;; ---------------------------------------------------------
;; Helper 1: Accumulate Data Lists
;; ---------------------------------------------------------
(defun addCount (key lst)
  (if (assoc key lst)
    (subst (cons key (1+ (cdr (assoc key lst)))) (assoc key lst) lst)
    (cons (cons key 1) lst)
  )
)

(defun addQuantity (key qtyStr lst / qty)
  (setq qty (if (and qtyStr (/= qtyStr "")) (read qtyStr) 1))
  (if (not (numberp qty)) (setq qty 1))
  (if (assoc key lst)
    (subst (cons key (+ qty (cdr (assoc key lst)))) (assoc key lst) lst)
    (cons (cons key qty) lst)
  )
)

;; ---------------------------------------------------------
;; Helper 2: Split "||"-Delimited Key
;; ---------------------------------------------------------
(defun splitKey (str / idx res)
  (setq res '())
  (while (setq idx (vl-string-search "||" str))
    (setq res (append res (list (substr str 1 idx))))
    (setq str (substr str (+ idx 3)))
  )
  (append res (list str))
)
;; ---------------------------------------------------------
;; Helper 2A: Natural Sort Compare (ROOM 2 before ROOM 10)
;; ---------------------------------------------------------
(defun natChunks (str / res i ch cur)
  (setq res '() cur "" i 1)
  (while (<= i (strlen str))
    (setq ch (substr str i 1))
    (if (and (/= cur "") (/= (wcmatch ch "#") (wcmatch (substr cur 1 1) "#")))
      (setq res (cons cur res) cur "")
    )
    (setq cur (strcat cur ch) i (1+ i))
  )
  (if (/= cur "") (setq res (cons cur res)))
  (reverse res)
)

(defun natLess (a b / ca cb x y res done)
  (setq ca (natChunks a) cb (natChunks b))
  (while (and (not done) ca cb)
    (setq x (car ca) y (car cb))
    (cond
      ((= x y) (setq ca (cdr ca) cb (cdr cb)))
      ((and (wcmatch x "#*") (wcmatch y "#*") (/= (atoi x) (atoi y)))
       (setq res (< (atoi x) (atoi y)) done t))
      (t (setq res (< x y) done t))
    )
  )
  (if done res (< (length ca) (length cb)))
)

(defun natSort (lst keyFn)
  (mapcar '(lambda (n) (nth n lst))
          (vl-sort-i lst '(lambda (a b) (natLess (apply keyFn (list a)) (apply keyFn (list b))))))
)
;; ---------------------------------------------------------
;; Helper 3: Start Excel (returns the Application or nil)
;; ---------------------------------------------------------
(defun xlStart ( / app)
  (setq app (vl-catch-all-apply 'vlax-get-or-create-object (list "Excel.Application")))
  (if (or (null app) (vl-catch-all-error-p app)) nil app)
)

;; ---------------------------------------------------------
;; Helper 3A: Get a Cell Range (row1,col1 to row2,col2)
;; ---------------------------------------------------------
(defun xlRange (ws r1 c1 r2 c2 / cells a b rng)
  (setq cells (vlax-get-property ws 'Cells)
        a     (vlax-variant-value (vlax-get-property cells 'Item r1 c1))
        b     (vlax-variant-value (vlax-get-property cells 'Item r2 c2))
        rng   (vlax-get-property ws 'Range a b))
  (vlax-release-object a) (vlax-release-object b) (vlax-release-object cells)
  rng
)

;; ---------------------------------------------------------
;; Helper 3B: Write a Block of Rows in One Call
;;   rows    = list of row lists (strings, integers or nil)
;;   numCols = 1-based columns inside the block that hold numbers;
;;             every other column is set to Text so Excel keeps
;;             values like 1/2 or 02 exactly as typed
;; ---------------------------------------------------------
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

;; ---------------------------------------------------------
;; Helper 3C: Style a Header Row (bold) or Room Banner Row
;;            (bold navy text on light blue fill)
;; ---------------------------------------------------------
(defun xlStyleRow (ws row c1 c2 isBanner / rng font fill)
  (setq rng  (xlRange ws row c1 row c2)
        font (vlax-get-property rng 'Font))
  (vlax-put-property font 'Bold :vlax-true)
  (if isBanner
    (progn
      (vlax-put-property font 'Color 8388608)
      (setq fill (vlax-get-property rng 'Interior))
      (vlax-put-property fill 'Color 16773862)
      (vlax-release-object fill)
    )
  )
  (vlax-release-object font)
  (vlax-release-object rng)
)

;; ---------------------------------------------------------
;; Helper 4: Room Grouping (Sorted by Room Name, with Banners and Spacers)
;; ---------------------------------------------------------
(defun getGroupedRows (dataList roomIdx / sortedGroups rowsOut roomName grp)
  (setq sortedGroups '())
  (foreach pair dataList
    (setq roomName (nth roomIdx (splitKey (car pair))))
    (if (or (= roomName nil) (= roomName "")) (setq roomName "UNASSIGNED"))
    (setq grp (assoc roomName sortedGroups))
    (if grp
      (setq sortedGroups (subst (cons roomName (append (cdr grp) (list pair))) grp sortedGroups))
      (setq sortedGroups (append sortedGroups (list (cons roomName (list pair)))))
    )
  )
  (setq sortedGroups (natSort sortedGroups '(lambda (g) (car g))))
  (setq rowsOut '())
  (foreach group sortedGroups
    (setq rowsOut (append rowsOut (list (list 'BANNER (car group)))))
    (foreach pair (natSort (cdr group) '(lambda (p) (car (splitKey (car p)))))
      (setq rowsOut (append rowsOut (list pair)))
    )
    (setq rowsOut (append rowsOut (list '(SPACER))))
  )
  rowsOut
)

;; ---------------------------------------------------------
;; Helper 4A: Turn Grouped Rows into Plain Row Lists
;;   Returns (rows bannerIndexes). The room column is left out,
;;   the quantity goes last as a number, and a spacer is an
;;   empty row.
;; ---------------------------------------------------------
(defun buildTableRows (dataList roomIdx / rows banners tokens vals i)
  (setq rows '() banners '())
  (foreach rowItem (getGroupedRows dataList roomIdx)
    (cond
      ((eq (car rowItem) 'BANNER)
       (setq banners (cons (length rows) banners)
             rows    (cons (list (strcat "--- " (cadr rowItem) " ---")) rows))
      )
      ((eq (car rowItem) 'SPACER) (setq rows (cons '() rows)))
      (t
       (setq tokens (splitKey (car rowItem)) vals '() i 0)
       (foreach tk tokens
         (if (/= i roomIdx) (setq vals (cons tk vals)))
         (setq i (1+ i))
       )
       (setq rows (cons (reverse (cons (cdr rowItem) vals)) rows))
      )
    )
  )
  (list (reverse rows) (reverse banners))
)

;; ---------------------------------------------------------
;; Helper 4B: Write One Room-Grouped Table to a Sheet
;;   col = first column of the table (1 = A). The header goes
;;   in row 1 and data starts in row 2. Last column = Quantity.
;; ---------------------------------------------------------
(defun xlWriteTable (ws col headers dataList roomIdx / nCols built)
  (setq nCols (length headers)
        built (buildTableRows dataList roomIdx))
  (xlWriteBlock ws 1 col (list headers) nil)
  (xlStyleRow ws 1 col (+ col nCols -1) nil)
  (xlWriteBlock ws 2 col (car built) (list nCols))
  (foreach b (cadr built)
    (xlStyleRow ws (+ 2 b) col (+ col nCols -1) t)
  )
)

;; ---------------------------------------------------------
;; Helper 5: Collect Container Block Names (L/P/LV scheme)
;;   Matches L1.0, P2.0, LV1.0, L1.0E, P10.0N etc. (suffix N/E/S/W).
;;   Skips xrefs. Sorted naturally (L2.0 before L10.0).
;; ---------------------------------------------------------
(defun getContainerNames ( / blk name names)
  (vlax-for blk (vla-get-blocks (vla-get-activedocument (vlax-get-acad-object)))
    (setq name (strcase (vla-get-name blk)))
    (if (and (= (vla-get-IsXref blk) :vlax-false)
             (wcmatch name (strcat "L#`.#,L##`.#,L#`.#[NESW],L##`.#[NESW],"
                                   "P#`.#,P##`.#,P#`.#[NESW],P##`.#[NESW],"
                                   "LV#`.#,LV##`.#,LV#`.#[NESW],LV##`.#[NESW]")))
      (setq names (cons name names))
    )
  )
  (natSort names '(lambda (n) n))
)

;; ---------------------------------------------------------
;; Helper 5A: Container Block Pick-List Dialog
;;   Returns the picked block names, 'PICK if "Pick on Screen"
;;   was pressed, or nil if cancelled or nothing was picked.
;; ---------------------------------------------------------
(defun pickContainers (names / dclFile f dcl res sel allStr i)
  (setq dclFile (vl-filename-mktemp "mtpick" nil ".dcl")
        f       (open dclFile "w"))
  (foreach ln
    '("MTPick : dialog {"
      "  label = \"Master Takeoff - Container Blocks\";"
      "  : list_box { key = \"blocks\"; multiple_select = true; width = 30; height = 15; }"
      "  : row {"
      "    : button { key = \"all\"; label = \"Select All\"; }"
      "    : button { key = \"pick\"; label = \"Pick on Screen\"; }"
      "  }"
      "  ok_cancel;"
      "}")
    (write-line ln f))
  (close f)
  (setq allStr "" i 0)
  (repeat (length names)
    (setq allStr (strcat allStr (itoa i) " ") i (1+ i)))
  (setq allStr (vl-string-right-trim " " allStr))
  (setq dcl (load_dialog dclFile))
  (if (and (> dcl 0) (new_dialog "MTPick" dcl))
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
    ((and (= res 1) (/= sel "")) (mapcar '(lambda (x) (nth x names)) (read (strcat "(" sel ")"))))
  )
)

;; =========================================================
;; MAIN COMMAND: MasterTakeoff
;; =========================================================
(defun c:MasterTakeoff ( / fixList lcMainList lcRepList lcTapeList lcKeypadList swList plugStdList plugHrList lvList
                           process-block-obj ssContainers i cEnt cObj cName containerNames doc
                           blocksDef scan-nested-def maxRows idx hrTokens rowItem
                           xlApp wbs wb sheets ws wsList rows
                        *error*)
  (vl-load-com)
(defun *error* (msg)
    ;; If Excel was started, turn screen updates back on and show it
    (if (and (= (type xlApp) 'VLA-OBJECT) (not (vlax-object-released-p xlApp)))
      (progn
        (vl-catch-all-apply 'vlax-put-property (list xlApp 'ScreenUpdating :vlax-true))
        (vl-catch-all-apply 'vlax-put-property (list xlApp 'Visible :vlax-true))
      )
    )
    ;; Release any Excel objects still held
    (foreach o (append wsList (list sheets wb wbs xlApp))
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
  (setq fixList '() lcMainList '() lcRepList '() lcTapeList '() lcKeypadList '() swList '() plugStdList '() plugHrList '() lvList '())

  ;; Attribute Extraction Function
  (defun process-block-obj (blkObj / attTag attVal
                                     desVal fixNameVal fixPkgVal housingVal ledVal driverVal
                                     tempVal wattVal lumenVal beamVal finishVal lengthVal roomVal
                                     lcDesVal lcFixNameVal lcFixPkgVal lcHousingVal lcLedVal lcShapeVal
                                     lcTempVal lcWattsVal lcLumenVal lcBeamAngleVal lcOpticStyleVal
                                     lcOpticAcessVal lcFinishVal lcLengthVal lcRoomVal lcRepHubVal lcRepHubNumVal hubCountVal
                                     lcTapeLightVal lcTlCtrlVal lcTlPwrIntVal piCountVal
                                     lcKeypadVal lcModelDesigVal lcButtonsVal lcKeypadRoomVal
                                     swVal slRoomVal plugVal hrVal lvFixNameVal lvRoomVal)
    (setq desVal "" fixNameVal "" fixPkgVal "" housingVal "" ledVal "" driverVal ""
          tempVal "" wattVal "" lumenVal "" beamVal "" finishVal "" lengthVal "" roomVal ""
          lcDesVal "" lcFixNameVal "" lcFixPkgVal "" lcHousingVal "" lcLedVal "" lcShapeVal ""
          lcTempVal "" lcWattsVal "" lcLumenVal "" lcBeamAngleVal "" lcOpticStyleVal ""
          lcOpticAcessVal "" lcFinishVal "" lcLengthVal "" lcRoomVal "" lcRepHubVal "" lcRepHubNumVal "" hubCountVal ""
          lcTapeLightVal "" lcTlCtrlVal "" lcTlPwrIntVal "" piCountVal ""
          lcKeypadVal "" lcModelDesigVal "" lcButtonsVal "" lcKeypadRoomVal ""
          swVal "" slRoomVal "" plugVal "" hrVal "" lvFixNameVal "" lvRoomVal "")

    (if (and blkObj (= (vla-get-objectname blkObj) "AcDbBlockReference"))
      (progn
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
                  ((= attTag "LENGTH")        (setq lengthVal attVal))
                  ((= attTag "ROOM")          (setq roomVal attVal))

                  ;; Lighting Control - Fixtures
                  ((= attTag "LC_DESIG")          (setq lcDesVal attVal))
                  ((= attTag "LC_FIX_NAME")       (setq lcFixNameVal attVal))
                  ((= attTag "LC_FIX_PKG")        (setq lcFixPkgVal attVal))
                  ((= attTag "LC_HOUSING_DESIG")  (setq lcHousingVal attVal))
                  ((= attTag "LC_LED_DESIG")      (setq lcLedVal attVal))
                  ((= attTag "LC_SHAPE")          (setq lcShapeVal attVal))
                  ((= attTag "LC_TEMP")           (setq lcTempVal attVal))
                  ((= attTag "LC_WATTS")          (setq lcWattsVal attVal))
                  ((= attTag "LC_LUMEN")          (setq lcLumenVal attVal))
                  ((= attTag "LC_BEAM_ANGLE")     (setq lcBeamAngleVal attVal))
                  ((= attTag "LC_OPTIC_STYLE")    (setq lcOpticStyleVal attVal))
                  ((= attTag "LC_OPTIC_ACESS")    (setq lcOpticAcessVal attVal))
                  ((= attTag "LC_FINISH")         (setq lcFinishVal attVal))
                  ((= attTag "LC_LENGTH")         (setq lcLengthVal attVal))
                  ((= attTag "LC_ROOM")           (setq lcRoomVal attVal))

                  ;; Lighting Control - Hubs and Tape Light
                  ((= attTag "LC_REP/HUB_DESIG")      (setq lcRepHubNumVal attVal))
                  ((= attTag "LC_REP/HUB")            (setq lcRepHubVal attVal))
                  ((= attTag "HUB_COUNT")             (setq hubCountVal attVal))
                  ((= attTag "LC_TAPE_LIGHT")         (setq lcTapeLightVal attVal))
                  ((= attTag "LC_TL_CONTROLLER")      (setq lcTlCtrlVal attVal))
                  ((= attTag "LC_TL_POWER_INTERFACE") (setq lcTlPwrIntVal attVal))
                  ((= attTag "PI_COUNT")              (setq piCountVal attVal))

                  ;; Lighting Control - Keypads
                  ((= attTag "LC_KEYPAD")         (setq lcKeypadVal attVal))
                  ((= attTag "LC_MODEL_DESIG")    (setq lcModelDesigVal attVal))
                  ((= attTag "LC_BUTTONS")        (setq lcButtonsVal attVal))
                  ((= attTag "LC_KEYPAD_ROOM")    (setq lcKeypadRoomVal attVal))

                  ;; Switches and Plugs
                  ((= attTag "SWITCH_COMBO")      (setq swVal attVal))
                  ((= attTag "SL_ROOM")           (setq slRoomVal attVal))
                  ((= attTag "PLUG_TYPE")         (setq plugVal attVal))
                  ((= attTag "HR")                (setq hrVal attVal))

                  ;; Low Voltage
                  ((= attTag "LV_FIX_NAME")       (setq lvFixNameVal attVal))
                  ((= attTag "LV_ROOM")           (setq lvRoomVal attVal))
                )

          )
        )
      )
    )

    ;; Routing
    (if (or (/= fixPkgVal "") (/= driverVal "") (and (or (/= desVal "") (/= fixNameVal "")) (= lcDesVal "") (= lcFixNameVal "")))
      (setq fixList (addCount (strcat desVal "||" fixNameVal "||" fixPkgVal "||" housingVal "||" ledVal "||" driverVal "||" tempVal "||" wattVal "||" lumenVal "||" beamVal "||" finishVal "||" lengthVal "||" roomVal) fixList))
    )
    (if (or (/= lcDesVal "") (/= lcFixNameVal "") (/= lcShapeVal ""))
      (setq lcMainList (addCount (strcat lcDesVal "||" lcFixNameVal "||" lcFixPkgVal "||" lcHousingVal "||" lcLedVal "||" lcShapeVal "||" lcTempVal "||" lcWattsVal "||" lcLumenVal "||" lcBeamAngleVal "||" lcOpticStyleVal "||" lcOpticAcessVal "||" lcFinishVal "||" lcLengthVal "||" lcRoomVal) lcMainList))
    )
    (if (or (/= lcRepHubVal "") (/= lcRepHubNumVal ""))
      (setq lcRepList (addQuantity (strcat lcRepHubVal "||" lcRepHubNumVal "||" lcRoomVal) hubCountVal lcRepList))
    )
    (if (or (/= lcTapeLightVal "") (/= lcTlCtrlVal "") (/= lcTlPwrIntVal ""))
      (setq lcTapeList (addQuantity (strcat lcTapeLightVal "||" lcTlCtrlVal "||" lcTlPwrIntVal "||" lcRoomVal) piCountVal lcTapeList))
    )
    (if (or (/= lcKeypadVal "") (/= lcModelDesigVal "") (/= lcButtonsVal "") (/= lcKeypadRoomVal ""))
      (setq lcKeypadList (addCount (strcat lcKeypadVal "||" lcModelDesigVal "||" lcButtonsVal "||" lcKeypadRoomVal) lcKeypadList))
    )
    (if (or (/= swVal "") (/= slRoomVal ""))
      (setq swList (addCount (strcat swVal "||" slRoomVal) swList))
    )
    (if (or (/= plugVal "") (/= hrVal ""))
      (if (/= hrVal "")
        (setq plugHrList  (addCount (strcat (if (= plugVal "") "" plugVal) "||" hrVal) plugHrList))
        (setq plugStdList (addCount plugVal plugStdList))
      )
    )
    (if (or (/= lvFixNameVal "") (/= lvRoomVal ""))
      (setq lvList (addCount (strcat lvFixNameVal "||" lvRoomVal) lvList))
    )
  )

  ;; Selection & Recursive Scan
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
          (if (not (member cName containerNames)) (setq containerNames (cons cName containerNames)))
        )
      )
    )
  )

  (if containerNames
    (progn

      (princ "\nScanning recursively inside selected container blocks...")
      (setq doc (vla-get-activedocument (vlax-get-acad-object)))
      (setq blocksDef (vla-get-blocks doc))

      (defun scan-nested-def (bDefName / bDef obj subName)
        (setq bDef (vl-catch-all-apply 'vla-item (list blocksDef bDefName)))
        (if (and (not (vl-catch-all-error-p bDef))
                 (= (vla-get-IsXref bDef) :vlax-false))
          (vlax-for obj bDef
            (if (= (vla-get-ObjectName obj) "AcDbBlockReference")
              (progn
                (setq subName (strcase (vla-get-effectivename obj)))
                (if (member subName containerNames) (scan-nested-def subName) (process-block-obj obj))
              )
            )
          )
        )
      )
      
      (foreach cName containerNames (scan-nested-def cName))
      (setq fixList (reverse fixList) lcMainList (reverse lcMainList) lcRepList (reverse lcRepList)
            lcTapeList (reverse lcTapeList) lcKeypadList (reverse lcKeypadList) swList (reverse swList)
            plugStdList (reverse plugStdList) plugHrList (reverse plugHrList) lvList (reverse lvList))

    ;; Excel Export (workbook is left open and unsaved)
      (setq xlApp (xlStart))
      (if (null xlApp)
        (princ "\nExcel could not be started. Export stopped.")
        (progn
          (vlax-put-property xlApp 'ScreenUpdating :vlax-false)
          (setq wbs    (vlax-get-property xlApp 'Workbooks)
                wb     (vlax-invoke-method wbs 'Add)
                sheets (vlax-get-property wb 'Worksheets))

          ;; Make sure the workbook has 6 sheets, then name them in order
          (while (< (vlax-get-property sheets 'Count) 6)
            (vlax-invoke-method sheets 'Add)
          )
          (setq wsList '() idx 1)
          (foreach nm '("Fixtures" "Lighting Control" "Keypads" "Switches" "Plugs" "Low Voltage")
            (setq ws (vlax-get-property sheets 'Item idx))
            (vlax-put-property ws 'Name nm)
            (setq wsList (append wsList (list ws)) idx (1+ idx))
          )

          ;; Sheet 1: Fixtures (Room at index 12)
          (xlWriteTable (nth 0 wsList) 1 '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Driver Type" "Color Temp" "Watts" "Lumen" "Beam Angle" "Finish" "Length" "Quantity") fixList 12)

          ;; Sheet 2: Lighting Control (3 tables side by side, blank columns P and T between them)
          (setq ws (nth 1 wsList))
          (xlWriteTable ws 1  '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Shape" "Temp" "Watts" "Lumen" "Beam Angle" "Optic Style" "Optic Accessory" "Finish" "Length" "Quantity") lcMainList 14)
          (xlWriteTable ws 17 '("Fixture Name" "Model #" "Hub Total Quantity") lcRepList 2)
          (xlWriteTable ws 21 '("Tape Light" "Tape Light Controller" "Tape Light Power Interface" "Power Interface Quantity") lcTapeList 3)

          ;; Sheet 3: Keypads (Room at index 3)
          (xlWriteTable (nth 2 wsList) 1 '("Keypad Type" "Model Number" "Button Count" "Quantity") lcKeypadList 3)

          ;; Sheet 4: Switches (Room at index 1)
          (xlWriteTable (nth 3 wsList) 1 '("Switch Combos" "Quantity") swList 1)

          ;; Sheet 5: Plugs (no room, kept in found order, Standard and HR side by side)
          (setq ws (nth 4 wsList) rows '() idx 0
                maxRows (max (length plugStdList) (length plugHrList)))
          (while (< idx maxRows)
            (setq rowItem  (nth idx plugStdList)
                  hrTokens (nth idx plugHrList))
            (setq rows (cons (append
                               (if rowItem (list (car rowItem) (cdr rowItem)) (list nil nil))
                               (list nil)
                               (if hrTokens (append (splitKey (car hrTokens)) (list (cdr hrTokens))) (list nil nil nil))
                             )
                             rows)
                  idx  (1+ idx))
          )
          (xlWriteBlock ws 1 1 (list '("Standard Plug Type" "Standard Quantity" nil "HR Plug Type" "Home Run" "HR Quantity")) nil)
          (xlStyleRow ws 1 1 2 nil)
          (xlStyleRow ws 1 4 6 nil)
          (xlWriteBlock ws 2 1 (reverse rows) '(2 6))

          ;; Sheet 6: Low Voltage (Room at index 1)
          (xlWriteTable (nth 5 wsList) 1 '("Fixture Name" "Quantity") lvList 1)

          ;; Autofit columns, show Excel on the Fixtures sheet, release everything
          (foreach ws wsList
            (vlax-invoke-method (vlax-get-property (vlax-get-property ws 'UsedRange) 'Columns) 'AutoFit)
          )
          (vlax-invoke-method (nth 0 wsList) 'Activate)
          (vlax-put-property xlApp 'ScreenUpdating :vlax-true)
          (vlax-put-property xlApp 'Visible :vlax-true)
          (foreach ws wsList (vlax-release-object ws))
          (vlax-release-object sheets) (vlax-release-object wb) (vlax-release-object wbs) (vlax-release-object xlApp)
          (setq xlApp nil)
          (gc)
          (princ "\nSuccess! Takeoff workbook is open in Excel (not saved yet).")
        )
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType MasterTakeoff to run the room-grouped Excel takeoff routine.")
(princ)