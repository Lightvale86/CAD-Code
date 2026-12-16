;;; ============================================================================
;;; PowerConnect.lsp
;;; Command: PWRCONNECT
;;; Draws a line from each P_OUT_n to the P_IN_1 it feeds, as named by the hidden
;;; SRC_1 PWRGRID writes ("FROM|outlet|POWER"), with a PWR TAG pill at each end.
;;; No arrows. Needs PowerCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (block names, signal layer, routing, xdata apps) are in PowerCommon.lsp.
;; ----------------------------------------------------------------------------
(setq *PC:PILL-DIST* 12.0)    ; Distance along the line from each port to its pill's insertion point
(setq *PC:PORT-WORD* "Port ") ; Fed-end pill text before the outlet number ("Out " to match the block)

;; ----------------------------------------------------------------------------
;; 2. POWERCOMMON CHECK
;; Loads PowerCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun PC:CheckCommon (/ path)
  (if (and (not *PW:COMMON-LOADED*)
           (setq path (findfile "PowerCommon.lsp")))
    (load path nil))
  (if *PW:COMMON-LOADED*
    T
    (progn
      (princ "\nPWRCONNECT needs PowerCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. EQUIPMENT READING
;; Item per block: (TAG handle ports srcs effName type label name). ports from
;; PW:BuildBlockCache ("IN 1" . pt); srcs are (inputNum FROM outlet SIGNAL), one
;; per filled SRC_n; type and label (LOAD LABEL) from PWRGRID's xdata ("" when missing).
;; ----------------------------------------------------------------------------
;; Attribute text for tag (ALL CAPS) on obj, trimmed, or nil when missing.
(defun PC:GetAtt (obj tag / val)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (= (strcase (vla-get-TagString a)) tag)
      (setq val (vl-string-trim " " (vla-get-TextString a)))))
  val)

;; Splits s at each d: ("A" "B" "C") for "A|B|C".
(defun PC:Split (s d / i out)
  (while (setq i (vl-string-search d s))
    (setq out (cons (substr s 1 i) out)
          s   (substr s (+ i 2))))
  (reverse (cons s out)))

;; Returns the item, or nil when EQUIP_TAG is blank.
(defun PC:EquipItem (ename / obj tag atag txt parts srcs info)
  (setq obj  (vlax-ename->vla-object ename)
        tag  (PC:GetAtt obj "EQUIP_TAG")
        info (PW:GetXdataStrings ename *PW:INFO-APP*))
  (foreach a (vlax-invoke obj 'GetAttributes)
    (setq atag (strcase (vla-get-TagString a))
          txt  (vl-string-trim " " (vla-get-TextString a)))
    ;; SRC_1 = "SURGE PROTECTOR #1|3|POWER" -> (1 "SURGE PROTECTOR #1" 3 "POWER")
    (if (and (wcmatch atag "SRC_#*")
             (= (length (setq parts (PC:Split txt "|"))) 3))
      (setq srcs (cons (list (atoi (substr atag 5)) (strcase (car parts)) (atoi (cadr parts)) (caddr parts))
                       srcs))))
  (if (and tag (/= tag ""))
    (list (strcase tag) (PW:Handle ename) (PW:BuildBlockCache ename) (reverse srcs) (PW:EffName ename)
          (strcase (cond ((car info)) (""))) (cond ((cadr info)) ("")) (cond ((PC:GetAtt obj "EQUIP_NAME")) ("")))))

;; ----------------------------------------------------------------------------
;; 3B. PAIRING
;; Matches each SRC_n to its FROM block's OUT port. Returns (pairs skipped).
;; Pair: (outPt inPt layer fromHandle toHandle label outPill inPill), where the
;; pills are the texts shown at the out end and the in end. skipped = report strings.
;; ----------------------------------------------------------------------------
;; Pill text for one end of a run from f's outlet to fed block to. Outlet end: to's
;; LOAD LABEL, else its name. Fed end: "Port n", or the source's name (Gude to UPS).
(defun PC:PillText (f to outlet outEnd)
  (cond
    (outEnd (if (/= (nth 6 to) "") (nth 6 to) (nth 7 to)))
    ((= (nth 5 f) "SOURCE") (nth 7 f))
    (T (strcat *PC:PORT-WORD* (itoa outlet)))))

(defun PC:PairPorts (items / from f outPt inPt lbl why pairs skipped)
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
                    ((not outPt) "no P_OUT point for that outlet")
                    ((not inPt) "no P_IN point for that input")))
      (if why
        (setq skipped (cons (strcat lbl ": " why) skipped))
        (setq pairs (cons (list outPt inPt (PW:LayerForSignal (cadddr src)) (cadr f) (cadr to) lbl
                                (PC:PillText f to (caddr src) T)
                                (PC:PillText f to (caddr src) nil))
                          pairs)))))
  (list (reverse pairs) (reverse skipped)))

