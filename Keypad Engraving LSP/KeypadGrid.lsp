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

;; ----------------------------------------------------------------------------
;; 2. ROW TO BLOCK
;; KG:RowToBlock turns one sheet row into (block-name atts) using the headers.
;; BUTTONS picks KEYPAD (n BUTTON); BUTTON_1..n fill the tags, missing ones get "". nil = skip.
;; ----------------------------------------------------------------------------
(defun KG:RowToBlock (hdrs row / up pos cnt name i tag atts)
  ;; Uppercase headers once so matching ignores case
  (setq up  (mapcar 'strcase hdrs)
        pos (vl-position "BUTTONS" up)
        cnt (if pos (nth pos row)))
  (if (and (member cnt '("2" "3" "4"))
           (tblsearch "BLOCK" (setq name (strcat "KEYPAD (" cnt " BUTTON)"))))
    (progn
      (setq i 1)
      (repeat (atoi cnt)
        (setq tag  (strcat "BUTTON_" (itoa i))
              pos  (vl-position tag up)
              ;; No column for this tag = blank
              atts (cons (cons tag (if pos (nth pos row) "")) atts)
              i    (1+ i)))
      (list name (reverse atts)))))

;; ----------------------------------------------------------------------------
;; 3. COLUMNS DIALOG
;; KG:AskCols asks for the number of columns (default 10). Returns it, or nil on cancel.
;; ----------------------------------------------------------------------------
(defun KG:AskCols (/ path f id res cols)
  ;; Write the dialog to a temp DCL file
  (setq path (vl-filename-mktemp "kpgrid" nil ".dcl")
        f    (open path "w"))
  (foreach ln '("kg_cols : dialog {"
                "  label = \"Keypad Grid\";"
                "  : edit_box { label = \"Number of Columns:\"; key = \"cols\"; edit_width = 8; }"
                "  ok_cancel_err;"
                "}")
    (write-line ln f))
  (close f)
  (setq id (load_dialog path))
  (if (and (> id 0) (new_dialog "kg_cols" id))
    (progn
      (set_tile "cols" "10")
      ;; OK only with a whole number of 1 or more
      (action_tile "accept"
        "(if (> (setq cols (atoi (get_tile \"cols\"))) 0) (done_dialog 1) (set_tile \"error\" \"Enter a whole number of 1 or more.\"))")
      (action_tile "cancel" "(done_dialog 0)")
      (setq res (start_dialog)))
    (princ "\nError loading DCL dialog."))
  (if (> id 0) (unload_dialog id))
  (vl-file-delete path)
  (if (= res 1) cols))