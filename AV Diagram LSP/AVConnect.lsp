;;; ============================================================================
;;; AVConnect.lsp (Modern ActiveX Rewrite)
;;; Command: AVCONNECT
;;; Groups blocks into rows by insertion point Y, sorts each row left to right,
;;; and routes a polyline from each block's
;;; OUT point to the IN point of its right-hand neighbor.
;;; ============================================================================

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

;; ----------------------------------------------------------------------------
;; 2. AVCOMMON CHECK
;; Loads AVCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun AC:CheckCommon (/ path)
  (if (and (not *AP:COMMON-LOADED*)
           (setq path (findfile "AVCommon.lsp")))
    (load path nil))
  (if *AP:COMMON-LOADED*
    T
    (progn
      (princ "\nAVCONNECT needs AVCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3A. ROW GROUPING
;; ----------------------------------------------------------------------------
;; Sorts a list of items by the value at position idx, using pred ('< or '>).
;; Uses vl-sort-i so items with equal values are never dropped.
(defun AP:SortItems (items idx pred / keys)
  (setq keys (mapcar '(lambda (x) (nth idx x)) items))
  (mapcar '(lambda (n) (nth n items)) (vl-sort-i keys pred)))

;; Builds one item per dynamic or hub block: (insX insY ports handle isHub)
;; ports = that block's (NAME . WCS point) list, built with the existing cache
;; function one block at a time. Blocks without ports stay in the list so they
;; still count as a neighbor. Other static blocks are skipped.
;; handle = the block's entity handle (DXF 5). Handles stay the same between
;; sessions, so they are used to tag the lines that connect blocks.
;; isHub = T when the block's effective name is in *AP:HUB-NAMES*, else nil.
(defun AP:BuildRowItems (ss / i ename obj d ip isHub items)
  (setq i 0)
  (repeat (sslength ss)
    (setq ename (ssname ss i)
          obj   (vlax-ename->vla-object ename))
    ;; Hubs are static blocks, so let them through by name
    (setq isHub (AP:IsBlockNamed ename *AP:HUB-NAMES*))
    (if (or isHub (= :vlax-true (vla-get-IsDynamicBlock obj)))
      (setq d     (entget ename)
            ip    (trans (cdr (assoc 10 d)) (cdr (assoc 210 d)) 0)
            items (cons (list (car ip) (cadr ip) (AP:BuildBlockCache ename)
                              (cdr (assoc 5 d)) isHub)
                        items)))    
    (setq i (1+ i)))
  (reverse items))

;; Groups items into rows by insertion Y (within tol of the row's top block),
;; then sorts each row left to right by insertion X. Rows run top to bottom.
(defun AP:GroupRows (items tol / sorted rows row refY)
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
;; nearest free "TYPE IN #" input on any selected hub (e.g. "ANALOG OUT" to
;; "ANALOG IN 2"). Rows run top to bottom. Each hub fills its inputs in number
;; order. Returns (connected skipped).
;; ----------------------------------------------------------------------------
;; Returns the lowest-numbered free "TYPE IN #" port on a hub, or nil.
;; used = list of (hub handle . port name) already connected this run.
(defun AP:HubFirstFree (hub sigType used / pre free)
  (setq pre (strcat sigType " IN"))
  (foreach port (caddr hub)
    (if (and (wcmatch (car port) (strcat pre " #*"))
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
                   ;; Stub stops halfway to the hub when the gap is under 2 stubs
                   (setq routePts (AP:ComputeOrthogonalRoute srcPt (cdr bestPort) (min *AP:STUB-LEN* (/ (abs (- (cadr bestPort) (car srcPt))) 2.0)))))
            (progn
              (setq pline    (AP:CreateLWPolyline space routePts (AP:LayerForType sigType))
                    ruleName (strcat srcName ">" (car bestPort))
                    used     (cons (cons (cadddr bestHub) (car bestPort)) used)
                    count    (1+ count))
              (AP:TagLine pline (cadddr endBlk) (cadddr bestHub) ruleName))
            (setq skipped (1+ skipped)))))))
  (list count skipped))

;; ----------------------------------------------------------------------------
;; 4. MASTER COMMAND
;; ----------------------------------------------------------------------------
(defun C:AVCONNECT ( / olderr space ss items rows total removed markStarted
                       hubs hubResult)
  (setq total 0)

;; Load check, then selection (supports pre-selection); order does not matter
  (cond
    ((not (AC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect blocks to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)

  (if ss
    (progn
      (AP:StartCmd "AVCONNECT")
      (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object))))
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

      (AP:EndCmd)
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
    (if *AP:COMMON-LOADED* (princ "\nNo blocks selected.")))

  (princ))