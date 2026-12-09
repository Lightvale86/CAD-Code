;; =========================================================
;; TakeoffCommon.lsp
;;   Shared helpers for MasterTakeoff.lsp, FixtureSchedule.lsp and PlugSchedule.lsp.
;;   Every name starts with tc: so nothing else can overwrite it.
;;   Load this file before running either command.
;; =========================================================
(vl-load-com)

;; ---------------------------------------------------------
;; Helper 3: Add a Quantity to a Row's Total
;;   qtyStr = "" or nil counts as 1. A value that isn't a
;;   number (like "A") also counts as 1.
;; ---------------------------------------------------------
(defun tc:addQuantity (key qtyStr lst / qty)
  (setq qty (if (and qtyStr (/= qtyStr "")) (read qtyStr) 1))
  (if (not (numberp qty)) (setq qty 1))
  (if (assoc key lst)
    (subst (cons key (+ qty (cdr (assoc key lst)))) (assoc key lst) lst)
    (cons (cons key qty) lst)
  )
)

;; ---------------------------------------------------------
;; Helper 3A: Split a "||"-Delimited Key into a List
;; ---------------------------------------------------------
(defun tc:splitKey (str / idx res)
  (setq res '())
  (while (setq idx (vl-string-search "||" str))
    (setq res (append res (list (substr str 1 idx))))
    (setq str (substr str (+ idx 3)))
  )
  (append res (list str))
)

;; ---------------------------------------------------------
;; Helper 3B: Round a Number to 2 Decimals (12.3333 -> 12.33)
;; ---------------------------------------------------------
(defun tc:round2 (num)
  (atof (rtos num 2 2))
)

;; ---------------------------------------------------------
;; Helper 3C: Natural Sort (ROOM 2 before ROOM 10)
;;   tc:natChunks splits a string into text and number pieces,
;;   tc:natLess compares two strings piece by piece,
;;   tc:natSort sorts a list using keyFn to get each item's string.
;; ---------------------------------------------------------
(defun tc:natChunks (str / res i ch cur)
  (setq res '() cur "" i 1)
  (while (<= i (strlen str))
    (setq ch (substr str i 1))
    (if (and (/= cur "") (/= (wcmatch ch "#") (wcmatch (substr cur 1 1) "#")))
      (setq res (cons cur res) cur "")
    )
    (setq cur (strcat cur ch) i (1+ i))
  )
  (if (/= cur "") (setq res (cons cur res)))
  (reverse res)
)

(defun tc:natLess (a b / ca cb x y res done)
  (setq ca (tc:natChunks a) cb (tc:natChunks b))
  (while (and (not done) ca cb)
    (setq x (car ca) y (car cb))
    (cond
      ((= x y) (setq ca (cdr ca) cb (cdr cb)))
      ((and (wcmatch x "#*") (wcmatch y "#*") (/= (atoi x) (atoi y)))
       (setq res (< (atoi x) (atoi y)) done t))
      (t (setq res (< x y) done t))
    )
  )
  (if done res (< (length ca) (length cb)))
)

(defun tc:natSort (lst keyFn)
  (mapcar '(lambda (n) (nth n lst))
          (vl-sort-i lst '(lambda (a b) (tc:natLess (apply keyFn (list a)) (apply keyFn (list b))))))
)

;; ---------------------------------------------------------
;; Helper 3D: Start Excel (returns the Application or nil)
;; ---------------------------------------------------------
(defun tc:xlStart ( / app)
  (setq app (vl-catch-all-apply 'vlax-get-or-create-object (list "Excel.Application")))
  (if (or (null app) (vl-catch-all-error-p app)) nil app)
)

;; ---------------------------------------------------------
;; Helper 3E: Get a Cell Range (row1,col1 to row2,col2)
;; ---------------------------------------------------------
(defun tc:xlRange (ws r1 c1 r2 c2 / cells a b rng)
  (setq cells (vlax-get-property ws 'Cells)
        a     (vlax-variant-value (vlax-get-property cells 'Item r1 c1))
        b     (vlax-variant-value (vlax-get-property cells 'Item r2 c2))
        rng   (vlax-get-property ws 'Range a b))
  (vlax-release-object a) (vlax-release-object b) (vlax-release-object cells)
  rng
)

;; ---------------------------------------------------------
;; Helper 3F: Write a Block of Rows in One Call
;;   rows    = list of row lists (strings, numbers or nil)
;;   numCols = 1-based columns inside the block that hold numbers;
;;             every other column is set to Text so Excel keeps
;;             values like 1/2 or 02 exactly as typed
;; ---------------------------------------------------------
(defun tc:xlWriteBlock (ws row col rows numCols / nR nC sa r c rng colRng)
  (setq nR (length rows)
        nC (if rows (apply 'max (mapcar 'length rows)) 0))
  (if (and (> nR 0) (> nC 0))
    (progn
      (setq sa (vlax-make-safearray vlax-vbVariant (cons 0 (1- nR)) (cons 0 (1- nC))) r 0)
      (foreach rw rows
        (setq c 0)
        (foreach v rw
          (if (and v (/= v "")) (vlax-safearray-put-element sa r c v))
          (setq c (1+ c))
        )
        (setq r (1+ r))
      )
      (setq rng (tc:xlRange ws row col (+ row nR -1) (+ col nC -1)))
      (vlax-put-property rng 'NumberFormat "@")
      (foreach n numCols
        (setq colRng (tc:xlRange ws row (+ col n -1) (+ row nR -1) (+ col n -1)))
        (vlax-put-property colRng 'NumberFormat "General")
        (vlax-release-object colRng)
      )
      (vlax-put-property rng 'Value2 (vlax-make-variant sa))
      (vlax-release-object rng)
    )
  )
)

;; ---------------------------------------------------------
;; Helper 3G: Style a Header Row (bold) or Room Banner Row
;;   isBanner = nil  -> bold header
;;   isBanner = T    -> bold navy text on light blue fill
;; ---------------------------------------------------------
(defun tc:xlStyleRow (ws row c1 c2 isBanner / rng font fill)
  (setq rng  (tc:xlRange ws row c1 row c2)
        font (vlax-get-property rng 'Font))
  (vlax-put-property font 'Bold :vlax-true)
  (if isBanner
    (progn
      (vlax-put-property font 'Color 8388608)
      (setq fill (vlax-get-property rng 'Interior))
      (vlax-put-property fill 'Color 16773862)
      (vlax-release-object fill)
    )
  )
  (vlax-release-object font)
  (vlax-release-object rng)
)

;; ---------------------------------------------------------
;; Helper 3H: Collect Container Block Names
;;   prefixes = list of letter prefixes to look for, e.g.
;;     '("L")            -> L1.0, L10.0, L1.0E ...
;;     '("L" "P" "LV")   -> L, P and LV containers
;;   Each prefix matches #.# and ##.#, with or without an
;;   N/E/S/W suffix. Skips xrefs. Sorted naturally.
;; ---------------------------------------------------------
(defun tc:getContainerNames (prefixes / pattern blk name names)
  (setq pattern "")
  (foreach p prefixes
    (setq pattern (strcat pattern (if (= pattern "") "" ",")
                          p "#`.#," p "##`.#," p "#`.#[NESW]," p "##`.#[NESW]"))
  )
  (vlax-for blk (vla-get-blocks (vla-get-activedocument (vlax-get-acad-object)))
    (setq name (strcase (vla-get-name blk)))
    (if (and (= (vla-get-IsXref blk) :vlax-false) (wcmatch name pattern))
      (setq names (cons name names))
    )
  )
  (tc:natSort names '(lambda (n) n))
)

;; ---------------------------------------------------------
;; Helper 3I: Container Block Pick-List Dialog
;;   title = dialog title, e.g. "Master Takeoff - Container Blocks"
;;   The DCL is written to a temp file, loaded, then deleted.
;;   Returns the picked names, 'PICK if "Pick on Screen" was
;;   pressed, or nil if cancelled or nothing was picked.
;; ---------------------------------------------------------
(defun tc:pickContainers (names title / dclFile f dcl res sel allStr i)
  (setq dclFile (vl-filename-mktemp "tcpick" nil ".dcl")
        f       (open dclFile "w"))
  (foreach ln
    (list
      "TCPick : dialog {"
      (strcat "  label = \"" title "\";")
      "  : list_box { key = \"blocks\"; multiple_select = true; width = 30; height = 15; }"
      "  : row {"
      "    : button { key = \"all\"; label = \"Select All\"; }"
      "    : button { key = \"pick\"; label = \"Pick on Screen\"; }"
      "  }"
      "  ok_cancel;"
      "}")
    (write-line ln f)
  )
  (close f)
  ;; Build "0 1 2 ..." so Select All can highlight every row
  (setq allStr "" i 0)
  (repeat (length names)
    (setq allStr (strcat allStr (itoa i) " ") i (1+ i))
  )
  (setq allStr (vl-string-right-trim " " allStr))
  (setq dcl (load_dialog dclFile))
  (if (and (> dcl 0) (new_dialog "TCPick" dcl))
    (progn
      (start_list "blocks")
      (foreach n names (add_list n))
      (end_list)
      (action_tile "all" "(set_tile \"blocks\" allStr)")
      (action_tile "pick" "(done_dialog 2)")
      (action_tile "accept" "(setq sel (get_tile \"blocks\")) (done_dialog 1)")
      (action_tile "cancel" "(done_dialog 0)")
      (setq res (start_dialog))
    )
    (princ "\nCould not load the container block dialog.")
  )
  (if (> dcl 0) (unload_dialog dcl))
  (vl-file-delete dclFile)
  (cond
    ((= res 2) 'PICK)
    ((and (= res 1) sel (/= sel "")) (mapcar '(lambda (x) (nth x names)) (read (strcat "(" sel ")"))))
  )
)

;; ---------------------------------------------------------
;; Helper 3J: Stretch Length of a Dynamic Block in Feet
;;   Drawing units are inches, so the value is divided by 12.
;;   Only Distance properties count (UnitsType 2). A property
;;   named *LEN* or *DIST* wins, otherwise the first Distance
;;   property above 0 is used. Returns 0.0 if there is none.
;; ---------------------------------------------------------
(defun tc:getDynLength (blkObj / val anyVal namedVal)
  (if (= (vla-get-IsDynamicBlock blkObj) :vlax-true)
    (foreach prop (vlax-invoke blkObj 'GetDynamicBlockProperties)
      (setq val (vlax-get prop 'Value))
      (if (and (= (vla-get-UnitsType prop) 2) (numberp val) (> val 0.0))
        (progn
          (if (null anyVal) (setq anyVal val))
          (if (and (null namedVal) (wcmatch (strcase (vla-get-PropertyName prop)) "*LEN*,*DIST*"))
            (setq namedVal val)
          )
        )
      )
    )
  )
  (/ (cond (namedVal) (anyVal) (0.0)) 12.0)
)

(princ "\nTakeoffCommon.lsp loaded.")
(princ)