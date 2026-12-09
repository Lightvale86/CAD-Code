(defun c:PlugSchedule ( / ssContainers i cEnt cObj cName containerNames doc blocksDef stdList hrList
                         process-block-obj scan-nested-def isPlugContainer xlWriteFlatTable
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
  
  ;; Helper 3: True if a block name is a P-series plug container (P1.0, P10.0, P1.0E etc.)
  (defun isPlugContainer (name)
    (wcmatch (strcase name) "P#`.#,P##`.#,P#`.#[NESW],P##`.#[NESW]")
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
  (setq stdList '() hrList '())
    
  ;; Function to process any individual block reference object
  (defun process-block-obj (blkObj / attTag attVal plugTypeVal hrVal)
    ;; Initialize attributes
    (setq plugTypeVal "" hrVal "")

    ;; Read each attribute tag (exact match) and store its value
    (if (= (vla-get-hasattributes blkObj) :vlax-true)
      (foreach att (vlax-invoke blkObj 'GetAttributes)
        (setq attTag (strcase (vla-get-tagstring att)))
        (setq attVal (vla-get-textstring att))
        (cond
          ;; Plugs
          ((= attTag "PLUG_TYPE") (setq plugTypeVal attVal))
          ((= attTag "HR")        (setq hrVal attVal))
        )
      )
    )

    ;; Routing: blank PLUG_TYPE is skipped. A filled HR goes only to the HR table, otherwise Standard
    (if (/= plugTypeVal "")
      (if (/= hrVal "")
        (setq hrList (tc:addQuantity (strcat plugTypeVal "||" hrVal) "1" hrList))
        (setq stdList (tc:addQuantity plugTypeVal "1" stdList))
      )
    )
  )
    ;; Pick container blocks from the dialog, or on screen if "Pick on Screen" was pressed
  (setq containerNames (tc:pickContainers (tc:getContainerNames '("P")) "Plug Schedule - Container Blocks"))
  (if (= containerNames 'PICK)
    (progn
      (setq containerNames '())
      (princ "\nSelect specific container blocks to look inside: ")
      (if (setq ssContainers (ssget '((0 . "INSERT"))))
        (repeat (setq i (sslength ssContainers))
          (setq cEnt (ssname ssContainers (setq i (1- i))))
          (setq cObj (vlax-ename->vla-object cEnt))
          (setq cName (strcase (vla-get-effectivename cObj)))
          ;; Only keep P-series plug containers, anything else picked is dropped
          (if (and (isPlugContainer cName) (not (member cName containerNames)))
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
          (vlax-put-property ws 'Name "Plug Schedule")

          ;; Write the 2 tables on one sheet, side by side with a blank column between them
          (setq xlCol 1)
          (setq xlCol (xlWriteFlatTable ws xlCol '("Plug Type" "Quantity") stdList nil))
          (setq xlCol (xlWriteFlatTable ws xlCol '("Plug Type" "Home Run" "Quantity") hrList nil))
          
          ;; Autofit columns, show Excel, release everything
          (vlax-invoke-method (vlax-get-property (vlax-get-property ws 'UsedRange) 'Columns) 'AutoFit)
          (vlax-invoke-method ws 'Activate)
          (vlax-put-property xlApp 'ScreenUpdating :vlax-true)
          (vlax-put-property xlApp 'Visible :vlax-true)
          (vlax-release-object ws) (vlax-release-object sheets) (vlax-release-object wb) (vlax-release-object wbs) (vlax-release-object xlApp)
          (setq xlApp nil)
          (gc)
          (princ "\nSuccess! Plug Schedule workbook is open in Excel (not saved yet).")
        )
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType PlugSchedule to export the plug schedule to Excel.")
(princ)