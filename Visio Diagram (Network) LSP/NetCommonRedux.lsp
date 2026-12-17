;; Holds network common functions and settings used by NetGridRedux and NetConnectRedux.
;; Sections are grouped by the commands that call them. Sections 2-5 are copied from VidCommon;
;; 5A adds the signal, block type, switch state and switch number lookups.

(vl-load-com)
(setq *NT:COMMON-LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the network commands, grouped by who reads them.
;; ----------------------------------------------------------------------------
;; NetGrid and NetConnect
;; Device type -> block effective name (ALL CAPS).
(setq *NT:BLOCKS*
  '(
    ("SWITCH" . "SWITCH")
    ("DEVICE" . "DEVICE")
    ("ROUTER" . "ROUTER") ; Placeholder until the ROUTER block is drawn
    ("MODEM"  . "MODEM")  ; Placeholder until the MODEM block is drawn
   )
)
(setq *NT:TAG-NAME* "NET TAG")  ; Pill label at the end of a run (LABEL attribute)
(setq *NT:INFO-APP* "NETGRID")  ; Xdata on placed blocks: (type room portLabel), read by NetConnect
;; SWITCH PORT AMOUNT states (ports . "state"), smallest first. The state also picks EQUIP_NAME_<state>.
(setq *NT:SWITCH-STATES* '((8 . "8") (16 . "16") (24 . "24") (48 . "48")))
;; Signal -> template layer (shared by every routine). Layers missing from the drawing use the current layer.
(setq *NT:SIGNAL-LAYERS*
  '(
    ("NET"        . "Network")
    ("NETWORK"    . "Network")
    ("POE"        . "POE")
    ("AVB"        . "Network") ; Own signal so it can get its own layer later
    ("HDMI"       . "HDMI")
    ("HDBT"       . "Network") ; HDBT runs over Cat 6
    ("AUDIO"      . "Analog Audio")
    ("IR"         . "IR - Speaker")
    ("RS232"      . "RS 232 Straight")
    ("RS232 NULL" . "RS 232 Null")
    ("USB"        . "USB")
    ("12V"        . "12V Trigger")
    ("RELAY"      . "Contact Closure - Relay")
   )
)
(setq *NT:DEFAULT-SIGNAL* "NET") ; Used for a blank SIGNAL / NET_SIGNAL and for router and modem links

