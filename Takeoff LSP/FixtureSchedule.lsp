(defun c:FixtureSchedule ( / ssContainers i cEnt cObj cName containerNames doc blocksDef fixList lcMainList lcRepList
                          lcTapeList lcTapeLenList process-block-obj scan-nested-def isLightContainer xlWriteFlatTable
                          xlApp wbs wb sheets ws xlCol *error*)
  (vl-load-com)
  (setq doc (vla-get-activedocument (vlax-get-acad-object)))
  (setq blocksDef (vla-get-blocks doc))
  
  ;; Error handler: if Excel was started, turn screen updates back on, show it, and release its objects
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

  ;; Stop if TakeoffCommon.lsp has not been loaded (it holds the shared tc: helpers)
  (if (not tc:xlStart)
    (progn
      (princ "\nLoad TakeoffCommon.lsp first.")
      (exit)
    )
  )
  
  ;; Helper 3: True if a block name is an L-series lighting container (L1.0, L10.0, L1.0E etc.)
  (defun isLightContainer (name)
    (wcmatch (strcase name) "L#`.#,L##`.#,L#`.#[NESW],L##`.#[NESW]")
  )
  
  ;; Helper 3A: Scan a container block definition and process every block inside it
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

  ;; Helper 3B: Write one table starting at column col (bold header in row 1, data rows in found order from row 2)
  ;;   The lists are built newest first, so consing them back puts the rows in found order.
  ;;   lenLst = nil for most tables. For tape light it holds each row's total length in feet,
  ;;   which fills the empty Length slot (second to last column) as a number.
  ;;   Returns the column the next table starts on (one blank column after this table).
  (defun xlWriteFlatTable (ws col headers lst lenLst / rows vals numCols)
    (setq rows '())
    (foreach pair lst
      (setq vals (tc:splitKey (car pair)))
      (if lenLst
        (setq vals (append (reverse (cdr (reverse vals)))
                           (list (tc:round2 (cdr (assoc (car pair) lenLst))))))
      )
      (setq rows (cons (append vals (list (cdr pair))) rows))
    )
    (setq numCols (if lenLst (list (1- (length headers)) (length headers)) (list (length headers))))
    (tc:xlWriteBlock ws 1 col (list headers) nil)
    (tc:xlStyleRow ws 1 col (+ col (length headers) -1) nil)
    (tc:xlWriteBlock ws 2 col rows numCols)
    (+ col (length headers) 1)
  )
  (setq fixList '() lcMainList '() lcRepList '() lcTapeList '() lcTapeLenList '())
  
  ;; Function to process any individual block reference object
  (defun process-block-obj (blkObj / attTag attVal
                                     desVal fixNameVal fixPkgVal housingVal ledVal driverVal
                                     tempVal wattVal lumenVal beamVal finishVal
                                     lcDesVal lcFixNameVal lcFixPkgVal lcHousingVal lcLedVal lcShapeVal
                                     lcTempVal lcWattsVal lcLumenVal lcBeamAngleVal lcOpticStyleVal
                                     lcOpticAcessVal lcFinishVal
                                     lcRepHubVal lcRepHubNumVal hubCountVal
                                     lcTapeLightVal lcTlCtrlVal lcTlPwrIntVal piCountVal tKey tLen)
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
      (setq fixList (tc:addQuantity (strcat desVal "||" fixNameVal "||" fixPkgVal "||" housingVal "||" ledVal "||" driverVal "||" tempVal "||" wattVal "||" lumenVal "||" beamVal "||" finishVal) "1" fixList))
    )
    (if (/= lcFixNameVal "")
      (setq lcMainList (tc:addQuantity (strcat lcDesVal "||" lcFixNameVal "||" lcFixPkgVal "||" lcHousingVal "||" lcLedVal "||" lcShapeVal "||" lcTempVal "||" lcWattsVal "||" lcLumenVal "||" lcBeamAngleVal "||" lcOpticStyleVal "||" lcOpticAcessVal "||" lcFinishVal) "1" lcMainList))
    )
    (if (/= lcRepHubVal "")
      (setq lcRepList (tc:addQuantity (strcat lcRepHubVal "||" lcRepHubNumVal) hubCountVal lcRepList))
    )
    ;; Tape light: the empty slot after the power interface is the Length column.
    ;;   Each block's stretch length (feet) is added to its row's total in lcTapeLenList.
    (if (/= lcTapeLightVal "")
      (progn
        (setq tKey (strcat lcTapeLightVal "||" lcTlCtrlVal "||" lcTlPwrIntVal "||")
              tLen (tc:getDynLength blkObj))
        (setq lcTapeList (tc:addQuantity tKey piCountVal lcTapeList))
        (if (assoc tKey lcTapeLenList)
          (setq lcTapeLenList (subst (cons tKey (+ tLen (cdr (assoc tKey lcTapeLenList)))) (assoc tKey lcTapeLenList) lcTapeLenList))
          (setq lcTapeLenList (cons (cons tKey tLen) lcTapeLenList))
        )
      )
    )
  )

  ;; Pick container blocks from the dialog, or on screen if "Pick on Screen" was pressed
  (setq lightNames (tc:getContainerNames '("L")))
  (setq containerNames (tc:pickContainers lightNames "Fixture Schedule - Container Blocks"))
  (if (= containerNames 'PICK)
    (progn
      (setq containerNames '())
      (princ "\nSelect specific container blocks to look inside: ")
      (if (setq ssContainers (ssget '((0 . "INSERT"))))
        (repeat (setq i (sslength ssContainers))
          (setq cEnt (ssname ssContainers (setq i (1- i))))
          (setq cObj (vlax-ename->vla-object cEnt))
          (setq cName (strcase (vla-get-effectivename cObj)))
          ;; Only keep containers in the dialog's list (TakeoffCommon 3H), anything else picked is dropped
          (if (and (member cName lightNames) (not (member cName containerNames)))
            (setq containerNames (cons cName containerNames))
          )
        )
      )
    )
  )
  
  (if containerNames
    (progn
      (princ "\nScanning selected blocks")

      ;; Triggers the scan for each selected container block
      (foreach cName containerNames
        (scan-nested-def cName)
      )
      
      ;; Export to Excel (workbook is left open and unsaved)
      (setq xlApp (tc:xlStart))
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
          (setq xlCol (xlWriteFlatTable ws xlCol '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Driver Type" "Color Temp" "Watts" "Lumen" "Beam Angle" "Finish" "Quantity") fixList nil))
          (setq xlCol (xlWriteFlatTable ws xlCol '("Designation" "Fixture Name" "Fixture Package" "Housing #" "LED #" "Shape" "Temp" "Watts" "Lumen" "Beam Angle" "Optic Style" "Optic Accessory" "Finish" "Quantity") lcMainList nil))
          (setq xlCol (xlWriteFlatTable ws xlCol '("Fixture Name" "Model #" "Hub Total Quantity") lcRepList nil))
          (setq xlCol (xlWriteFlatTable ws xlCol '("Tape Light" "Tape Light Controller" "Tape Light Power Interface" "Length" "Power Interface Quantity") lcTapeList lcTapeLenList))
          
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

(princ "\nType FixtureSchedule to export the fixture schedule to Excel.")
(princ)