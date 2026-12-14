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