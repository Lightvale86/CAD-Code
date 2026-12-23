;; CtlCommon.lsp: control settings and shared functions used by CtlGrid and CtlConnect.
;; Sections are grouped by the commands that call them.

(vl-load-com)
(setq *CD:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the control commands, grouped by who reads them. Sizes in inches.
;; ----------------------------------------------------------------------------
;; CtlGrid and CtlConnect
(setq *CD:PREFIX* "CTRL") ; Every block name is "<PREFIX> - <WORD>" (CD:BlockName)
;; Device type -> block word (ALL CAPS). Hubs are found by DEVICE MODEL (CD:HubBlock).
(setq *CD:BLOCKS*
  '(
    ("DEVICE" . "DEVICE")
   )
)
;; Signal word (from the output's port tag) -> template layer. Missing layers use the current layer.
(setq *CD:SIGNAL-LAYERS*
  '(
    ("12V" . "12V Trigger")
    ("IR"  . "IR - Speaker")
   )
)
(setq *CD:LABEL-ONLY* '("HDMI")) ; Signal words that are labels here, never control ports
;; Line distances, from the leftmost block edge. CtlGrid also uses them to size the frame
(setq *CD:LANE-1* 16.0)   ; To a signal's first (inner) vertical
(setq *CD:LANE-STEP* 9.0) ; Between neighboring verticals
;; Signals whose first vertical sits farther out. They always stay left of the other signals.
(setq *CD:LANE-FAR*
  '(
    ("12V" . 57.0)
   )
)

;; CtlGrid only
(setq *CD:HEADER-ROW* 2) ; Row 1 holds table titles; headers on row 2, data from row 3
(setq *CD:NEED-COLS* '("TYPE" "DEVICE MODEL" "DEVICE NAME" "CONTROL UPLINK" "CONTROL PORT")) ; warned when missing
(setq *CD:OFE-TEXT* "OFE EQUIPMENT")      ; Model line when DEVICE MODEL is OFE
(setq *CD:CLOSET-NAME* "EQUIPMENT CLOSET") ; Frame title

;; CtlConnect only
(setq *CD:XDATA-APP* "CTLCONNECT") ; Xdata app that tags CTLCONNECT lines and arrows

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL CONTROL COMMANDS
;; Layer fallback, block names and handles. Called by CtlGrid, CtlConnect
;; and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun CD:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals.
(defun CD:EffName (ename)
  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))

;; Handle string of an ename.
(defun CD:Handle (ename)
  (cdr (assoc 5 (entget ename))))

;; Ename for a saved handle, or nil when the handle is nil or the entity is deleted.
(defun CD:LiveEnt (handle / e)
  (if (and handle (setq e (handent handle)) (entget e)) e))

;; Full block name for a word: "DEVICE" -> "CTRL - DEVICE".
(defun CD:BlockName (word)
  (strcat (strcase *CD:PREFIX*) " - " (strcase word)))

