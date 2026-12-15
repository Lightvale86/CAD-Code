;; Holds video common functions and settings used by VidGrid and VidConnect.
;; Sections are grouped by the commands that call them. Sections 2-4 are copied from NetCommon.

(vl-load-com)
(setq *VD:COMMON-LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the video commands, grouped by who reads them.
;; ----------------------------------------------------------------------------
;; VidGrid and VidConnect
;; Device type -> block effective name (ALL CAPS). Hubs use the block named in HUB MODEL.
(setq *VD:BLOCKS*
  '(
    ("SOURCE"   . "VID SOURCE")
    ("RECEIVER" . "VID RECEIVER")
    ("DISPLAY"  . "VID DISPLAY")
   )
)
(setq *VD:TAG-NAME* "VID TAG")   ; Pill label at the end of a run
(setq *VD:ROOM-NAME* "VID ROOM") ; Room frame
(setq *VD:INFO-APP* "VIDGRID")   ; Xdata app on placed blocks: (type location), read by VidConnect
;; Signal -> template layer (shared by every routine). Layers missing from the drawing use the current layer.
(setq *VD:SIGNAL-LAYERS*
  '(
    ("HDMI"       . "HDMI")
    ("HDBT"       . "Network") ; HDBT runs over Cat 6
    ("NETWORK"    . "Network")
    ("POE"        . "POE")
    ("AUDIO"      . "Analog Audio")
    ("IR"         . "IR - Speaker")
    ("RS232"      . "RS 232 Straight")
    ("RS232 NULL" . "RS 232 Null")
    ("USB"        . "USB")
    ("12V"        . "12V Trigger")
    ("RELAY"      . "Contact Closure - Relay")
   )
)

;; VidGrid only
(setq *VD:HEADER-ROW* 2) ; Row 1 holds group titles; headers on row 2, data from row 3
(setq *VD:NEED-COLS* '("HUB" "PORT")) ; warned when missing
(setq *VD:HEADEND-NAME* "EQUIPMENT CLOSET") ; Location of every source and hub
;; Signal per link type (from block type to block type)
(setq *VD:LINK-SIGNALS*
  '(
    ("SOURCE>HUB"       . "HDMI")
    ("HUB>RECEIVER"     . "HDBT")
    ("RECEIVER>DISPLAY" . "HDMI")
    ("HUB>DISPLAY"      . "HDMI")
    ("HUB>HUB"          . "HDMI")
   )
)
;; Visibility states per device type, smallest first: (stateName maxInputs maxOutputs).
;; nil state = block has one state. Hubs use HUB STATE instead. Names must match the blocks once drawn.
(setq *VD:STATES*
  '(
    ("SOURCE"   ("1" 0 1) ("2" 0 2))
    ("RECEIVER" (nil 1 1))
    ("DISPLAY"  ("1" 1 0) ("2" 2 0) ("4" 4 0))
   )
)

;; VidConnect only (also read by the routing code in section 4)
(setq *VD:STUB-LEN* 24.0)  ; Horizontal departure distance before 90-degree bend (room for a pill)
(setq *VD:LANE-STEP* 6.0)  ; Spacing between stepped lane heights
(setq *VD:LANE-COUNT* 4)   ; Stepped lane heights tried above and below each normal lane
(setq *VD:CLEARANCE* 6.0)  ; Gap kept between a rerouted line and any block it goes around
(setq *VD:LANE-CLR* 3.0)   ; Gap kept between a line and the top or bottom of a block
(setq *VD:XDATA-APP* "VIDCONNECT") ; Xdata application name used to tag VIDCONNECT lines and pills

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL VIDEO COMMANDS
;; Layer fallback, block names, handles and sorting. Called by VidGrid,
;; VidConnect and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun VD:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals (works on dynamic blocks).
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

