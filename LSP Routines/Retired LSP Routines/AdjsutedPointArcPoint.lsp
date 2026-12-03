;;; ArcPoint.lsp
;;; ARCP - same arcs as ARC0 (layer 0, selection order, 45 degrees alternating)
;;; but they run between each block's dynamic point instead of its
;;; insertion point. Blocks without any of the target points are left out.

(vl-load-com)

;; ==========================================
;; CHANGED #1: Hardcoded AP:PARAM-LIST containing 
;; multiple point parameter names to check against.
;; ==========================================
(setq AP:PARAM-LIST '("HDMI Out" "HDMI In" "Optical Out" "Optical In" "CAT6 Out" "CAT6 In" "Analog Out"))

;; the block's dynamic point in WCS, or nil if it has none
(defun AP:Point (e / obj props x y name d ip n a px py curParam)
  (setq obj (vlax-ename->vla-object e))
  (if (= :vlax-true (vla-get-IsDynamicBlock obj))
    (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
      (setq name (strcase (vla-get-PropertyName p)))
      
      ;; ==========================================
      ;; CHANGED #2: Only check for coordinates if we haven't 
      ;; found a valid point yet (not x and not y). This prevents 
      ;; later items in the list from overwriting valid coordinates with nil.
      ;; Also converts curParam to uppercase for strict matching.
      ;; (Fixed extra closing parenthesis syntax error here).
      ;; ==========================================
      (if (not (and x y))
        (foreach curParam AP:PARAM-LIST
          (cond
            ((= name (strcat (strcase curParam) " X")) (setq x (vlax-get p 'Value)))
            ((= name (strcat (strcase curParam) " Y")) (setq y (vlax-get p 'Value))))))))
          
  (if (and x y)
    (progn
      ;; X / Y are measured from the base point in block units, so apply the
      ;; reference's scale (negative = mirrored), rotation and insertion point
      (setq d  (entget e)
            ip (cdr (assoc 10 d))
            n  (cdr (assoc 210 d))
            a  (cdr (assoc 50 d))
            px (* x (cdr (assoc 41 d)))
            py (* y (cdr (assoc 42 d))))
      (trans (list (+ (car ip) (- (* px (cos a)) (* py (sin a))))
                   (+ (cadr ip) (+ (* px (sin a)) (* py (cos a))))
                   (caddr ip))
             n 0))))

;; WCS points in selection order, blocks without the point dropped
(defun AP:Points (ss / i p pts)
  (setq i 0)
  (repeat (sslength ss)
    (if (setq p (AP:Point (ssname ss i)))
      (setq pts (cons p pts)))
    (setq i (1+ i)))
  (reverse pts))

(defun AP:Draw (pts / ang)
  (setq ang 45)
  (while (cdr pts)
    ;; two points on top of each other have no arc between them
    (if (not (equal (car pts) (cadr pts) 1e-6))
      (progn
        (command "_.ARC" "_non" (trans (car pts) 0 1)
                 "_E" "_non" (trans (cadr pts) 0 1) "_A" ang)
        (setq ang (- ang))))
    (setq pts (cdr pts))))

(defun C:ARCP ( / *error* ss pts skipped vars)
  (defun *error* (msg)
    (foreach v vars (setvar (car v) (cdr v)))
    (if (not (wcmatch (strcase msg) "*BREAK*,*CANCEL*,*EXIT*"))
      (princ (strcat "\nARCP error: " msg)))
    (princ))

  ;; ==========================================
  ;; CHANGED #3: Removed the interactive command-line prompt 
  ;; so it uses the hardcoded AP:PARAM-LIST automatically.
  ;; ==========================================

  (if (setq ss (ssget "_I" '((0 . "INSERT"))))
    (princ "\nUsing pre-selected blocks.")
    (progn
      (princ "\nSelect blocks in order to draw arcs: ")
      (setq ss (ssget '((0 . "INSERT"))))))
  
  (sssetfirst nil nil)

  (if ss
    (setq pts     (AP:Points ss)
          skipped (- (sslength ss) (length pts))))
  (if (and pts (cdr pts))
    (progn
      (setq vars (mapcar (function (lambda (v) (cons v (getvar v))))
                         '("CMDECHO" "CLAYER")))
      (setvar "CMDECHO" 0)
      (command "_.UNDO" "_Begin")
      (setvar "CLAYER" "0")
      (AP:Draw pts)
      (foreach v vars (setvar (car v) (cdr v)))
      (command "_.UNDO" "_End"))
    (princ "\nSelect at least two blocks that have one of the specified points."))
  (if (and skipped (> skipped 0))
    (princ (strcat "\nLeft out " (itoa skipped) " block(s) with no matching point.")))

  (princ))

(princ "\nArcPoint loaded - type ARCP.")
(princ)