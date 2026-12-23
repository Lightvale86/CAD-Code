;; PwrCommon.lsp: power settings and shared functions used by PwrGrid and PwrConnect.
;; Sections are grouped by the commands that call them.

(vl-load-com)
(setq *PW:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the power commands, grouped by who reads them. Sizes in inches.
;; ----------------------------------------------------------------------------
;; PwrGrid and PwrConnect
(setq *PW:PREFIX* "P") ; Every block name is "<PREFIX> - <WORD>" (PW:BlockName)
;; Device type -> block word (ALL CAPS). Hubs are found by DEVICE MODEL (PW:HubBlock).
(setq *PW:BLOCKS*
  '(
    ("SURGE" . "SURGE")
    ("LOAD"  . "LOAD")
   )
)
(setq *PW:INFO-APP* "PWRGRID") ; Xdata app on placed blocks: (type place), read by PwrConnect
;; Signal word (from the output's port tag) -> template layer. Missing layers use the current layer.
(setq *PW:SIGNAL-LAYERS*
  '(
    ("POWER" . "USB")
   )
)
;; Line distances. PwrGrid also uses them to leave room for the lines
(setq *PW:TURN-1* 24.0)    ; Hub outlet to the first turn
(setq *PW:TURN-STEP* 3.0)  ; Gap between turns
(setq *PW:TURN-CLEAR* 12.0) ; Extra space between a UPS's turns and its PDUs' turns
(setq *PW:SURGE-OUT* 30.0) ; SURGE outlet to its turn
(setq *PW:LANE-1* 6.0)     ; Hub's bottom edge to the first line running back left
(setq *PW:LANE-STEP* 6.0)  ; Gap between the lines running back left
(setq *PW:LEFT-1* 6.0)     ; Hubs' left edge to the first line running down
(setq *PW:LEFT-STEP* 3.0)  ; Gap between the lines running down the left

;; PwrGrid only
(setq *PW:HEADER-ROW* 2) ; Row 1 holds table titles; headers on row 2, data from row 3
(setq *PW:NEED-COLS* '("TYPE" "DEVICE MODEL" "DEVICE NAME" "POWER UPLINK" "POWER PORT")) ; warned when missing
(setq *PW:CLOSET-NAME* "EQUIPMENT CLOSET") ; Frame title

;; PwrConnect only
(setq *PW:PILL-WORD* "TAG")        ; Pill block word (P - TAG)
(setq *PW:XDATA-APP* "PWRCONNECT") ; Xdata app that tags PWRCONNECT lines, pills and arrows

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL POWER COMMANDS
;; Layer fallback, block names and handles. Called by PwrGrid, PwrConnect
;; and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun PW:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals.
(defun PW:EffName (ename)
  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))

;; Handle string of an ename.
(defun PW:Handle (ename)
  (cdr (assoc 5 (entget ename))))

;; Ename for a saved handle, or nil when the handle is nil or the entity is deleted.
(defun PW:LiveEnt (handle / e)
  (if (and handle (setq e (handent handle)) (entget e)) e))

;; Full block name for a word: "LOAD" -> "P - LOAD".
(defun PW:BlockName (word)
  (strcat (strcase *PW:PREFIX*) " - " (strcase word)))

;; Block in the drawing named "P - <WORD> (<MODEL>)" for model, or nil.
;; Plain string compares, since # . * ? are wildcards in wcmatch.
(defun PW:HubBlock (model / pre end blk name hit)
  (if (and model (/= (setq model (strcase (vl-string-trim " \t" model))) ""))
    (progn
      (setq pre (strcat (strcase *PW:PREFIX*) " - ")
            end (strcat "(" model ")"))
      ;; tblnext rewinds on the first pass only (blk is still nil)
      (while (and (not hit) (setq blk (tblnext "BLOCK" (not blk))))
        (setq name (strcase (cdr (assoc 2 blk))))
        (if (and (> (strlen name) (+ (strlen pre) (strlen end)))
                 (= (substr name 1 (strlen pre)) pre)
                 (= (substr name (1+ (- (strlen name) (strlen end)))) end))
          (setq hit (cdr (assoc 2 blk)))))))
  hit)

