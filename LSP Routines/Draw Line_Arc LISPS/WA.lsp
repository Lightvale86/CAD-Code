(defun C:WA (/ *error* osm ent entData ptList pt1 pt2); = Wiring Arcs
  (defun *error* (errmsg)
    (if (not (wcmatch errmsg "Function cancelled,quit / exit abort,console break"))
      (princ (strcat "\nError: " errmsg))
    ); if
    (setvar 'osmode osm)
    (princ)
  ); defun - *error*

  (setq osm (getvar 'osmode))
  (setvar 'osmode 0); Turn off osnap during selection loop for clean picking
  
  (setq ptList nil)
  (princ "\nSelect blocks in order (Press Enter/Right-Click when finished): ")
  
  ;; Loop to pick blocks individually, preserving pick order
  (while (setq ent (entsel "\nSelect block (or Enter to finish): "))
    (setq entData (entget (car ent)))
    ;; Check if the selected entity is a block reference (INSERT)
    (if (= (cdr (assoc 0 entData)) "INSERT")
      (progn
        ;; Extract insertion point (Group Code 10) and add to list
        (setq ptList (append ptList (list (cdr (assoc 10 entData)))))
        (princ (strcat "\nBlock added. Total selected: " (itoa (length ptList))))
      )
      (princ "\nSelected object is not a block. Try again.")
    )
  )

  ;; Restore original osmode before drawing
  (setvar 'osmode osm)

  ;; Check if we have at least 2 points to draw arcs between
  (if (>= (length ptList) 2)
    (progn
      (setq pt1 (car ptList))
      ;; Iterate through the remaining points in the list
      (foreach pt2 (cdr ptList)
        (command
          "_.arc" pt1 "_e" pt2 "_direction"
          (angtos (apply (if (> (car pt2) (car pt1)) '+ '-) (list (angle pt1 pt2) (/ pi 5))))
            ; change 5 above to lower number for more bulge, higher for less
        ); command
        (setq pt1 pt2); shift current end point to start point for next arc
      ); foreach
    ); progn
    (princ "\nNeed at least 2 blocks selected to draw arcs.")
  ); if

  (princ)
); defun