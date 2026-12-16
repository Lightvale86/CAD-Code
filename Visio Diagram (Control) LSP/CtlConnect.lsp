;;; ============================================================================
;;; CtlConnect.lsp
;;; Command: CTLCONNECT
;;; Draws a line from each P_<SIGNAL>_OUT_n to the P_<SIGNAL>_IN_n it feeds, as
;;; named by the hidden SRC_<SIGNAL>_n attributes CTLGRID writes
;;; ("FROM|P_<SIGNAL>_OUT_n"), with a CTL TAG pill at each end naming the far
;;; end. Left-edge runs use nested lanes. Needs CtlCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (block names, signal layers, lanes, xdata app) are in CtlCommon.lsp.
;; ----------------------------------------------------------------------------
(setq *CC:PILL-DIST* 12.0) ; Distance along the line from each port to its pill's insertion point

;; ----------------------------------------------------------------------------
;; 2. CTLCOMMON CHECK
;; Loads CtlCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun CC:CheckCommon (/ path)
  (if (and (not *CL:COMMON-LOADED*)
           (setq path (findfile "CtlCommon.lsp")))
    (load path nil))
  (if *CL:COMMON-LOADED*
    T
    (progn
      (princ "\nCTLCONNECT needs CtlCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. EQUIPMENT READING
;; Item per block: (TAG handle ports srcs effName name labels). ports from
;; CL:BuildBlockCache ("P_IR_OUT_1" . pt); srcs are (inTag FROM outTag), one per
;; filled SRC_<SIGNAL>_n; labels are (("P_IR_OUT_1" . text) ...).
;; ----------------------------------------------------------------------------
;; Attribute text for tag (ALL CAPS) on obj, trimmed, or nil when missing.
(defun CC:GetAtt (obj tag / val)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (= (strcase (vla-get-TagString a)) tag)
      (setq val (vl-string-trim " " (vla-get-TextString a)))))
  val)

;; Input port tag for a SRC tag ("SRC_IR_2" -> "P_IR_IN_2"), or nil when atag is not one.
(defun CC:SrcPort (atag / parts)
  (setq parts (reverse (CL:Split (substr atag 5) "_")))
  (if (and (wcmatch atag "SRC_*_*") (CL:PosInt (car parts)) (cdr parts))
    (strcat "P_" (CL:Join (reverse (cdr parts)) "_") "_IN_" (car parts))))

;; Returns the item, or nil when EQUIP_TAG is blank.
(defun CC:EquipItem (ename / obj tag atag txt in parts srcs labels)
  (setq obj (vlax-ename->vla-object ename)
        tag (CC:GetAtt obj "EQUIP_TAG"))
  (foreach a (vlax-invoke obj 'GetAttributes)
    (setq atag (strcase (vla-get-TagString a))
          txt  (vl-string-trim " " (vla-get-TextString a)))
    (if (CL:ParsePort atag) (setq labels (cons (cons atag txt) labels)))
    ;; SRC_IR_2 = "SIPA 1|P_IR_OUT_2" -> ("P_IR_IN_2" "SIPA 1" "P_IR_OUT_2")
    (if (and (setq in (CC:SrcPort atag))
             (= (length (setq parts (CL:Split txt "|"))) 2))
      (setq srcs (cons (list in (strcase (vl-string-trim " " (car parts))) (strcase (vl-string-trim " " (cadr parts))))
                       srcs))))
  (if (and tag (/= tag ""))
    (list (strcase tag) (CL:Handle ename) (CL:BuildBlockCache ename) (reverse srcs) (CL:EffName ename)
          (cond ((CC:GetAtt obj "EQUIP_NAME")) ("")) labels)))

;; ----------------------------------------------------------------------------
;; 3B. PAIRING
;; Matches each SRC to its FROM block's OUT port. Returns (pairs skipped).
;; Pair: (outPt inPt signal fromHandle toHandle label outPill inPill).
;; ----------------------------------------------------------------------------
;; Pill at the controller end: the device's name, else its tag.
(defun CC:DevPill (to) (if (/= (nth 5 to) "") (nth 5 to) (car to)))

;; Pill at the device end: the controller port's label. A bare number gets its signal
;; word in front ("1" -> "IR 1"); a blank label shows signal and number.
(defun CC:PortPill (from outTag / lbl p)
  (setq lbl (cond ((cdr (assoc outTag (nth 6 from)))) (""))
        p   (CL:ParsePort outTag))
  (cond
    ((= lbl "") (strcat (car p) " " (itoa (caddr p))))
    ((CL:PosInt lbl) (strcat (car p) " " lbl))
    (T lbl)))

(defun CC:PairPorts (items / from f op sig outPt inPt lbl why pairs skipped)
  (foreach to items
    (foreach src (cadddr to)
      (setq from  (vl-remove-if-not '(lambda (x) (= (car x) (cadr src))) items)
            f     (car from)
            sig   (car (CL:ParsePort (car src)))
            op    (CL:ParsePort (caddr src))
            outPt (if (= (length from) 1) (cdr (assoc (caddr src) (caddr f))))
            inPt  (cdr (assoc (car src) (caddr to)))
            lbl   (strcat (cadr src) " " (caddr src) " > " (car to) " " (car src))
            why   (cond
                    ((not from) (strcat (cadr src) " is not selected"))
                    ((cdr from) (strcat "more than one selected block is tagged " (cadr src)))
                    ((not (and op (= (cadr op) "OUT") (= (car op) sig))) (strcat "FROM port is not a P_" sig "_OUT_n tag"))
                    ((not outPt) "no such port on the FROM block")
                    ((not inPt) "no such port on this block")))
      (if why
        (setq skipped (cons (strcat lbl ": " why) skipped))
        (setq pairs (cons (list outPt inPt sig (cadr f) (cadr to) lbl
                                (CC:DevPill to) (CC:PortPill f (caddr src)))
                          pairs)))))
  (list (reverse pairs) (reverse skipped)))

;; ----------------------------------------------------------------------------
;; 4. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. PILLS
;; Inserts a CTL TAG with its LABEL at dist along pline, on the line's layer,
;; tagged like the line plus "PILL" so a rerun deletes it. Skipped when the
;; drawing has no CTL TAG block.
;; ----------------------------------------------------------------------------
(defun CC:Pill (space pline dist text tags / pt obj)
  (if (and (tblsearch "BLOCK" *CL:TAG-NAME*)
           (setq pt (vlax-curve-getPointAtDist pline dist)))
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point pt) *CL:TAG-NAME* 1.0 1.0 1.0 0.0))
      (vla-put-Layer obj (vla-get-Layer pline))
      (foreach a (vlax-invoke obj 'GetAttributes)
        (if (= (strcase (vla-get-TagString a)) "LABEL") (vla-put-TextString a text)))
      (CL:PutXdata (vlax-vla-object->ename obj) *CL:XDATA-APP* (append tags '("PILL"))))))

;; ----------------------------------------------------------------------------
;; 4B. ONE RUN
;; Draws pts on the pair's signal layer, tagged (fromHandle toHandle), with a pill
;; near each end. Uses CC:DrawPairs' drawn, count and unknown.
;; ----------------------------------------------------------------------------
(defun CC:DrawRun (space pr pts / lay pline tags len d)
  (if (not (CL:KnownSignal (nth 2 pr)))
    (setq unknown (cons (strcat (nth 5 pr) ": signal " (nth 2 pr) " has no layer") unknown)))
  (setq lay   (CL:LayerForSignal (nth 2 pr))
        pline (CL:CreateLWPolyline space pts lay)
        tags  (list (nth 3 pr) (nth 4 pr))
        len   (vlax-curve-getDistAtParam pline (vlax-curve-getEndParam pline))
        ;; Short lines put each pill a third of the way in
        d     (min *CC:PILL-DIST* (/ len 3.0)))
  (CL:PutXdata (vlax-vla-object->ename pline) *CL:XDATA-APP* tags)
  (CC:Pill space pline d (nth 6 pr) tags)
  (CC:Pill space pline (- len d) (nth 7 pr) tags)
  (setq drawn (cons pts drawn)
        count (1+ count)))

;; ----------------------------------------------------------------------------
;; 4C. NESTED LANES AND DRAWING
;; Runs with both ports on a left edge go out to their own vertical lane left of
;; the column, the shortest run on the inner lane so nested runs never cross.
;; Other runs use CL:ComputeClearRoute. Returns (count failed unknown).
;; ----------------------------------------------------------------------------
(defun CC:DrawPairs (space pairs names / boxes left other colX b x z i pts drawn count failed unknown)
  (setq boxes (CL:BlockBoxes names)
        count 0)
  (foreach pr pairs
    (if (and (= -1 (CL:PortSide (car pr) (CL:BoxAt (car pr) boxes) (car (cadr pr))))
             (= -1 (CL:PortSide (cadr pr) (CL:BoxAt (cadr pr) boxes) (car (car pr)))))
      (setq left (cons pr left))
      (setq other (cons pr other))))
  ;; Column edge: leftmost box edge of any lane run's block
  (foreach pr left
    (foreach pt (list (car pr) (cadr pr))
      (setq b    (CL:BoxAt pt boxes)
            x    (if b (caar b) (car pt))
            colX (if colX (min colX x) x))))
  ;; Shortest vertical span first (inner lane); vl-sort-i keeps equal spans
  (setq left (mapcar '(lambda (n) (nth n left))
                     (vl-sort-i (mapcar '(lambda (pr) (abs (- (cadr (car pr)) (cadr (cadr pr))))) left) '<))
        i    0)
  (foreach pr left
    (setq x   (- colX *CL:STUB-LEN* (* i *CL:LANE-STEP*))
          z   (caddr (car pr))
          pts (CL:CleanPts (list (car pr) (list x (cadr (car pr)) z) (list x (cadr (cadr pr)) z) (cadr pr)))
          i   (1+ i))
    (CC:DrawRun space pr pts))
  (foreach pr (reverse other)
    (if (setq pts (CL:ComputeClearRoute (car pr) (cadr pr) *CL:STUB-LEN* boxes drawn))
      (CC:DrawRun space pr pts)
      (setq failed (cons (nth 5 pr) failed))))
  (list count (reverse failed) (reverse unknown)))

;; ----------------------------------------------------------------------------
;; 4D. OLD LINE CLEANUP
;; Deletes CTLCONNECT lines and pills into a selected block, or with either end gone.
;; Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun CC:DeleteOldLines (handles)
  (if handles
    (CL:DeleteTagged *CL:XDATA-APP*
                     '(lambda (vals) ; vals = (from to) or (from to "PILL")
                        (or (member (cadr vals) handles)
                            (not (CL:LiveEnt (car vals)))
                            (not (CL:LiveEnt (cadr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 5. CONNECT AND MASTER COMMAND
;; CC:Run connects the blocks in ss inside its own undo mark and prints the
;; report. CTLGRID calls it on the blocks it just placed; CTLCONNECT on a selection.
;; ----------------------------------------------------------------------------
(defun CC:Run (ss / olderr markStarted space i e x hs items names untagged removed res drawn)
  (CL:StartCmd "CTLCONNECT")
  (setq space    (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        i        0
        untagged 0)
  ;; Any block with an EQUIP_TAG is control equipment
  (repeat (sslength ss)
    (setq e (ssname ss i)
          i (1+ i))
    (cond
      ;; Pills from an earlier run are not equipment
      ((= (CL:EffName e) (strcase *CL:TAG-NAME*)))
      ((setq x (CC:EquipItem e))
       (setq items (cons x items)
             hs    (cons (cadr x) hs)
             names (if (member (nth 4 x) names) names (cons (nth 4 x) names))))
      (T (setq untagged (1+ untagged)))))

  (setq removed (CC:DeleteOldLines hs)
        res     (CC:PairPorts items)
        drawn   (CC:DrawPairs space (car res) names))
  (CL:EndCmd)

  (if (> removed 0)
    (princ (strcat "\nRemoved " (itoa removed) " old line(s) and pill(s).")))
  (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) between " (itoa (length items)) " block(s)."))
  (if (and (> (car drawn) 0) (not (tblsearch "BLOCK" *CL:TAG-NAME*)))
    (princ (strcat "\nNo " *CL:TAG-NAME* " block in this drawing, so no pills were added.")))
  (if (cadr drawn)
    (progn
      (princ (strcat "\nCould not route " (itoa (length (cadr drawn))) " line(s):"))
      (foreach f (cadr drawn) (princ (strcat "\n  " f)))))
  (if (caddr drawn)
    (progn
      (princ "\nDrawn on the current layer:")
      (foreach f (caddr drawn) (princ (strcat "\n  " f)))))
  (if (> untagged 0)
    (princ (strcat "\nIgnored " (itoa untagged) " block(s) with no EQUIP_TAG (not control equipment).")))
  (if (cadr res)
    (progn
      (princ (strcat "\nSkipped " (itoa (length (cadr res))) " connection(s):"))
      (foreach s (cadr res) (princ (strcat "\n  " s)))))
  (princ))

;; Manual run: load check, then selection (supports pre-selection).
(defun C:CTLCONNECT (/ ss)
  (cond
    ((not (CC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect control blocks to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)
  (cond
    (ss (CC:Run ss))
    (*CL:COMMON-LOADED* (princ "\nNo blocks selected.")))
  (princ))

(princ)