;; NetGrid only
(setq *NT:HEADER-ROW* 2) ; Row 1 holds group titles; headers on row 2, data from row 3
(setq *NT:NEED-COLS* '("SWITCH" "PORT" "DEVICE NAME")) ; warned when missing
(setq *NT:CLOSET-NAME* "EQUIPMENT CLOSET") ; Frame for the modem, router, switches and CLOSET = Y devices
(setq *NT:SHEET-SIGNALS* '("NET" "POE")) ; Only values accepted in the SIGNAL column
(setq *NT:UPLINK-PORT* 1)      ; Switch port kept for the router uplink; device rows on it are skipped
(setq *NT:PILL-ONLY* "*MOTU*") ; DEVICE NAME match (wcmatch, ALL CAPS): switch-end pill only, no block or line

;; NetConnect only (also read by the routing code in section 4)
;; Router and modem port tags: SWITCH N port 1 <-> router uplink N, modem LAN <-> router WAN.
;; Placeholders until the ROUTER and MODEM blocks are drawn.
(setq *NT:ROUTER-UPLINK* "P_PORT_") ; Followed by the switch number
(setq *NT:ROUTER-WAN* "P_WAN")
(setq *NT:MODEM-LAN* "P_LAN")
(setq *NT:STUB-LEN* 24.0)  ; Horizontal departure distance before 90-degree bend (room for a pill)
(setq *NT:LANE-STEP* 6.0)  ; Spacing between stepped lane heights
(setq *NT:LANE-COUNT* 4)   ; Stepped lane heights tried above and below each normal lane
(setq *NT:CLEARANCE* 6.0)  ; Gap kept between a rerouted line and any block it goes around
(setq *NT:LANE-CLR* 3.0)   ; Gap kept between a line and the top or bottom of a block
(setq *NT:XDATA-APP* "NETCONNECT") ; Xdata application name used to tag NETCONNECT lines and pills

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
;; Returns that block's (NAME . WCS point) list, every P_ tag in every
;; visibility state; callers drop ports above the state.
;; ----------------------------------------------------------------------------
(defun NT:BuildBlockCache (ename / obj att tag ad pt ports)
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

;; Deletes every polyline or block tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun NT:DeleteTagged (xdApp xdTest / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE,INSERT") (list -3 (list xdApp)))))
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
;; Copied from VidCommon 4A-4G. Used by NetConnect.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. BLOCK OUTLINES
;; Returns the visible-geometry box (NT:VisibleBox) of every model space block whose effective name
;; (ALL CAPS) is in names, as ((minX minY) (maxX maxY)) in WCS.
;; Blocks whose box cannot be read are skipped.
;; ----------------------------------------------------------------------------
(defun NT:BlockBoxes (names / ss i b boxes)
  (if (setq ss (ssget "_X" '((0 . "INSERT") (410 . "Model"))))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (if (and (NT:IsBlockNamed (ssname ss i) names)
                 (setq b (NT:VisibleBox (ssname ss i))))
          (setq boxes (cons b boxes)))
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
;; 5A. LOOKUPS
;; Signal -> layer, type -> block name, whole numbers, switch states and switch numbers.
;; ----------------------------------------------------------------------------
(defun NT:LayerForSignal (sig)
  (NT:LayerOrCurrent (cdr (assoc (strcase (if sig sig "")) *NT:SIGNAL-LAYERS*))))

;; Block effective name for a BLOCK column value, or nil when not listed.
(defun NT:BlockFor (kind)
  (cdr (assoc (strcase (if kind kind "")) *NT:BLOCKS*)))

;; Whole number above 0 from text, or nil.
(defun NT:PosInt (s / n)
  (if (and s (setq n (distof s 2)) (> n 0) (equal n (fix n) 1e-9)) (fix n)))

;; sig in capitals and trimmed, or *NT:DEFAULT-SIGNAL* when blank or nil.
(defun NT:SignalOr (sig)
  (if (and sig (/= (vl-string-trim " " sig) ""))
    (strcase (vl-string-trim " " sig))
    *NT:DEFAULT-SIGNAL*))

;; Type ("SWITCH", "DEVICE", "ROUTER", "MODEM") for an ALL CAPS effective block name, or nil.
(defun NT:KindOf (effName / hit)
  (foreach b *NT:BLOCKS*
    (if (and (not hit) (= (strcase (cdr b)) effName)) (setq hit (car b))))
  hit)

;; Smallest SWITCH state ("24") with at least n ports, or nil when n is above every state.
(defun NT:SwitchState (n / hit)
  (foreach s *NT:SWITCH-STATES*
    (if (and (not hit) (>= (car s) n)) (setq hit (cdr s))))
  hit)

;; Port count of a SWITCH state name ("24" -> 24), or nil when not in *NT:SWITCH-STATES*.
(defun NT:StatePorts (state / hit)
  (foreach s *NT:SWITCH-STATES*
    (if (= (cdr s) state) (setq hit (car s))))
  hit)

;; Name attribute filled for a SWITCH state: "24" -> "EQUIP_NAME_24".
(defun NT:NameTag (state) (strcat "EQUIP_NAME_" state))

;; Switch number: the last run of digits in name ("POE SWITCH #2" -> 2), or nil.
(defun NT:NameNum (name / i c digits)
  (setq i (strlen name))
  (while (and (> i 0) (not (wcmatch (substr name i 1) "#"))) (setq i (1- i)))
  (while (and (> i 0) (wcmatch (setq c (substr name i 1)) "#"))
    (setq digits (strcat c (cond (digits) (""))) i (1- i)))
  (if digits (atoi digits)))

;; ----------------------------------------------------------------------------
;; 5B. WORKBOOK READER
;; NT:ReadWorkbook picks an xlsx, lists its sheets, asks which diagram sheet to
;; use and reads it through Excel (one COM call). Returns (sheetName row ...); a
;; row is (rowNum ("HEADER" . "value") ...). Read cells with NT:Col.
;; Headers are on *NT:HEADER-ROW*; data stops at the first blank row.
;; Returns nil on cancel or error. Excel is always closed.
;; ----------------------------------------------------------------------------
;; One cell variant as a trimmed string. Whole numbers lose the ".0".
(defun NT:CellStr (v)
  (setq v (vlax-variant-value v))
  (cond
    ((= (type v) 'STR) (vl-string-trim " \t" v))
    ((and (numberp v) (< (abs v) 2147483647) (equal v (fix v) 1e-9)) (itoa (fix v)))
    ((numberp v) (vl-princ-to-string v))
    (T "")))

;; Rows below the header row, by header (in capitals). Rows above it are ignored, the first
;; blank row ends the data, and missing headers in need are warned.
(defun NT:SheetRows (ws name need / rng v r hdrs rows done)
  (setq rng (vlax-get-property ws 'UsedRange)
        v   (vlax-variant-value (vlax-get-property rng 'Value2))
        r   (vlax-get rng 'Row))
  ;; A single used cell is not an array: no data
  (if (= (type v) 'SAFEARRAY)
    (foreach cells (mapcar '(lambda (row) (mapcar 'NT:CellStr row)) (vlax-safearray->list v))
      (cond
        (done)
        ((< r *NT:HEADER-ROW*))
        ((= r *NT:HEADER-ROW*) (setq hdrs (mapcar 'strcase cells)))
        ((not (vl-remove "" cells)) (setq done T))
        (T (setq rows (cons (cons r (mapcar 'cons hdrs cells)) rows))))
      (setq r (1+ r))))
  (foreach h need
    (if (not (member h hdrs))
      (princ (strcat "\nWarning: sheet " name " has no " h " column."))))
  (vlax-release-object rng)
  (reverse rows))

;; Sheet names of wb in tab order.
(defun NT:SheetNames (wb / names)
  (vlax-for ws (vlax-get-property wb 'Worksheets)
    (setq names (cons (vlax-get-property ws 'Name) names)))
  (reverse names))

;; Lists the sheets and returns the picked name; one sheet is used without asking. nil on cancel.
(defun NT:PickSheet (names / i n)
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
(defun NT:ReadPicked (wb / name ws rows)
  (if (setq name (NT:PickSheet (NT:SheetNames wb)))
    (progn
      (setq ws   (vlax-get-property (vlax-get-property wb 'Worksheets) 'Item name)
            rows (NT:SheetRows ws name *NT:NEED-COLS*))
      (vlax-release-object ws)
      (cons name rows))))

(defun NT:ReadWorkbook (/ path xl wb res)
  (if (setq path (getfiled "Select network workbook" "" "xlsx" 0))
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
            (setq res (vl-catch-all-apply 'NT:ReadPicked (list wb)))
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
(defun NT:Col (row hdr) (cond ((cdr (assoc hdr (cdr row)))) ("")))

;; Last line: set only when the whole file has loaded
(setq *NT:COMMON-LOADED* T)
