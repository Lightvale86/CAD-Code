;; =========================================================
;; MAIN COMMAND: MasterTakeoff
;; =========================================================
(defun c:MasterTakeoff ( / fixList fixLenList lcMainList lcRepList lcTapeList lcTapeLenList lcKeypadList swList plugStdList plugHrList lvList
                           process-block-obj ssContainers i cEnt cObj cName containerNames masterNames doc
                           blocksDef scan-nested-def maxRows idx hrTokens rowItem
                           xlApp wbs wb sheets ws wsList rows
                           addCount addLength getGroupedRows buildTableRows xlWriteRoomTable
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
  
  ;; Stop if TakeoffCommon.lsp has not been loaded (it holds the shared tc: helpers)
  (if (not tc:xlStart)
    (progn
      (princ "\nLoad TakeoffCommon.lsp first.")
      (exit)
    )
  )

  ;; ---------------------------------------------------------
  ;; Helper 3: Add 1 to a Row's Quantity
  ;; ---------------------------------------------------------
  (defun addCount (key lst)
    (if (assoc key lst)
      (subst (cons key (1+ (cdr (assoc key lst)))) (assoc key lst) lst)
      (cons (cons key 1) lst)
    )
  )

  ;; ---------------------------------------------------------
  ;; Helper 3A: Add a Tape Light Length (feet) to a Row's Total Length
  ;; ---------------------------------------------------------
  (defun addLength (key len lst)
    (if (assoc key lst)
      (subst (cons key (+ len (cdr (assoc key lst)))) (assoc key lst) lst)
      (cons (cons key len) lst)
    )
  )

  ;; ---------------------------------------------------------
  ;; Helper 3B: Room Grouping (sorted by room name, with banners and spacers)
  ;; ---------------------------------------------------------
  (defun getGroupedRows (dataList roomIdx / sortedGroups rowsOut roomName grp)
    (setq sortedGroups '())
    (foreach pair dataList
      (setq roomName (nth roomIdx (tc:splitKey (car pair))))
      (if (or (= roomName nil) (= roomName "")) (setq roomName "UNASSIGNED"))
      (setq grp (assoc roomName sortedGroups))
      (if grp
        (setq sortedGroups (subst (cons roomName (append (cdr grp) (list pair))) grp sortedGroups))
        (setq sortedGroups (append sortedGroups (list (cons roomName (list pair)))))
      )
    )
    (setq sortedGroups (tc:natSort sortedGroups '(lambda (g) (car g))))
    (setq rowsOut '())
    (foreach group sortedGroups
      (setq rowsOut (append rowsOut (list (list 'BANNER (car group)))))
      (foreach pair (tc:natSort (cdr group) '(lambda (p) (car (tc:splitKey (car p)))))
        (setq rowsOut (append rowsOut (list pair)))
      )
      (setq rowsOut (append rowsOut (list '(SPACER))))
    )
    rowsOut
  )

  ;; ---------------------------------------------------------
  ;; Helper 3C: Turn Grouped Rows into Plain Row Lists
  ;;   Returns (rows bannerIndexes). The room column is left out,
  ;;   the quantity goes last as a number, and a spacer is an
  ;;   empty row.
  ;;   lenLst = nil for most tables. For tape light it holds each
  ;;   row's total length in feet, which fills the empty Length
  ;;   slot at lenIdx as a number rounded to 2 decimals.
  ;; ---------------------------------------------------------
  (defun buildTableRows (dataList roomIdx lenLst lenIdx / rows banners tokens vals i len)
    (setq rows '() banners '())
    (foreach rowItem (getGroupedRows dataList roomIdx)
      (cond
        ((eq (car rowItem) 'BANNER)
         (setq banners (cons (length rows) banners)
               rows    (cons (list (strcat "--- " (cadr rowItem) " ---")) rows))
        )
        ((eq (car rowItem) 'SPACER) (setq rows (cons '() rows)))
        (t
         (setq tokens (tc:splitKey (car rowItem)) vals '() i 0
               len    (cdr (assoc (car rowItem) lenLst)))
         (foreach tk tokens
           (cond
             ((= i roomIdx))
             ((and len (= i lenIdx)) (setq vals (cons (tc:round2 len) vals)))
             (t (setq vals (cons tk vals)))
           )
           (setq i (1+ i))
         )
         (setq rows (cons (reverse (cons (cdr rowItem) vals)) rows))
        )
      )
    )
    (list (reverse rows) (reverse banners))
  )

  ;; ---------------------------------------------------------
  ;; Helper 3D: Write One Room-Grouped Table to a Sheet
  ;;   col = first column of the table (1 = A). The header goes
  ;;   in row 1 and data starts in row 2. Last column = Quantity.
  ;;   lenLst/lenIdx = nil nil, or the tape light lengths and the
  ;;   key index of the Length slot (that column is kept a number).
  ;; ---------------------------------------------------------
  (defun xlWriteRoomTable (ws col headers dataList roomIdx lenLst lenIdx / nCols built numCols)
    (setq nCols   (length headers)
          built   (buildTableRows dataList roomIdx lenLst lenIdx)
          numCols (if lenLst
                    (list (if (< lenIdx roomIdx) (1+ lenIdx) lenIdx) nCols)
                    (list nCols)))
    (tc:xlWriteBlock ws 1 col (list headers) nil)
    (tc:xlStyleRow ws 1 col (+ col nCols -1) nil)
    (tc:xlWriteBlock ws 2 col (car built) numCols)
    (foreach b (cadr built)
      (tc:xlStyleRow ws (+ 2 b) col (+ col nCols -1) t)
    )
  )

   (setq fixList '() fixLenList '() lcMainList '() lcRepList '() lcTapeList '() lcTapeLenList '() lcKeypadList '() swList '() plugStdList '() plugHrList '() lvList '())

  ;; Attribute Extraction Function
  (defun process-block-obj (blkObj / attTag attVal
                                     desVal fixNameVal fixPkgVal housingVal ledVal driverVal
                                     tempVal wattVal lumenVal beamVal finishVal lengthVal roomVal
                                     lcDesVal lcFixNameVal lcFixPkgVal lcHousingVal lcLedVal lcShapeVal
                                     lcTempVal lcWattsVal lcLumenVal lcBeamAngleVal lcOpticStyleVal
                                     lcOpticAcessVal lcFinishVal lcLengthVal lcRoomVal lcRepHubVal lcRepHubNumVal hubCountVal
                                     lcTapeLightVal lcTlCtrlVal lcTlPwrIntVal piCountVal
                                     lcKeypadVal lcModelDesigVal lcButtonsVal lcKeypadRoomVal
                                      swVal slRoomVal plugVal hrVal lvFixNameVal lvRoomVal tKey)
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
        ;; Fixtures: tape light blocks (FIX_NAME + LC_TAPE_LIGHT) also add their length to fixLenList
    (if (or (/= fixPkgVal "") (/= driverVal "") (and (or (/= desVal "") (/= fixNameVal "")) (= lcDesVal "") (= lcFixNameVal "")))
      (progn
        (setq tKey (strcat desVal "||" fixNameVal "||" fixPkgVal "||" housingVal "||" ledVal "||" driverVal "||" tempVal "||" wattVal "||" lumenVal "||" beamVal "||" finishVal "||" lengthVal "||" roomVal))
        (setq fixList (addCount tKey fixList))
        (if (/= lcTapeLightVal "")
          (setq fixLenList (addLength tKey (tc:getDynLength blkObj) fixLenList))
        )
      )
    )
    (if (or (/= lcDesVal "") (/= lcFixNameVal "") (/= lcShapeVal ""))
      (setq lcMainList (addCount (strcat lcDesVal "||" lcFixNameVal "||" lcFixPkgVal "||" lcHousingVal "||" lcLedVal "||" lcShapeVal "||" lcTempVal "||" lcWattsVal "||" lcLumenVal "||" lcBeamAngleVal "||" lcOpticStyleVal "||" lcOpticAcessVal "||" lcFinishVal "||" lcLengthVal "||" lcRoomVal) lcMainList))
    )
    (if (or (/= lcRepHubVal "") (/= lcRepHubNumVal ""))
      (setq lcRepList (tc:addQuantity (strcat lcRepHubVal "||" lcRepHubNumVal "||" lcRoomVal) hubCountVal lcRepList))
    )
    ;; Tape light: the empty slot before the room is the Length column.
    ;;   Each tape light block's stretch length (feet) is added to its row's total in lcTapeLenList.
    (if (or (/= lcTapeLightVal "") (/= lcTlCtrlVal "") (/= lcTlPwrIntVal ""))
      (progn
        (setq tKey (strcat lcTapeLightVal "||" lcTlCtrlVal "||" lcTlPwrIntVal "||||" lcRoomVal))
        (setq lcTapeList (tc:addQuantity tKey piCountVal lcTapeList))
        (if (/= lcTapeLightVal "")
          (setq lcTapeLenList (addLength tKey (tc:getDynLength blkObj) lcTapeLenList))
        )
      )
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
  (setq masterNames (tc:getContainerNames '("L" "P" "LV")))
  (setq containerNames (tc:pickContainers masterNames "Master Takeoff - Container Blocks"))
  (if (= containerNames 'PICK)
    (progn
      (setq containerNames '())
      (princ "\nSelect specific container blocks to look inside: ")
      (if (setq ssContainers (ssget '((0 . "INSERT"))))
        (repeat (setq i (sslength ssContainers))
          (setq cEnt (ssname ssContainers (setq i (1- i))))
          (setq cObj (vlax-ename->vla-object cEnt))
          (setq cName (strcase (vla-get-effectivename cObj)))
          ;; Keep only blocks in the container list (same list as the dialog)
          (if (and (member cName masterNames) (not (member cName containerNames)))
            (setq containerNames (cons cName containerNames)))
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
      (setq xlApp (tc:xlStart))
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

          ;; Sheet 1: Fixtures (Room at index 12, tape light Length at index 11)
          (xlWriteRoomTable (nth 0 wsList) 1 '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Driver Type" "Color Temp" "Watts" "Lumen" "Beam Angle" "Finish" "Length" "Quantity") fixList 12 fixLenList 11)

          ;; Sheet 2: Lighting Control (3 tables side by side, blank columns P and T between them)
          ;;   Tape light: Room at index 4, Length at index 3
          (setq ws (nth 1 wsList))
          (xlWriteRoomTable ws 1  '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Shape" "Temp" "Watts" "Lumen" "Beam Angle" "Optic Style" "Optic Accessory" "Finish" "Length" "Quantity") lcMainList 14 nil nil)
          (xlWriteRoomTable ws 17 '("Fixture Name" "Model #" "Hub Total Quantity") lcRepList 2 nil nil)
          (xlWriteRoomTable ws 21 '("Tape Light" "Tape Light Controller" "Tape Light Power Interface" "Length" "Power Interface Quantity") lcTapeList 4 lcTapeLenList 3)

          ;; Sheet 3: Keypads (Room at index 3)
          (xlWriteRoomTable (nth 2 wsList) 1 '("Keypad Type" "Model Number" "Button Count" "Quantity") lcKeypadList 3 nil nil)

          ;; Sheet 4: Switches (Room at index 1)
          (xlWriteRoomTable (nth 3 wsList) 1 '("Switch Combos" "Quantity") swList 1 nil nil)

          ;; Sheet 5: Plugs (no room, kept in found order, Standard and HR side by side)
          (setq ws (nth 4 wsList) rows '() idx 0
                maxRows (max (length plugStdList) (length plugHrList)))
          (while (< idx maxRows)
            (setq rowItem  (nth idx plugStdList)
                  hrTokens (nth idx plugHrList))
            (setq rows (cons (append
                               (if rowItem (list (car rowItem) (cdr rowItem)) (list nil nil))
                               (list nil)
                               (if hrTokens (append (tc:splitKey (car hrTokens)) (list (cdr hrTokens))) (list nil nil nil))
                             )
                             rows)
                  idx  (1+ idx))
          )
          (tc:xlWriteBlock ws 1 1 (list '("Standard Plug Type" "Standard Quantity" nil "HR Plug Type" "Home Run" "HR Quantity")) nil)
          (tc:xlStyleRow ws 1 1 2 nil)
          (tc:xlStyleRow ws 1 4 6 nil)
          (tc:xlWriteBlock ws 2 1 (reverse rows) '(2 6))

          ;; Sheet 6: Low Voltage (Room at index 1)
          (xlWriteRoomTable (nth 5 wsList) 1 '("Fixture Name" "Quantity") lvList 1 nil nil)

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