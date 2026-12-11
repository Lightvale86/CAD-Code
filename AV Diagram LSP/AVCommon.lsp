;; Holds AV common functions and constants used by the AVConnect/AVSpeaker LISP routines.

(vl-load-com)
(setq *AP:STUB-LEN* 12.0) ; Horizontal departure distance before 90-degree bend
(setq *AP:CLEARANCE* 6.0) ; Gap (inches) kept between a rerouted line and any block it goes around
(setq *AP:LANE-CLR* 3.0) ; Gap (inches) kept between a line and the top or bottom of a block it runs above or below
(setq *AP:XDATA-APP* "AVCONNECT") ; Xdata application name used to tag AVCONNECT lines

;; Block names (effective name, ALL CAPS) that count as multi-input hubs.
;; Hubs are kept out of rows; each row's last block connects to the nearest one.
(setq *AP:HUB-NAMES* '("SAVANT SIPA125SM-10"))

;; Signal type -> layer. The type is the start of the port name
;; ("CAT6 OUT" -> "CAT6"). Types not listed here, or layers missing from
;; the drawing, use the current layer.
(setq *AP:TYPE-LAYERS*
  '(
    ("HDMI"    . "HDMI")
    ("OPTICAL" . "HDMI")
    ("CAT6"    . "NETWORK")
    ("ANALOG"  . "ANALOG AUDIO")
   )
)

;; ----------------------------------------------------------------------------
;; 1. SIGNAL TYPE LAYER LOOKUP
;; Returns the layer for a signal type from *AP:TYPE-LAYERS*. Falls back to
;; the current layer if the type is not listed or the layer is not in the drawing.
;; ----------------------------------------------------------------------------
(defun AP:LayerForType (sigType / layerName)
  (setq layerName (cdr (assoc (strcase sigType) *AP:TYPE-LAYERS*)))
  (if (and layerName (tblsearch "LAYER" layerName))
    layerName
    (getvar "CLAYER")))

