;;; ============================================================================
;;; VidConnectRedux.lsp
;;; Command: VIDCONNECT
;;; Draws a line from each P_OUT_n to the P_IN_n it feeds, as named by the hidden
;;; SRC_n attributes VIDGRID writes ("FROM|port|SIGNAL"), with a VID TAG pill at
;;; each end naming the far end. Needs VidCommonRedux.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (block names, signal layers, routing, xdata app) are in VidCommonRedux.lsp.
;; ----------------------------------------------------------------------------
(setq *VC:PILL-DIST* 12.0) ; Distance along the line from each port to its pill's insertion point

;; ----------------------------------------------------------------------------
;; 2. VIDCOMMON CHECK
;; Loads VidCommonRedux.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun VC:CheckCommon (/ path)
  (if (and (not *VD:REDUX-LOADED*)
           (setq path (findfile "VidCommonRedux.lsp")))
    (load path nil))
  (if *VD:REDUX-LOADED*
    T
    (progn
      (princ "\nVIDCONNECT needs VidCommonRedux.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. EQUIPMENT READING
;; Item per block: (TAG handle ports srcs effName type location name labels).
;; ports from VD:BuildBlockCache ("IN 1" . pt); srcs are (inputNum FROM fromPort
;; SIGNAL), one per filled SRC_n; type and location from VIDGRID's xdata ("" when
;; missing); labels are (("P_IN_1" . text) ...).
;; ----------------------------------------------------------------------------
;; Attribute text for tag (ALL CAPS) on obj, trimmed, or nil when missing.
(defun VC:GetAtt (obj tag / val)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (= (strcase (vla-get-TagString a)) tag)
      (setq val (vl-string-trim " " (vla-get-TextString a)))))
  val)

;; Splits s at each d: ("A" "B" "C") for "A|B|C".
(defun VC:Split (s d / i out)
  (while (setq i (vl-string-search d s))
    (setq out (cons (substr s 1 i) out)
          s   (substr s (+ i 2))))
  (reverse (cons s out)))

