;; VidConnect.lsp: command VIDCONNECT. Draws a line from each output to the input it feeds,
;; as named by the hidden SRC_n attributes VIDGRID writes (FROM|PORT|SIGNAL), with a
;; VID - TAG pill at each end naming the far end. Needs VidCommon.lsp.

(vl-load-com)
(setq *VC:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (prefix, pill word, signal layers, routing, xdata apps) are in VidCommon.lsp.
;; ----------------------------------------------------------------------------
(setq *VC:PILL-DIST* 12.0) ; Distance along the line from each port to its pill's insertion point
(setq *VC:PILL-TEXT-W* 11.0) ; Widest line of LABEL text before it stacks (12" pill, 1/2" each end)

;; ----------------------------------------------------------------------------
;; 2. VIDCOMMON CHECK
;; Loads VidCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun VC:CheckCommon (/ path)
  (if (and (not *VD:LOADED*)
           (setq path (findfile "VidCommon.lsp")))
    (load path nil))
  (if *VD:LOADED*
    T
    (progn
      (princ "\nVIDCONNECT needs VidCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. ATTRIBUTE HELPERS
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

;; ----------------------------------------------------------------------------
;; 3B. EQUIPMENT ITEM
;; Item per block: (TAG handle ports srcs type location name labels ename).
;; ports from VD:BuildBlockCache (side num signal pt tag); srcs are (inputNum FROM
;; fromPort SIGNAL), one per filled SRC_n; type and location from VIDGRID's xdata
;; ("" when missing); labels are (("P_HDMI_IN_1" . text) ...).
;; ----------------------------------------------------------------------------
;; Returns the item, or nil when DEVICE_TAG is blank.
(defun VC:EquipItem (ename / obj tag info atag txt parts srcs labels)
  (setq obj (vlax-ename->vla-object ename)
        tag (VC:GetAtt obj "DEVICE_TAG"))
  (if (and tag (/= tag ""))
    (progn
      (setq info (VD:GetXdataStrings ename *VD:INFO-APP*))
      (foreach a (vlax-invoke obj 'GetAttributes)
        (setq atag (strcase (vla-get-TagString a))
              txt  (vl-string-trim " " (vla-get-TextString a)))
        (if (VD:ParseTag atag) (setq labels (cons (cons atag txt) labels)))
        ;; SRC_3 = "CABLE BOX 1|1|HDMI" -> (3 "CABLE BOX 1" 1 "HDMI")
        (if (and (wcmatch atag "SRC_#*")
                 (= (length (setq parts (VC:Split txt "|"))) 3))
          (setq srcs (cons (list (atoi (substr atag 5))
                                 (strcase (vl-string-trim " " (car parts)))
                                 (atoi (cadr parts))
                                 (strcase (vl-string-trim " " (caddr parts))))
                           srcs))))
      (list (strcase tag) (VD:Handle ename) (VD:BuildBlockCache ename) (reverse srcs)
            (strcase (cond ((car info)) (""))) (cond ((cadr info)) (""))
            (cond ((VC:GetAtt obj "DEVICE_NAME")) ("")) labels ename))))

;; Port (side num signal pt tag) of item for side ("IN"/"OUT") and num, or nil.
(defun VC:Port (item side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) p)) (nth 2 item)))

;; ----------------------------------------------------------------------------
;; 4. PAIRING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. PILL TEXT
;; Text for the pill at near's end, naming far: a hub's port label (farTag), a
;; source's name, the room of a device in another location, else far's name.
;; ----------------------------------------------------------------------------
(defun VC:PillText (near far farTag / lbl)
  (cond
    ((= (nth 4 far) "HUB")
     (if (/= (setq lbl (cond ((cdr (assoc farTag (nth 7 far)))) (""))) "") lbl farTag))
    ((= (nth 4 far) "SOURCE") (nth 6 far))
    ((and (/= (nth 5 far) "") (/= (strcase (nth 5 far)) (strcase (nth 5 near)))) (nth 5 far))
    (T (nth 6 far))))

;; ----------------------------------------------------------------------------
;; 4B. PAIRS
;; Matches each SRC_n to its FROM block's output by number. Returns (pairs skipped notes).
;; Pair: (run layer label outPill inPill); run is (fromHandle toHandle outPt inPt
;; outBox inBox) for VD:RouteRuns. The signal and layer come from the output's tag;
;; notes list runs whose SRC_n signal differs from it. skipped = report strings.
;; ----------------------------------------------------------------------------
(defun VC:PairPorts (items / from f op ip lbl why pairs skipped notes)
  (foreach to items
    (foreach src (nth 3 to)
      (setq from (vl-remove-if-not '(lambda (x) (= (car x) (cadr src))) items)
            f    (car from)
            op   (if (and f (not (cdr from))) (VC:Port f "OUT" (caddr src)))
            ip   (VC:Port to "IN" (car src))
            lbl  (strcat (cadr src) " OUT " (itoa (caddr src)) " > " (car to) " IN " (itoa (car src)))
            why  (cond
                   ((not from) (strcat (cadr src) " is not selected"))
                   ((cdr from) (strcat "more than one selected block is tagged " (cadr src)))
                   ((not op) "no output with that number")
                   ((not ip) "no input with that number")))
      (if why
        (setq skipped (cons (strcat lbl ": " why) skipped))
        (progn
          (if (/= (caddr op) (cadddr src))
            (setq notes (cons (strcat lbl ": SRC_" (itoa (car src)) " says " (cadddr src)
                                      ", output tag says " (caddr op))
                              notes)))
          (setq pairs (cons (list (list (cadr f) (cadr to) (nth 3 op) (nth 3 ip)
                                        (VD:BlockBox (nth 8 f)) (VD:BlockBox (nth 8 to)))
                                  (VD:LayerForSignal (caddr op))
                                  lbl
                                  (VC:PillText f to (nth 4 ip))
                                  (VC:PillText to f (nth 4 op)))
                            pairs))))))
  (list (reverse pairs) (reverse skipped) (reverse notes)))

;; ----------------------------------------------------------------------------
;; 5. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. PILLS
;; Inserts a VID - TAG with its LABEL at dist along pline, on the line's layer,
;; tagged like the line plus "PILL" so a rerun deletes it. Skipped when the
;; drawing has no VID - TAG block.
;; ----------------------------------------------------------------------------
;; Fits LABEL attribute a inside the pill: narrows its width factor down to
;; *VC:PILL-MIN-WF*, then lowers its height, lifted so it stays centered.
(defun VC:FitLabel (a / lo hi w wf h nh ap)
  (vla-Update a)
  (vla-GetBoundingBox a 'lo 'hi)
  (setq w (- (car (vlax-safearray->list hi)) (car (vlax-safearray->list lo))))
  (if (> w *VC:PILL-TEXT-W*)
    (progn
      (setq wf (* (vla-get-ScaleFactor a) (/ *VC:PILL-TEXT-W* w))
            h  (vla-get-Height a))
      ;; Still too wide at the minimum width factor: lower the height for the rest
      (if (< wf *VC:PILL-MIN-WF*)
        (setq nh (* h (/ wf *VC:PILL-MIN-WF*))
              wf *VC:PILL-MIN-WF*))
      (vla-put-ScaleFactor a wf)
      (if nh
        (progn
          (setq ap (vlax-get a 'TextAlignmentPoint))
          (vla-put-Height a nh)
          ;; Center justification sits on the baseline, so lift by half the height lost
          (vlax-put a 'TextAlignmentPoint
                    (list (car ap) (+ (cadr ap) (/ (- h nh) 2.0)) (caddr ap))))))))
;; Width of txt in attribute a's text style and height.
(defun VC:TextWidth (a txt / sty box)
  (setq sty (vla-get-StyleName a)
        box (textbox (list (cons 1 txt)
                           (cons 7 sty)
                           (cons 40 (vla-get-Height a))
                           (cons 41 (cdr (assoc 41 (tblsearch "STYLE" sty)))))))
  (- (caadr box) (caar box)))

;; Fills LABEL attribute a, starting a new line (\P) at a space when a line would pass
;; *VC:PILL-TEXT-W*, or a's own text width when that is set and narrower.
;; A single-line LABEL is filled as is, since it would show the \P.
(defun VC:StackLabel (a txt / own w i word line new out)
  (if (= (vla-get-MTextAttribute a) :vlax-true)
    (progn
      (setq own (vla-get-MTextBoundaryWidth a)
            w   (if (< 0.0 own *VC:PILL-TEXT-W*) own *VC:PILL-TEXT-W*)
            out "")
      (while (/= txt "")
        (setq i    (vl-string-search " " txt)
              word (if i (substr txt 1 i) txt)
              txt  (if i (substr txt (+ i 2)) "")
              new  (if line (strcat line " " word) word))
        (if (and line (> (VC:TextWidth a new) w))
          (setq out  (strcat out line "\\P")
                line word)
          (setq line new)))
      (setq txt (strcat out (if line line "")))))
  (vla-put-TextString a txt))

(defun VC:Pill (space pline dist text tags / name pt obj)
  (setq name (VD:BlockName *VD:PILL-WORD*))
  (if (and (tblsearch "BLOCK" name)
           (setq pt (vlax-curve-getPointAtDist pline dist)))
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point pt) name 1.0 1.0 1.0 0.0))
      (vla-put-Layer obj (vla-get-Layer pline))
      (foreach a (vlax-invoke obj 'GetAttributes)
        (if (= (strcase (vla-get-TagString a)) "LABEL")
          (VC:StackLabel a (strcase text))))
      (VD:PutXdata (vlax-vla-object->ename obj) *VD:XDATA-APP* (append tags '("PILL"))))))

;; ----------------------------------------------------------------------------
;; 5B. DRAWING
;; Routes every pair in one VD:RouteRuns call (runs sharing a hub are stepped
;; apart), draws each on its signal layer tagged (fromHandle toHandle), with a pill
;; near each end. No arrows. Returns (count failedLabels).
;; ----------------------------------------------------------------------------
(defun VC:DrawPairs (space pairs / routes pts pline tags len d count failed)
  (setq routes (VD:RouteRuns (mapcar 'car pairs))
        count  0)
  (foreach pr pairs
    (setq pts    (car routes)
          routes (cdr routes))
    (if pts
      (progn
        (setq pline (VD:CreateLWPolyline space pts (cadr pr))
              tags  (list (car (car pr)) (cadr (car pr)))
              len   (vlax-curve-getDistAtParam pline (vlax-curve-getEndParam pline))
              ;; Short lines put each pill a third of the way in
              d     (min *VC:PILL-DIST* (/ len 3.0)))
        (VD:PutXdata (vlax-vla-object->ename pline) *VD:XDATA-APP* tags)
        (VC:Pill space pline d (nth 3 pr) tags)
        (VC:Pill space pline (- len d) (nth 4 pr) tags)
        (setq count (1+ count)))
      (setq failed (cons (nth 2 pr) failed))))
  (list count (reverse failed)))

;; ----------------------------------------------------------------------------
;; 5C. OLD LINE CLEANUP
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
;; 6. CONNECT AND MASTER COMMAND
;; VC:Run connects the blocks in ss inside its own undo mark and prints the
;; report. VIDGRID calls it on the blocks it just placed; VIDCONNECT on a selection.
;; ----------------------------------------------------------------------------
(defun VC:Run (ss / olderr markStarted space pill i e x hs items untagged removed res drawn)
  (VD:StartCmd "VIDCONNECT")
  (setq space    (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        pill     (VD:BlockName *VD:PILL-WORD*)
        i        0
        untagged 0)
  ;; Any block with a DEVICE_TAG is video equipment
  (repeat (sslength ss)
    (setq e (ssname ss i)
          i (1+ i))
    (cond
      ;; Pills from an earlier run are not equipment
      ((= (VD:EffName e) pill))
      ((setq x (VC:EquipItem e))
       (setq items (cons x items)
             hs    (cons (cadr x) hs)))
      (T (setq untagged (1+ untagged)))))

  (setq items   (reverse items)
        removed (VC:DeleteOldLines hs)
        res     (VC:PairPorts items)
        drawn   (VC:DrawPairs space (car res)))
  (VD:EndCmd)

  (if (> removed 0)
    (princ (strcat "\nRemoved " (itoa removed) " old line(s) and pill(s).")))
  (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) between " (itoa (length items)) " block(s)."))
  (if (and (> (car drawn) 0) (not (tblsearch "BLOCK" pill)))
    (princ (strcat "\nNo " pill " block in this drawing, so no pills were added.")))
  (if (cadr drawn)
    (progn
      (princ (strcat "\nNo line for " (itoa (length (cadr drawn))) " connection(s) whose ports are at the same point:"))
      (foreach f (cadr drawn) (princ (strcat "\n  " f)))))
  (if (> untagged 0)
    (princ (strcat "\nIgnored " (itoa untagged) " block(s) with no DEVICE_TAG (not video equipment).")))
  (if (cadr res)
    (progn
      (princ (strcat "\nSkipped " (itoa (length (cadr res))) " connection(s):"))
      (foreach s (cadr res) (princ (strcat "\n  " s)))))
  (if (caddr res)
    (progn
      (princ (strcat "\nDrawn with the output tag's signal, which differs from SRC_n on "
                     (itoa (length (caddr res))) " connection(s):"))
      (foreach s (caddr res) (princ (strcat "\n  " s)))))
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
    (*VD:LOADED* (princ "\nNo blocks selected.")))
  (princ))

;; Last line: set only when the whole file has loaded
(setq *VC:LOADED* T)
