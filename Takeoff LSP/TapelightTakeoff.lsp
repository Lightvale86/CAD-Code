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

          ;; Round totals to 2 decimals so Excel shows 12.33, not 12.3333333
          (setq dataList (mapcar '(lambda (p) (cons (car p) (atof (rtos (cdr p) 2 2)))) dataList))