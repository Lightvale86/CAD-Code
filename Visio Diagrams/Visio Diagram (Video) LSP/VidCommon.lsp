;; VidCommon.lsp: video settings and shared functions used by VidGrid and VidConnect.
;; Sections are grouped by the commands that call them.

(vl-load-com)
(setq *VD:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the video commands, grouped by who reads them.
;; ----------------------------------------------------------------------------
;; VidGrid and VidConnect
(setq *VD:PREFIX* "VID") ; Every block name is "<PREFIX> - <WORD>" (VD:BlockName)
;; Device type -> block word (ALL CAPS). Hubs are found by DEVICE MODEL (VD:HubBlock).
(setq *VD:BLOCKS*
  '(
    ("SOURCE"  . "SOURCE")
    ("BALUN"   . "BALUN")
    ("DISPLAY" . "DISPLAY")
   )
)
(setq *VD:PILL-WORD* "TAG")    ; Pill block word (VID - TAG) at each end of a run
(setq *VD:INFO-APP* "VIDGRID") ; Xdata app on placed blocks: (type location), read by VidConnect
;; Signal word (from the output's port tag) -> template layer. Missing layers use the current layer.
(setq *VD:SIGNAL-LAYERS*
  '(
    ("HDMI"       . "HDMI")
    ("HDBT"       . "Network") ; HDBT runs over Cat 6
    ("CAT6"       . "Network")
    ("ANALOG"     . "Analog Audio")
    ("IR"         . "IR - Speaker")
    ("RS232"      . "RS 232 Straight")
    ("RS232 NULL" . "RS 232 Null")
   )
)

;; VidGrid only
(setq *VD:HEADER-ROW* 2) ; Row 1 holds table titles; headers on row 2, data from row 3
(setq *VD:NEED-COLS* '("TYPE" "DEVICE NAME" "VIDEO UPLINK" "VIDEO PORT")) ; warned when missing
(setq *VD:BALUN-MODEL* "AV PRO AC-EX70-444-RNE") ; Balun model when RECEIVER MODEL is blank
(setq *VD:OFE-TEXT* "OFE EQUIPMENT")             ; Model line when DEVICE MODEL is OFE
(setq *VD:HEADEND-NAME* "EQUIPMENT CLOSET")      ; Location of every source and hub

;; VidConnect only
(setq *VD:XDATA-APP* "VIDCONNECT") ; Xdata app that tags VIDCONNECT lines and pills
(setq *VD:STUB-LEN* 24.0) ; Room for a pill: forward runs turn this far before the input, back runs out and in
(setq *VD:TURN-STEP* 6.0) ; Gap between the verticals of runs in one group (4B)

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL VIDEO COMMANDS
;; Layer fallback, block names and handles. Called by VidGrid, VidConnect
;; and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun VD:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals.
(defun VD:EffName (ename)
  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))

;; T when the block's effective name is in names (an ALL CAPS list), else nil.
(defun VD:IsBlockNamed (ename names)
  (if (member (VD:EffName ename) names) T))

;; Handle string of an ename.
(defun VD:Handle (ename)
  (cdr (assoc 5 (entget ename))))

;; Ename for a saved handle, or nil when the handle is nil or the entity is deleted.
(defun VD:LiveEnt (handle / e)
  (if (and handle (setq e (handent handle)) (entget e)) e))

;; Full block name for a word: "SOURCE" -> "VID - SOURCE".
(defun VD:BlockName (word)
  (strcat (strcase *VD:PREFIX*) " - " (strcase word)))