;; Block in the drawing named "CTRL - <WORD> (<MODEL>)" for model, or nil.
;; Plain string compares, since # . * ? are wildcards in wcmatch.
(defun CD:HubBlock (model / pre end blk name hit)
  (if (and model (/= (setq model (strcase (vl-string-trim " \t" model))) ""))
    (progn
      (setq pre (strcat (strcase *CD:PREFIX*) " - ")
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
;; Saves *error*, installs CD:CmdError and starts an undo mark.
(defun CD:StartCmd (cmdName)
  (setq olderr   *error*
        *CD:CMD* cmdName
        *error*  CD:CmdError)
  (vla-StartUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
  (setq markStarted T))

;; Ends the open undo mark, restores *error*, and prints the error unless cancelled.
(defun CD:CmdError (msg)
  (if markStarted
    (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object))))
  (setq markStarted nil
        *error*     olderr)
  (if (not (member msg '("Function cancelled" "quit / exit abort")))
    (princ (strcat "\n" *CD:CMD* " Error: " msg)))
  (princ))

;; Ends the undo mark and restores *error*. Does nothing if CD:StartCmd never ran.
(defun CD:EndCmd ()
  (if markStarted
    (progn
      (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
      (setq markStarted nil
            *error*     olderr))))

;; ----------------------------------------------------------------------------
;; 3. SHARED BY CTLGRID AND CTLCONNECT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. PORT READING
;; CD:ParseTag splits a port tag P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n.
;; CD:BuildBlockCache returns an inserted block's ports as (side num signal pt tag), pt in WCS.
;; ----------------------------------------------------------------------------
;; ("OUT" 3 "IR") for "P_IR_OUT_3", or nil when tag is not a numbered control port
;; (*CD:LABEL-ONLY* signals are labels).
;; Underscores in the signal become spaces (P_RS232_NULL_OUT_1 -> "RS232 NULL").
(defun CD:ParseTag (tag / p num rest side sig)
  (setq tag (strcase tag)
        p   (vl-string-position (ascii "_") tag nil T)) ; last underscore
  (if p
    (setq num  (substr tag (+ p 2))
          rest (substr tag 1 p)
          side (cond ((wcmatch rest "P_?*_IN") "IN")
                     ((wcmatch rest "P_?*_OUT") "OUT"))))
  (if side
    (setq sig (vl-string-translate "_" " " (substr rest 3 (- (strlen rest) 3 (strlen side))))))
  (if (and side
           (not (member sig *CD:LABEL-ONLY*))
           (/= num "")
           (= (vl-string-trim "0123456789" num) "")
           (> (atoi num) 0))
    (list side (atoi num) sig)))

;; Ports of one INSERT: ("OUT" 3 "IR" pt "P_IR_OUT_3") per port tag, in attribute order.
(defun CD:BuildBlockCache (ename / obj att tag port ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (if (setq port (CD:ParseTag tag))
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
(defun CD:CreateLWPolyline (space pts layerName / flatPts sa pline)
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
(defun CD:PutXdata (ename app strings)
  (regapp app) ; returns nil if already registered, which is fine
  (entmod
    (append (entget ename)
            (list (list -3 (cons app (mapcar '(lambda (s) (cons 1000 s)) strings)))))))

;; Returns app's 1000 strings on ename in order, or nil when untagged.
(defun CD:GetXdataStrings (ename app)
  (mapcar 'cdr
          (vl-remove-if-not '(lambda (g) (= (car g) 1000))
                            (cdr (assoc app (cdr (assoc -3 (entget ename (list app)))))))))

;; Deletes every polyline or block tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun CD:DeleteTagged (xdApp xdTest / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE,INSERT") (list -3 (list xdApp)))))
    (progn
      (setq xdI 0)
      (repeat (sslength xdSS)
        (setq xdE (ssname xdSS xdI))
        (if (and (apply xdTest (list (CD:GetXdataStrings xdE xdApp)))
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
(defun CD:BlockBox (ename / mn mx)
  (if (not (vl-catch-all-error-p
             (vl-catch-all-apply 'vla-GetBoundingBox
               (list (vlax-ename->vla-object ename) 'mn 'mx))))
    (progn
      (setq mn (vlax-safearray->list mn)
            mx (vlax-safearray->list mx))
      (list (list (car mn) (cadr mn)) (list (car mx) (cadr mx))))))

;; ----------------------------------------------------------------------------
;; 4. ROUTING
;; Routes for CtlConnect, as the 1100 Uptown drawing. Every control port is on its block's left
;; edge, so a line runs left out of the output, along a vertical lane, and right into the input.
;; A run is (fromKey toKey outNum signal outPt inPt). No block avoidance.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. LANE ORDER
;; Runs of one signal, inner lane first: the hub with the shortest reach first, and a hub's
;; highest output first, so output 1 ends up farthest left.
;; ----------------------------------------------------------------------------
;; (lowY highY) of a run's vertical.
(defun CD:RunSpan (run / a b)
  (setq a (cadr (nth 4 run))
        b (cadr (nth 5 run)))
  (list (min a b) (max a b)))

;; Each run is sorted as (hubReach fromKey outNum run).
(defun CD:LaneOrder (runs)
  (mapcar 'cadddr
    (vl-sort
      (mapcar '(lambda (r / ys)
                 (setq ys (apply 'append
                                 (mapcar '(lambda (q) (if (= (car q) (car r)) (CD:RunSpan q))) runs)))
                 (list (- (apply 'max ys) (apply 'min ys)) (car r) (caddr r) r))
              runs)
      '(lambda (a b)
         (cond
           ((not (equal (car a) (car b) 1e-6)) (< (car a) (car b)))
           ((/= (cadr a) (cadr b)) (< (cadr a) (cadr b)))
           (T (> (caddr a) (caddr b))))))))

;; ----------------------------------------------------------------------------
;; 4B. LANES AND ROUTES
;; A run takes the first lane outside every run already placed beside it; runs that don't
;; reach the same height share a lane. *CD:LANE-FAR* signals start outside all the others.
;; ----------------------------------------------------------------------------
;; Distance from the blocks to a signal's first lane.
(defun CD:LaneStart (sig) (cond ((cdr (assoc sig *CD:LANE-FAR*))) (*CD:LANE-1*)))

;; Out, along the vertical at x, in. nil when both ports are the same point.
(defun CD:RoutePts (o i x)
  (cond
    ((equal o i 1e-6) nil)
    ((equal (cadr o) (cadr i) 1e-6) (list o i))
    (T (list o (list x (cadr o) 0.0) (list x (cadr i) 0.0) i))))

;; Point list per run, in the same order as runs. boxes are the diagram's block boxes.
(defun CD:RouteRuns (runs boxes / base sigs far start done s n d routes)
  (if runs
    (progn
      ;; Lanes are measured from the leftmost block edge or port
      (setq base (apply 'min (append (mapcar 'caar boxes)
                                     (mapcar '(lambda (r) (car (nth 4 r))) runs)
                                     (mapcar '(lambda (r) (car (nth 5 r))) runs))))
      ;; Normal signals share one set of lanes; each far signal gets its own, nearest first
      (setq sigs (cons nil
                       (vl-sort (vl-remove-if-not
                                  '(lambda (f) (vl-some '(lambda (r) (= (cadddr r) f)) runs))
                                  (mapcar 'car *CD:LANE-FAR*))
                                '(lambda (a b) (< (CD:LaneStart a) (CD:LaneStart b))))))
      (foreach sig sigs
        (setq start (if far
                      (max (CD:LaneStart sig) (+ far *CD:LANE-STEP*))
                      (CD:LaneStart sig))
              done  nil)
        (foreach r (CD:LaneOrder
                     (vl-remove-if-not
                       '(lambda (r) (= (car (assoc (cadddr r) *CD:LANE-FAR*)) sig))
                       runs))
          (setq s (CD:RunSpan r)
                n 0)
          (foreach p done ; (low high lane)
            (if (and (< (car s) (+ (cadr p) *CD:LANE-STEP*))
                     (> (cadr s) (- (car p) *CD:LANE-STEP*)))
              (setq n (max n (1+ (caddr p))))))
          (setq d      (+ start (* n *CD:LANE-STEP*))
                far    (if far (max far d) d)
                done   (cons (append s (list n)) done)
                routes (cons (list r (CD:RoutePts (nth 4 r) (nth 5 r) (- base d))) routes))))
      (mapcar '(lambda (r) (cadr (assoc r routes))) runs))))

;; ----------------------------------------------------------------------------
;; 5. CTLGRID AND CTLCONNECT INPUT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. LOOKUPS
;; Signal -> layer, TYPE -> full block name, whole numbers.
;; ----------------------------------------------------------------------------
(defun CD:LayerForSignal (sig)
  (CD:LayerOrCurrent (cdr (assoc (strcase (if sig sig "")) *CD:SIGNAL-LAYERS*))))

;; Full block name for a TYPE ("DEVICE" -> "CTRL - DEVICE"), or nil when not listed.
(defun CD:BlockFor (kind / w)
  (if (setq w (cdr (assoc (strcase (if kind kind "")) *CD:BLOCKS*)))
    (CD:BlockName w)))

;; Whole number above 0 from text, or nil.
(defun CD:PosInt (s / n)
  (if (and s (setq n (distof s 2)) (> n 0) (equal n (fix n) 1e-9)) (fix n)))

;; ----------------------------------------------------------------------------
;; 5B. WORKBOOK READER
;; CD:ReadWorkbook picks an xlsx, lists its sheets, asks which diagram sheet to
;; use and reads it through Excel (one COM call). Returns (sheetName row ...); a
;; row is (rowNum ("HEADER" . "value") ...). Read cells with CD:Col.
;; Headers are on *CD:HEADER-ROW*; data stops at the first blank row.
;; Returns nil on cancel or error. Excel is always closed.
;; ----------------------------------------------------------------------------
;; One cell variant as a trimmed string. Whole numbers lose the ".0".
(defun CD:CellStr (v)
  (setq v (vlax-variant-value v))
  (cond
    ((= (type v) 'STR) (vl-string-trim " \t" v))
    ((and (numberp v) (< (abs v) 2147483647) (equal v (fix v) 1e-9)) (itoa (fix v)))
    ((numberp v) (vl-princ-to-string v))
    (T "")))

;; Rows below the header row, by header (in capitals). Rows above it are ignored, the first
;; blank row ends the data, and missing headers in need are warned.
(defun CD:SheetRows (ws name need / rng v r hdrs rows done)
  (setq rng (vlax-get-property ws 'UsedRange)
        v   (vlax-variant-value (vlax-get-property rng 'Value2))
        r   (vlax-get rng 'Row))
  ;; A single used cell is not an array: no data
  (if (= (type v) 'SAFEARRAY)
    (foreach cells (mapcar '(lambda (row) (mapcar 'CD:CellStr row)) (vlax-safearray->list v))
      (cond
        (done)
        ((< r *CD:HEADER-ROW*))
        ((= r *CD:HEADER-ROW*) (setq hdrs (mapcar 'strcase cells)))
        ((not (vl-remove "" cells)) (setq done T))
        (T (setq rows (cons (cons r (mapcar 'cons hdrs cells)) rows))))
      (setq r (1+ r))))
  (foreach h need
    (if (not (member h hdrs))
      (princ (strcat "\nWarning: sheet " name " has no " h " column."))))
  (vlax-release-object rng)
  (reverse rows))

;; Sheet names of wb in tab order.
(defun CD:SheetNames (wb / names)
  (vlax-for ws (vlax-get-property wb 'Worksheets)
    (setq names (cons (vlax-get-property ws 'Name) names)))
  (reverse names))

;; Lists the sheets and returns the picked name; one sheet is used without asking. nil on cancel.
(defun CD:PickSheet (names / i n)
  (if (cdr names)
    (progn
      (setq i 0)
      (foreach s names (princ (strcat "\n  " (itoa (setq i (1+ i))) ". " s)))
      ;; Enter returns nil (cancel); initget 6 refuses zero and negatives
      (while (progn
               (initget 6)
               (and (setq n (getint (strcat "\nControl sheet number (1-" (itoa i) "): ")))
                    (> n i)))
        (princ "\nNo sheet with that number."))
      (if n (nth (1- n) names)))
    (car names)))

;; Picked sheet as (name row ...), or nil on cancel.
(defun CD:ReadPicked (wb / name ws rows)
  (if (setq name (CD:PickSheet (CD:SheetNames wb)))
    (progn
      (setq ws   (vlax-get-property (vlax-get-property wb 'Worksheets) 'Item name)
            rows (CD:SheetRows ws name *CD:NEED-COLS*))
      (vlax-release-object ws)
      (cons name rows))))

(defun CD:ReadWorkbook (/ path xl wb res)
  (if (setq path (getfiled "Select control workbook" "" "xlsx" 0))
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
            (setq res (vl-catch-all-apply 'CD:ReadPicked (list wb)))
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
(defun CD:Col (row hdr) (cond ((cdr (assoc hdr (cdr row)))) ("")))

;; Last line: set only when the whole file has loaded
(setq *CD:LOADED* T)
