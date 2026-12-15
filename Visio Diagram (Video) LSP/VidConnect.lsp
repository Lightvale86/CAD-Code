;;; ============================================================================
;;; VidConnect.lsp
;;; Command: VIDCONNECT
;;; Draws a line from each P_OUT_n to the P_IN_n it feeds, as named by the hidden
;;; SRC_n attributes VIDGRID writes ("FROM|port|SIGNAL"). Needs VidCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (block names, signal layers, routing, xdata app) are in VidCommon.lsp.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 2. VIDCOMMON CHECK
;; Loads VidCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun VC:CheckCommon (/ path)
  (if (and (not *VD:COMMON-LOADED*)
           (setq path (findfile "VidCommon.lsp")))
    (load path nil))
  (if *VD:COMMON-LOADED*
    T
    (progn
      (princ "\nVIDCONNECT needs VidCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. EQUIPMENT READING
;; Item per block: (TAG handle ports srcs name). ports from VD:BuildBlockCache
;; ("IN 1" . pt); srcs are (inputNum FROM fromPort SIGNAL), one per filled SRC_n;
;; name is the effective block name.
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

;; Returns the item, or nil when EQUIP_TAG is blank.
(defun VC:EquipItem (ename / obj tag atag parts srcs)
  (setq obj (vlax-ename->vla-object ename)
        tag (VC:GetAtt obj "EQUIP_TAG"))
  (foreach a (vlax-invoke obj 'GetAttributes)
    (setq atag (strcase (vla-get-TagString a)))
    ;; SRC_3 = "CABLE BOX 1|1|HDMI" -> (3 "CABLE BOX 1" 1 "HDMI")
    (if (and (wcmatch atag "SRC_#*")
             (= (length (setq parts (VC:Split (vl-string-trim " " (vla-get-TextString a)) "|"))) 3))
      (setq srcs (cons (list (atoi (substr atag 5)) (strcase (car parts)) (atoi (cadr parts)) (caddr parts))
                       srcs))))
  (if (and tag (/= tag ""))
    (list (strcase tag) (VD:Handle ename) (VD:BuildBlockCache ename) (reverse srcs) (VD:EffName ename))))

;; ----------------------------------------------------------------------------
;; 3B. PAIRING
;; Matches each SRC_n to its FROM block's OUT port. Returns (pairs skipped).
;; Pair: (outPt inPt layer fromHandle toHandle label). skipped = report strings.
;; ----------------------------------------------------------------------------
(defun VC:PairPorts (items / from outPt inPt lbl why pairs skipped)
  (foreach to items
    (foreach src (cadddr to)
      (setq from  (vl-remove-if-not '(lambda (x) (= (car x) (cadr src))) items)
            outPt (if (= (length from) 1)
                    (cdr (assoc (strcat "OUT " (itoa (caddr src))) (caddr (car from)))))
            inPt  (cdr (assoc (strcat "IN " (itoa (car src))) (caddr to)))
            lbl   (strcat (cadr src) " OUT " (itoa (caddr src)) " > " (car to) " IN " (itoa (car src)))
            why   (cond
                    ((not from) (strcat (cadr src) " is not selected"))
                    ((cdr from) (strcat "more than one selected block is tagged " (cadr src)))
                    ((not outPt) "no P_OUT point for that port")
                    ((not inPt) "no P_IN point for that port")))
      (if why
        (setq skipped (cons (strcat lbl ": " why) skipped))
        (setq pairs (cons (list outPt inPt (VD:LayerForSignal (cadddr src))
                                (cadr (car from)) (cadr to) lbl)
                          pairs)))))
  (list (reverse pairs) (reverse skipped)))

;; ----------------------------------------------------------------------------
;; 4. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. DRAWING
;; Routes each pair clear of the selected blocks' kinds and earlier lines, on its signal
;; layer, tagged (fromHandle toHandle). Lane order, end tags and arrows come later.
;; ----------------------------------------------------------------------------
(defun VC:DrawPairs (space pairs names / boxes drawn pts pline count failed)
  (setq boxes (VD:BlockBoxes names)
        count 0)
  (foreach pr pairs
    (if (setq pts (VD:ComputeClearRoute (car pr) (cadr pr) *VD:STUB-LEN* boxes drawn))
      (progn
        (setq pline (VD:CreateLWPolyline space pts (nth 2 pr)))
        (VD:PutXdata (vlax-vla-object->ename pline) *VD:XDATA-APP* (list (nth 3 pr) (nth 4 pr)))
        (setq drawn (cons pts drawn)
              count (1+ count)))
      (setq failed (cons (nth 5 pr) failed))))
  (list count (reverse failed)))

;; ----------------------------------------------------------------------------
;; 4B. OLD LINE CLEANUP
;; Deletes VIDCONNECT lines into a selected block, or with either end gone.
;; Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun VC:DeleteOldLines (handles)
  (if handles
    (VD:DeleteTagged *VD:XDATA-APP*
                     '(lambda (vals) ; vals = (from to)
                        (or (member (cadr vals) handles)
                            (not (VD:LiveEnt (car vals)))
                            (not (VD:LiveEnt (cadr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; ----------------------------------------------------------------------------
(defun C:VIDCONNECT (/ olderr markStarted space ss i e x hs items names untagged removed res drawn)
  ;; Load check, then selection (supports pre-selection)
  (cond
    ((not (VC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect video blocks to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)

  (if ss
    (progn
      (VD:StartCmd "VIDCONNECT")
      (setq space    (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
            i        0
            untagged 0)
      ;; Any block with an EQUIP_TAG is video equipment (hub blocks have model names)
      (repeat (sslength ss)
        (setq e (ssname ss i)
              i (1+ i))
        (if (setq x (VC:EquipItem e))
          (setq items (cons x items)
                hs    (cons (cadr x) hs)
                names (if (member (nth 4 x) names) names (cons (nth 4 x) names)))
          (setq untagged (1+ untagged))))

      (setq removed (VC:DeleteOldLines hs)
            res     (VC:PairPorts items)
            drawn   (VC:DrawPairs space (car res) names))
      (VD:EndCmd)

      (if (> removed 0)
        (princ (strcat "\nRemoved " (itoa removed) " old line(s).")))
      (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) between " (itoa (length items)) " block(s)."))
      (if (cadr drawn)
        (progn
          (princ (strcat "\nCould not route " (itoa (length (cadr drawn))) " line(s):"))
          (foreach f (cadr drawn) (princ (strcat "\n  " f)))))
      (if (> untagged 0)
        (princ (strcat "\nIgnored " (itoa untagged) " block(s) with no EQUIP_TAG (not video equipment).")))
      (if (cadr res)
        (progn
          (princ (strcat "\nSkipped " (itoa (length (cadr res))) " connection(s):"))
          (foreach s (cadr res) (princ (strcat "\n  " s))))))
    (if *VD:COMMON-LOADED* (princ "\nNo blocks selected.")))
  (princ))

(princ)
