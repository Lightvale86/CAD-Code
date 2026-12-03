(defun c:ConnectBlocksTwoNames ( / ent1 ent2 paramName1 paramName2 entData1 entData2 ins1 rot1 scl1 ins2 rot2 scl2 valX1 valY1 valX2 valY2 pt1 pt2)
  (vl-load-com)
  
  ;; Select the two blocks
  (setq ent1 (car (entsel "\nSelect First Dynamic Block: ")))
  (setq ent2 (car (entsel "\nSelect Second Dynamic Block: ")))

  (if (and ent1 ent2)
    (progn
      ;; Prompt for independent parameter names
      (setq paramName1 (getstring T "\nEnter point parameter name for the FIRST block (e.g., PtA): "))
      (if (= paramName1 "") (setq paramName1 "PtA"))

      (setq paramName2 (getstring T "\nEnter point parameter name for the SECOND block (e.g., PtB): "))
      (if (= paramName2 "") (setq paramName2 "PtB"))

      ;; Extract base geometry data (Insertion point, Rotation, Scale) for Block 1
      (setq entData1 (entget ent1))
      (setq ins1 (cdr (assoc 10 entData1)))
      (setq rot1 (cdr (assoc 50 entData1)))
      (setq scl1 (cdr (assoc 41 entData1)))
      (if (not scl1) (setq scl1 1.0))
      (if (not rot1) (setq rot1 0.0))

      ;; Extract base geometry data for Block 2
      (setq entData2 (entget ent2))
      (setq ins2 (cdr (assoc 10 entData2)))
      (setq rot2 (cdr (assoc 50 entData2)))
      (setq scl2 (cdr (assoc 41 entData2)))
      (if (not scl2) (setq scl2 1.0))
      (if (not rot2) (setq rot2 0.0))

      ;; Retrieve local X and Y property values for both point parameters
      (setq valX1 (getpropertyvalue ent1 (strcat "AcDbDynBlockProperty" paramName1 " X")))
      (setq valY1 (getpropertyvalue ent1 (strcat "AcDbDynBlockProperty" paramName1 " Y")))
      
      (setq valX2 (getpropertyvalue ent2 (strcat "AcDbDynBlockProperty" paramName2 " X")))
      (setq valY2 (getpropertyvalue ent2 (strcat "AcDbDynBlockProperty" paramName2 " Y")))

      (if (and valX1 valY1 valX2 valY2)
        (progn
          ;; Transform Block 1 local point parameter to World Coordinates (WCS)
          (setq pt1 
            (list 
              (+ (car ins1) (* scl1 (- (* valX1 (cos rot1)) (* valY1 (sin rot1)))))
              (+ (cadr ins1) (* scl1 (+ (* valX1 (sin rot1)) (* valY1 (cos rot1)))))
              (caddr ins1)
            )
          )

          ;; Transform Block 2 local point parameter to World Coordinates (WCS)
          (setq pt2 
            (list 
              (+ (car ins2) (* scl2 (- (* valX2 (cos rot2)) (* valY2 (sin rot2)))))
              (+ (cadr ins2) (* scl2 (+ (* valX2 (sin rot2)) (* valY2 (cos rot2)))))
              (caddr ins2)
            )
          )
          
          ;; Draw the line between the computed world coordinates
          (command-s "_LINE" pt1 pt2 "")
          (princ "\nSuccess: Line successfully drawn between the two point parameters.")
        )
        (princ "\nError: Could not find one or both point parameter properties. Verify your parameter names.")
      )
    )
    (princ "\nSelection cancelled or invalid.")
  )
  (princ)
)

(princ "\nLoaded! Type ConnectBlocksTwoNames to run.")
(princ)