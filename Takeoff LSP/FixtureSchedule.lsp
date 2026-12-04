(defun c:FixtureSchedule ( / ssContainers i cEnt cObj cName containerNames doc blocksDef fixList lcMainList lcRepList
                          lcTapeList process-block-obj scan-nested-def addQuantity splitKey isLightContainer
                          getContainerNames pickContainers xlStart xlRange xlWriteBlock xlStyleHeader xlWriteTable
                          xlApp wbs wb sheets ws xlCol *error*)
  (vl-load-com)
  (setq doc (vla-get-activedocument (vlax-get-acad-object)))
  (setq blocksDef (vla-get-blocks doc))
  
   ;;Error handler: if Excel was started, turn screen updates back on, show it, and release its objects
  (defun *error* (msg)
    (if (and (= (type xlApp) 'VLA-OBJECT) (not (vlax-object-released-p xlApp)))
      (progn
        (vl-catch-all-apply 'vlax-put-property (list xlApp 'ScreenUpdating :vlax-true))
        (vl-catch-all-apply 'vlax-put-property (list xlApp 'Visible :vlax-true))
      )
    )
    (foreach o (list ws sheets wb wbs xlApp)
      (if (and (= (type o) 'VLA-OBJECT) (not (vlax-object-released-p o)))
        (vl-catch-all-apply 'vlax-release-object (list o))
      )
    )
    (gc)
    (if (and msg (not (wcmatch (strcase msg t) "*break*,*cancel*,*exit*")))
      (princ (strcat "\nError: " msg))
    )
    (princ)
  )

  ;; Helper 3: Add a quantity to a row's total ("1" for each fixture, or the HUB_COUNT / PI_COUNT value)
  (defun addQuantity (key qtyStr lst / qty)
    (setq qty (if (and qtyStr (/= qtyStr "")) (read qtyStr) 1))
    (if (assoc key lst)
      (subst (cons key (+ qty (cdr (assoc key lst)))) (assoc key lst) lst)
      (cons (cons key qty) lst)
    )
  )

  ;; Helper 3A: Split a "||" key back into its list of values
  (defun splitKey (str / idx res)
    (setq res '())
    (while (setq idx (vl-string-search "||" str))
      (setq res (append res (list (substr str 1 idx))))
      (setq str (substr str (+ idx 3)))
    )
    (append res (list str))
  )

  ;; Helper 3C: True if a block name is an L-series lighting container (L1.0, L10.0, L1.0E etc.)
  (defun isLightContainer (name)
    (wcmatch (strcase name) "L#`.#,L##`.#,L#`.#[NESW],L##`.#[NESW]")
  )

  ;; Helper 3D: Collect lighting container block names from the drawing, skip xrefs, sort L2.0 before L10.0
  (defun getContainerNames ( / blk name names)
    (vlax-for blk blocksDef
      (setq name (strcase (vla-get-name blk)))
      (if (and (= (vla-get-IsXref blk) :vlax-false) (isLightContainer name))
        (setq names (cons name names))
      )
    )
    (vl-sort names
      '(lambda (a b)
         (if (= (atoi (substr a 2)) (atoi (substr b 2)))
           (< a b)
           (< (atoi (substr a 2)) (atoi (substr b 2)))
         )
       )
    )
  )

  ;; Helper 3E: Container block pick-list dialog. The DCL is written to a temp file, loaded, then deleted.
  ;; Returns the picked names, 'PICK if "Pick on Screen" was pressed, or nil if cancelled
  (defun pickContainers (names / dclFile f dcl res sel allStr i)
    (setq dclFile (vl-filename-mktemp "fspick" nil ".dcl")
          f       (open dclFile "w"))
    (foreach ln
      '("FSPick : dialog {"
        "  label = \"Fixture Schedule - Container Blocks\";"
        "  : list_box { key = \"blocks\"; multiple_select = true; width = 30; height = 15; }"
        "  : row {"
        "    : button { key = \"all\"; label = \"Select All\"; }"
        "    : button { key = \"pick\"; label = \"Pick on Screen\"; }"
        "  }"
        "  ok_cancel;"
        "}")
      (write-line ln f)
    )
    (close f)
    ;; Build "0 1 2 ..." so Select All can highlight every row
    (setq allStr "" i 0)
    (repeat (length names)
      (setq allStr (strcat allStr (itoa i) " ") i (1+ i))
    )
    (setq allStr (vl-string-right-trim " " allStr))
    (setq dcl (load_dialog dclFile))
    (if (and (> dcl 0) (new_dialog "FSPick" dcl))
      (progn
        (start_list "blocks")
        (foreach n names (add_list n))
        (end_list)
        (action_tile "all" "(set_tile \"blocks\" allStr)")
        (action_tile "pick" "(done_dialog 2)")
        (action_tile "accept" "(setq sel (get_tile \"blocks\")) (done_dialog 1)")
        (action_tile "cancel" "(done_dialog 0)")
        (setq res (start_dialog))
      )
      (princ "\nCould not load the container block dialog.")
    )
    (if (> dcl 0) (unload_dialog dcl))
    (vl-file-delete dclFile)
    (cond
      ((= res 2) 'PICK)
      ((and (= res 1) sel (/= sel "")) (mapcar '(lambda (x) (nth x names)) (read (strcat "(" sel ")"))))
    )
  )

  ;; Helper 3F: Scan a container block definition and process every block inside it
  (defun scan-nested-def (bDefName / bDef obj)
    (setq bDef (vl-catch-all-apply 'vla-item (list blocksDef bDefName)))
    (if (and (not (vl-catch-all-error-p bDef))
             (= (vla-get-IsXref bDef) :vlax-false))
      (vlax-for obj bDef
        (if (= (vla-get-ObjectName obj) "AcDbBlockReference")
          (process-block-obj obj)
        )
      )
    )
  )

    ;; Helper 3G: Start Excel (returns the Application or nil)
  (defun xlStart ( / app)
    (setq app (vl-catch-all-apply 'vlax-get-or-create-object (list "Excel.Application")))
    (if (or (null app) (vl-catch-all-error-p app)) nil app)
  )

  ;; Helper 3H: Get a cell range (row1,col1 to row2,col2)
  (defun xlRange (ws r1 c1 r2 c2 / cells a b rng)
    (setq cells (vlax-get-property ws 'Cells)
          a     (vlax-variant-value (vlax-get-property cells 'Item r1 c1))
          b     (vlax-variant-value (vlax-get-property cells 'Item r2 c2))
          rng   (vlax-get-property ws 'Range a b))
    (vlax-release-object a) (vlax-release-object b) (vlax-release-object cells)
    rng
  )

  ;; Helper 3I: Write a block of rows in one call. Every column is set to Text so Excel keeps values
  ;;   like 1/2 or 02 exactly as typed. numCols = 1-based columns that stay General (numbers).
  (defun xlWriteBlock (ws row col rows numCols / nR nC sa r c rng colRng)
    (setq nR (length rows)
          nC (if rows (apply 'max (mapcar 'length rows)) 0))
    (if (and (> nR 0) (> nC 0))
      (progn
        (setq sa (vlax-make-safearray vlax-vbVariant (cons 0 (1- nR)) (cons 0 (1- nC))) r 0)
        (foreach rw rows
          (setq c 0)
          (foreach v rw
            (if (and v (/= v "")) (vlax-safearray-put-element sa r c v))
            (setq c (1+ c))
          )
          (setq r (1+ r))
        )
        (setq rng (xlRange ws row col (+ row nR -1) (+ col nC -1)))
        (vlax-put-property rng 'NumberFormat "@")
        (foreach n numCols
          (setq colRng (xlRange ws row (+ col n -1) (+ row nR -1) (+ col n -1)))
          (vlax-put-property colRng 'NumberFormat "General")
          (vlax-release-object colRng)
        )
        (vlax-put-property rng 'Value2 (vlax-make-variant sa))
        (vlax-release-object rng)
      )
    )
  )

  ;; Helper 3J: Make a table's header row bold
  (defun xlStyleHeader (ws row c1 c2 / rng font)
    (setq rng  (xlRange ws row c1 row c2)
          font (vlax-get-property rng 'Font))
    (vlax-put-property font 'Bold :vlax-true)
    (vlax-release-object font)
    (vlax-release-object rng)
  )

  ;; Helper 3K: Write one table starting at column col (bold header in row 1, data rows in found order from row 2)
  ;;   The lists are built newest first, so consing them back puts the rows in found order.
  ;;   Returns the column the next table starts on (one blank column after this table).
  (defun xlWriteTable (ws col headers lst / rows)
    (setq rows '())
    (foreach pair lst
      (setq rows (cons (append (splitKey (car pair)) (list (cdr pair))) rows))
    )
    (xlWriteBlock ws 1 col (list headers) nil)
    (xlStyleHeader ws 1 col (+ col (length headers) -1))
    (xlWriteBlock ws 2 col rows (list (length headers)))
    (+ col (length headers) 1)
  )
  (setq fixList '() lcMainList '() lcRepList '() lcTapeList '())
  
  ;; Function to process any individual block reference object
  (defun process-block-obj (blkObj / attTag attVal
                                     desVal fixNameVal fixPkgVal housingVal ledVal driverVal
                                     tempVal wattVal lumenVal beamVal finishVal
                                     lcDesVal lcFixNameVal lcFixPkgVal lcHousingVal lcLedVal lcShapeVal
                                     lcTempVal lcWattsVal lcLumenVal lcBeamAngleVal lcOpticStyleVal
                                     lcOpticAcessVal lcFinishVal
                                     lcRepHubVal lcRepHubNumVal hubCountVal
                                     lcTapeLightVal lcTlCtrlVal lcTlPwrIntVal piCountVal)
    ;; Initialize attributes
    (setq desVal "" fixNameVal "" fixPkgVal "" housingVal "" ledVal "" driverVal ""
          tempVal "" wattVal "" lumenVal "" beamVal "" finishVal ""
          lcDesVal "" lcFixNameVal "" lcFixPkgVal "" lcHousingVal "" lcLedVal "" lcShapeVal ""
          lcTempVal "" lcWattsVal "" lcLumenVal "" lcBeamAngleVal "" lcOpticStyleVal ""
          lcOpticAcessVal "" lcFinishVal ""
          lcRepHubVal "" lcRepHubNumVal "" hubCountVal ""
          lcTapeLightVal "" lcTlCtrlVal "" lcTlPwrIntVal "" piCountVal "")

    ;; Read each attribute tag (exact match) and store its value
    (if (= (vla-get-hasattributes blkObj) :vlax-true)
      (foreach att (vlax-invoke blkObj 'GetAttributes)
        (setq attTag (strcase (vla-get-tagstring att)))
        (setq attVal (vla-get-textstring att))
        (cond
          ;; Fixtures
          ((= attTag "DESIG")         (setq desVal attVal))
          ((= attTag "FIX_NAME")      (setq fixNameVal attVal))
          ((= attTag "FIX_PKG")       (setq fixPkgVal attVal))
          ((= attTag "HOUSING_DESIG") (setq housingVal attVal))
          ((= attTag "LED_DESIG")     (setq ledVal attVal))
          ((= attTag "DRIVER")        (setq driverVal attVal))
          ((= attTag "TEMP")          (setq tempVal attVal))
          ((= attTag "WATTS")         (setq wattVal attVal))
          ((= attTag "LUMEN")         (setq lumenVal attVal))
          ((= attTag "BEAM_ANGLE")    (setq beamVal attVal))
          ((= attTag "FINISH")        (setq finishVal attVal))

          ;; Lighting Control - Fixtures
          ((= attTag "LC_DESIG")         (setq lcDesVal attVal))
          ((= attTag "LC_FIX_NAME")      (setq lcFixNameVal attVal))
          ((= attTag "LC_FIX_PKG")       (setq lcFixPkgVal attVal))
          ((= attTag "LC_HOUSING_DESIG") (setq lcHousingVal attVal))
          ((= attTag "LC_LED_DESIG")     (setq lcLedVal attVal))
          ((= attTag "LC_SHAPE")         (setq lcShapeVal attVal))
          ((= attTag "LC_TEMP")          (setq lcTempVal attVal))
          ((= attTag "LC_WATTS")         (setq lcWattsVal attVal))
          ((= attTag "LC_LUMEN")         (setq lcLumenVal attVal))
          ((= attTag "LC_BEAM_ANGLE")    (setq lcBeamAngleVal attVal))
          ((= attTag "LC_OPTIC_STYLE")   (setq lcOpticStyleVal attVal))
          ((= attTag "LC_OPTIC_ACESS")   (setq lcOpticAcessVal attVal))
          ((= attTag "LC_FINISH")        (setq lcFinishVal attVal))

          ;; Lighting Control - Hubs and Tape Light
          ((= attTag "LC_REP/HUB")            (setq lcRepHubVal attVal))
          ((= attTag "LC_REP/HUB_DESIG")      (setq lcRepHubNumVal attVal))
          ((= attTag "HUB_COUNT")             (setq hubCountVal attVal))
          ((= attTag "LC_TAPE_LIGHT")         (setq lcTapeLightVal attVal))
          ((= attTag "LC_TL_CONTROLLER")      (setq lcTlCtrlVal attVal))
          ((= attTag "LC_TL_POWER_INTERFACE") (setq lcTlPwrIntVal attVal))
          ((= attTag "PI_COUNT")              (setq piCountVal attVal))
        )
      )
    )

    ;; Routing: each table only takes blocks that have its key tag filled in
    (if (/= fixNameVal "")
      (setq fixList (addQuantity (strcat desVal "||" fixNameVal "||" fixPkgVal "||" housingVal "||" ledVal "||" driverVal "||" tempVal "||" wattVal "||" lumenVal "||" beamVal "||" finishVal) "1" fixList))
    )
    (if (/= lcFixNameVal "")
      (setq lcMainList (addQuantity (strcat lcDesVal "||" lcFixNameVal "||" lcFixPkgVal "||" lcHousingVal "||" lcLedVal "||" lcShapeVal "||" lcTempVal "||" lcWattsVal "||" lcLumenVal "||" lcBeamAngleVal "||" lcOpticStyleVal "||" lcOpticAcessVal "||" lcFinishVal) "1" lcMainList))
    )
    (if (/= lcRepHubVal "")
      (setq lcRepList (addQuantity (strcat lcRepHubVal "||" lcRepHubNumVal) hubCountVal lcRepList))
    )
    ;; The empty slot after the power interface is the blank Length column
    (if (/= lcTapeLightVal "")
      (setq lcTapeList (addQuantity (strcat lcTapeLightVal "||" lcTlCtrlVal "||" lcTlPwrIntVal "||") piCountVal lcTapeList))
    )
  )

  ;; Pick container blocks from the dialog, or on screen if "Pick on Screen" was pressed
  (setq containerNames (pickContainers (getContainerNames)))
  (if (= containerNames 'PICK)
    (progn
      (setq containerNames '())
      (princ "\nSelect specific container blocks to look inside: ")
      (if (setq ssContainers (ssget '((0 . "INSERT"))))
        (repeat (setq i (sslength ssContainers))
          (setq cEnt (ssname ssContainers (setq i (1- i))))
          (setq cObj (vlax-ename->vla-object cEnt))
          (setq cName (strcase (vla-get-effectivename cObj)))
          ;; Only keep L-series lighting containers, anything else picked is dropped
          (if (and (isLightContainer cName) (not (member cName containerNames)))
            (setq containerNames (cons cName containerNames))
          )
        )
      )
    )
  )
  
  (if containerNames
    (progn
      (princ "\nScanning recursively inside selected container blocks...")

      ;; Trigger the recursive scan for each selected container block name
      (foreach cName containerNames
        (scan-nested-def cName)
      )
      
      ;; Export to Excel (workbook is left open and unsaved)
      (setq xlApp (xlStart))
      (if (null xlApp)
        (princ "\nExcel could not be started. Export stopped.")
        (progn
          (vlax-put-property xlApp 'ScreenUpdating :vlax-false)
          (setq wbs    (vlax-get-property xlApp 'Workbooks)
                wb     (vlax-invoke-method wbs 'Add)
                sheets (vlax-get-property wb 'Worksheets)
                ws     (vlax-get-property sheets 'Item 1))
          (vlax-put-property ws 'Name "Fixture Schedule")

          ;; Write the 4 tables on one sheet, side by side with a blank column between them
          (setq xlCol 1)
          (setq xlCol (xlWriteTable ws xlCol '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Driver Type" "Color Temp" "Watts" "Lumen" "Beam Angle" "Finish" "Quantity") fixList))
          (setq xlCol (xlWriteTable ws xlCol '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Shape" "Temp" "Watts" "Lumen" "Beam Angle" "Optic Style" "Optic Accessory" "Finish" "Quantity") lcMainList))
          (setq xlCol (xlWriteTable ws xlCol '("Fixture Name" "Model #" "Hub Total Quantity") lcRepList))
          (setq xlCol (xlWriteTable ws xlCol '("Tape Light" "Tape Light Controller" "Tape Light Power Interface" "Length" "Power Interface Quantity") lcTapeList))
          
          ;; Autofit columns, show Excel, release everything
          (vlax-invoke-method (vlax-get-property (vlax-get-property ws 'UsedRange) 'Columns) 'AutoFit)
          (vlax-invoke-method ws 'Activate)
          (vlax-put-property xlApp 'ScreenUpdating :vlax-true)
          (vlax-put-property xlApp 'Visible :vlax-true)
          (vlax-release-object ws) (vlax-release-object sheets) (vlax-release-object wb) (vlax-release-object wbs) (vlax-release-object xlApp)
          (setq xlApp nil)
          (gc)
          (princ "\nSuccess! Fixture Schedule workbook is open in Excel (not saved yet).")
        )
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType FixtureSchedule to run the container-only network-enabled takeoff routine.")
(princ)