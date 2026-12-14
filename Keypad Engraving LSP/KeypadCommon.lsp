;;; KEYPADCOMMON - shared helpers for the keypad engraving routine
;;; Standalone. Excel reader, block insert with attributes, grid points.

(vl-load-com)

;; ----------------------------------------------------------------------------
;; 1. EXCEL READER
;; KP:ReadXlsx reads the first sheet of an .xlsx in a hidden, read-only Excel.
;; Returns (headers rows): row 1, then rows 2+, each a list of strings. nil on error.
;; ----------------------------------------------------------------------------

;; Cell value to a trimmed string; blank = "", whole numbers drop the ".0"
(defun KP:CellStr (v / x)
  (setq x (if (= (type v) 'VARIANT) (vlax-variant-value v) v))
  (cond
    ((null x) "")
    ((= (type x) 'STR) (vl-string-trim " \t\r\n" x))
    ((= (type x) 'INT) (itoa x))
    ((and (= (type x) 'REAL) (equal x (fix x) 1e-9)) (itoa (fix x)))
    ((= (type x) 'REAL) (rtos x 2 6))
    (T (vl-princ-to-string x))))

;; Release COM objects that are still live (nils are skipped)
(defun KP:Release (objs)
  (foreach o objs
    (if (and (= (type o) 'VLA-OBJECT) (not (vlax-object-released-p o)))
      (vlax-release-object o))))

(defun KP:ReadXlsx (path / xl wbs wb shs ws used ur uc a1 rng nr nc val rows res)
  (cond
    ((not (setq path (findfile path)))
     (princ "\nExcel file not found.") nil)
    ((not (setq xl (vlax-create-object "Excel.Application")))
     (princ "\nCould not start Excel.") nil)
    (T
     (vlax-put-property xl 'DisplayAlerts :vlax-false)
     ;; Catch errors so Excel always closes below
     (setq res
       (vl-catch-all-apply
         '(lambda ()
            ;; Open(FileName, UpdateLinks = 0, ReadOnly = True)
            (setq wbs  (vlax-get-property xl 'Workbooks)
                  wb   (vlax-invoke-method wbs 'Open path 0 :vlax-true)
                  shs  (vlax-get-property wb 'Worksheets)
                  ws   (vlax-get-property shs 'Item 1)
                  used (vlax-get-property ws 'UsedRange)
                  ur   (vlax-get-property used 'Rows)
                  uc   (vlax-get-property used 'Columns)
                  ;; Read from A1 so row 1 is always the header row
                  nr   (+ (vlax-get-property used 'Row) (vlax-get-property ur 'Count) -1)
                  nc   (+ (vlax-get-property used 'Column) (vlax-get-property uc 'Count) -1)
                  a1   (vlax-get-property ws 'Range "A1")
                  rng  (vlax-get-property a1 'Resize nr nc)
                  val  (vlax-get-property rng 'Value2))
            ;; A one-cell range returns a single value, not an array
            (setq rows (if (> (logand (vlax-variant-type val) 8192) 0)
                         (mapcar '(lambda (r) (mapcar 'KP:CellStr r))
                                 (vlax-safearray->list (vlax-variant-value val)))
                         (list (list (KP:CellStr val)))))
            (list (car rows) (cdr rows)))))
     (if wb (vl-catch-all-apply 'vlax-invoke-method (list wb 'Close :vlax-false)))
     (vl-catch-all-apply 'vlax-invoke-method (list xl 'Quit))
     (KP:Release (list rng a1 uc ur used ws shs wb wbs xl))
     (gc)
     (if (vl-catch-all-error-p res)
       (progn
         (princ (strcat "\nCould not read the Excel file: " (vl-catch-all-error-message res)))
         nil)
       res))))

;; ----------------------------------------------------------------------------
;; 2. BLOCK INSERT
;; KP:InsertWithAtts inserts a block at a UCS point (scale 1, rotation 0) in the current
;; space and fills attributes from (("TAG" . "value") ...). Returns the ename or nil.
;; ----------------------------------------------------------------------------
(defun KP:InsertWithAtts (name pt atts / doc spc obj up pair)
  (if (not (tblsearch "BLOCK" name))
    (progn (princ (strcat "\nBlock not in drawing: " name)) nil)
    (progn
      (setq doc (vla-get-ActiveDocument (vlax-get-acad-object))
            spc (if (= (getvar "CVPORT") 1) (vla-get-PaperSpace doc) (vla-get-ModelSpace doc))
            obj (vla-InsertBlock spc (vlax-3d-point (trans pt 1 0)) name 1.0 1.0 1.0 0.0)
            ;; Uppercase tags once so matching ignores case
            up  (mapcar '(lambda (p) (cons (strcase (car p)) (cdr p))) atts))
      ;; Tags not in atts keep the block's default value
      (if (= :vlax-true (vla-get-HasAttributes obj))
        (foreach att (vlax-invoke obj 'GetAttributes)
          (if (setq pair (assoc (strcase (vla-get-TagString att)) up))
            (vla-put-TextString att (cdr pair)))))
      (vlax-vla-object->ename obj))))

;; ----------------------------------------------------------------------------
;; 3. GRID POINTS
;; KP:GridPoints returns n insertion points from base, left to right then down.
;; nil cols/xsp/ysp use the defaults: 10 columns, 20" across, 24" down.
;; ----------------------------------------------------------------------------
(defun KP:GridPoints (base n cols xsp ysp / i pts)
  (setq cols (if (and cols (> cols 0)) (fix cols) 10)
        xsp  (if xsp xsp 20.0)
        ysp  (if ysp ysp 24.0)
        i    0)
  (repeat n
    (setq pts (cons (list (+ (car base) (* (rem i cols) xsp))
                          (- (cadr base) (* (/ i cols) ysp))
                          (if (caddr base) (caddr base) 0.0))
                    pts)
          i   (1+ i)))
  (reverse pts))