;; Sorts a list of items by the value at position idx, using pred ('< or '>).
;; Uses vl-sort-i so items with equal values are never dropped.
(defun VD:SortItems (items idx pred / keys)
  (setq keys (mapcar '(lambda (x) (nth idx x)) items))
  (mapcar '(lambda (n) (nth n items)) (vl-sort-i keys pred)))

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
;; 3A. PORT EXTRACTION
;; Reads one block's P_ attributes as ports at their WCS positions.
;; Returns that block's (NAME . WCS point) list, every P_ tag in every
;; visibility state; callers drop ports above the state.
;; ----------------------------------------------------------------------------
(defun VD:BuildBlockCache (ename / obj att tag ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  ;; P_ tags are ports (P_OUT_1 -> "OUT 1")
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (if (wcmatch tag "P_*")
        (setq ad (entget (vlax-vla-object->ename att))
              ;; Left/baseline uses the insertion point; other justifications use the alignment point
              pt (cdr (assoc (if (and (member (cdr (assoc 72 ad)) '(nil 0))
                                      (member (cdr (assoc 74 ad)) '(nil 0))) 10 11) ad))
              ports (cons (cons (vl-string-translate "_" " " (substr tag 3))
                                (trans pt (cdr (assoc 210 ad)) 0))
                          ports)))))
  (reverse ports))

;; ----------------------------------------------------------------------------
;; 3B. ACTIVE-X POLYLINE GENERATOR
;; ----------------------------------------------------------------------------
(defun VD:CreateLWPolyline (space pts layerName / flatPts sa pline)
  (if pts
    (progn
      ;; Flatten 3D WCS points into 2D X/Y safearray required by AddLightWeightPolyline
      (setq flatPts (apply 'append (mapcar '(lambda (p) (list (car p) (cadr p))) pts)))
      (setq sa (vlax-make-safearray vlax-vbDouble (cons 0 (1- (length flatPts)))))
      (vlax-safearray-fill sa flatPts)
      (setq pline (vla-AddLightWeightPolyline space sa))
      (vla-put-Layer pline layerName)
      (vla-put-Color pline acByLayer)
      pline)))

;; ----------------------------------------------------------------------------
;; 3C. ORTHOGONAL ROUTE
;; Calculates horizontal exit stub and 90-degree orthogonal turn coordinates.
;; Used by VD:ComputeClearRoute (4G) only when there are no blocks to route around.
;; ----------------------------------------------------------------------------
(defun VD:ComputeOrthogonalRoute (pt1 pt2 stubLen / stubPt cornerPt)
  (cond
    ;; Same point: nothing to draw
    ((equal pt1 pt2 1e-6) nil)
    ;; Level points: straight two-point line
    ((equal (cadr pt1) (cadr pt2) 1e-6)
     (list pt1 pt2))
    ;; Different heights: horizontal stub, then 90-degree turn
    (T
     (setq stubPt (list (if (> (car pt2) (car pt1))
                          (+ (car pt1) stubLen)
                          (- (car pt1) stubLen))
                        (cadr pt1)
                        (caddr pt1)))
     (setq cornerPt (list (car stubPt) (cadr pt2) (caddr stubPt)))
     (list pt1 stubPt cornerPt pt2))))

;; ----------------------------------------------------------------------------
;; 3D. XDATA HELPERS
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
;; 4. BLOCK-AWARE ROUTING
;; Copied from NetCommon 4A-4G. Used by VidConnect.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. BLOCK OUTLINES
;; Returns the visible-geometry box (VD:VisibleBox) of every model space block whose effective name
;; (ALL CAPS) is in names, as ((minX minY) (maxX maxY)) in WCS.
;; Blocks whose box cannot be read are skipped.
;; ----------------------------------------------------------------------------
(defun VD:BlockBoxes (names / ss i b boxes)
  (if (setq ss (ssget "_X" '((0 . "INSERT") (410 . "Model"))))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (if (and (VD:IsBlockNamed (ssname ss i) names)
                 (setq b (VD:VisibleBox (ssname ss i))))
          (setq boxes (cons b boxes)))
        (setq i (1+ i)))))
  boxes)

;; Box of one INSERT's visible geometry, as ((minX minY) (maxX maxY)) in WCS, or nil.
;; A dynamic block's own box includes parts hidden by its visibility state, so it is measured from
;; a temporary exploded copy (attribute definitions skipped). Other blocks use GetBoundingBox.
(defun VD:VisibleBox (ename / obj parts lo hi mn mx)
  (setq obj (vlax-ename->vla-object ename))
  (if (= :vlax-true (vla-get-IsDynamicBlock obj))
    (setq parts (vl-catch-all-apply 'vlax-invoke (list obj 'Explode))))
  (if (vl-catch-all-error-p parts) (setq parts nil))
  ;; Measure the exploded parts, or the block itself when it was not exploded
  (foreach p (cond ((vl-remove-if '(lambda (o) (= (vla-get-ObjectName o) "AcDbAttributeDefinition")) parts))
                   (T (list obj)))
    (if (not (vl-catch-all-error-p (vl-catch-all-apply 'vla-GetBoundingBox (list p 'mn 'mx))))
      (setq mn (vlax-safearray->list mn)
            mx (vlax-safearray->list mx)
            lo (if lo (list (min (car lo) (car mn)) (min (cadr lo) (cadr mn))) (list (car mn) (cadr mn)))
            hi (if hi (list (max (car hi) (car mx)) (max (cadr hi) (cadr mx))) (list (car mx) (cadr mx))))))
  ;; Remove the temporary copies
  (foreach p parts (vl-catch-all-apply 'vla-Delete (list p)))
  (if lo (list lo hi)))

;; ----------------------------------------------------------------------------
;; 4B. BOX LOOKUP AND HIT TEST
;; VD:BoxAt returns the box that holds pt (the port's own block), or nil.
;; VD:SegHitsBox is T when a horizontal or vertical segment passes through
;; a box or touches its edge. Running along an edge counts as a hit.
;; ----------------------------------------------------------------------------
(defun VD:BoxAt (pt boxes / hit)
  (foreach b boxes
    (if (and (not hit)
             (<= (- (caar b) 0.01) (car pt) (+ (caadr b) 0.01))
             (<= (- (cadar b) 0.01) (cadr pt) (+ (cadadr b) 0.01)))
      (setq hit b)))
  hit)

(defun VD:SegHitsBox (p q b)
  (and (<= (min (car p) (car q))   (+ (caadr b) 1e-6))
       (>= (max (car p) (car q))   (- (caar b) 1e-6))
       (<= (min (cadr p) (cadr q)) (+ (cadadr b) 1e-6))
       (>= (max (cadr p) (cadr q)) (- (cadar b) 1e-6))))

;; T when two horizontal (or two vertical) segments lie on the same line and share a run longer than 0.01.
;; T when two horizontal or vertical segments cross, touch or share a run (0.01 tolerance).
(defun VD:SegsOverlap (p q r s)
  (and (<= (max (min (car p) (car q)) (min (car r) (car s)))
           (+ (min (max (car p) (car q)) (max (car r) (car s))) 0.01))
       (<= (max (min (cadr p) (cadr q)) (min (cadr r) (cadr s)))
           (+ (min (max (cadr p) (cadr q)) (max (cadr r) (cadr s))) 0.01))))

;; T when segment p-q overlaps any leg of route (a point list).
(defun VD:RouteOverlaps (p q route / hit)
  (while (and (not hit) (cdr route))
    (setq hit   (VD:SegsOverlap p q (car route) (cadr route))
          route (cdr route)))
  hit)

;; ----------------------------------------------------------------------------
;; 4C. ROUTE CLEARANCE CHECK
;; T when no leg passes through a box or crosses or touches a route in drawn. The first
;; leg may cross the source block and the last leg the target block, since the ports sit there.
;; ----------------------------------------------------------------------------
(defun VD:RouteClear (pts boxes srcBox dstBox drawn / lastLeg n ok)
  (setq ok      T
        n       0
        lastLeg (- (length pts) 2))
  (while (and ok (<= n lastLeg))
    (foreach b boxes
      (if (and ok
               (not (and (= n 0) (equal b srcBox)))
               (not (and (= n lastLeg) (equal b dstBox)))
               (VD:SegHitsBox (nth n pts) (nth (1+ n) pts) b))
        (setq ok nil)))
    ;; Reject a leg that crosses, touches or runs along an already drawn line
    (foreach d drawn
      (if (and ok (VD:RouteOverlaps (nth n pts) (nth (1+ n) pts) d)) (setq ok nil)))
    (setq n (1+ n)))
  ok)

;; ----------------------------------------------------------------------------
;; 4D. ROUTE POINT CLEANUP
;; Drops repeated points and middle points on a straight run, so the
;; polyline only keeps its real corners.
;; ----------------------------------------------------------------------------
(defun VD:CleanPts (pts / dedup res a b c)
  (foreach p pts
    (if (not (and dedup (equal p (car dedup) 1e-6)))
      (setq dedup (cons p dedup))))
  (setq dedup (reverse dedup)
        res   (list (car dedup)))
  (while (cdr dedup)
    (setq a (car res)
          b (cadr dedup)
          c (caddr dedup))
    (if (not (and c
                  (or (and (equal (car a) (car b) 1e-6)
                           (equal (car b) (car c) 1e-6)
                           (<= (min (cadr a) (cadr c)) (cadr b) (max (cadr a) (cadr c))))
                      (and (equal (cadr a) (cadr b) 1e-6)
                           (equal (cadr b) (cadr c) 1e-6)
                           (<= (min (car a) (car c)) (car b) (max (car a) (car c)))))))
      (setq res (cons b res)))
    (setq dedup (cdr dedup)))
  (reverse res))

;; ----------------------------------------------------------------------------
;; 4E. PORT EXIT SIDE AND STUB
;; VD:PortSide: 1 when the port sits right of its block's center, -1 when
;; left. A centered port, or one with no box, faces toward towardX.
;; VD:StubX: X of the stub end, moved out past the port's own block by clr
;; when the normal stub would stop inside it.
;; ----------------------------------------------------------------------------
(defun VD:PortSide (pt box towardX / cx)
  (if box (setq cx (/ (+ (caar box) (caadr box)) 2.0)))
  (cond
    ((and box (> (car pt) (+ cx 1e-6))) 1)
    ((and box (< (car pt) (- cx 1e-6))) -1)
    ((>= towardX (car pt)) 1)
    (T -1)))

(defun VD:StubX (pt box side stubLen clr / x)
  (setq x (+ (car pt) (* side stubLen)))
  (cond
    ((not box) x)
    ((= side 1) (max x (+ (caadr box) clr)))
    (T (min x (- (caar box) clr)))))

;; ----------------------------------------------------------------------------
;; 4F. VERTICAL LEG PUSH
;; Moves a vertical leg at x (running from ya to yb) past any box it passes
;; through, clr beyond that box's edge in the side direction. Returns the new X.
;; ----------------------------------------------------------------------------
(defun VD:PushX (x ya yb side boxes clr / moved tries)
  (setq moved T
        tries 0)
  (while (and moved (<= tries (length boxes)))
    (setq moved nil)
    (foreach b boxes
      (if (and (not moved)
               (VD:SegHitsBox (list x ya) (list x yb) b))
        (setq x     (if (= side 1) (+ (caadr b) clr) (- (caar b) clr))
              moved T)))
    (setq tries (1+ tries)))
  x)

;; ----------------------------------------------------------------------------
;; 4G. BLOCK-AWARE ROUTE
;; Keeps every leg out of the blocks in boxes and off the lines in drawn (list of earlier routes' point lists). Route: source stub,
;; vertical, horizontal lane, vertical, then into the target. Lanes: target height, source height, *VD:LANE-CLR* above or below each
;; block, then each of those moved up and down by *VD:LANE-STEP* (up to *VD:LANE-COUNT* times), shortest detour first.
;; stubLen is used on the source side only; the target side tries *VD:STUB-LEN*, then *VD:CLEARANCE* off the block. Returns nil when no clear route is found.
;; ----------------------------------------------------------------------------
(defun VD:ComputeClearRoute (pt1 pt2 stubLen boxes drawn / clr z y1 y2 srcBox dstBox sSide dSide
                                  dEdge edges extra k byDetour lanes ly sx exList pts route)
  (setq clr *VD:CLEARANCE*
        z   (caddr pt1)
        y1  (cadr pt1)
        y2  (cadr pt2))
  (cond
    ((equal pt1 pt2 1e-6) nil)
    ((not boxes) (VD:ComputeOrthogonalRoute pt1 pt2 stubLen))
    (T
     (setq srcBox (VD:BoxAt pt1 boxes)
           dstBox (VD:BoxAt pt2 boxes)
           sSide  (VD:PortSide pt1 srcBox (car pt2))
           dSide  (VD:PortSide pt2 dstBox (car pt1))
           ;; Target port on its block's edge: -1 bottom, 1 top, nil for a side port
           dEdge  (cond
                    ((not dstBox) nil)
                    ((equal y2 (cadar dstBox) 0.01) -1)
                    ((equal y2 (cadadr dstBox) 0.01) 1)))
     ;; Level ports facing each other: try a straight line first
     (if (and (not dEdge)
              (equal y1 y2 1e-6)
              (> (* sSide (- (car pt2) (car pt1))) 0)
              (> (* dSide (- (car pt1) (car pt2))) 0)
              (VD:RouteClear (list pt1 pt2) boxes srcBox dstBox drawn))
       (setq route (list pt1 pt2)))
     ;; Lane heights just above and below each block
     (foreach b boxes
       (setq edges (cons (- (cadar b) *VD:LANE-CLR*) (cons (+ (cadadr b) *VD:LANE-CLR*) edges))))
     ;; Stepped copies of every base lane, used when the base heights are taken
     (setq k 1)
     (repeat *VD:LANE-COUNT*
       (foreach l (cons y2 (cons y1 edges))
         (setq extra (cons (+ l (* k *VD:LANE-STEP*)) (cons (- l (* k *VD:LANE-STEP*)) extra))))
       (setq k (1+ k)))
     (setq byDetour (function (lambda (e1 e2)
                                (< (+ (abs (- e1 y1)) (abs (- e1 y2)))
                                   (+ (abs (- e2 y1)) (abs (- e2 y2))))))
           lanes    (append (list y2 y1) (vl-sort edges byDetour) (vl-sort extra byDetour)))
     ;; Top or bottom edge port: keep only lanes on the open side of the port
     (if dEdge
       (setq lanes (vl-remove-if-not
                     '(lambda (l) (> (* dEdge (- l y2)) 1e-6))
                     lanes)))
     (while (and (not route) lanes)
       (setq ly     (car lanes)
             lanes  (cdr lanes)
             sx     (VD:PushX (VD:StubX pt1 srcBox sSide stubLen clr)
                              y1 ly sSide boxes clr)
             exList (if dEdge
                      ;; Top or bottom edge port: last leg goes straight up or down into it
                      (list (car pt2))
                      (mapcar '(lambda (s)
                                 (VD:PushX (VD:StubX pt2 dstBox dSide s clr)
                                           y2 ly dSide boxes clr))
                              (list *VD:STUB-LEN* 0.0))))
       ;; At target height, try one shared vertical leg first (the old route shape)
       (if (and (not dEdge)
                (equal ly y2 1e-6)
                (> (* dSide (- sx (car pt2))) 0))
         (setq exList (cons sx exList)))
       (foreach ex exList
         (if (not route)
           (progn
             (setq pts (VD:CleanPts (list pt1 (list sx y1 z) (list sx ly z)
                                          (list ex ly z) (list ex y2 z) pt2)))
             (if (VD:RouteClear pts boxes srcBox dstBox drawn)
               (setq route pts))))))
     route)))


;; ----------------------------------------------------------------------------
;; 5. VIDGRID AND VIDCONNECT INPUT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. LOOKUPS
;; Signal -> layer, BLOCK value -> block name, whole numbers.
;; ----------------------------------------------------------------------------
(defun VD:LayerForSignal (sig)
  (VD:LayerOrCurrent (cdr (assoc (strcase (if sig sig "")) *VD:SIGNAL-LAYERS*))))

;; Block effective name for a BLOCK column value, or nil when not listed.
(defun VD:BlockFor (kind)
  (cdr (assoc (strcase (if kind kind "")) *VD:BLOCKS*)))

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
(setq *VD:COMMON-LOADED* T)
