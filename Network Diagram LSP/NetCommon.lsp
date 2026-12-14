;; Holds network common functions and constants used by NetGrid and NetConnect.
;; Sections are grouped by the commands that call them.

(vl-load-com)
(setq *NT:COMMON-LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the network commands, grouped by who reads them.
;; ----------------------------------------------------------------------------
;; NetGrid and NetConnect
(setq *NT:SWITCH-NAME* "NETWORK SWITCH") ; Switch block effective name (ALL CAPS)
(setq *NT:DEVICE-NAME* "DEVICE") ; Device block effective name (ALL CAPS)
;; Sheet Type -> layer. Types not listed, or layers missing from the drawing, use the current layer.
(setq *NT:TYPE-LAYERS*
  '(
    ("NET" . "NETWORK")
    ("POE" . "POE")
   )
)

;; NetGrid only
(setq *NT:SHEET-NAME* "Devices") ; Worksheet read by the device list reader
;; Row 1 headers for columns A-G, in order. A mismatch only prints a warning.
(setq *NT:HEADERS* '("SWITCH" "PORT" "LABEL" "MODEL" "ROOM" "TYPE" "SWITCH MODEL"))

;; NetConnect only
(setq *NT:STUB-LEN* 6.0) ; Horizontal departure distance before 90-degree bend
(setq *NT:LANE-STEP* 6.0) ; Spacing between vertical lanes, and between stepped lane heights when a run is taken
(setq *NT:LANE-COUNT* 4) ; Stepped lane heights tried above and below each normal lane (4 x 6" = up to 24" away)
(setq *NT:CLEARANCE* 6.0) ; Gap (inches) kept between a rerouted line and any block it goes around
(setq *NT:LANE-CLR* 3.0) ; Gap (inches) kept between a line and the top or bottom of a block it runs above or below
(setq *NT:XDATA-APP* "NETCONNECT") ; Xdata application name used to tag NETCONNECT lines

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL NETWORK COMMANDS
;; Layer fallback, block names, handles and sorting. Called by NetGrid,
;; NetConnect and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun NT:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals (works on dynamic blocks).
(defun NT:EffName (ename)
  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))

;; T when the block's effective name is in names (an ALL CAPS list), else nil.
(defun NT:IsBlockNamed (ename names)
  (if (member (NT:EffName ename) names) T))

;; Handle string of an ename.
(defun NT:Handle (ename)
  (cdr (assoc 5 (entget ename))))

;; Ename for a saved handle, or nil when the handle is nil or the entity is deleted.
(defun NT:LiveEnt (handle / e)
  (if (and handle (setq e (handent handle)) (entget e)) e))