;; ----------------------------------------------------------------------------
;; 2. PORT EXTRACTION
;; Reads one block's P_ attributes as ports at their WCS positions.
;; Returns that block's (NAME . WCS point) list.
;; ----------------------------------------------------------------------------
(defun AP:BuildBlockCache (ename / obj att tag ad pt ports allowed)
  (setq obj (vlax-ename->vla-object ename))
  
  ;; P_ tags are ports (P_ANALOG_IN_1 -> "ANALOG IN 1"); IN/OUT tags (from the
  ;; block property table) list the ports to keep. No IN/OUT = keep all ports.
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (cond
        ((wcmatch tag "P_*")
         (setq ad (entget (vlax-vla-object->ename att))
               ;; Left/baseline uses the insertion point; other justifications use the alignment point
               pt (cdr (assoc (if (and (member (cdr (assoc 72 ad)) '(nil 0))
                                       (member (cdr (assoc 74 ad)) '(nil 0))) 10 11) ad))
               ports (cons (cons (vl-string-translate "_" " " (substr tag 3))
                                 (trans pt (cdr (assoc 210 ad)) 0))
                           ports)))
        ((member tag '("IN" "OUT"))
         (setq allowed (cons (strcase (vla-get-TextString att)) allowed))))))
  (if allowed
    (setq ports (vl-remove-if-not '(lambda (r) (member (car r) allowed)) ports)))

  (reverse ports))

;; ----------------------------------------------------------------------------
;; 3. GEOMETRY ROUTING ENGINE
;; Calculates horizontal exit stub and 90-degree orthogonal turn coordinates.
;; ----------------------------------------------------------------------------
(defun AP:ComputeOrthogonalRoute (pt1 pt2 stubLen / stubPt cornerPt)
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
;; 3A. BLOCK OUTLINES
;; Returns the bounding box of every model space block whose effective name
;; (ALL CAPS) is in names, as ((minX minY) (maxX maxY)) in WCS.
;; Blocks whose box cannot be read are skipped.
;; ----------------------------------------------------------------------------
(defun AP:BlockBoxes (names / ss i obj res minPt maxPt boxes)
  (if (setq ss (ssget "_X" '((0 . "INSERT") (410 . "Model"))))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (setq obj (vlax-ename->vla-object (ssname ss i)))
        (if (member (strcase (vla-get-EffectiveName obj)) names)
          (progn
            (setq res (vl-catch-all-apply 'vla-GetBoundingBox (list obj 'minPt 'maxPt)))
            (if (not (vl-catch-all-error-p res))
              (setq minPt (vlax-safearray->list minPt)
                    maxPt (vlax-safearray->list maxPt)
                    boxes (cons (list (list (car minPt) (cadr minPt))
                                      (list (car maxPt) (cadr maxPt)))
                                boxes)))))
        (setq i (1+ i)))))
  boxes)

;; ----------------------------------------------------------------------------
;; 3B. BOX LOOKUP AND HIT TEST
;; AP:BoxAt returns the box that holds pt (the port's own block), or nil.
;; AP:SegHitsBox is T when a horizontal or vertical segment passes through
;; a box or touches its edge. Running along an edge counts as a hit.
;; ----------------------------------------------------------------------------
(defun AP:BoxAt (pt boxes / hit)
  (foreach b boxes
    (if (and (not hit)
             (<= (- (caar b) 0.01) (car pt) (+ (caadr b) 0.01))
             (<= (- (cadar b) 0.01) (cadr pt) (+ (cadadr b) 0.01)))
      (setq hit b)))
  hit)

(defun AP:SegHitsBox (p q b)
  (and (<= (min (car p) (car q))   (+ (caadr b) 1e-6))
       (>= (max (car p) (car q))   (- (caar b) 1e-6))
       (<= (min (cadr p) (cadr q)) (+ (cadadr b) 1e-6))
       (>= (max (cadr p) (cadr q)) (- (cadar b) 1e-6))))

;; ----------------------------------------------------------------------------
;; 3C. ROUTE CLEARANCE CHECK
;; T when no leg of the route passes through a box. The first leg may cross
;; the source block and the last leg the target block, since the ports sit there.
;; ----------------------------------------------------------------------------
(defun AP:RouteClear (pts boxes srcBox dstBox / lastLeg n ok)
  (setq ok      T
        n       0
        lastLeg (- (length pts) 2))
  (while (and ok (<= n lastLeg))
    (foreach b boxes
      (if (and ok
               (not (and (= n 0) (equal b srcBox)))
               (not (and (= n lastLeg) (equal b dstBox)))
               (AP:SegHitsBox (nth n pts) (nth (1+ n) pts) b))
        (setq ok nil)))
    (setq n (1+ n)))
  ok)

;; ----------------------------------------------------------------------------
;; 3D. ROUTE POINT CLEANUP
;; Drops repeated points and middle points on a straight run, so the
;; polyline only keeps its real corners.
;; ----------------------------------------------------------------------------
(defun AP:CleanPts (pts / dedup res a b c)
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
;; 3E. PORT EXIT SIDE AND STUB
;; AP:PortSide: 1 when the port sits right of its block's center, -1 when
;; left. A centered port, or one with no box, faces toward towardX.
;; AP:StubX: X of the stub end, moved out past the port's own block by clr
;; when the normal stub would stop inside it.
;; ----------------------------------------------------------------------------
(defun AP:PortSide (pt box towardX / cx)
  (if box (setq cx (/ (+ (caar box) (caadr box)) 2.0)))
  (cond
    ((and box (> (car pt) (+ cx 1e-6))) 1)
    ((and box (< (car pt) (- cx 1e-6))) -1)
    ((>= towardX (car pt)) 1)
    (T -1)))

(defun AP:StubX (pt box side stubLen clr / x)
  (setq x (+ (car pt) (* side stubLen)))
  (cond
    ((not box) x)
    ((= side 1) (max x (+ (caadr box) clr)))
    (T (min x (- (caar box) clr)))))

;; ----------------------------------------------------------------------------
;; 3F. VERTICAL LEG PUSH
;; Moves a vertical leg at x (running from ya to yb) past any box it passes
;; through, clr beyond that box's edge in the side direction. Returns the new X.
;; ----------------------------------------------------------------------------
(defun AP:PushX (x ya yb side boxes clr / moved tries)
  (setq moved T
        tries 0)
  (while (and moved (<= tries (length boxes)))
    (setq moved nil)
    (foreach b boxes
      (if (and (not moved)
               (AP:SegHitsBox (list x ya) (list x yb) b))
        (setq x     (if (= side 1) (+ (caadr b) clr) (- (caar b) clr))
              moved T)))
    (setq tries (1+ tries)))
  x)

;; ----------------------------------------------------------------------------
;; 3G. BLOCK-AWARE ROUTE
;; Same job as AP:ComputeOrthogonalRoute, but keeps every leg out of the blocks in boxes. Route: source stub, vertical, horizontal lane, vertical,
;; then into the target. Lanes are tried in order: target height, source height, then *AP:LANE-CLR* above or below each block, shortest detour first.
;; stubLen (the output's lane stub) is used on the source side only. The target side tries the base *AP:STUB-LEN* stub, then *AP:CLEARANCE* off the block,
;; so a long lane stub can't land the last leg inside a neighboring block. Falls back to AP:ComputeOrthogonalRoute when no clear route is found.
;; ----------------------------------------------------------------------------
(defun AP:ComputeClearRoute (pt1 pt2 stubLen boxes / clr z y1 y2 srcBox dstBox
                                  sSide dSide dEdge edges lanes ly sx exList pts route)
  (setq clr *AP:CLEARANCE*
        z   (caddr pt1)
        y1  (cadr pt1)
        y2  (cadr pt2))
  (cond
    ((equal pt1 pt2 1e-6) nil)
    ((not boxes) (AP:ComputeOrthogonalRoute pt1 pt2 stubLen))
    (T
     (setq srcBox (AP:BoxAt pt1 boxes)
           dstBox (AP:BoxAt pt2 boxes)
           sSide  (AP:PortSide pt1 srcBox (car pt2))
           dSide  (AP:PortSide pt2 dstBox (car pt1))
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
              (AP:RouteClear (list pt1 pt2) boxes srcBox dstBox))
       (setq route (list pt1 pt2)))
     ;; Lane heights just above and below each block, shortest detour first
     (foreach b boxes
       (setq edges (cons (- (cadar b) *AP:LANE-CLR*) (cons (+ (cadadr b) *AP:LANE-CLR*) edges))))
     (setq lanes (append (list y2 y1)
                         (vl-sort edges
                                  '(lambda (e1 e2)
                                     (< (+ (abs (- e1 y1)) (abs (- e1 y2)))
                                        (+ (abs (- e2 y1)) (abs (- e2 y2))))))))
           ;; Top or bottom edge port: keep only lanes on the open side of the port
     (if dEdge
       (setq lanes (vl-remove-if-not
                     '(lambda (l) (> (* dEdge (- l y2)) 1e-6))
                     lanes)))
     (while (and (not route) lanes)
       (setq ly     (car lanes)
             lanes  (cdr lanes)
             sx     (AP:PushX (AP:StubX pt1 srcBox sSide stubLen clr)
                              y1 ly sSide boxes clr)
             exList (if dEdge
                      ;; Top or bottom edge port: last leg goes straight up or down into it
                      (list (car pt2))
                      (mapcar '(lambda (s)
                                 (AP:PushX (AP:StubX pt2 dstBox dSide s clr)
                                           y2 ly dSide boxes clr))
                              (list *AP:STUB-LEN* 0.0))))
       ;; At target height, try one shared vertical leg first (the old route shape)
       (if (and (not dEdge)
                (equal ly y2 1e-6)
                (> (* dSide (- sx (car pt2))) 0))
         (setq exList (cons sx exList)))
       (foreach ex exList
         (if (not route)
           (progn
             (setq pts (AP:CleanPts (list pt1 (list sx y1 z) (list sx ly z)
                                          (list ex ly z) (list ex y2 z) pt2)))
             (if (AP:RouteClear pts boxes srcBox dstBox)
               (setq route pts))))))
     (if route
       route
       (AP:ComputeOrthogonalRoute pt1 pt2 stubLen)))))

;; ----------------------------------------------------------------------------
;; 4. ACTIVE-X POLYLINE GENERATOR
;; ----------------------------------------------------------------------------
(defun AP:CreateLWPolyline (space pts layerName / flatPts sa pline)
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
;; 4A. LINE TAGGING
;; Attaches xdata to a polyline so later runs can recognize it.
;; Tag layout under *AP:XDATA-APP*:
;;   1000 = rule name (e.g. "CAT6 OUT>CAT6 IN")
;;   1000 = source block handle
;;   1000 = target block handle
;; ----------------------------------------------------------------------------
(defun AP:TagLine (pline srcHandle dstHandle ruleName / ename d)
  (if (and pline srcHandle dstHandle)
    (progn
      (regapp *AP:XDATA-APP*) ; returns nil if already registered, which is fine
      (setq ename (handent (vla-get-Handle pline))
            d     (entget ename))
      (entmod
        (append d
                (list (list -3 (list *AP:XDATA-APP*
                                     (cons 1000 ruleName)
                                     (cons 1000 srcHandle)
                                     (cons 1000 dstHandle)))))))))

;; ----------------------------------------------------------------------------
;; 4B. OLD LINE CLEANUP
;; Deletes every polyline tagged by AVCONNECT whose source or target block
;; handle is in the handles list. Untagged lines are never selected.
;; Lines on locked layers are skipped. Returns the number deleted.
;; ----------------------------------------------------------------------------
(defun AP:DeleteTaggedLines (handles / tagged i ename xd vals src dst removed)
  (setq removed 0)
  (if (and handles
           (setq tagged (ssget "_X" (list '(0 . "LWPOLYLINE")
                                          (list -3 (list *AP:XDATA-APP*))))))
    (progn
      (setq i 0)
      (repeat (sslength tagged)
        (setq ename (ssname tagged i)
              xd    (cdr (assoc *AP:XDATA-APP*
                                (cdr (assoc -3 (entget ename (list *AP:XDATA-APP*))))))
              vals  (mapcar 'cdr (vl-remove-if-not '(lambda (g) (= (car g) 1000)) xd))
              src   (cadr vals)   ; vals = (rule source target)
              dst   (caddr vals))
        (if (and (or (member src handles) (member dst handles))
                 (not (vl-catch-all-error-p
                        (vl-catch-all-apply 'vla-Delete
                          (list (vlax-ename->vla-object ename))))))
          (setq removed (1+ removed)))
        (setq i (1+ i)))))
  removed)

;; ----------------------------------------------------------------------------
;; 4C. XDATA HELPERS
;; Write, read and delete-by-tag for any xdata app name. Strings only (1000).
;; Locals start with xd so they never hide a variable the caller's testFn uses.
;; ----------------------------------------------------------------------------
;; Replaces app's xdata on ename with strings. An empty list clears it.
(defun AP:PutXdata (ename app strings)
  (regapp app) ; returns nil if already registered, which is fine
  (entmod
    (append (entget ename)
            (list (list -3 (cons app (mapcar '(lambda (s) (cons 1000 s)) strings)))))))

;; Returns app's 1000 strings on ename in order, or nil when untagged.
(defun AP:GetXdataStrings (ename app)
  (mapcar 'cdr
          (vl-remove-if-not '(lambda (g) (= (car g) 1000))
                            (cdr (assoc app (cdr (assoc -3 (entget ename (list app)))))))))

;; Deletes every polyline tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun AP:DeleteTagged (app testFn / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE") (list -3 (list app)))))
    (progn
      (setq xdI 0)
      (repeat (sslength xdSS)
        (setq xdE (ssname xdSS xdI))
        (if (and (apply testFn (list (AP:GetXdataStrings xdE app)))
                 (not (vl-catch-all-error-p
                        (vl-catch-all-apply 'vla-Delete
                          (list (vlax-ename->vla-object xdE))))))
          (setq xdN (1+ xdN)))
        (setq xdI (1+ xdI)))))
  xdN)

;; Layer for hub-to-speaker lines. Falls back to the current layer if missing.
(setq *SP:LAYER* "IR - Speaker")

;; ----------------------------------------------------------------------------
;; 5. SPEAKER LAYER LOOKUP
;; Returns *SP:LAYER* if it is in the drawing, otherwise the current layer.
;; ----------------------------------------------------------------------------
(defun SP:SpeakerLayer ()
  (if (tblsearch "LAYER" *SP:LAYER*)
    *SP:LAYER*
    (getvar "CLAYER")))