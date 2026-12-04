(defun c:TapelightTakeoff ( / *error* getDynLength process-block-obj scan-nested-def
                             dataList ssContainers i cEnt cObj cName containerNames
                             doc blocksDef xlApp wbs wb sheets ws)
  (vl-load-com)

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

  ;; This routine uses MasterTakeoff's helpers (dialog, natural sort, Excel), so stop if it is not loaded
  (if (not (and xlStart xlWriteTable getContainerNames pickContainers))
    (progn
      (princ "\nLoad MasterTakeoff.lsp first, then run TapelightTakeoff again.")
      (exit)
    )
  )

  ;; Helper 3: Stretch length of a dynamic block in feet (drawing units are inches), 0.0 if none
  ;;   Only Distance properties count (UnitsType 2). A property named *LEN* or *DIST* wins,
  ;;   otherwise the first Distance property above 0 is used.
  (defun getDynLength (blkObj / val anyVal namedVal)
    (if (= (vla-get-IsDynamicBlock blkObj) :vlax-true)
      (foreach prop (vlax-invoke blkObj 'GetDynamicBlockProperties)
        (setq val (vlax-get prop 'Value))
        (if (and (= (vla-get-UnitsType prop) 2) (numberp val) (> val 0.0))
          (progn
            (if (null anyVal) (setq anyVal val))
            (if (and (null namedVal) (wcmatch (strcase (vla-get-PropertyName prop)) "*LEN*,*DIST*"))
              (setq namedVal val)
            )
          )
        )
      )
    )
    (/ (cond (namedVal) (anyVal) (0.0)) 12.0)
  )

  ;; Helper 3A: Add a stretched tape light's length to its Fixture Name + Room row
  ;;   Name = FIX_NAME, or LC_TAPE_LIGHT if FIX_NAME is blank. Room = ROOM or LC_ROOM.
  ;;   Blocks with no stretch length or no name are skipped.
  (defun process-block-obj (blkObj / lenVal attTag fixNameVal tapeVal roomVal key existing)
    (setq lenVal (getDynLength blkObj))
    (if (and (> lenVal 0.0) (= (vla-get-hasattributes blkObj) :vlax-true))
      (progn
        (setq fixNameVal "" tapeVal "" roomVal "")
        (foreach att (vlax-invoke blkObj 'GetAttributes)
          (setq attTag (strcase (vla-get-tagstring att)))
          (cond
            ((= attTag "FIX_NAME")               (setq fixNameVal (vla-get-textstring att)))
            ((= attTag "LC_TAPE_LIGHT")          (setq tapeVal (vla-get-textstring att)))
            ((member attTag '("ROOM" "LC_ROOM")) (setq roomVal (vla-get-textstring att)))
          )
        )
        (if (= fixNameVal "") (setq fixNameVal tapeVal))
        (if (/= fixNameVal "")
          (progn
            (setq key (strcat fixNameVal "||" roomVal))
            (if (setq existing (assoc key dataList))
              (setq dataList (subst (cons key (+ (cdr existing) lenVal)) existing dataList))
              (setq dataList (cons (cons key lenVal) dataList))
            )
          )
        )
      )
    )
  )

  ;; Helper 3B: Scan a container block definition, stepping into nested containers
  (defun scan-nested-def (bDefName / bDef subName)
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

  (setq doc       (vla-get-activedocument (vlax-get-acad-object))
        blocksDef (vla-get-blocks doc)
        dataList  '())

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
      (princ "\nScanning container blocks for stretched tape lights...")
      (foreach cName containerNames (scan-nested-def cName))

      (if (null dataList)
        (princ "\nNo stretched tape lights found.")
        (progn
          ;; Round totals to 2 decimals so Excel shows 12.33, not 12.3333333
          (setq dataList (mapcar '(lambda (p) (cons (car p) (atof (rtos (cdr p) 2 2)))) dataList))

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
              (vlax-put-property ws 'Name "Tape Light Takeoff")

              ;; Room at index 1, rooms sorted naturally with banner and spacer rows
              (xlWriteTable ws 1 '("Fixture Name" "Total Length (FT)") dataList 1)

              ;; Autofit columns, show Excel, release everything
              (vlax-invoke-method (vlax-get-property (vlax-get-property ws 'UsedRange) 'Columns) 'AutoFit)
              (vlax-put-property xlApp 'ScreenUpdating :vlax-true)
              (vlax-put-property xlApp 'Visible :vlax-true)
              (vlax-release-object ws) (vlax-release-object sheets) (vlax-release-object wb) (vlax-release-object wbs) (vlax-release-object xlApp)
              (setq xlApp nil)
              (gc)
              (princ "\nSuccess! Tape light takeoff workbook is open in Excel (not saved yet).")
            )
          )
        )
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType TapelightTakeoff to run the stretched tape light length takeoff (load MasterTakeoff.lsp first).")
(princ)