;; Sorts a list of items by the value at position idx, using pred ('< or '>).
;; Uses vl-sort-i so items with equal values are never dropped.
(defun NT:SortItems (items idx pred / keys)
  (setq keys (mapcar '(lambda (x) (nth idx x)) items))
  (mapcar '(lambda (n) (nth n items)) (vl-sort-i keys pred)))

;; ----------------------------------------------------------------------------
;; 2A. COMMAND START AND END
;; Shared error handler and undo mark. The calling command must declare
;; olderr and markStarted as locals; these helpers set and read them.
;; ----------------------------------------------------------------------------
;; Saves *error*, installs NT:CmdError and starts an undo mark.
(defun NT:StartCmd (cmdName)
  (setq olderr   *error*
        *NT:CMD* cmdName
        *error*  NT:CmdError)
  (vla-StartUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
  (setq markStarted T))

;; Ends the open undo mark, restores *error*, and prints the error unless cancelled.
(defun NT:CmdError (msg)
  (if markStarted
    (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object))))
  (setq markStarted nil
        *error*     olderr)
  (if (not (member msg '("Function cancelled" "quit / exit abort")))
    (princ (strcat "\n" *NT:CMD* " Error: " msg)))
  (princ))

;; Ends the undo mark and restores *error*. Does nothing if NT:StartCmd never ran.
(defun NT:EndCmd ()
  (if markStarted
    (progn
      (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
      (setq markStarted nil
            *error*     olderr))))

;; ----------------------------------------------------------------------------
;; 3. SHARED BY NETGRID AND NETCONNECT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. PORT EXTRACTION
;; Reads one block's P_ attributes as ports at their WCS positions.
;; Returns that block's (NAME . WCS point) list. A SWITCH returns all 48 ports
;; in every visibility state; callers drop ports above the state.
;; ----------------------------------------------------------------------------
(defun NT:BuildBlockCache (ename / obj att tag ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  ;; P_ tags are ports (P_PORT_OUT_1 -> "PORT OUT 1")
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
(defun NT:CreateLWPolyline (space pts layerName / flatPts sa pline)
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
;; Used by NT:ComputeClearRoute (4G) only when there are no blocks to route around.
;; ----------------------------------------------------------------------------
(defun NT:ComputeOrthogonalRoute (pt1 pt2 stubLen / stubPt cornerPt)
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
(defun NT:PutXdata (ename app strings)
  (regapp app) ; returns nil if already registered, which is fine
  (entmod
    (append (entget ename)
            (list (list -3 (cons app (mapcar '(lambda (s) (cons 1000 s)) strings)))))))

;; Returns app's 1000 strings on ename in order, or nil when untagged.
(defun NT:GetXdataStrings (ename app)
  (mapcar 'cdr
          (vl-remove-if-not '(lambda (g) (= (car g) 1000))
                            (cdr (assoc app (cdr (assoc -3 (entget ename (list app)))))))))

;; Deletes every polyline tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun NT:DeleteTagged (xdApp xdTest / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE") (list -3 (list xdApp)))))
    (progn
      (setq xdI 0)
      (repeat (sslength xdSS)
        (setq xdE (ssname xdSS xdI))
        (if (and (apply xdTest (list (NT:GetXdataStrings xdE xdApp)))
                 (not (vl-catch-all-error-p
                        (vl-catch-all-apply 'vla-Delete
                          (list (vlax-ename->vla-object xdE))))))
          (setq xdN (1+ xdN)))
        (setq xdI (1+ xdI)))))
  xdN)

;; ----------------------------------------------------------------------------
;; 4. BLOCK-AWARE ROUTING
;; Copied from AVCommon 5B-5H. Used by NetConnect.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. BLOCK OUTLINES
;; Returns the bounding box of every model space block whose effective name
;; (ALL CAPS) is in names, as ((minX minY) (maxX maxY)) in WCS.
;; Blocks whose box cannot be read are skipped.
;; ----------------------------------------------------------------------------
(defun NT:BlockBoxes (names / ss i obj res minPt maxPt boxes)
  (if (setq ss (ssget "_X" '((0 . "INSERT") (410 . "Model"))))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (if (NT:IsBlockNamed (ssname ss i) names)
          (progn
            (setq obj (vlax-ename->vla-object (ssname ss i)))
            (setq res (vl-catch-all-apply 'vla-GetBoundingBox (list obj 'minPt 'maxPt)))
            (if (not (vl-catch-all-error-p res))
              (setq minPt (vlax-safearray->list minPt)
                    maxPt (vlax-safearray->list maxPt)
                    boxes (cons (list (list (car minPt) (cadr minPt))
                                      (list (car maxPt) (cadr maxPt)))
                                boxes)))))
        (setq i (1+ i)))))
  boxes)

;; Box of one INSERT's visible geometry, as ((minX minY) (maxX maxY)) in WCS, or nil.
;; A dynamic block's own box includes parts hidden by its visibility state, so it is measured from
;; a temporary exploded copy (attribute definitions skipped). Other blocks use GetBoundingBox.
(defun NT:VisibleBox (ename / obj parts lo hi mn mx)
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
;; NT:BoxAt returns the box that holds pt (the port's own block), or nil.
;; NT:SegHitsBox is T when a horizontal or vertical segment passes through
;; a box or touches its edge. Running along an edge counts as a hit.
;; ----------------------------------------------------------------------------
(defun NT:BoxAt (pt boxes / hit)
  (foreach b boxes
    (if (and (not hit)
             (<= (- (caar b) 0.01) (car pt) (+ (caadr b) 0.01))
             (<= (- (cadar b) 0.01) (cadr pt) (+ (cadadr b) 0.01)))
      (setq hit b)))
  hit)

(defun NT:SegHitsBox (p q b)
  (and (<= (min (car p) (car q))   (+ (caadr b) 1e-6))
       (>= (max (car p) (car q))   (- (caar b) 1e-6))
       (<= (min (cadr p) (cadr q)) (+ (cadadr b) 1e-6))
       (>= (max (cadr p) (cadr q)) (- (cadar b) 1e-6))))

;; T when two horizontal (or two vertical) segments lie on the same line and share a run longer than 0.01.
;; T when two horizontal or vertical segments cross, touch or share a run (0.01 tolerance).
(defun NT:SegsOverlap (p q r s)
  (and (<= (max (min (car p) (car q)) (min (car r) (car s)))
           (+ (min (max (car p) (car q)) (max (car r) (car s))) 0.01))
       (<= (max (min (cadr p) (cadr q)) (min (cadr r) (cadr s)))
           (+ (min (max (cadr p) (cadr q)) (max (cadr r) (cadr s))) 0.01))))

;; T when segment p-q overlaps any leg of route (a point list).
(defun NT:RouteOverlaps (p q route / hit)
  (while (and (not hit) (cdr route))
    (setq hit   (NT:SegsOverlap p q (car route) (cadr route))
          route (cdr route)))
  hit)

;; ----------------------------------------------------------------------------
;; 4C. ROUTE CLEARANCE CHECK
;; T when no leg passes through a box or crosses or touches a route in drawn. The first
;; leg may cross the source block and the last leg the target block, since the ports sit there.
;; ----------------------------------------------------------------------------
(defun NT:RouteClear (pts boxes srcBox dstBox drawn / lastLeg n ok)
  (setq ok      T
        n       0
        lastLeg (- (length pts) 2))
  (while (and ok (<= n lastLeg))
    (foreach b boxes
      (if (and ok
               (not (and (= n 0) (equal b srcBox)))
               (not (and (= n lastLeg) (equal b dstBox)))
               (NT:SegHitsBox (nth n pts) (nth (1+ n) pts) b))
        (setq ok nil)))
    ;; Reject a leg that crosses, touches or runs along an already drawn line
    (foreach d drawn
      (if (and ok (NT:RouteOverlaps (nth n pts) (nth (1+ n) pts) d)) (setq ok nil)))
    (setq n (1+ n)))
  ok)

;; ----------------------------------------------------------------------------
;; 4D. ROUTE POINT CLEANUP
;; Drops repeated points and middle points on a straight run, so the
;; polyline only keeps its real corners.
;; ----------------------------------------------------------------------------
(defun NT:CleanPts (pts / dedup res a b c)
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
;; NT:PortSide: 1 when the port sits right of its block's center, -1 when
;; left. A centered port, or one with no box, faces toward towardX.
;; NT:StubX: X of the stub end, moved out past the port's own block by clr
;; when the normal stub would stop inside it.
;; ----------------------------------------------------------------------------
(defun NT:PortSide (pt box towardX / cx)
  (if box (setq cx (/ (+ (caar box) (caadr box)) 2.0)))
  (cond
    ((and box (> (car pt) (+ cx 1e-6))) 1)
    ((and box (< (car pt) (- cx 1e-6))) -1)
    ((>= towardX (car pt)) 1)
    (T -1)))

(defun NT:StubX (pt box side stubLen clr / x)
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
(defun NT:PushX (x ya yb side boxes clr / moved tries)
  (setq moved T
        tries 0)
  (while (and moved (<= tries (length boxes)))
    (setq moved nil)
    (foreach b boxes
      (if (and (not moved)
               (NT:SegHitsBox (list x ya) (list x yb) b))
        (setq x     (if (= side 1) (+ (caadr b) clr) (- (caar b) clr))
              moved T)))
    (setq tries (1+ tries)))
  x)

;; ----------------------------------------------------------------------------
;; 4G. BLOCK-AWARE ROUTE
;; Keeps every leg out of the blocks in boxes and off the lines in drawn (list of earlier routes' point lists). Route: source stub,
;; vertical, horizontal lane, vertical, then into the target. Lanes: target height, source height, *NT:LANE-CLR* above or below each
;; block, then each of those moved up and down by *NT:LANE-STEP* (up to *NT:LANE-COUNT* times), shortest detour first.
;; stubLen is used on the source side only; the target side tries *NT:STUB-LEN*, then *NT:CLEARANCE* off the block. Returns nil when no clear route is found.
;; ----------------------------------------------------------------------------
(defun NT:ComputeClearRoute (pt1 pt2 stubLen boxes drawn / clr z y1 y2 srcBox dstBox sSide dSide
                                  dEdge edges extra k byDetour lanes ly sx exList pts route)
  (setq clr *NT:CLEARANCE*
        z   (caddr pt1)
        y1  (cadr pt1)
        y2  (cadr pt2))
  (cond
    ((equal pt1 pt2 1e-6) nil)
    ((not boxes) (NT:ComputeOrthogonalRoute pt1 pt2 stubLen))
    (T
     (setq srcBox (NT:BoxAt pt1 boxes)
           dstBox (NT:BoxAt pt2 boxes)
           sSide  (NT:PortSide pt1 srcBox (car pt2))
           dSide  (NT:PortSide pt2 dstBox (car pt1))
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
              (NT:RouteClear (list pt1 pt2) boxes srcBox dstBox drawn))
       (setq route (list pt1 pt2)))
     ;; Lane heights just above and below each block
     (foreach b boxes
       (setq edges (cons (- (cadar b) *NT:LANE-CLR*) (cons (+ (cadadr b) *NT:LANE-CLR*) edges))))
     ;; Stepped copies of every base lane, used when the base heights are taken
     (setq k 1)
     (repeat *NT:LANE-COUNT*
       (foreach l (cons y2 (cons y1 edges))
         (setq extra (cons (+ l (* k *NT:LANE-STEP*)) (cons (- l (* k *NT:LANE-STEP*)) extra))))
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
             sx     (NT:PushX (NT:StubX pt1 srcBox sSide stubLen clr)
                              y1 ly sSide boxes clr)
             exList (if dEdge
                      ;; Top or bottom edge port: last leg goes straight up or down into it
                      (list (car pt2))
                      (mapcar '(lambda (s)
                                 (NT:PushX (NT:StubX pt2 dstBox dSide s clr)
                                           y2 ly dSide boxes clr))
                              (list *NT:STUB-LEN* 0.0))))
       ;; At target height, try one shared vertical leg first (the old route shape)
       (if (and (not dEdge)
                (equal ly y2 1e-6)
                (> (* dSide (- sx (car pt2))) 0))
         (setq exList (cons sx exList)))
       (foreach ex exList
         (if (not route)
           (progn
             (setq pts (NT:CleanPts (list pt1 (list sx y1 z) (list sx ly z)
                                          (list ex ly z) (list ex y2 z) pt2)))
             (if (NT:RouteClear pts boxes srcBox dstBox drawn)
               (setq route pts))))))
     route)))

;; ----------------------------------------------------------------------------
;; 5. NETGRID AND NETCONNECT INPUT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. TYPE LAYER LOOKUP
;; Returns the layer for a sheet Type (NET, POE) from *NT:TYPE-LAYERS*. Falls back
;; to the current layer if the type is not listed or the layer is not in the drawing.
;; ----------------------------------------------------------------------------
(defun NT:LayerForType (netType)
  (NT:LayerOrCurrent (cdr (assoc (strcase (if netType netType "")) *NT:TYPE-LAYERS*))))

;; ----------------------------------------------------------------------------
;; 5B. DEVICE LIST READER
;; NT:ReadDeviceList picks an xlsx, reads its *NT:SHEET-NAME* sheet (columns A-G
;; from row 2) through Excel and returns one list per row, in sheet order:
;;   (rowNum switch port label model room type swModel)
;; port is an integer or nil, type is in capitals, the rest are trimmed strings
;; ("" when empty). Stops at the first row with Switch and Label both empty.
;; Returns nil on cancel or error. Excel is always closed and released.
;; ----------------------------------------------------------------------------
;; One cell variant as a trimmed string. Whole numbers lose the ".0".
(defun NT:CellStr (v)
  (setq v (vlax-variant-value v))
  (cond
    ((= (type v) 'STR) (vl-string-trim " \t" v))
    ((and (numberp v) (< (abs v) 2147483647) (equal v (fix v) 1e-9)) (itoa (fix v)))
    ((numberp v) (vl-princ-to-string v))
    (T "")))

;; Port text as a positive integer, or nil when it is blank or not a whole number.
(defun NT:PortNum (s / n)
  (if (and (setq n (distof s 2)) (> n 0) (equal n (fix n) 1e-9)) (fix n)))

;; Row r, columns A-G, as a list of 7 strings (one COM call per row).
(defun NT:ReadRow (ws r)
  (mapcar 'NT:CellStr
          (car (vlax-safearray->list
                 (vlax-variant-value
                   (vlax-get-property
                     (vlax-get-property ws 'Range (strcat "A" (itoa r) ":G" (itoa r)))
                     'Value2))))))

;; Checks the headers, then reads data rows until the stop row.
(defun NT:ReadRows (ws / r cells rows)
  (if (not (equal (mapcar 'strcase (NT:ReadRow ws 1)) *NT:HEADERS*))
    (princ "\nWarning: row 1 headers don't match Switch, Port, Label, Model, Room, Type, Switch Model. Reading A-G anyway."))
  (setq r 2)
  (while (not (and (= (nth 0 (setq cells (NT:ReadRow ws r))) "") (= (nth 2 cells) "")))
    (setq rows (cons (list r (nth 0 cells) (NT:PortNum (nth 1 cells)) (nth 2 cells)
                           (nth 3 cells) (nth 4 cells) (strcase (nth 5 cells)) (nth 6 cells))
                     rows)
          r    (1+ r)))
  (if (not rows) (princ "\nNo device rows found."))
  (reverse rows))

(defun NT:ReadDeviceList (/ path xl wb ws res)
  (if (setq path (getfiled "Select device list" "" "xlsx" 0))
    (if (not (setq xl (vlax-create-object "Excel.Application")))
      (princ "\nCould not start Excel.")
      (progn
        ;; Own Excel instance, so quitting it never closes the user's workbooks
        (vlax-put-property xl 'DisplayAlerts :vlax-false)
        (setq wb (vl-catch-all-apply 'vlax-invoke-method
                   (list (vlax-get-property xl 'Workbooks) 'Open path 0 :vlax-true)))
        (cond
          ((vl-catch-all-error-p wb)
           (setq wb nil)
           (princ (strcat "\nCould not open " path)))
          ((vl-catch-all-error-p
             (setq ws (vl-catch-all-apply 'vlax-get-property
                        (list (vlax-get-property wb 'Worksheets) 'Item *NT:SHEET-NAME*))))
           (setq ws nil)
           (princ (strcat "\nNo sheet named " *NT:SHEET-NAME* " in that file.")))
          (T
           (setq res (vl-catch-all-apply 'NT:ReadRows (list ws)))
           (if (vl-catch-all-error-p res)
             (progn
               (princ (strcat "\nError reading the device list: " (vl-catch-all-error-message res)))
               (setq res nil)))))
        ;; Close without saving, quit and release in reverse order
        (if ws (vlax-release-object ws))
        (if wb
          (progn
            (vl-catch-all-apply 'vlax-invoke-method (list wb 'Close :vlax-false))
            (vlax-release-object wb)))
        (vl-catch-all-apply 'vlax-invoke-method (list xl 'Quit))
        (vlax-release-object xl)
        (gc))))
  res)

;; Last line: set only when the whole file has loaded
(setq *NT:COMMON-LOADED* T)