;; ----------------------------------------------------------------------------
;; 4. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. PILLS
;; Inserts a PWR TAG with its LABEL at dist along pline, on the line's layer,
;; tagged like the line plus "PILL" so a rerun deletes it. Skipped when the
;; drawing has no PWR TAG block.
;; ----------------------------------------------------------------------------
(defun PC:Pill (space pline dist text tags / pt obj)
  (if (and (tblsearch "BLOCK" *PW:TAG-NAME*)
           (setq pt (vlax-curve-getPointAtDist pline dist)))
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point pt) *PW:TAG-NAME* 1.0 1.0 1.0 0.0))
      (vla-put-Layer obj (vla-get-Layer pline))
      (foreach a (vlax-invoke obj 'GetAttributes)
        (if (= (strcase (vla-get-TagString a)) "LABEL") (vla-put-TextString a text)))
      (PW:PutXdata (vlax-vla-object->ename obj) *PW:XDATA-APP* (append tags '("PILL"))))))

;; ----------------------------------------------------------------------------
;; 4B. DRAWING
;; Routes each pair clear of the selected blocks' kinds and earlier lines, on the
;; Power layer, tagged (fromHandle toHandle), with a pill near each end. No arrows.
;; ----------------------------------------------------------------------------
(defun PC:DrawPairs (space pairs names / boxes drawn pts pline tags len d count failed)
  (setq boxes (PW:BlockBoxes names)
        count 0)
  (foreach pr pairs
    (if (setq pts (PW:ComputeClearRoute (car pr) (cadr pr) *PW:STUB-LEN* boxes drawn))
      (progn
        (setq pline (PW:CreateLWPolyline space pts (nth 2 pr))
              tags  (list (nth 3 pr) (nth 4 pr))
              len   (vlax-curve-getDistAtParam pline (vlax-curve-getEndParam pline))
              ;; Short lines put each pill a third of the way in
              d     (min *PC:PILL-DIST* (/ len 3.0)))
        (PW:PutXdata (vlax-vla-object->ename pline) *PW:XDATA-APP* tags)
        (PC:Pill space pline d (nth 6 pr) tags)
        (PC:Pill space pline (- len d) (nth 7 pr) tags)
        (setq drawn (cons pts drawn)
              count (1+ count)))
      (setq failed (cons (nth 5 pr) failed))))
  (list count (reverse failed)))

;; ----------------------------------------------------------------------------
;; 4C. OLD LINE CLEANUP
;; Deletes PWRCONNECT lines and pills into a selected block, or with either end gone.
;; Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun PC:DeleteOldLines (handles)
  (if handles
    (PW:DeleteTagged *PW:XDATA-APP*
                     '(lambda (vals) ; vals = (from to) or (from to "PILL")
                        (or (member (cadr vals) handles)
                            (not (PW:LiveEnt (car vals)))
                            (not (PW:LiveEnt (cadr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 5. CONNECT AND MASTER COMMAND
;; PC:Run connects the blocks in ss inside its own undo mark and prints the
;; report. PWRGRID calls it on the blocks it just placed; PWRCONNECT on a selection.
;; ----------------------------------------------------------------------------
(defun PC:Run (ss / olderr markStarted space i e x hs items names untagged removed res drawn)
  (PW:StartCmd "PWRCONNECT")
  (setq space    (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        i        0
        untagged 0)
  ;; Any block with an EQUIP_TAG is power equipment (hub blocks have model names)
  (repeat (sslength ss)
    (setq e (ssname ss i)
          i (1+ i))
    (cond
      ;; Pills from an earlier run are not equipment
      ((= (PW:EffName e) (strcase *PW:TAG-NAME*)))
      ((setq x (PC:EquipItem e))
       (setq items (cons x items)
             hs    (cons (cadr x) hs)
             names (if (member (nth 4 x) names) names (cons (nth 4 x) names))))
      (T (setq untagged (1+ untagged)))))

  (setq removed (PC:DeleteOldLines hs)
        res     (PC:PairPorts items)
        drawn   (PC:DrawPairs space (car res) names))
  (PW:EndCmd)

  (if (> removed 0)
    (princ (strcat "\nRemoved " (itoa removed) " old line(s) and pill(s).")))
  (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) between " (itoa (length items)) " block(s)."))
  (if (and (> (car drawn) 0) (not (tblsearch "BLOCK" *PW:TAG-NAME*)))
    (princ (strcat "\nNo " *PW:TAG-NAME* " block in this drawing, so no pills were added.")))
  (if (cadr drawn)
    (progn
      (princ (strcat "\nCould not route " (itoa (length (cadr drawn))) " line(s):"))
      (foreach f (cadr drawn) (princ (strcat "\n  " f)))))
  (if (> untagged 0)
    (princ (strcat "\nIgnored " (itoa untagged) " block(s) with no EQUIP_TAG (not power equipment).")))
  (if (cadr res)
    (progn
      (princ (strcat "\nSkipped " (itoa (length (cadr res))) " connection(s):"))
      (foreach s (cadr res) (princ (strcat "\n  " s)))))
  (princ))

;; Manual run: load check, then selection (supports pre-selection).
(defun C:PWRCONNECT (/ ss)
  (cond
    ((not (PC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect power blocks to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)
  (cond
    (ss (PC:Run ss))
    (*PW:COMMON-LOADED* (princ "\nNo blocks selected.")))
  (princ))

(princ)
