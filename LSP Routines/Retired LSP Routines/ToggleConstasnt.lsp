(defun c:ToggleConstants ( / ss i ent obj effName blockNames doc blocksDef bDef attObj targetConst)
  (vl-load-com)
  
  (princ "\nSelect blocks whose attribute constant mode you want to change: ")
  (setq ss (ssget '((0 . "INSERT"))))
  
  (if ss
    (progn
      ;; Ask user for the target Constant state
      (initget "Yes No")
      (setq targetConst (getkword "\nSet attributes to Constant? [Yes/No] <No>: "))
      (if (= targetConst "Yes")
        (setq targetConst :vlax-true)
        (setq targetConst :vlax-false)
      )

      ;; Collect unique effective names from selected blocks (supports dynamic blocks)
      (setq blockNames '())
      (repeat (setq i (sslength ss))
        (setq ent (ssname ss (setq i (1- i))))
        (setq obj (vlax-ename->vla-object ent))
        (setq effName (strcase (vlax-get-property obj 'EffectiveName)))
        (if (not (member effName blockNames))
          (setq blockNames (cons effName blockNames))
        )
      )

      (setq doc (vla-get-activedocument (vlax-get-acad-object)))
      (setq blocksDef (vla-get-blocks doc))

      ;; Iterate through block definitions and update attribute definitions
      (vlax-for bDef blocksDef
        (if (member (strcase (vla-get-name bDef)) blockNames)
          (progn
            (vlax-for obj bDef
              (if (= (vla-get-objectname obj) "AcDbAttributeDefinition")
                (vl-catch-all-apply 'vla-put-constant (list obj targetConst))
              )
            )
            ;; Automatically sync all instances of this block in the drawing
            (command "-attsync" "N" (vla-get-name bDef))
            (while (> (getvar "CMDACTIVE") 0) (command ""))
          )
        )
      )
      
      (princ "\nSuccess! Selected block definitions updated and synchronized.")
    )
    (princ "\nNo blocks selected.")
  )
  (princ)
)

(princ "\nType ToggleConstants to run the block attribute mode editor.")
(princ)