(defun c:FixtureSchedule ( / ssContainers i cEnt cObj cName containerNames doc blocksDef fixList lcMainList lcRepList 
                          lcTapeList process-block-obj scan-nested-def defaultPath filename file cleanMText csvEscape 
                          addCount addQuantity splitKey writeTable isLightContainer getContainerNames pickContainers)
  (vl-load-com)
  
  ;; Helper 1: Pure AutoLISP MText cleaner (Strips CAD formatting like \f...;, \P, {}, etc.)
  (defun cleanMText (str / i len ch inBrace inSlash res)
    (if (and str (/= str ""))
      (progn
        (setq i 1 len (strlen str) res "" inBrace nil inSlash nil)
        (while (<= i len)
          (setq ch (substr str i 1))
          (cond
            ;; Handle backslash formatting codes (\P, \L, \f...;)
            ((= ch "\\")
             (if (and (< i len) (= (strcase (substr str (1+ i) 1)) "P"))
               (progn (setq res (strcat res " ")) (setq i (1+ i))) ; Replace \P linebreaks with a space
               (if (and (< i len) (member (strcase (substr str (1+ i) 1)) '("f" "H" "W" "C" "T" "Q" "A")))
                 ;; Skip formatting tags until semi-colon ';'
                 (while (and (<= i len) (/= (substr str i 1) ";"))
                   (setq i (1+ i))
                 )
                 (setq i (1+ i)) ; Skip escaped backslash or single char code
               )
             )
            )
            ;; Skip grouping braces { }
            ((or (= ch "{") (= ch "}")) nil)
            ;; Keep standard characters
            (t (setq res (strcat res ch)))
          )
          (setq i (1+ i))
        )
        res
      )
      ""
    )
  )

  ;; Helper 2: Clean MText and properly escape double quotes for CSV (turns " into "")
  (defun csvEscape (str / i len ch res)
    (setq str (cleanMText str))
    (setq i 1 len (strlen str) res "")
    (while (<= i len)
      (setq ch (substr str i 1))
      (if (= ch "\"")
        (setq res (strcat res "\"\"")) ; Double up quotes for CSV standard
        (setq res (strcat res ch))
      )
      (setq i (1+ i))
    )
    res
  )

  ;; Helper 3: Add 1 to a row's count, or start the row at 1
  (defun addCount (key lst)
    (if (assoc key lst)
      (subst (cons key (1+ (cdr (assoc key lst)))) (assoc key lst) lst)
      (cons (cons key 1) lst)
    )
  )

  ;; Helper 3A: Add a quantity attribute (HUB_COUNT, PI_COUNT) to a row's total. Blank or non-numbers count as 1
  (defun addQuantity (key qtyStr lst / qty)
    (setq qty (if (and qtyStr (/= qtyStr "")) (read qtyStr) 1))
    (if (not (numberp qty)) (setq qty 1))
    (if (assoc key lst)
      (subst (cons key (+ qty (cdr (assoc key lst)))) (assoc key lst) lst)
      (cons (cons key qty) lst)
    )
  )

  ;; Helper 3B: Split a "||" key back into its list of values
  (defun splitKey (str / idx res)
    (setq res '())
    (while (setq idx (vl-string-search "||" str))
      (setq res (append res (list (substr str 1 idx))))
      (setq str (substr str (+ idx 3)))
    )
    (append res (list str))
  )

  ;; Helper 3C: Write one table to the CSV (header row, data rows in found order, blank spacer row)
  (defun writeTable (file headers lst / row)
    (write-line headers file)
    (foreach pair (reverse lst)
      (setq row "")
      (foreach v (splitKey (car pair))
        (setq row (strcat row "\"" (csvEscape v) "\","))
      )
      (write-line (strcat row (vl-princ-to-string (cdr pair))) file)
    )
    (write-line "" file)
  )
  
  ;; Helper 3D: True if a block name is an L-series lighting container (L1.0, L10.0, L1.0E etc.)
  (defun isLightContainer (name)
    (wcmatch (strcase name) "L#`.#,L##`.#,L#`.#[NESW],L##`.#[NESW]")
  )

  ;; Helper 3E: Collect lighting container block names from the drawing, skip xrefs, sort L2.0 before L10.0
  (defun getContainerNames ( / blk name names)
    (vlax-for blk (vla-get-blocks (vla-get-activedocument (vlax-get-acad-object)))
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

  ;; Helper 3F: Container block pick-list dialog. The DCL is written to a temp file, loaded, then deleted.
  ;;   Returns the picked names, 'PICK if "Pick on Screen" was pressed, or nil if cancelled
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
      (setq fixList (addCount (strcat desVal "||" fixNameVal "||" fixPkgVal "||" housingVal "||" ledVal "||" driverVal "||" tempVal "||" wattVal "||" lumenVal "||" beamVal "||" finishVal) fixList))
    )
    (if (/= lcFixNameVal "")
      (setq lcMainList (addCount (strcat lcDesVal "||" lcFixNameVal "||" lcFixPkgVal "||" lcHousingVal "||" lcLedVal "||" lcShapeVal "||" lcTempVal "||" lcWattsVal "||" lcLumenVal "||" lcBeamAngleVal "||" lcOpticStyleVal "||" lcOpticAcessVal "||" lcFinishVal) lcMainList))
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
      (setq doc (vla-get-activedocument (vlax-get-acad-object)))
      (setq blocksDef (vla-get-blocks doc))

      ;; Recursive function to scan block definitions
      (defun scan-nested-def (bDefName / bDef obj subName)
        (setq bDef (vl-catch-all-apply 'vla-item (list blocksDef bDefName)))
        (if (and (not (vl-catch-all-error-p bDef))
                 (= (vla-get-IsXref bDef) :vlax-false))
          (vlax-for obj bDef
            (if (= (vla-get-ObjectName obj) "AcDbBlockReference")
              (progn
                (setq subName (strcase (vla-get-effectivename obj)))
                (if (member subName containerNames)
                  (scan-nested-def subName)
                  (process-block-obj obj)
                )
              )
            )
          )
        )
      )

      ;; Trigger the recursive scan for each selected container block name
      (foreach cName containerNames
        (scan-nested-def cName)
      )
      
      ;; Export CSV File
      (setq defaultPath "G:\\DESIGNS by Address\\0000 0000 ### Street Fixture Takeoff.csv")
      (setq filename (getfiled "Export Block Summary CSV" defaultPath "csv" 1))
      
      (if filename
        (progn
          (setq file (open filename "w"))
          
          ;; Write the 4 tables, one under the other
          (writeTable file "Designation,Fixture Name,Fixture Package,Housing #,LED #,Driver Type,Color Temp,Watts,Lumen,Beam Angle,Finish,Quantity" fixList)
          (writeTable file "Designation,Fixture Name,Fixture Package,Housing #,LED #,Shape,Temp,Watts,Lumen,Beam Angle,Optic Style,Optic Accessory,Finish,Quantity" lcMainList)
          (writeTable file "Fixture Name,Model #,Hub Total Quantity" lcRepList)
          (writeTable file "Tape Light,Tape Light Controller,Tape Light Power Interface,Length,Power Interface Quantity" lcTapeList)
          
          (close file)
          (princ (strcat "\nSuccess! Exported matching blocks to: " filename))
        )
        (princ "\nExport cancelled.")
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType FixtureSchedule to run the container-only network-enabled takeoff routine.")
(princ)