;;; ArcZero.lsp
;;; ARC0 - the arcs from ARCLIGHTS and nothing else, drawn on layer 0:
;;; insertion point to insertion point in selection order, 45 degrees,
;;; bulge alternating side. No zone tag, leader, room link or colour change.

(defun C:ARC0 ( / *error* ss i pts ang vars)
  (defun *error* (msg)
    (foreach v vars (setvar (car v) (cdr v)))
    (if (not (wcmatch (strcase msg) "*BREAK*,*CANCEL*,*EXIT*"))
      (princ (strcat "\nARC0 error: " msg)))
    (princ))

  (if (setq ss (ssget "_I" '((0 . "INSERT"))))
    (princ "\nUsing pre-selected blocks.")
    (progn
      (princ "\nSelect blocks in order to draw arcs: ")
      (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)

  (if (and ss (> (sslength ss) 1))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (setq pts (cons (cdr (assoc 10 (entget (ssname ss i)))) pts)
              i   (1+ i)))
      (setq pts  (reverse pts)
            ang  45
            vars (mapcar (function (lambda (v) (cons v (getvar v))))
                         '("CMDECHO" "CLAYER")))
      (setvar "CMDECHO" 0)
      (command "_.UNDO" "_Begin")
      (setvar "CLAYER" "0")
      (while (cdr pts)
        ;; two blocks stacked on one point have no arc between them
        (if (not (equal (car pts) (cadr pts) 1e-6))
          (progn
            (command "_.ARC" "_non" (trans (car pts) 0 1)
                     "_E" "_non" (trans (cadr pts) 0 1) "_A" ang)
            (setq ang (- ang))))
        (setq pts (cdr pts)))
      (foreach v vars (setvar (car v) (cdr v)))
      (command "_.UNDO" "_End"))
    (princ "\nSelect at least two blocks."))
  (princ))

(princ "\nArcZero loaded - type ARC0.")
(princ)
