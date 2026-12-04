;;; ============================================================================
;;; AVConnect.lsp (Modern ActiveX Rewrite)
;;; Command: AVCONNECT
;;; Groups blocks into rows by insertion point Y, sorts each row left to right,
;;; and routes a polyline from each block's
;;; OUT point to the IN point of its right-hand neighbor.
;;; ============================================================================
(vl-load-com)

;; ----------------------------------------------------------------------------
;; 1. UNIFIED CONFIGURATION
;; ----------------------------------------------------------------------------
;; Format: ("Source word" . "Target word"). A port named "TYPE + source word"
;; connects to the neighbor's port named "TYPE + target word",
;; e.g. "CAT6 OUT" connects to "CAT6 IN".
(setq *AP:RULES*
  '(
    ("OUT" . "IN")
   )
)

(setq *AP:ROW-TOL* 6.0) ; Max Y difference (inches) for blocks to count as one row

(setq *AP:STUB-LEN* 12.0) ; Horizontal departure distance before 90-degree bend
(setq *AP:XDATA-APP* "AVCONNECT") ; Xdata application name used to tag AVCONNECT lines

;; Block names (effective name, ALL CAPS) that count as multi-input hubs.
;; Hubs are kept out of rows; each row's last block connects to the nearest one.
(setq *AP:HUB-NAMES* '("CONNECTION HUB"))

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
;; 2. SIGNAL TYPE LAYER LOOKUP
;; Returns the layer for a signal type from *AP:TYPE-LAYERS*. Falls back to
;; the current layer if the type is not listed or the layer is not in the drawing.
;; ----------------------------------------------------------------------------
(defun AP:LayerForType (sigType / layerName)
  (setq layerName (cdr (assoc (strcase sigType) *AP:TYPE-LAYERS*)))
  (if (and layerName (tblsearch "LAYER" layerName))
    layerName
    (getvar "CLAYER")))

;; ----------------------------------------------------------------------------
;; 3. SINGLE-PASS PROPERTY EXTRACTION & CACHING
;; Scans one dynamic block, transforming local X/Y parameter
;; coordinates into WCS points (accounting for scale, mirroring, and rotation).
;; Returns that block's (NAME . WCS point) list.
;; ----------------------------------------------------------------------------
(defun AP:BuildBlockCache (ename / obj d ip n a sx sy rawProps 
                              pName pVal baseName existing 
                              wcsPt blockParams allowed px py)
  (setq obj      (vlax-ename->vla-object ename)
        d        (entget ename)
        ip       (cdr (assoc 10 d))
        n        (cdr (assoc 210 d))
        a        (cdr (assoc 50 d))
        sx       (cdr (assoc 41 d))
        sy       (cdr (assoc 42 d)))
  
  ;; Gather all X/Y dynamic property values into a temporary alist.
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (setq pName (strcase (vla-get-PropertyName p))
          pVal  (vlax-get p 'Value))
    (cond
      ((wcmatch pName "* X")
       (setq baseName (substr pName 1 (- (strlen pName) 2)))
       (setq existing (assoc baseName rawProps))
       (if existing
         (setq rawProps (subst (cons baseName (list pVal (caddr existing))) existing rawProps))
         (setq rawProps (cons (cons baseName (list pVal nil)) rawProps))))
      ((wcmatch pName "* Y")
       (setq baseName (substr pName 1 (- (strlen pName) 2)))
       (setq existing (assoc baseName rawProps))
       (if existing
         (setq rawProps (subst (cons baseName (list (cadr existing) pVal)) existing rawProps))
         (setq rawProps (cons (cons baseName (list nil pVal)) rawProps))))))
  
  ;; Keep only the ports named by the block's IN and OUT attributes
  ;; (set by the block property table for the current row).
  ;; Blocks without IN/OUT attributes keep all of their ports.
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (if (member (strcase (vla-get-TagString att)) '("IN" "OUT"))
        (setq allowed (cons (strcase (vla-get-TextString att)) allowed)))))
  (if allowed
    (setq rawProps (vl-remove-if-not '(lambda (r) (member (car r) allowed)) rawProps)))

  ;; Convert complete X/Y pairs into transformed WCS coordinates
  (foreach item rawProps
    (if (and (cadr item) (caddr item))
      (progn
        (setq px (* (cadr item) sx)
              py (* (caddr item) sy)
              wcsPt (trans (list (+ (car ip) (- (* px (cos a)) (* py (sin a))))
                                 (+ (cadr ip) (+ (* px (sin a)) (* py (cos a))))
                                 (caddr ip))
                           n 0))
        (setq blockParams (cons (cons (car item) wcsPt) blockParams)))))
  (reverse blockParams))

;; ----------------------------------------------------------------------------
;; 3A. ROW GROUPING
;; ----------------------------------------------------------------------------
;; Sorts a list of items by the value at position idx, using pred ('< or '>).
;; Uses vl-sort-i so items with equal values are never dropped.
(defun AP:SortItems (items idx pred / keys)
  (setq keys (mapcar '(lambda (x) (nth idx x)) items))
  (mapcar '(lambda (n) (nth n items)) (vl-sort-i keys pred)))

;; Builds one item per dynamic block: (insX insY ports handle isHub)
;; ports = that block's (NAME . WCS point) list, built with the existing cache
;; function one block at a time. Blocks without ports stay in the list so they
;; still count as a neighbor.
;; handle = the block's entity handle (DXF 5). Handles stay the same between
;; sessions, so they are used to tag the lines that connect blocks.
;; isHub = T when the block's effective name is in *AP:HUB-NAMES*, else nil.
(defun AP:BuildRowItems (ss / i ename obj d ip isHub items)
  (setq i 0)
  (repeat (sslength ss)
    (setq ename (ssname ss i)
          obj   (vlax-ename->vla-object ename))
    (if (= :vlax-true (vla-get-IsDynamicBlock obj))
      (progn
        (setq d     (entget ename)
              ip    (trans (cdr (assoc 10 d)) (cdr (assoc 210 d)) 0)
              isHub (if (member (strcase (vla-get-EffectiveName obj)) *AP:HUB-NAMES*) T)
              items (cons (list (car ip) (cadr ip) (AP:BuildBlockCache ename)
                                (cdr (assoc 5 d)) isHub)
                          items))))
    (setq i (1+ i)))
  (reverse items))

;; Groups items into rows by insertion Y (within tol of the row's top block),
;; then sorts each row left to right by insertion X. Rows run top to bottom.
(defun AP:GroupRows (items tol / sorted rows row refY itm)
  (setq sorted (AP:SortItems items 1 '>))
  (foreach itm sorted
    (if (and row (<= (abs (- (cadr itm) refY)) tol))
      (setq row (cons itm row))
      (progn
        (if row (setq rows (cons row rows)))
        (setq row  (list itm)
              refY (cadr itm)))))
  (if row (setq rows (cons row rows)))
  (mapcar '(lambda (r) (AP:SortItems r 0 '<)) (reverse rows)))

;; ----------------------------------------------------------------------------
;; 3B. NEIGHBOR PAIRING
;; For each block, every port ending in the rule's source word (e.g. "CAT6 OUT")
;; connects to the port of the same signal type ending in the target word
;; (e.g. "CAT6 IN") on the next block to its right. No match means no line.
;; ----------------------------------------------------------------------------
(defun AP:ConnectRow (space row srcWord dstWord / a b pat srcName sigType dstName
                                                  srcPt dstPt routePts pline ruleName count)
  (setq count 0
        pat   (strcat "* " (strcase srcWord)))
  (while (cdr row)
    (setq a (car row)
          b (cadr row))
    (foreach port (caddr a)
      (setq srcName (car port))
      (if (wcmatch srcName pat)
        (progn
          ;; "CAT6 OUT" -> type "CAT6" -> look for "CAT6 IN" on the neighbor
          (setq sigType (substr srcName 1 (- (strlen srcName) (strlen srcWord) 1))
                dstName (strcat sigType " " (strcase dstWord))
                srcPt   (cdr port)
                dstPt   (cdr (assoc dstName (caddr b))))
          (if (and dstPt
                   (setq routePts (AP:ComputeOrthogonalRoute srcPt dstPt *AP:STUB-LEN*)))
            (progn
              (setq pline    (AP:CreateLWPolyline space routePts (AP:LayerForType sigType))
                    ruleName (strcat srcName ">" dstName))
              (AP:TagLine pline (cadddr a) (cadddr b) ruleName)
              (setq count (1+ count)))))))
    (setq row (cdr row)))
  count)

;; ----------------------------------------------------------------------------
;; 3C. HUB PAIRING
;; The last (rightmost) block in each row connects each "TYPE OUT" port to the
;; nearest free "TYPE IN#" input on any selected hub (e.g. "ANALOG OUT" to
;; "ANALOG IN2"). Rows run top to bottom. Each hub fills its inputs in number
;; order. Returns (connected skipped).
;; ----------------------------------------------------------------------------
;; Returns the lowest-numbered free "TYPE IN#" port on a hub, or nil.
;; used = list of (hub handle . port name) already connected this run.
(defun AP:HubFirstFree (hub sigType used / pre free)
  (setq pre (strcat sigType " IN"))
  (foreach port (caddr hub)
    (if (and (wcmatch (car port) (strcat pre "#*"))
             (not (member (cons (cadddr hub) (car port)) used)))
      (setq free (cons port free))))
  (car (vl-sort free
                '(lambda (p q)
                   (< (atoi (substr (car p) (1+ (strlen pre))))
                      (atoi (substr (car q) (1+ (strlen pre)))))))))

(defun AP:ConnectHubs (space rows hubs / endBlk srcName sigType srcPt port dist
                                         bestHub bestPort bestDist used routePts
                                         pline ruleName count skipped)
  (setq count   0
        skipped 0)
  (foreach row rows
    (setq endBlk (car (reverse row)))
    (foreach src (caddr endBlk)
      (setq srcName (car src))
      (if (wcmatch srcName "* OUT")
        (progn
          ;; "ANALOG OUT" -> type "ANALOG"
          (setq sigType  (substr srcName 1 (- (strlen srcName) 4))
                srcPt    (cdr src)
                bestHub  nil
                bestPort nil
                bestDist nil)
          ;; Pick the hub whose first free matching input is closest
          (foreach hub hubs
            (if (setq port (AP:HubFirstFree hub sigType used))
              (progn
                (setq dist (distance (list (car srcPt) (cadr srcPt))
                                     (list (cadr port) (caddr port))))
                (if (or (not bestDist) (< dist bestDist))
                  (setq bestHub  hub
                        bestPort port
                        bestDist dist)))))
          (if (and bestPort
                   (setq routePts (AP:ComputeOrthogonalRoute srcPt (cdr bestPort) *AP:STUB-LEN*)))
            (progn
              (setq pline    (AP:CreateLWPolyline space routePts (AP:LayerForType sigType))
                    ruleName (strcat srcName ">" (car bestPort))
                    used     (cons (cons (cadddr bestHub) (car bestPort)) used)
                    count    (1+ count))
              (AP:TagLine pline (cadddr endBlk) (cadddr bestHub) ruleName))
            (setq skipped (1+ skipped)))))))
  (list count skipped))

;; ----------------------------------------------------------------------------
;; 4. GEOMETRY ROUTING ENGINE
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
;; 5. ACTIVE-X POLYLINE GENERATOR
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
;; 5A. LINE TAGGING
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
;; 5B. OLD LINE CLEANUP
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
;; 6. MASTER COMMAND
;; ----------------------------------------------------------------------------
(defun C:AVCONNECT ( / olderr doc space ss items rows rule row total removed markStarted
                       hubs hubResult)
  (setq olderr      *error*
        doc         (vla-get-ActiveDocument (vlax-get-acad-object))
        space       (vla-get-ModelSpace doc)
        total       0)

  (setq *error*
         (lambda (msg)
           (if markStarted (vla-EndUndoMark doc))
           (setq *error* olderr)
           (if (not (member msg '("Function cancelled" "quit / exit abort")))
             (princ (strcat "\nAVCONNECT Error: " msg)))
           (princ)))

;; Prompt for selection (supports pre-selection); order does not matter
  (if (setq ss (ssget "_I" '((0 . "INSERT"))))
    (princ "\nUsing pre-selected blocks.")
    (progn
      (princ "\nSelect blocks to connect: ")
      (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)

  (if ss
    (progn
      (vla-StartUndoMark doc)
      (setq markStarted T)

      (setq items (AP:BuildRowItems ss))

;; Remove old AVCONNECT lines that touch any selected block, then redraw
      (setq removed (AP:DeleteTaggedLines (mapcar 'cadddr items)))

;; Split hubs out so they are never grouped into a row
      (setq hubs  (vl-remove-if-not '(lambda (x) (nth 4 x)) items)
            items (vl-remove-if '(lambda (x) (nth 4 x)) items))

      (setq rows (AP:GroupRows items *AP:ROW-TOL*))

      (foreach rule *AP:RULES*
        (foreach row rows
          (setq total (+ total (AP:ConnectRow space row (car rule) (cdr rule))))))

;; Connect the last block of each row to the nearest selected hub
      (if hubs
        (setq hubResult (AP:ConnectHubs space rows hubs)))

      (vla-EndUndoMark doc)
      (setq markStarted nil)
      (if (> removed 0)
        (princ (strcat "\nRemoved " (itoa removed) " old connection(s).")))
      (princ (strcat "\nRouted " (itoa total) " connection(s) across "
                     (itoa (length rows)) " row(s)."))
      (if hubResult
        (progn
          (princ (strcat "\nConnected " (itoa (car hubResult)) " row(s) to "
                         (itoa (length hubs)) " hub(s)."))
          (if (> (cadr hubResult) 0)
            (princ (strcat "\nSkipped " (itoa (cadr hubResult))
                           " row output(s): no free matching hub input."))))))
    (princ "\nNo blocks selected."))

  (setq *error* olderr)
  (princ))