;; ----------------------------------------------------------------------------
;; 2A. COMMAND START AND END
;; Shared error handler and undo mark. The calling command must declare
;; olderr and markStarted as locals; these helpers set and read them.
;; ----------------------------------------------------------------------------
;; Saves *error*, installs PW:CmdError and starts an undo mark.
(defun PW:StartCmd (cmdName)
  (setq olderr   *error*
        *PW:CMD* cmdName
        *error*  PW:CmdError)
  (vla-StartUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
  (setq markStarted T))

;; Ends the open undo mark, restores *error*, and prints the error unless cancelled.
(defun PW:CmdError (msg)
  (if markStarted
    (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object))))
  (setq markStarted nil
        *error*     olderr)
  (if (not (member msg '("Function cancelled" "quit / exit abort")))
    (princ (strcat "\n" *PW:CMD* " Error: " msg)))
  (princ))

;; Ends the undo mark and restores *error*. Does nothing if PW:StartCmd never ran.
(defun PW:EndCmd ()
  (if markStarted
    (progn
      (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
      (setq markStarted nil
            *error*     olderr))))

;; ----------------------------------------------------------------------------
;; 3. SHARED BY PWRGRID AND PWRCONNECT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. PORT READING
;; PW:ParseTag splits a port tag P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n.
;; PW:BuildBlockCache returns an inserted block's ports as (side num signal pt tag), pt in WCS.
;; ----------------------------------------------------------------------------
;; ("OUT" 3 "POWER") for "P_POWER_OUT_3", or nil when tag is not a numbered port.
;; Underscores in the signal become spaces (P_RS232_NULL_OUT_1 -> "RS232 NULL").
(defun PW:ParseTag (tag / p num rest side)
  (setq tag (strcase tag)
        p   (vl-string-position (ascii "_") tag nil T)) ; last underscore
  (if p
    (setq num  (substr tag (+ p 2))
          rest (substr tag 1 p)
          side (cond ((wcmatch rest "P_?*_IN") "IN")
                     ((wcmatch rest "P_?*_OUT") "OUT"))))
  (if (and side
           (/= num "")
           (= (vl-string-trim "0123456789" num) "")
           (> (atoi num) 0))
    (list side
          (atoi num)
          (vl-string-translate "_" " " (substr rest 3 (- (strlen rest) 3 (strlen side)))))))

;; Ports of one INSERT: ("OUT" 3 "POWER" pt "P_POWER_OUT_3") per port tag, in attribute order.
(defun PW:BuildBlockCache (ename / obj att tag port ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (if (setq port (PW:ParseTag tag))
        (setq ad (entget (vlax-vla-object->ename att))
              ;; Left/baseline uses the insertion point; other justifications use the alignment point
              pt (cdr (assoc (if (and (member (cdr (assoc 72 ad)) '(nil 0))
                                      (member (cdr (assoc 74 ad)) '(nil 0))) 10 11) ad))
              ports (cons (append port (list (trans pt (cdr (assoc 210 ad)) 0) tag))
                          ports)))))
  (reverse ports))

;; ----------------------------------------------------------------------------
;; 3B. POLYLINE
;; Draws a lightweight polyline through WCS points on layerName, color ByLayer.
;; ----------------------------------------------------------------------------
(defun PW:CreateLWPolyline (space pts layerName / flatPts sa pline)
  (if pts
    (progn
      ;; Flatten 3D WCS points into the 2D X/Y safearray AddLightWeightPolyline needs
      (setq flatPts (apply 'append (mapcar '(lambda (p) (list (car p) (cadr p))) pts)))
      (setq sa (vlax-make-safearray vlax-vbDouble (cons 0 (1- (length flatPts)))))
      (vlax-safearray-fill sa flatPts)
      (setq pline (vla-AddLightWeightPolyline space sa))
      (vla-put-Layer pline layerName)
      (vla-put-Color pline acByLayer)
      pline)))

;; ----------------------------------------------------------------------------
;; 3C. XDATA HELPERS
;; Write, read and delete-by-tag for any xdata app name. Strings only (1000).
;; Locals start with xd so they never hide a variable the caller's testFn uses.
;; ----------------------------------------------------------------------------
;; Replaces app's xdata on ename with strings. An empty list clears it.
(defun PW:PutXdata (ename app strings)
  (regapp app) ; returns nil if already registered, which is fine
  (entmod
    (append (entget ename)
            (list (list -3 (cons app (mapcar '(lambda (s) (cons 1000 s)) strings)))))))

;; Returns app's 1000 strings on ename in order, or nil when untagged.
(defun PW:GetXdataStrings (ename app)
  (mapcar 'cdr
          (vl-remove-if-not '(lambda (g) (= (car g) 1000))
                            (cdr (assoc app (cdr (assoc -3 (entget ename (list app)))))))))

;; Deletes every polyline or block tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun PW:DeleteTagged (xdApp xdTest / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE,INSERT") (list -3 (list xdApp)))))
    (progn
      (setq xdI 0)
      (repeat (sslength xdSS)
        (setq xdE (ssname xdSS xdI))
        (if (and (apply xdTest (list (PW:GetXdataStrings xdE xdApp)))
                 (not (vl-catch-all-error-p
                        (vl-catch-all-apply 'vla-Delete
                          (list (vlax-ename->vla-object xdE))))))
          (setq xdN (1+ xdN)))
        (setq xdI (1+ xdI)))))
  xdN)

;; ----------------------------------------------------------------------------
;; 3D. BLOCK BOX
;; Box of one INSERT as ((minX minY) (maxX maxY)) in WCS, or nil.
;; GetBoundingBox only; blocks are never exploded (few or no dynamic blocks).
;; ----------------------------------------------------------------------------
(defun PW:BlockBox (ename / mn mx)
  (if (not (vl-catch-all-error-p
             (vl-catch-all-apply 'vla-GetBoundingBox
               (list (vlax-ename->vla-object ename) 'mn 'mx))))
    (progn
      (setq mn (vlax-safearray->list mn)
            mx (vlax-safearray->list mx))
      (list (list (car mn) (cadr mn)) (list (car mx) (cadr mx))))))

;; ----------------------------------------------------------------------------
;; 4. ROUTING
;; The six power routing rules, read from the 1100 Uptown drawings.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. RUN KINDS AND ORDER
;; A run is (fromKey toKey outPt inPt outBox inBox fromType toPlace); keys are block
;; handles, boxes come from PW:BlockBox (nil allowed).
;; ----------------------------------------------------------------------------
;; "BACK" (down the left side), "LEVEL", "DOWN" or "UP". toPlace "BOTTOM" is a load
;; under the hubs, reached down the left side like a hub.
(defun PW:RunKind (run / o i)
  (setq o (nth 2 run)
        i (nth 3 run))
  (cond
    ((or (= (nth 7 run) "BOTTOM") (< (car i) (car o))) "BACK")
    ((equal (cadr o) (cadr i) 0.01) "LEVEL")
    ((< (cadr i) (cadr o)) "DOWN")
    (T "UP")))

;; Number of runs whose point n (2 = outlet, 3 = input) is above y (side T) or below it (nil).
(defun PW:CountPast (runs n y side)
  (length (vl-remove-if-not
            '(lambda (r) (if side (> (cadr (nth n r)) (+ y 1e-6)) (< (cadr (nth n r)) (- y 1e-6))))
            runs)))

;; ----------------------------------------------------------------------------
;; 4B. ROUTE SHAPES
;; Turns step out from the hub: runs going up from the top outlet down, runs going down
;; or back from the bottom outlet up, so the runs of one block don't cross. A PDU's turns
;; start past those of the UPS above it, since its top loads can sit higher than the UPS's lines.
;; ----------------------------------------------------------------------------
;; Point list per run, in the same order as runs (nil when both ends are the same point).
(defun PW:RouteRuns (runs)
  (mapcar '(lambda (r)
             (PW:RouteOne r (vl-remove-if-not '(lambda (s) (= (car s) (car r))) runs) (PW:FeederBacks r runs)))
          runs))

;; Turns run's block has to clear: the BACK runs from the hub that feeds it. On a SURGE it is
;; the SURGE's own line, only when the block has no BACK runs (those stay below that line).
(defun PW:FeederBacks (run runs / f)
  (setq f (vl-some '(lambda (r) (if (= (cadr r) (car run)) r)) runs))
  (if (and f (or (/= (nth 6 f) "SURGE") (= (PW:BackRuns (car run) runs) 0)))
    (PW:BackRuns (car f) runs)
    0))

;; Number of BACK runs from the block with handle key.
(defun PW:BackRuns (key runs)
  (length (vl-remove-if-not '(lambda (r) (and (= (car r) key) (= (PW:RunKind r) "BACK"))) runs)))

;; Route for one run; sibs are the runs from the same block, this one included, and
;; past is the number of turns to clear first.
(defun PW:RouteOne (run sibs past / o i z kind n x)
  (setq o    (nth 2 run)
        i    (nth 3 run)
        z    (caddr o)
        kind (PW:RunKind run)
        n    (if (= kind "UP")
               (PW:CountPast (vl-remove-if-not '(lambda (r) (= (PW:RunKind r) "UP")) sibs) 2 (cadr o) T)
               (PW:CountPast (vl-remove-if-not '(lambda (r) (member (PW:RunKind r) '("DOWN" "BACK"))) sibs)
                             2 (cadr o) nil))
        x    (+ (car o) (if (= (nth 6 run) "SURGE") *PW:SURGE-OUT* *PW:TURN-1*) (* (+ past n) *PW:TURN-STEP*)
                (if (> past 0) *PW:TURN-CLEAR* 0.0)))
  (cond
    ((equal o i 1e-6) nil)
    ((= kind "LEVEL") (list o i))
    ((= kind "BACK") (PW:BackRoute run (vl-remove-if-not '(lambda (r) (= (PW:RunKind r) "BACK")) sibs) x))
    (T (list o (list x (cadr o) z) (list x (cadr i) z) i))))

;; Out to x, down, back left, down the left side, right into the input. backs are the block's
;; BACK runs. The lowest outlet takes the highest lane; the lowest input goes farthest left.
(defun PW:BackRoute (run backs x / o i z bot top left lane)
  (setq o    (nth 2 run)
        i    (nth 3 run)
        z    (caddr o)
        bot  (if (nth 4 run) (cadar (nth 4 run)) (cadr o))
        top  (if (nth 5 run) (cadadr (nth 5 run)) (cadr i))
        ;; Left edge of the feeding block and the hubs it feeds
        left (apply 'min (cons (if (nth 4 run) (caar (nth 4 run)) (car o))
                               (mapcar '(lambda (r) (car (nth 3 r))) backs)))
        left (- left *PW:LEFT-1* (* *PW:LEFT-STEP* (PW:CountPast backs 3 (cadr i) T)))
        lane (if (= (nth 6 run) "SURGE")
               (/ (+ bot top) 2.0) ; Halfway between the SURGE and the block it feeds
               (- bot *PW:LANE-1* (* *PW:LANE-STEP* (PW:CountPast backs 2 (cadr o) nil)))))
  (list o (list x (cadr o) z) (list x lane z) (list left lane z) (list left (cadr i) z) i))

;; ----------------------------------------------------------------------------
;; 5. PWRGRID AND PWRCONNECT INPUT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. LOOKUPS
;; Signal -> layer, TYPE -> full block name, whole numbers.
;; ----------------------------------------------------------------------------
(defun PW:LayerForSignal (sig)
  (PW:LayerOrCurrent (cdr (assoc (strcase (if sig sig "")) *PW:SIGNAL-LAYERS*))))

;; Full block name for a TYPE ("LOAD" -> "P - LOAD"), or nil when not listed.
(defun PW:BlockFor (kind / w)
  (if (setq w (cdr (assoc (strcase (if kind kind "")) *PW:BLOCKS*)))
    (PW:BlockName w)))

;; Whole number above 0 from text, or nil.
(defun PW:PosInt (s / n)
  (if (and s (setq n (distof s 2)) (> n 0) (equal n (fix n) 1e-9)) (fix n)))

;; ----------------------------------------------------------------------------
;; 5B. WORKBOOK READER
;; PW:ReadWorkbook picks an xlsx, lists its sheets, asks which diagram sheet to
;; use and reads it through Excel (one COM call). Returns (sheetName row ...); a
;; row is (rowNum ("HEADER" . "value") ...). Read cells with PW:Col.
;; Headers are on *PW:HEADER-ROW*; data stops at the first blank row.
;; Returns nil on cancel or error. Excel is always closed.
;; ----------------------------------------------------------------------------
;; One cell variant as a trimmed string. Whole numbers lose the ".0".
(defun PW:CellStr (v)
  (setq v (vlax-variant-value v))
  (cond
    ((= (type v) 'STR) (vl-string-trim " \t" v))
    ((and (numberp v) (< (abs v) 2147483647) (equal v (fix v) 1e-9)) (itoa (fix v)))
    ((numberp v) (vl-princ-to-string v))
    (T "")))

;; Rows below the header row, by header (in capitals). Rows above it are ignored, the first
;; blank row ends the data, and missing headers in need are warned.
(defun PW:SheetRows (ws name need / rng v r hdrs rows done)
  (setq rng (vlax-get-property ws 'UsedRange)
        v   (vlax-variant-value (vlax-get-property rng 'Value2))
        r   (vlax-get rng 'Row))
  ;; A single used cell is not an array: no data
  (if (= (type v) 'SAFEARRAY)
    (foreach cells (mapcar '(lambda (row) (mapcar 'PW:CellStr row)) (vlax-safearray->list v))
      (cond
        (done)
        ((< r *PW:HEADER-ROW*))
        ((= r *PW:HEADER-ROW*) (setq hdrs (mapcar 'strcase cells)))
        ((not (vl-remove "" cells)) (setq done T))
        (T (setq rows (cons (cons r (mapcar 'cons hdrs cells)) rows))))
      (setq r (1+ r))))
  (foreach h need
    (if (not (member h hdrs))
      (princ (strcat "\nWarning: sheet " name " has no " h " column."))))
  (vlax-release-object rng)
  (reverse rows))

;; Sheet names of wb in tab order.
(defun PW:SheetNames (wb / names)
  (vlax-for ws (vlax-get-property wb 'Worksheets)
    (setq names (cons (vlax-get-property ws 'Name) names)))
  (reverse names))

;; Lists the sheets and returns the picked name; one sheet is used without asking. nil on cancel.
(defun PW:PickSheet (names / i n)
  (if (cdr names)
    (progn
      (setq i 0)
      (foreach s names (princ (strcat "\n  " (itoa (setq i (1+ i))) ". " s)))
      ;; Enter returns nil (cancel); initget 6 refuses zero and negatives
      (while (progn
               (initget 6)
               (and (setq n (getint (strcat "\nDiagram sheet number (1-" (itoa i) "): ")))
                    (> n i)))
        (princ "\nNo sheet with that number."))
      (if n (nth (1- n) names)))
    (car names)))

;; Picked sheet as (name row ...), or nil on cancel.
(defun PW:ReadPicked (wb / name ws rows)
  (if (setq name (PW:PickSheet (PW:SheetNames wb)))
    (progn
      (setq ws   (vlax-get-property (vlax-get-property wb 'Worksheets) 'Item name)
            rows (PW:SheetRows ws name *PW:NEED-COLS*))
      (vlax-release-object ws)
      (cons name rows))))

(defun PW:ReadWorkbook (/ path xl wb res)
  (if (setq path (getfiled "Select power workbook" "" "xlsx" 0))
    (if (not (setq xl (vlax-create-object "Excel.Application")))
      (princ "\nCould not start Excel.")
      (progn
        ;; Own Excel instance, so quitting it never closes the user's workbooks
        (vlax-put-property xl 'DisplayAlerts :vlax-false)
        (setq wb (vl-catch-all-apply 'vlax-invoke-method
                   (list (vlax-get-property xl 'Workbooks) 'Open path 0 :vlax-true)))
        (if (vl-catch-all-error-p wb)
          (progn
            (setq wb nil)
            (princ (strcat "\nCould not open " path)))
          (progn
            (setq res (vl-catch-all-apply 'PW:ReadPicked (list wb)))
            (if (vl-catch-all-error-p res)
              (progn
                (princ (strcat "\nError reading the workbook: " (vl-catch-all-error-message res)))
                (setq res nil)))))
        ;; Close without saving, quit and release in reverse order
        (if wb
          (progn
            (vl-catch-all-apply 'vlax-invoke-method (list wb 'Close :vlax-false))
            (vlax-release-object wb)))
        (vl-catch-all-apply 'vlax-invoke-method (list xl 'Quit))
        (vlax-release-object xl)
        (gc))))
  res)

;; Trimmed text under header hdr (ALL CAPS) in row, "" when blank or missing.
(defun PW:Col (row hdr) (cond ((cdr (assoc hdr (cdr row)))) ("")))

;; Last line: set only when the whole file has loaded
(setq *PW:LOADED* T)
