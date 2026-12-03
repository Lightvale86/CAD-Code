;; ---------------------------------------------------------
;; Helper 1: Clean MText & Escape XML Special Characters
;; ---------------------------------------------------------
(defun xmlEscape (str / i len ch res)
  (if (and str (/= str ""))
    (progn
      (setq i 1 len (strlen str) res "")
      (while (<= i len)
        (setq ch (substr str i 1))
        (cond
          ((= ch "\\")
           (if (and (< i len) (= (strcase (substr str (1+ i) 1)) "P"))
             (progn (setq res (strcat res " ")) (setq i (1+ i)))
             (if (and (< i len) (member (strcase (substr str (1+ i) 1)) '("f" "H" "W" "C" "T" "Q" "A")))
               (while (and (<= i len) (/= (substr str i 1) ";")) (setq i (1+ i)))
               (setq i (1+ i))
             )
           )
          )
          ((or (= ch "{") (= ch "}")) nil)
          ((= ch "&")  (setq res (strcat res "&amp;")))
          ((= ch "<")  (setq res (strcat res "&lt;")))
          ((= ch ">")  (setq res (strcat res "&gt;")))
          ((= ch "\"") (setq res (strcat res "&quot;")))
          ((= ch "'")  (setq res (strcat res "&apos;")))
          (t           (setq res (strcat res ch)))
        )
        (setq i (1+ i))
      )
      res
    )
    ""
  )
)

;; ---------------------------------------------------------
;; Helper 2: Accumulate Data Lists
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
;; Helper 3: Split "||"-Delimited Key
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
;; Helper 3A: Natural Sort Compare (ROOM 2 before ROOM 10)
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
;; Helper 4: Excel XML Cell Writer
;; ---------------------------------------------------------
(defun writeCell (f val isNum isHeader)
  (cond
    ((or (= val "") (= val nil)) (write-line "    <Cell/>" f))
    (isHeader (write-line (strcat "    <Cell ss:StyleID=\"Header\"><Data ss:Type=\"String\">" (xmlEscape val) "</Data></Cell>") f))
    (isNum    (write-line (strcat "    <Cell><Data ss:Type=\"Number\">" val "</Data></Cell>") f))
    (t        (write-line (strcat "    <Cell><Data ss:Type=\"String\">" (xmlEscape val) "</Data></Cell>") f))
  )
)

;; ---------------------------------------------------------
;; Helper 5: Room Grouping & Table Row Builder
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

(defun writeSimpleSheet (f sheetName headers dataList roomIdx colCount / rowItem tokens i)
  (write-line (strcat " <Worksheet ss:Name=\"" sheetName "\">") f)
  (write-line "  <Table>" f)
  (write-line "   <Row>" f)
  (foreach h headers (writeCell f h nil t))
  (write-line "   </Row>" f)
  (foreach rowItem (getGroupedRows dataList roomIdx)
    (write-line "   <Row>" f)
    (cond
      ((eq (car rowItem) 'BANNER)
       (write-line (strcat "    <Cell ss:StyleID=\"RoomBanner\"><Data ss:Type=\"String\">--- " (xmlEscape (cadr rowItem)) " ---</Data></Cell>") f)
       (repeat (1- colCount) (write-line "    <Cell/>" f))
      )
      ((eq (car rowItem) 'SPACER) (repeat colCount (write-line "    <Cell/>" f)))
      (t
       (setq tokens (splitKey (car rowItem)))
       (setq i 0)
       (while (< i (length tokens))
         (if (/= i roomIdx)
           (writeCell f (nth i tokens) nil nil)
         )
         (setq i (1+ i))
       )
       (writeCell f (itoa (cdr rowItem)) t nil)
      )
    )
    (write-line "   </Row>" f)
  )
  (write-line "  </Table>" f)
  (write-line " </Worksheet>" f)
)


;; =========================================================
;; MAIN COMMAND: MasterTakeoff
;; =========================================================
(defun c:MasterTakeoff ( / fixList lcMainList lcRepList lcTapeList lcKeypadList swList plugStdList plugHrList lvList
                           process-block-obj ssContainers i cEnt cObj cName containerNames doc
                           blocksDef blockDict scan-nested-def defaultPath filename file maxRows idx hrTokens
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
  (defun process-block-obj (blkObj / attsVar attList attTag attVal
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
        (vl-catch-all-apply 'vla-update (list blkObj))
        (if (and (= (vla-get-hasattributes blkObj) :vlax-true)
                 (setq attsVar (vl-catch-all-apply 'vla-getattributes (list blkObj)))
                 (not (vl-catch-all-error-p attsVar))
                 (setq attList (vl-catch-all-apply 'vlax-safearray->list (list (vlax-variant-value attsVar))))
                 (not (vl-catch-all-error-p attList)))
          (foreach att attList
            (if (and att (not (vl-catch-all-error-p (vl-catch-all-apply 'vla-get-tagstring (list att)))))
              (progn
                (setq attTag (strcase (vla-get-tagstring att)))
                (setq attVal (vla-get-textstring att))
                (cond
                  ((= attTag "DESIG") (setq desVal attVal))
                  ((and (wcmatch attTag "*FIX_NAME*") (wcmatch attTag "~*LC_*") (wcmatch attTag "~*LV_*")) (setq fixNameVal attVal))
                  ((and (wcmatch attTag "*FIX_PKG*") (wcmatch attTag "~*LC_*")) (setq fixPkgVal attVal))
                  ((and (wcmatch attTag "*HOUSING_DESIG*") (wcmatch attTag "~*LC_*")) (setq housingVal attVal))
                  ((and (wcmatch attTag "*LED_DESIG*") (wcmatch attTag "~*LC_*")) (setq ledVal attVal))
                  ((and (wcmatch attTag "*DRIVER*") (wcmatch attTag "~*LC_*")) (setq driverVal attVal))
                  ((and (wcmatch attTag "*TEMP*") (wcmatch attTag "~*LC_*")) (setq tempVal attVal))
                  ((and (wcmatch attTag "*WATT*") (wcmatch attTag "~*LC_*")) (setq wattVal attVal))
                  ((and (wcmatch attTag "*LUMEN*") (wcmatch attTag "~*LC_*")) (setq lumenVal attVal))
                  ((and (wcmatch attTag "*BEAM*") (wcmatch attTag "~*LC_*")) (setq beamVal attVal))
                  ((and (wcmatch attTag "*FINISH*") (wcmatch attTag "~*LC_*")) (setq finishVal attVal))
                  ((and (wcmatch attTag "*LENGTH*") (wcmatch attTag "~*LC_*")) (setq lengthVal attVal))
                  ((and (= attTag "ROOM") (wcmatch attTag "~*LC_*") (wcmatch attTag "~*SL_*") (wcmatch attTag "~*LV_*")) (setq roomVal attVal))

                  ((wcmatch attTag "*LC_DESIG*")          (setq lcDesVal attVal))
                  ((wcmatch attTag "*LC_FIX_NAME*")       (setq lcFixNameVal attVal))
                  ((wcmatch attTag "*LC_FIX_PKG*")        (setq lcFixPkgVal attVal))
                  ((wcmatch attTag "*LC_HOUSING_DESIG*")  (setq lcHousingVal attVal))
                  ((wcmatch attTag "*LC_LED_DESIG*")      (setq lcLedVal attVal))
                  ((wcmatch attTag "*LC_SHAPE*")          (setq lcShapeVal attVal))
                  ((wcmatch attTag "*LC_TEMP*")           (setq lcTempVal attVal))
                  ((wcmatch attTag "*LC_WATTS*")          (setq lcWattsVal attVal))
                  ((wcmatch attTag "*LC_LUMEN*")          (setq lcLumenVal attVal))
                  ((wcmatch attTag "*LC_BEAM_ANGLE*")     (setq lcBeamAngleVal attVal))
                  ((wcmatch attTag "*LC_OPTIC_STYLE*")    (setq lcOpticStyleVal attVal))
                  ((wcmatch attTag "*LC_OPTIC_ACESS*")    (setq lcOpticAcessVal attVal))
                  ((wcmatch attTag "*LC_FINISH*")         (setq lcFinishVal attVal))
                  ((wcmatch attTag "*LC_LENGTH*")         (setq lcLengthVal attVal))
                  ((wcmatch attTag "*LC_ROOM*")           (setq lcRoomVal attVal))
                  ((wcmatch attTag "*LC_REP/HUB_DESIG*")  (setq lcRepHubNumVal attVal))
                  ((wcmatch attTag "*LC_REP/HUB*")        (setq lcRepHubVal attVal))
                  ((wcmatch attTag "*HUB_COUNT*")         (setq hubCountVal attVal))
                  ((wcmatch attTag "*LC_TAPE_LIGHT*")     (setq lcTapeLightVal attVal))
                  ((wcmatch attTag "*LC_TL_CONTROLLER*")  (setq lcTlCtrlVal attVal))
                  ((wcmatch attTag "*LC_TL_POWER_INTERFACE*") (setq lcTlPwrIntVal attVal))
                  ((wcmatch attTag "*PI_COUNT*")          (setq piCountVal attVal))
                  ((and (wcmatch attTag "*LC_KEYPAD*") (wcmatch attTag "~*LC_KEYPAD_ROOM*")) (setq lcKeypadVal attVal))
                  ((wcmatch attTag "*LC_MODEL_DESIG*")    (setq lcModelDesigVal attVal))
                  ((wcmatch attTag "*LC_BUTTONS*")        (setq lcButtonsVal attVal))
                  ((wcmatch attTag "*LC_KEYPAD_ROOM*")    (setq lcKeypadRoomVal attVal))

                  ((wcmatch attTag "*SWITCH_COMBO*") (setq swVal attVal))
                  ((wcmatch attTag "*SL_ROOM*")    (setq slRoomVal attVal))
                  ((wcmatch attTag "*PLUG_TYPE*")  (setq plugVal attVal))
                  ((= attTag "HR")                 (setq hrVal attVal))

                  ((wcmatch attTag "*LV_FIX_NAME*") (setq lvFixNameVal attVal))
                  ((wcmatch attTag "*LV_ROOM*")     (setq lvRoomVal attVal))
                )
              )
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
        (setq cName (strcase (vlax-get-property cObj 'EffectiveName)))
        (if (not (member cName containerNames)) (setq containerNames (cons cName containerNames)))
      )

      (princ "\nScanning recursively inside selected container blocks...")
      (setq doc (vla-get-activedocument (vlax-get-acad-object)))
      (setq blocksDef (vla-get-blocks doc))

      (setq blockDict '())
      (vlax-for bDef blocksDef
        (if (/= (substr (vla-get-name bDef) 1 1) "*")
          (setq blockDict (cons (cons (strcase (vla-get-name bDef)) bDef) blockDict))
        )
      )

      (defun scan-nested-def (bDefName / foundBDefs bDef obj subName)
        (setq foundBDefs '())
        (foreach pair blockDict (if (= (car pair) bDefName) (setq foundBDefs (cons (cdr pair) foundBDefs))))
        (foreach bDef foundBDefs
          (if (= (vla-get-IsXref bDef) :vlax-false)
            (vlax-for obj bDef
              (if (and obj (= (vla-get-ObjectName obj) "AcDbBlockReference"))
                (progn
                  (setq subName (strcase (vlax-get-property obj 'EffectiveName)))
                  (if (member subName containerNames) (scan-nested-def subName) (process-block-obj obj))
                )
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