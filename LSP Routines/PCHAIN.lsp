(vl-load-com)

(defun c:pchain (/ get_points _sortby draw_pline ; local functions
		  ss points^ xdir^ ydir^)

 (defun get_points ()
  (mapcar
    (function
      (lambda (ename)
       (cdr (assoc '10 (entget ename))) 
      ); lambda
    ); function
   (vl-remove-if 'listp (mapcar 'cadr (ssnamex ss)))
  ); mapcar
 ); get_points

  
 (setq _sortby (lambda (f l) (vl-sort l (function (lambda (e0 e1) (< (f e0) (f e1))))))) 

  
 (defun draw_pline (lst / pt)
  (command "._line")
  (foreach pt lst
   (command "_none" pt)
  )
  (command "")
 ); draw_pline
  

 ; here start c:pchain