;; Block in the drawing named "VID - <WORD> (<MODEL>)" for model, or nil.
;; Plain string compares, since # . * ? are wildcards in wcmatch.
(defun VD:HubBlock (model / pre end blk name hit)
  (if (and model (/= (setq model (strcase (vl-string-trim " \t" model))) ""))
    (progn
      (setq pre (strcat (strcase *VD:PREFIX*) " - ")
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
;; Saves *error*, installs VD:CmdError and starts an undo mark.
(defun VD:StartCmd (cmdName)
  (setq olderr   *error*
        *VD:CMD* cmdName
        *error*  VD:CmdError)
  (vla-StartUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
  (setq markStarted T))

;; Ends the open undo mark, restores *error*, and prints the error unless cancelled.
(defun VD:CmdError (msg)
  (if markStarted
    (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object))))
  (setq markStarted nil
        *error*     olderr)
  (if (not (member msg '("Function cancelled" "quit / exit abort")))
    (princ (strcat "\n" *VD:CMD* " Error: " msg)))
  (princ))

;; Ends the undo mark and restores *error*. Does nothing if VD:StartCmd never ran.
(defun VD:EndCmd ()
  (if markStarted
    (progn
      (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
      (setq markStarted nil
            *error*     olderr))))

;; ----------------------------------------------------------------------------
;; 3. SHARED BY VIDGRID AND VIDCONNECT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. PORT READING
;; VD:ParseTag splits a port tag P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n.
;; VD:BuildBlockCache returns an inserted block's ports as (side num signal pt tag), pt in WCS.
;; ----------------------------------------------------------------------------
;; ("OUT" 9 "HDMI") for "P_HDMI_OUT_9", or nil when tag is not a numbered port.
;; Underscores in the signal become spaces (P_RS232_NULL_OUT_1 -> "RS232 NULL").
(defun VD:ParseTag (tag / p num rest side)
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

;; Ports of one INSERT: ("OUT" 9 "HDMI" pt "P_HDMI_OUT_9") per port tag, in attribute order.
(defun VD:BuildBlockCache (ename / obj att tag port ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (if (setq port (VD:ParseTag tag))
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
(defun VD:CreateLWPolyline (space pts layerName / flatPts sa pline)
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
(defun VD:PutXdata (ename app strings)
  (regapp app) ; returns nil if already registered, which is fine
  (entmod
    (append (entget ename)
            (list (list -3 (cons app (mapcar '(lambda (s) (cons 1000 s)) strings)))))))

;; Returns app's 1000 strings on ename in order, or nil when untagged.
(defun VD:GetXdataStrings (ename app)
  (mapcar 'cdr
          (vl-remove-if-not '(lambda (g) (= (car g) 1000))
                            (cdr (assoc app (cdr (assoc -3 (entget ename (list app)))))))))

;; Deletes every polyline or block tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun VD:DeleteTagged (xdApp xdTest / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE,INSERT") (list -3 (list xdApp)))))
    (progn
      (setq xdI 0)
      (repeat (sslength xdSS)
        (setq xdE (ssname xdSS xdI))
        (if (and (apply xdTest (list (VD:GetXdataStrings xdE xdApp)))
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
(defun VD:BlockBox (ename / mn mx)
  (if (not (vl-catch-all-error-p
             (vl-catch-all-apply 'vla-GetBoundingBox
               (list (vlax-ename->vla-object ename) 'mn 'mx))))
    (progn
      (setq mn (vlax-safearray->list mn)
            mx (vlax-safearray->list mx))
      (list (list (car mn) (cadr mn)) (list (car mx) (cadr mx))))))

;; ----------------------------------------------------------------------------
;; 4. ROUTING
;; Left-to-right routes for VidConnect, copied from the 1100 Uptown drawing.
;; No block or line avoidance: every route has a fixed shape.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. RUN GROUPS AND KINDS
;; A run is (fromKey toKey outPt inPt outBox inBox); keys are block handles,
;; boxes come from VD:BlockBox (nil allowed). Runs are grouped by the shared
;; block: the from block when it feeds more than one run, otherwise the to block.
;; ----------------------------------------------------------------------------
;; Group key of run: "F"+fromKey when that block feeds several runs, else "T"+toKey.
(defun VD:RunGroup (run runs)
  (if (cdr (vl-remove-if-not '(lambda (r) (= (car r) (car run))) runs))
    (strcat "F" (car run))
    (strcat "T" (cadr run))))

;; "BACK" (target left of the output), "LEVEL", "DOWN" or "UP".
(defun VD:RunKind (run / o i)
  (setq o (nth 2 run)
        i (nth 3 run))
  (cond
    ((< (car i) (car o)) "BACK")
    ((equal (cadr o) (cadr i) 1e-6) "LEVEL")
    ((< (cadr i) (cadr o)) "DOWN")
    (T "UP")))

;; ----------------------------------------------------------------------------
;; 4B. ROUTE SHAPES
;; Forward: out, vertical, in. The vertical sits at the group's leftmost input X
;; minus *VD:STUB-LEN*, minus *VD:TURN-STEP* per step. Down and up runs count
;; their own steps from 0: down runs highest start first, up runs lowest start first.
;; Back: out, down, left, down, right (hub to hub).
;; ----------------------------------------------------------------------------
;; Point list per run, in the same order as runs (nil when both ends are the same point).
(defun VD:RouteRuns (runs / keys kinds)
  (setq keys  (mapcar '(lambda (r) (VD:RunGroup r runs)) runs)
        kinds (mapcar 'VD:RunKind runs))
  (mapcar '(lambda (r g k) (VD:RouteOne r g k runs keys kinds)) runs keys kinds))

;; Route for one run; grp and kind are its group key and kind.
(defun VD:RouteOne (run grp kind runs keys kinds / o i z base n x)
  (setq o (nth 2 run)
        i (nth 3 run)
        z (caddr o)
        n 0)
  (cond
    ((equal o i 1e-6) nil)
    ((= kind "LEVEL") (list o i))
    ((= kind "BACK") (VD:BackRoute run))
    (T
     ;; Leftmost forward input X in the group, and runs of this kind that turn closer to the target
     (mapcar '(lambda (r g k)
                (if (= g grp)
                  (progn
                    (if (member k '("DOWN" "UP"))
                      (setq base (if base (min base (car (nth 3 r))) (car (nth 3 r)))))
                    (if (and (= k kind)
                             (if (= kind "DOWN")
                               (> (cadr (nth 2 r)) (+ (cadr o) 1e-6))
                               (< (cadr (nth 2 r)) (- (cadr o) 1e-6))))
                      (setq n (1+ n))))))
             runs keys kinds)
     (setq x (- base *VD:STUB-LEN* (* n *VD:TURN-STEP*)))
     (list o (list x (cadr o) z) (list x (cadr i) z) i))))

;; Out, down, left, down, right for a target left of its output.
;; Lane: halfway between the two blocks, or below both when they overlap in height.
(defun VD:BackRoute (run / o i z ob ib x1 x2 ly)
  (setq o  (nth 2 run)
        i  (nth 3 run)
        z  (caddr o)
        ob (nth 4 run)
        ib (nth 5 run)
        x1 (+ (car o) *VD:STUB-LEN*)
        x2 (- (car i) *VD:STUB-LEN*)
        ly (cond
             ((not (and ob ib)) (/ (+ (cadr o) (cadr i)) 2.0))
             ;; Target block below the output's block
             ((< (cadadr ib) (cadar ob)) (/ (+ (cadadr ib) (cadar ob)) 2.0))
             ;; Target block above the output's block
             ((> (cadar ib) (cadadr ob)) (/ (+ (cadar ib) (cadadr ob)) 2.0))
             (T (- (min (cadar ob) (cadar ib)) *VD:STUB-LEN*))))
  (list o (list x1 (cadr o) z) (list x1 ly z) (list x2 ly z) (list x2 (cadr i) z) i))

;; Lane Y between lo and hi: the middle of the widest gap not crossed by another
;; run's output or input height, so a back run's lane keeps clear of nearby lines.
(defun VD:LaneY (lo hi runs / ys best ly)
  (setq ys   (vl-sort
               (append (list lo hi)
                       (vl-remove-if-not '(lambda (y) (< lo y hi))
                         (apply 'append
                                (mapcar '(lambda (r) (list (cadr (nth 2 r)) (cadr (nth 3 r)))) runs))))
               '<)
        best -1.0)
  (mapcar '(lambda (a b) (if (> (- b a) best) (setq best (- b a) ly (/ (+ a b) 2.0))))
          ys (cdr ys))
  ly)

;; ----------------------------------------------------------------------------
;; 5. VIDGRID AND VIDCONNECT INPUT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. LOOKUPS
;; Signal -> layer, TYPE -> full block name, whole numbers.
;; ----------------------------------------------------------------------------
(defun VD:LayerForSignal (sig)
  (VD:LayerOrCurrent (cdr (assoc (strcase (if sig sig "")) *VD:SIGNAL-LAYERS*))))

;; Full block name for a TYPE ("SOURCE" -> "VID - SOURCE"), or nil when not listed.
(defun VD:BlockFor (kind / w)
  (if (setq w (cdr (assoc (strcase (if kind kind "")) *VD:BLOCKS*)))
    (VD:BlockName w)))

;; Whole number above 0 from text, or nil.
(defun VD:PosInt (s / n)
  (if (and s (setq n (distof s 2)) (> n 0) (equal n (fix n) 1e-9)) (fix n)))

;; ----------------------------------------------------------------------------
;; 5B. WORKBOOK READER
;; VD:ReadWorkbook picks an xlsx, lists its sheets, asks which diagram sheet to
;; use and reads it through Excel (one COM call). Returns (sheetName row ...); a
;; row is (rowNum ("HEADER" . "value") ...). Read cells with VD:Col.
;; Headers are on *VD:HEADER-ROW*; data stops at the first blank row.
;; Returns nil on cancel or error. Excel is always closed.
;; ----------------------------------------------------------------------------
;; One cell variant as a trimmed string. Whole numbers lose the ".0".
(defun VD:CellStr (v)
  (setq v (vlax-variant-value v))
  (cond
    ((= (type v) 'STR) (vl-string-trim " \t" v))
    ((and (numberp v) (< (abs v) 2147483647) (equal v (fix v) 1e-9)) (itoa (fix v)))
    ((numberp v) (vl-princ-to-string v))
    (T "")))

;; Rows below the header row, by header (in capitals). Rows above it are ignored, the first
;; blank row ends the data, and missing headers in need are warned.
(defun VD:SheetRows (ws name need / rng v r hdrs rows done)
  (setq rng (vlax-get-property ws 'UsedRange)
        v   (vlax-variant-value (vlax-get-property rng 'Value2))
        r   (vlax-get rng 'Row))
  ;; A single used cell is not an array: no data
  (if (= (type v) 'SAFEARRAY)
    (foreach cells (mapcar '(lambda (row) (mapcar 'VD:CellStr row)) (vlax-safearray->list v))
      (cond
        (done)
        ((< r *VD:HEADER-ROW*))
        ((= r *VD:HEADER-ROW*) (setq hdrs (mapcar 'strcase cells)))
        ((not (vl-remove "" cells)) (setq done T))
        (T (setq rows (cons (cons r (mapcar 'cons hdrs cells)) rows))))
      (setq r (1+ r))))
  (foreach h need
    (if (not (member h hdrs))
      (princ (strcat "\nWarning: sheet " name " has no " h " column."))))
  (vlax-release-object rng)
  (reverse rows))

;; Sheet names of wb in tab order.
(defun VD:SheetNames (wb / names)
  (vlax-for ws (vlax-get-property wb 'Worksheets)
    (setq names (cons (vlax-get-property ws 'Name) names)))
  (reverse names))

;; Lists the sheets and returns the picked name; one sheet is used without asking. nil on cancel.
(defun VD:PickSheet (names / i n)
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
(defun VD:ReadPicked (wb / name ws rows)
  (if (setq name (VD:PickSheet (VD:SheetNames wb)))
    (progn
      (setq ws   (vlax-get-property (vlax-get-property wb 'Worksheets) 'Item name)
            rows (VD:SheetRows ws name *VD:NEED-COLS*))
      (vlax-release-object ws)
      (cons name rows))))

(defun VD:ReadWorkbook (/ path xl wb res)
  (if (setq path (getfiled "Select video workbook" "" "xlsx" 0))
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
            (setq res (vl-catch-all-apply 'VD:ReadPicked (list wb)))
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
(defun VD:Col (row hdr) (cond ((cdr (assoc hdr (cdr row)))) ("")))

;; Last line: set only when the whole file has loaded
(setq *VD:LOADED* T)
