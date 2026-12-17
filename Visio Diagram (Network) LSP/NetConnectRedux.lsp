;;; ============================================================================
;;; NetConnectRedux.lsp
;;; Command: NETCONNECT
;;; Draws a line from each SWITCH P_PORT_OUT_n to the DEVICE whose hidden
;;; NET_SWITCH / NET_PORT name it, on its NET_SIGNAL layer, plus the fixed router
;;; links (SWITCH N port 1 <-> router uplink N, modem LAN <-> router WAN), with a
;;; NET TAG pill at each switch, router and device end. Needs NetCommonRedux.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (block names, signal layers, routing, xdata app) are in NetCommonRedux.lsp.
;; ----------------------------------------------------------------------------
(setq *NC:PILL-DIST* 12.0) ; Distance along the line from each port to its pill's insertion point

;; ----------------------------------------------------------------------------
;; 2. NETCOMMONREDUX CHECK
;; Loads NetCommonRedux.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun NC:CheckCommon (/ path)
  (if (and (not *NT:COMMON-LOADED*)
           (setq path (findfile "NetCommonRedux.lsp")))
    (load path nil))
  (if *NT:COMMON-LOADED*
    T
    (progn
      (princ "\nNETCONNECT needs NetCommonRedux.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. EQUIPMENT READING
;; Item per block: (type handle ports atts name statePorts info).
;; type from *NT:BLOCKS*; ports from NT:BuildBlockCache ("PORT OUT 3" . pt);
;; atts (("TAG" . text) ...); name is a switch's filled EQUIP_NAME_n or a device's
;; EQUIP_NAME; statePorts is a switch's PORT AMOUNT; info is NETGRID's xdata.
;; ----------------------------------------------------------------------------
;; Port key for a P_ tag, as NT:BuildBlockCache names it: "P_PORT_OUT_3" -> "PORT OUT 3".
(defun NC:PortKey (tag) (vl-string-translate "_" " " (substr tag 3)))

;; SWITCH state: the first dynamic property whose value is a *NT:SWITCH-STATES* state, or nil.
(defun NC:SwitchState (obj / st v)
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (setq v (vl-princ-to-string (vlax-get p 'Value)))
    (if (and (not st) (NT:StatePorts v)) (setq st v)))
  st)

;; Returns the item, or nil when the block is not in *NT:BLOCKS*.
(defun NC:EquipItem (ename / obj kind atts st name)
  (setq obj  (vlax-ename->vla-object ename)
        kind (NT:KindOf (NT:EffName ename)))
  (if kind
    (progn
      (foreach a (vlax-invoke obj 'GetAttributes)
        (setq atts (cons (cons (strcase (vla-get-TagString a)) (vl-string-trim " " (vla-get-TextString a))) atts)))
      (if (= kind "SWITCH")
        (setq st   (NC:SwitchState obj)
              name (if st (cdr (assoc (NT:NameTag st) atts))))
        (setq name (cdr (assoc "EQUIP_NAME" atts))))
      (list kind (NT:Handle ename) (NT:BuildBlockCache ename) atts (cond (name) (""))
            (if st (NT:StatePorts st)) (NT:GetXdataStrings ename *NT:INFO-APP*)))))

;; ----------------------------------------------------------------------------
;; 3B. PAIRING
;; Returns (pairs skipped). Pair: (outPt inPt layer fromHandle toHandle label
;; outPill inPill); a nil pill text places no pill. skipped = report strings.
;; ----------------------------------------------------------------------------
;; Switch-end pill for device d: NETGRID's PORT LABEL, else EQUIP_NAME in capitals.
(defun NC:SwitchPill (d / lbl)
  (setq lbl (caddr (nth 6 d)))
  (if (and lbl (/= lbl "")) lbl (strcase (nth 4 d))))

;; Items of type kind.
(defun NC:OfKind (items kind) (vl-remove-if-not '(lambda (x) (= (car x) kind)) items))

;; Device runs: NET_SWITCH names a switch's filled EQUIP_NAME_n, NET_PORT its P_PORT_OUT_n.
(defun NC:DevicePairs (items / sws swn port sw outPt inPt lbl why pairs skipped)
  (setq sws (NC:OfKind items "SWITCH"))
  (foreach d (NC:OfKind items "DEVICE")
    (setq swn   (strcase (cond ((cdr (assoc "NET_SWITCH" (nth 3 d)))) ("")))
          port  (NT:PosInt (cdr (assoc "NET_PORT" (nth 3 d))))
          sw    (vl-remove-if-not '(lambda (s) (and (/= swn "") (= (strcase (nth 4 s)) swn))) sws)
          outPt (if (and port (= (length sw) 1))
                  (cdr (assoc (strcat "PORT OUT " (itoa port)) (nth 2 (car sw)))))
          inPt  (cdr (assoc "NETWORK" (nth 2 d)))
          lbl   (strcat swn " PORT " (if port (itoa port) "?") " > " (nth 4 d))
          why   (cond
                  ((= swn "") "NET_SWITCH is blank")
                  ((not port) "NET_PORT is not a number")
                  ((not sw) (strcat swn " is not selected"))
                  ((cdr sw) (strcat "more than one selected switch is named " swn))
                  ((not (nth 5 (car sw))) "the switch's PORT AMOUNT state could not be read")
                  ((> port (nth 5 (car sw))) "the port is above the switch's PORT AMOUNT")
                  ((not outPt) "no P_PORT_OUT point for that port")
                  ((not inPt) "no P_NETWORK point on the device")))
    (if why
      (setq skipped (cons (strcat lbl ": " why) skipped))
      (setq pairs (cons (list outPt inPt (NT:LayerForSignal (NT:SignalOr (cdr (assoc "NET_SIGNAL" (nth 3 d)))))
                              (cadr (car sw)) (cadr d) lbl
                              (NC:SwitchPill d)
                              ;; Device end shows the switch's port text ("Port 3")
                              (cond ((cdr (assoc (strcat "P_PORT_OUT_" (itoa port)) (nth 3 (car sw)))))
                                    ((strcat "Port " (itoa port)))))
                        pairs))))
  (list (reverse pairs) (reverse skipped)))

;; Fixed router links: SWITCH N port 1 -> router uplink N (pills: switch name at the
;; router, "ROUTER" at the switch); modem LAN -> router WAN with no pills.
(defun NC:RouterPairs (items / sws routers modems r m n outPt inPt lbl why pairs skipped)
  (setq sws     (NC:OfKind items "SWITCH")
        routers (NC:OfKind items "ROUTER")
        modems  (NC:OfKind items "MODEM"))
  (cond
    ((and (or sws modems) (not routers))
     (setq skipped (list "Router links: no ROUTER selected")))
    ((cdr routers)
     (setq skipped (list "Router links: more than one ROUTER selected")))
    (routers
     (setq r (car routers))
     (foreach s sws
       (setq n     (NT:NameNum (nth 4 s))
             lbl   (strcat "ROUTER > " (nth 4 s))
             outPt (if n (cdr (assoc (NC:PortKey (strcat *NT:ROUTER-UPLINK* (itoa n))) (nth 2 r))))
             inPt  (cdr (assoc (strcat "PORT OUT " (itoa *NT:UPLINK-PORT*)) (nth 2 s)))
             why   (cond
                     ((= (nth 4 s) "") "the switch's name is blank")
                     ((not n) "the switch name has no number")
                     ((cdr (vl-remove-if-not '(lambda (o) (= (NT:NameNum (nth 4 o)) n)) sws))
                      (strcat "more than one selected switch has number " (itoa n)))
                     ((not outPt) (strcat "no " *NT:ROUTER-UPLINK* (itoa n) " on the router"))
                     ((not inPt) (strcat "no P_PORT_OUT_" (itoa *NT:UPLINK-PORT*) " on the switch"))))
       (if why
         (setq skipped (cons (strcat lbl ": " why) skipped))
         (setq pairs (cons (list outPt inPt (NT:LayerForSignal *NT:DEFAULT-SIGNAL*) (cadr r) (cadr s) lbl
                                 (nth 4 s) "ROUTER")
                           pairs))))
     (cond
       ((cdr modems) (setq skipped (cons "MODEM > ROUTER: more than one MODEM selected" skipped)))
       (modems
        (setq m     (car modems)
              outPt (cdr (assoc (NC:PortKey *NT:MODEM-LAN*) (nth 2 m)))
              inPt  (cdr (assoc (NC:PortKey *NT:ROUTER-WAN*) (nth 2 r))))
        (cond
          ((not outPt) (setq skipped (cons (strcat "MODEM > ROUTER: no " *NT:MODEM-LAN* " on the modem") skipped)))
          ((not inPt) (setq skipped (cons (strcat "MODEM > ROUTER: no " *NT:ROUTER-WAN* " on the router") skipped)))
          (T (setq pairs (cons (list outPt inPt (NT:LayerForSignal *NT:DEFAULT-SIGNAL*) (cadr m) (cadr r)
                                     "MODEM > ROUTER" nil nil)
                               pairs))))))))
  (list (reverse pairs) (reverse skipped)))

;; ----------------------------------------------------------------------------
;; 4. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. PILLS
;; Inserts a NET TAG with its LABEL at pt on layer, tagged like the line plus
;; "PILL" so a rerun deletes it. Skipped when text or pt is nil or the drawing
;; has no NET TAG block.
;; ----------------------------------------------------------------------------
(defun NC:Pill (space pt layer text tags / obj)
  (if (and text pt (tblsearch "BLOCK" *NT:TAG-NAME*))
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point pt) *NT:TAG-NAME* 1.0 1.0 1.0 0.0))
      (vla-put-Layer obj layer)
      (foreach a (vlax-invoke obj 'GetAttributes)
        (if (= (strcase (vla-get-TagString a)) "LABEL") (vla-put-TextString a text)))
      (NT:PutXdata (vlax-vla-object->ename obj) *NT:XDATA-APP* (append tags '("PILL"))))))

;; Point *NC:PILL-DIST* out from port pt on its block's open side (toward other when unknown).
(defun NC:OffPort (pt other boxes / side)
  (setq side (NT:PortSide pt (NT:BoxAt pt boxes) (car other)))
  (list (+ (car pt) (* side *NC:PILL-DIST*)) (cadr pt) (caddr pt)))

;; ----------------------------------------------------------------------------
;; 4B. DRAWING
;; Routes each pair clear of the selected blocks' kinds and earlier lines, on its
;; signal layer, tagged (fromHandle toHandle), with a pill near each end. No arrows.
;; A run that cannot be routed still gets both pills, out from its ports.
;; ----------------------------------------------------------------------------
(defun NC:DrawPairs (space pairs names / boxes drawn pts pline tags len d count failed)
  (setq boxes (NT:BlockBoxes names)
        count 0)
  (foreach pr pairs
    (setq tags (list (nth 3 pr) (nth 4 pr)))
    (if (setq pts (NT:ComputeClearRoute (car pr) (cadr pr) *NT:STUB-LEN* boxes drawn))
      (progn
        (setq pline (NT:CreateLWPolyline space pts (nth 2 pr))
              len   (vlax-curve-getDistAtParam pline (vlax-curve-getEndParam pline))
              ;; Short lines put each pill a third of the way in
              d     (min *NC:PILL-DIST* (/ len 3.0)))
        (NT:PutXdata (vlax-vla-object->ename pline) *NT:XDATA-APP* tags)
        (NC:Pill space (vlax-curve-getPointAtDist pline d) (nth 2 pr) (nth 6 pr) tags)
        (NC:Pill space (vlax-curve-getPointAtDist pline (- len d)) (nth 2 pr) (nth 7 pr) tags)
        (setq drawn (cons pts drawn)
              count (1+ count)))
      (progn
        (NC:Pill space (NC:OffPort (car pr) (cadr pr) boxes) (nth 2 pr) (nth 6 pr) tags)
        (NC:Pill space (NC:OffPort (cadr pr) (car pr) boxes) (nth 2 pr) (nth 7 pr) tags)
        (setq failed (cons (nth 5 pr) failed)))))
  (list count (reverse failed)))

;; ----------------------------------------------------------------------------
;; 4C. OLD LINE CLEANUP
;; Deletes NETCONNECT lines and pills into a selected block, or with either end
;; gone. NETGRID's pill-only pills carry no NETCONNECT tag, so they stay.
;; Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun NC:DeleteOldLines (handles)
  (if handles
    (NT:DeleteTagged *NT:XDATA-APP*
                     '(lambda (vals) ; vals = (from to) or (from to "PILL")
                        (or (member (cadr vals) handles)
                            (not (NT:LiveEnt (car vals)))
                            (not (NT:LiveEnt (cadr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 5. CONNECT AND MASTER COMMAND
;; NC:Run connects the blocks in ss inside its own undo mark and prints the
;; report. NETGRID calls it on the blocks it just placed; NETCONNECT on a selection.
;; ----------------------------------------------------------------------------
(defun NC:Run (ss / olderr markStarted space i e x hs items names other removed dev rtr pairs drawn)
  (NT:StartCmd "NETCONNECT")
  (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        i     0
        other 0)
  (repeat (sslength ss)
    (setq e (ssname ss i)
          i (1+ i))
    (cond
      ;; Pills are not equipment
      ((= (NT:EffName e) (strcase *NT:TAG-NAME*)))
      ((setq x (NC:EquipItem e))
       (setq items (cons x items)
             hs    (cons (cadr x) hs)
             names (if (member (NT:EffName e) names) names (cons (NT:EffName e) names))))
      (T (setq other (1+ other)))))
  (setq items   (reverse items)
        removed (NC:DeleteOldLines hs)
        rtr     (NC:RouterPairs items)
        dev     (NC:DevicePairs items)
        pairs   (append (car rtr) (car dev))
        drawn   (NC:DrawPairs space pairs names))
  (NT:EndCmd)

  (if (> removed 0)
    (princ (strcat "\nRemoved " (itoa removed) " old line(s) and pill(s).")))
  (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) between " (itoa (length items)) " block(s)."))
  (if (and pairs (not (tblsearch "BLOCK" *NT:TAG-NAME*)))
    (princ (strcat "\nNo " *NT:TAG-NAME* " block in this drawing, so no pills were added.")))
  (if (cadr drawn)
    (progn
      (princ (strcat "\nCould not route " (itoa (length (cadr drawn))) " line(s); their pills were still placed:"))
      (foreach f (cadr drawn) (princ (strcat "\n  " f)))))
  (if (> other 0)
    (princ (strcat "\nIgnored " (itoa other) " block(s) that are not in *NT:BLOCKS*.")))
  (if (or (cadr rtr) (cadr dev))
    (progn
      (princ (strcat "\nSkipped " (itoa (+ (length (cadr rtr)) (length (cadr dev)))) " connection(s):"))
      (foreach s (append (cadr rtr) (cadr dev)) (princ (strcat "\n  " s)))))
  (princ))

;; Manual run: load check, then selection (supports pre-selection).
(defun C:NETCONNECT (/ ss)
  (cond
    ((not (NC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect network blocks to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)
  (cond
    (ss (NC:Run ss))
    (*NT:COMMON-LOADED* (princ "\nNo blocks selected.")))
  (princ))

(princ)
