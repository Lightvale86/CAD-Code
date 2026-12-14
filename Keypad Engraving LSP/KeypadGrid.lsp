;;; KEYPADGRID - places a grid of KEYPAD blocks from an Excel sheet (command KPGRID)
;;; Needs KeypadCommon.lsp (KP: helpers). Sheet rules: Excel-Sheet-Spec.md

(vl-load-com)

;; ----------------------------------------------------------------------------
;; 1. SETUP
;; Loads KeypadCommon.lsp and finds the lowest existing keypad for the start point.
;; ----------------------------------------------------------------------------

;; Loads KeypadCommon.lsp from the support path if needed. T when ready, else nil
(defun KG:CheckCommon (/ path)
  (if (and (not KP:ReadXlsx)
           (setq path (findfile "KeypadCommon.lsp")))
    (load path nil))
  (if (and KP:ReadXlsx KP:InsertWithAtts KP:GridPoints)
    T
    (progn
      (princ "\nKPGRID needs KeypadCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; Lowest bottom edge (Y) of any KEYPAD block in the current space (nil if none)
(defun KG:LowestY (/ ss i res minPt maxPt y low)
  (setq ss (ssget "_X" (list '(0 . "INSERT")
                             '(2 . "KEYPAD (2 BUTTON),KEYPAD (3 BUTTON),KEYPAD (4 BUTTON)")
                             (cons 410 (getvar "CTAB"))))
        i  0)
  (if ss
    (repeat (sslength ss)
      ;; Bounding box bottom (nil if it fails)
      (setq res (vl-catch-all-apply 'vla-GetBoundingBox
                                    (list (vlax-ename->vla-object (ssname ss i)) 'minPt 'maxPt))
            y   (if (not (vl-catch-all-error-p res)) (cadr (vlax-safearray->list minPt)))
            i   (1+ i))
      (if (and y (or (null low) (< y low)))
        (setq low y))))
  low)