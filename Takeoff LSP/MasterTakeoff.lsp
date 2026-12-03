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


;; =========================================================
;; MAIN COMMAND: MasterTakeoff
;; =========================================================
(defun c:MasterTakeoff ( / fixList lcMainList lcRepList lcTapeList lcKeypadList swList plugStdList plugHrList lvList
                           process-block-obj ssContainers i cEnt cObj cName containerNames doc
                           blocksDef scan-nested-def defaultPath filename file maxRows idx hrTokens
                           lcMainRows lcRepRows lcTapeRows rowItem tokens colIdx
                        *error*)
  (vl-load-com)
  (defun *error* (msg)
    (if (= (type file) 'FILE) (close file))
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
  (princ "\nSelect specific container blocks to look inside: ")
  (setq ssContainers (ssget '((0 . "INSERT"))))

  (if ssContainers
    (progn
      (setq containerNames '())
      (repeat (setq i (sslength ssContainers))
        (setq cEnt (ssname ssContainers (setq i (1- i))))
        (setq cObj (vlax-ename->vla-object cEnt))
        (setq cName (strcase (vla-get-effectivename cObj)))
        (if (not (member cName containerNames)) (setq containerNames (cons cName containerNames)))
      )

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

      ;; Excel XML Export
      (setq defaultPath "G:\\DESIGNS by Address\\0000 0000 ### Master Takeoff.xml")
      (setq filename (getfiled "Export Multi-Sheet Takeoff Workbook" defaultPath "xml" 1))

      (if filename
        (progn
          (setq file (open filename "w"))
          (write-line "<?xml version=\"1.0\"?>" file)
          (write-line "<?mso-application progid=\"Excel.Sheet\"?>" file)
          (write-line "<Workbook xmlns=\"urn:schemas-microsoft-com:office:spreadsheet\"" file)
          (write-line " xmlns:o=\"urn:schemas-microsoft-com:office:office\"" file)
          (write-line " xmlns:x=\"urn:schemas-microsoft-com:office:excel\"" file)
          (write-line " xmlns:ss=\"urn:schemas-microsoft-com:office:spreadsheet\">" file)
          (write-line " <Styles>" file)
          (write-line "  <Style ss:ID=\"Header\"><Font ss:Bold=\"1\"/></Style>" file)
          (write-line "  <Style ss:ID=\"RoomBanner\"><Font ss:Bold=\"1\" ss:Color=\"#000080\"/><Interior ss:Color=\"#E6F2FF\" ss:Pattern=\"Solid\"/></Style>" file)
          (write-line " </Styles>" file)

          ;; Sheet 1: Fixtures (Room attribute at index 12, omitted from 13 display columns)
          (writeSimpleSheet file "Fixtures" '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Driver Type" "Color Temp" "Watts" "Lumen" "Beam Angle" "Finish" "Length" "Quantity") fixList 12 13)

          ;; Sheet 2: Lighting Control (Multi-Table Sheet)
          (write-line " <Worksheet ss:Name=\"Lighting Control\">" file)
          (write-line "  <Table>" file)
          (write-line "   <Row>" file)
          (foreach h '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Shape" "Temp" "Watts" "Lumen" "Beam Angle" "Optic Style" "Optic Accessory" "Finish" "Length" "Quantity") (writeCell file h nil t))
          (writeCell file "" nil nil)
          (foreach h '("Fixture Name" "Model #" "Hub Total Quantity") (writeCell file h nil t))
          (writeCell file "" nil nil)
          (foreach h '("Tape Light" "Tape Light Controller" "Tape Light Power Interface" "Power Interface Quantity") (writeCell file h nil t))
          (write-line "   </Row>" file)

          (setq lcMainRows (getGroupedRows lcMainList 14)
                lcRepRows  (getGroupedRows lcRepList 2)
                lcTapeRows (getGroupedRows lcTapeList 3)
                maxRows (max (length lcMainRows) (max (length lcRepRows) (length lcTapeRows)))
                idx 0)

          (while (< idx maxRows)
            (write-line "   <Row>" file)
            ;; Main Table (Room index 14, 15 display columns)
            (if (< idx (length lcMainRows))
              (progn
                (setq rowItem (nth idx lcMainRows))
                (cond
                  ((eq (car rowItem) 'BANNER)
                   (write-line (strcat "    <Cell ss:StyleID=\"RoomBanner\"><Data ss:Type=\"String\">--- " (xmlEscape (cadr rowItem)) " ---</Data></Cell>") file)
                   (repeat 14 (write-line "    <Cell/>" file))
                  )
                  ((eq (car rowItem) 'SPACER) (repeat 15 (write-line "    <Cell/>" file)))
                  (t
                   (setq tokens (splitKey (car rowItem)))
                   (setq colIdx 0)
                   (while (< colIdx (length tokens))
                     (if (/= colIdx 14) (writeCell file (nth colIdx tokens) nil nil))
                     (setq colIdx (1+ colIdx))
                   )
                   (writeCell file (itoa (cdr rowItem)) t nil)
                  )
                )
              )
              (repeat 15 (write-line "    <Cell/>" file))
            )
            (writeCell file "" nil nil)
            ;; Hub/Rep Table (Room index 2, 3 display columns)
            (if (< idx (length lcRepRows))
              (progn
                (setq rowItem (nth idx lcRepRows))
                (cond
                  ((eq (car rowItem) 'BANNER)
                   (write-line (strcat "    <Cell ss:StyleID=\"RoomBanner\"><Data ss:Type=\"String\">--- " (xmlEscape (cadr rowItem)) " ---</Data></Cell>") file)
                   (repeat 2 (write-line "    <Cell/>" file))
                  )
                  ((eq (car rowItem) 'SPACER) (repeat 3 (write-line "    <Cell/>" file)))
                  (t
                   (setq tokens (splitKey (car rowItem)))
                   (setq colIdx 0)
                   (while (< colIdx (length tokens))
                     (if (/= colIdx 2) (writeCell file (nth colIdx tokens) nil nil))
                     (setq colIdx (1+ colIdx))
                   )
                   (writeCell file (itoa (cdr rowItem)) t nil)
                  )
                )
              )
              (repeat 3 (write-line "    <Cell/>" file))
            )
            (writeCell file "" nil nil)
            ;; Tape Light Table (Room index 3, 4 display columns)
            (if (< idx (length lcTapeRows))
              (progn
                (setq rowItem (nth idx lcTapeRows))
                (cond
                  ((eq (car rowItem) 'BANNER)
                   (write-line (strcat "    <Cell ss:StyleID=\"RoomBanner\"><Data ss:Type=\"String\">--- " (xmlEscape (cadr rowItem)) " ---</Data></Cell>") file)
                   (repeat 3 (write-line "    <Cell/>" file))
                  )
                  ((eq (car rowItem) 'SPACER) (repeat 4 (write-line "    <Cell/>" file)))
                  (t
                   (setq tokens (splitKey (car rowItem)))
                   (setq colIdx 0)
                   (while (< colIdx (length tokens))
                     (if (/= colIdx 3) (writeCell file (nth colIdx tokens) nil nil))
                     (setq colIdx (1+ colIdx))
                   )
                   (writeCell file (itoa (cdr rowItem)) t nil)
                  )
                )
              )
              (repeat 4 (write-line "    <Cell/>" file))
            )
            (write-line "   </Row>" file)
            (setq idx (1+ idx))
          )
          (write-line "  </Table>" file)
          (write-line " </Worksheet>" file)

          ;; Sheet 3: Keypads (Room attribute at index 3, omitted from 4 display columns)
          (writeSimpleSheet file "Keypads" '("Keypad Type" "Model Number" "Button Count" "Quantity") lcKeypadList 3 4)

          ;; Sheet 4: Switches (Room attribute at index 1, omitted from 2 display columns)
          (writeSimpleSheet file "Switches" '("Switch Combos" "Quantity") swList 1 2)

          ;; Sheet 5: Plugs (Unchanged - no room attribute)
          (write-line " <Worksheet ss:Name=\"Plugs\">" file)
          (write-line "  <Table>" file)
          (write-line "   <Row>" file)
          (writeCell file "Standard Plug Type" nil t) (writeCell file "Standard Quantity" nil t)
          (writeCell file "" nil nil)
          (writeCell file "HR Plug Type" nil t) (writeCell file "Home Run" nil t) (writeCell file "HR Quantity" nil t)
          (write-line "   </Row>" file)

          (setq maxRows (max (length plugStdList) (length plugHrList)) idx 0)
          (while (< idx maxRows)
            (write-line "   <Row>" file)
            (if (< idx (length plugStdList))
              (progn (writeCell file (car (nth idx plugStdList)) nil nil) (writeCell file (itoa (cdr (nth idx plugStdList))) t nil))
              (repeat 2 (writeCell file "" nil nil))
            )
            (writeCell file "" nil nil)
            (if (< idx (length plugHrList))
              (progn
                (setq hrTokens (splitKey (car (nth idx plugHrList))))
                (writeCell file (nth 0 hrTokens) nil nil) (writeCell file (nth 1 hrTokens) nil nil)
                (writeCell file (itoa (cdr (nth idx plugHrList))) t nil)
              )
              (repeat 3 (writeCell file "" nil nil))
            )
            (write-line "   </Row>" file)
            (setq idx (1+ idx))
          )
          (write-line "  </Table>" file)
          (write-line " </Worksheet>" file)

          ;; Sheet 6: Low Voltage (Room attribute at index 1, omitted from 2 display columns)
          (writeSimpleSheet file "Low Voltage" '("Fixture Name" "Quantity") lvList 1 2)

          (write-line "</Workbook>" file)
          (close file) (setq file nil)
          (princ (strcat "\nSuccess! Exported workbook to: " filename))
        )
        (princ "\nExport cancelled.")
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType MasterTakeoff to run the room-grouped XML export routine.")
(princ)