;; Returns the item, or nil when DEVICE_TAG is blank.
(defun VC:EquipItem (ename / obj tag atag txt parts srcs labels info)
  (setq obj  (vlax-ename->vla-object ename)
        tag  (VC:GetAtt obj "DEVICE_TAG")
        info (VD:GetXdataStrings ename *VD:INFO-APP*))
  (foreach a (vlax-invoke obj 'GetAttributes)
    (setq atag (strcase (vla-get-TagString a))
          txt  (vl-string-trim " " (vla-get-TextString a)))
    (if (wcmatch atag "P_*") (setq labels (cons (cons atag txt) labels)))
    ;; SRC_3 = "CABLE BOX 1|1|HDMI" -> (3 "CABLE BOX 1" 1 "HDMI")
    (if (and (wcmatch atag "SRC_#*")
             (= (length (setq parts (VC:Split txt "|"))) 3))
      (setq srcs (cons (list (atoi (substr atag 5)) (strcase (car parts)) (atoi (cadr parts)) (caddr parts))
                       srcs))))
  (if (and tag (/= tag ""))
    (list (strcase tag) (VD:Handle ename) (VD:BuildBlockCache ename) (reverse srcs) (VD:EffName ename)
          (cond ((car info)) ("")) (cond ((cadr info)) ("")) (cond ((VC:GetAtt obj "DEVICE_NAME")) (""))
          labels)))

;; ----------------------------------------------------------------------------
;; 3B. PAIRING
;; Matches each SRC_n to its FROM block's OUT port. Returns (pairs skipped).
;; Pair: (outPt inPt layer fromHandle toHandle label outPill inPill), where the
;; pills are the texts shown at the out end and the in end. skipped = report strings.
;; ----------------------------------------------------------------------------
;; Text for the pill at near's end, naming far: a hub's port label (farTag), a
;; source's name, the room of a device in another location, else far's name.
(defun VC:PillText (near far farTag)
  (cond
    ((= (nth 5 far) "HUB") (cond ((cdr (assoc farTag (nth 8 far)))) (farTag)))
    ((= (nth 5 far) "SOURCE") (nth 7 far))
    ((and (/= (nth 6 far) "") (/= (strcase (nth 6 far)) (strcase (nth 6 near)))) (nth 6 far))
    (T (nth 7 far))))

(defun VC:PairPorts (items / from f outPt inPt lbl why pairs skipped)
  (foreach to items
    (foreach src (cadddr to)
      (setq from  (vl-remove-if-not '(lambda (x) (= (car x) (cadr src))) items)
            f     (car from)
            outPt (if (= (length from) 1)
                    (cdr (assoc (strcat "OUT " (itoa (caddr src))) (caddr f))))
            inPt  (cdr (assoc (strcat "IN " (itoa (car src))) (caddr to)))
            lbl   (strcat (cadr src) " OUT " (itoa (caddr src)) " > " (car to) " IN " (itoa (car src)))
            why   (cond
                    ((not from) (strcat (cadr src) " is not selected"))
                    ((cdr from) (strcat "more than one selected block is tagged " (cadr src)))
                    ((not outPt) "no P_OUT point for that port")
                    ((not inPt) "no P_IN point for that port")))
      (if why
        (setq skipped (cons (strcat lbl ": " why) skipped))
        (setq pairs (cons (list outPt inPt (VD:LayerForSignal (cadddr src)) (cadr f) (cadr to) lbl
                                (VC:PillText f to (strcat "P_IN_" (itoa (car src))))
                                (VC:PillText to f (strcat "P_OUT_" (itoa (caddr src)))))
                          pairs)))))
  (list (reverse pairs) (reverse skipped)))

;; ----------------------------------------------------------------------------
;; 4. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. PILLS
;; Inserts a VID TAG with its LABEL at dist along pline, on the line's layer,
;; tagged like the line plus "PILL" so a rerun deletes it. Skipped when the
;; drawing has no VID TAG block.
;; ----------------------------------------------------------------------------
(defun VC:Pill (space pline dist text tags / pt obj)
  (if (and (tblsearch "BLOCK" *VD:TAG-NAME*)
           (setq pt (vlax-curve-getPointAtDist pline dist)))
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point pt) *VD:TAG-NAME* 1.0 1.0 1.0 0.0))
      (vla-put-Layer obj (vla-get-Layer pline))
      (foreach a (vlax-invoke obj 'GetAttributes)
        (if (= (strcase (vla-get-TagString a)) "LABEL") (vla-put-TextString a text)))
      (VD:PutXdata (vlax-vla-object->ename obj) *VD:XDATA-APP* (append tags '("PILL"))))))

;; ----------------------------------------------------------------------------
;; 4B. DRAWING
;; Routes each pair clear of the selected blocks' kinds and earlier lines, on its
;; signal layer, tagged (fromHandle toHandle), with a pill near each end. No arrows.
;; Lane order comes later.
;; ----------------------------------------------------------------------------
(defun VC:DrawPairs (space pairs names / boxes drawn pts pline tags len d count failed)
  (setq boxes (VD:BlockBoxes names)
        count 0)
  (foreach pr pairs
    (if (setq pts (VD:ComputeClearRoute (car pr) (cadr pr) *VD:STUB-LEN* boxes drawn))
      (progn
        (setq pline (VD:CreateLWPolyline space pts (nth 2 pr))
              tags  (list (nth 3 pr) (nth 4 pr))
              len   (vlax-curve-getDistAtParam pline (vlax-curve-getEndParam pline))
              ;; Short lines put each pill a third of the way in
              d     (min *VC:PILL-DIST* (/ len 3.0)))
        (VD:PutXdata (vlax-vla-object->ename pline) *VD:XDATA-APP* tags)
        (VC:Pill space pline d (nth 6 pr) tags)
        (VC:Pill space pline (- len d) (nth 7 pr) tags)
        (setq drawn (cons pts drawn)
              count (1+ count)))
      (setq failed (cons (nth 5 pr) failed))))
  (list count (reverse failed)))

;; ----------------------------------------------------------------------------
;; 4C. OLD LINE CLEANUP
;; Deletes VIDCONNECT lines and pills into a selected block, or with either end gone.
;; Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun VC:DeleteOldLines (handles)
  (if handles
    (VD:DeleteTagged *VD:XDATA-APP*
                     '(lambda (vals) ; vals = (from to) or (from to "PILL")
                        (or (member (cadr vals) handles)
                            (not (VD:LiveEnt (car vals)))
                            (not (VD:LiveEnt (cadr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 5. CONNECT AND MASTER COMMAND
;; VC:Run connects the blocks in ss inside its own undo mark and prints the
;; report. VIDGRID calls it on the blocks it just placed; VIDCONNECT on a selection.
;; ----------------------------------------------------------------------------
(defun VC:Run (ss / olderr markStarted space i e x hs items names untagged removed res drawn)
  (VD:StartCmd "VIDCONNECT")
  (setq space    (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        i        0
        untagged 0)
  ;; Any block with a DEVICE_TAG is video equipment (hub blocks have model names)
  (repeat (sslength ss)
    (setq e (ssname ss i)
          i (1+ i))
    (cond
      ;; Pills from an earlier run are not equipment
      ((= (VD:EffName e) (strcase *VD:TAG-NAME*)))
      ((setq x (VC:EquipItem e))
       (setq items (cons x items)
             hs    (cons (cadr x) hs)
             names (if (member (nth 4 x) names) names (cons (nth 4 x) names))))
      (T (setq untagged (1+ untagged)))))

  (setq removed (VC:DeleteOldLines hs)
        res     (VC:PairPorts items)
        drawn   (VC:DrawPairs space (car res) names))
  (VD:EndCmd)

  (if (> removed 0)
    (princ (strcat "\nRemoved " (itoa removed) " old line(s) and pill(s).")))
  (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) between " (itoa (length items)) " block(s)."))
  (if (and (> (car drawn) 0) (not (tblsearch "BLOCK" *VD:TAG-NAME*)))
    (princ (strcat "\nNo " *VD:TAG-NAME* " block in this drawing, so no pills were added.")))
  (if (cadr drawn)
    (progn
      (princ (strcat "\nCould not route " (itoa (length (cadr drawn))) " line(s):"))
      (foreach f (cadr drawn) (princ (strcat "\n  " f)))))
  (if (> untagged 0)
    (princ (strcat "\nIgnored " (itoa untagged) " block(s) with no DEVICE_TAG (not video equipment).")))
  (if (cadr res)
    (progn
      (princ (strcat "\nSkipped " (itoa (length (cadr res))) " connection(s):"))
      (foreach s (cadr res) (princ (strcat "\n  " s)))))
  (princ))

;; Manual run: load check, then selection (supports pre-selection).
(defun C:VIDCONNECT (/ ss)
  (cond
    ((not (VC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect video blocks to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)
  (cond
    (ss (VC:Run ss))
    (*VD:REDUX-LOADED* (princ "\nNo blocks selected.")))
  (princ))

;; Last line: set only when the whole file has loaded
(setq *VC:REDUX-LOADED* T)
(princ)
