;; Temporary NETCONNECT routing diagnostic. Not part of the routines; delete when done.
;; NTDIAG: pick a switch, a port number and a device; prints how NetCommon sees that route.
(vl-load-com)

;; "x,y" text for a point, and "min - max" text for a box.
(defun NTD:Pt (p) (strcat (rtos (car p) 2 2) "," (rtos (cadr p) 2 2)))
(defun NTD:Box (b) (if b (strcat "(" (NTD:Pt (car b)) " to " (NTD:Pt (cadr b)) ")") ""))

;; Effective name and handle of the model space block whose bounding box is b.
(defun NTD:BoxName (b / ss i e obj mn mx name)
  (if (and b (setq ss (ssget "_X" '((0 . "INSERT") (410 . "Model")))))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (setq e   (ssname ss i)
              obj (vlax-ename->vla-object e))
        (if (and (not name)
                 (not (vl-catch-all-error-p (vl-catch-all-apply 'vla-GetBoundingBox (list obj 'mn 'mx))))
                 (equal b (list (list (car (vlax-safearray->list mn)) (cadr (vlax-safearray->list mn)))
                                (list (car (vlax-safearray->list mx)) (cadr (vlax-safearray->list mx))))
                        1e-6))
          (setq name (strcat (NT:EffName e) " #" (NT:Handle e))))
        (setq i (1+ i)))))
  (cond (name) (b "unknown block") (T "none")))

;; First box that blocks pts, as "leg n hits NAME", or "clear". Same exemptions as NT:RouteClear.
(defun NTD:Blocker (pts boxes srcBox dstBox / n lastLeg msg)
  (setq n       0
        lastLeg (- (length pts) 2))
  (while (and (not msg) (<= n lastLeg))
    (foreach b boxes
      (if (and (not msg)
               (not (and (= n 0) (equal b srcBox)))
               (not (and (= n lastLeg) (equal b dstBox)))
               (NT:SegHitsBox (nth n pts) (nth (1+ n) pts) b))
        (setq msg (strcat "leg " (itoa n) " hits " (NTD:BoxName b) " " (NTD:Box b)))))
    (setq n (1+ n)))
  (cond (msg) ("clear")))

(defun C:NTDIAG (/ sw n dv pt1 pt2 boxes clr z y1 y2 srcBox dstBox sSide dSide dEdge
                   edges byDetour lanes k ly sx exList pts)
  (cond
    ((not *NT:COMMON-LOADED*) (princ "\nLoad NetCommon.lsp first."))
    ((not (setq sw (car (entsel "\nSelect switch: ")))) nil)
    ((not (setq n (getint "\nPort number: "))) nil)
    ((not (setq dv (car (entsel "\nSelect device: ")))) nil)
    ((not (setq pt1 (cdr (assoc (strcat "PORT OUT " (itoa n)) (NT:BuildBlockCache sw)))))
     (princ "\nThat switch has no such port."))
    ((not (setq pt2 (cdr (assoc "NETWORK" (NT:BuildBlockCache dv)))))
     (princ "\nThat device has no NETWORK point."))
    (T
     (setq boxes  (NT:BlockBoxes (list *NT:SWITCH-NAME* *NT:DEVICE-NAME*))
           clr    *NT:CLEARANCE*
           z      (caddr pt1)
           y1     (cadr pt1)
           y2     (cadr pt2)
           srcBox (NT:BoxAt pt1 boxes)
           dstBox (NT:BoxAt pt2 boxes)
           sSide  (NT:PortSide pt1 srcBox (car pt2))
           dSide  (NT:PortSide pt2 dstBox (car pt1))
           dEdge  (cond
                    ((not dstBox) nil)
                    ((equal y2 (cadar dstBox) 0.01) -1)
                    ((equal y2 (cadadr dstBox) 0.01) 1)))
     (princ (strcat "\nBoxes found: " (itoa (length boxes))))
     (princ (strcat "\nSwitch picked: " (NT:EffName sw) " #" (NT:Handle sw)))
     (princ (strcat "\n  Port " (NTD:Pt pt1) " own box: " (NTD:BoxName srcBox) " " (NTD:Box srcBox)))
     (princ (strcat "\nDevice picked: " (NT:EffName dv) " #" (NT:Handle dv)))
     (princ (strcat "\n  Port " (NTD:Pt pt2) " own box: " (NTD:BoxName dstBox) " " (NTD:Box dstBox)))
     (princ (strcat "\nExit side (1 right, -1 left) switch: " (itoa sSide) "  device: " (itoa dSide)
                    "  device port on: " (cond ((not dEdge) "side") ((= dEdge 1) "top") (T "bottom"))))
     ;; Base lanes, built the same way as NT:ComputeClearRoute (4G)
     (foreach b boxes
       (setq edges (cons (- (cadar b) *NT:LANE-CLR*) (cons (+ (cadadr b) *NT:LANE-CLR*) edges))))
     (setq byDetour (function (lambda (e1 e2)
                                (< (+ (abs (- e1 y1)) (abs (- e1 y2)))
                                   (+ (abs (- e2 y1)) (abs (- e2 y2))))))
           lanes    (append (list y2 y1) (vl-sort edges byDetour))
           k        0)
     (if dEdge
       (setq lanes (vl-remove-if-not '(lambda (l) (> (* dEdge (- l y2)) 1e-6)) lanes)))
     ;; First 10 lanes: where each try is blocked
     (while (and lanes (< k 10))
       (setq ly     (car lanes)
             lanes  (cdr lanes)
             k      (1+ k)
             sx     (NT:PushX (NT:StubX pt1 srcBox sSide *NT:STUB-LEN* clr) y1 ly sSide boxes clr)
             exList (if dEdge
                      (list (car pt2))
                      (mapcar '(lambda (s) (NT:PushX (NT:StubX pt2 dstBox dSide s clr) y2 ly dSide boxes clr))
                              (list *NT:STUB-LEN* 0.0))))
       (if (and (not dEdge) (equal ly y2 1e-6) (> (* dSide (- sx (car pt2))) 0))
         (setq exList (cons sx exList)))
       (foreach ex exList
         (setq pts (NT:CleanPts (list pt1 (list sx y1 z) (list sx ly z) (list ex ly z) (list ex y2 z) pt2)))
         (princ (strcat "\nLane y=" (rtos ly 2 2) " sx=" (rtos sx 2 2) " ex=" (rtos ex 2 2) ": "
                        (NTD:Blocker pts boxes srcBox dstBox)))))
     (princ (strcat "\nNT:ComputeClearRoute with no drawn lines: "
                    (if (NT:ComputeClearRoute pt1 pt2 *NT:STUB-LEN* boxes nil) "found a route" "nil")))))
  (princ))