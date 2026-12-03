; MtLnk selects MText and links unformated text string as a field to another selected MText using Text property
; OP:
; https://forums.autodesk.com/t5/autocad-lt-forum/fields-referencing-contents-of-mtext/m-p/13125702/highlight/true#M207214
(defun c:MTLnk (/ en1 en2 txt)  
 (vl-load-com)
 (while (not en1)
  (princ"\nPick MText Source...")
  (if (setq en1 (ssget "_+.:E:S" '((0 . "MTEXT"))))
   (progn
    (setq en1 (ssname en1 0))
    (redraw en1 3) ; highlight it
   )
  )
 )
 (while (not en2)
  (princ"\nPick MText Target...")
  (if (setq en2 (ssget "_+.:E:S" '((0 . "MTEXT"))))
   (setq en2 (ssname en2 0))
  )
 )
 (setq txt(strcat "%<\\AcObjProp Object(%<\\_ObjId " (itoa(vla-get-ObjectID (vlax-ename->vla-object en1))) ">%).Text>%")) ; create new text string as field
 (vla-put-TextString (vlax-ename->vla-object en2) "") ; empty current text fields if any
 (vla-put-TextString (vlax-ename->vla-object en2) txt) ; replace with new text string as field
 (redraw en1 4) ; unhighlight it
 (princ)
) ; defun