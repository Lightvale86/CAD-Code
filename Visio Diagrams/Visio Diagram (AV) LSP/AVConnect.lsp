;; AVConnect.lsp: command AVCONNECT. Draws a line from each output to the input it feeds,
;; as named by the hidden SRC_n attributes AVGRID writes (FROM|PORT|SIGNAL, several feeds
;; split by ;), with AV - TAG pills and AV - ARROW arrows. Needs AVCommon.lsp.

(vl-load-com)
(setq *AC:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (prefix, pill word, signal layers, routing, xdata apps) are in AVCommon.lsp.
;; ----------------------------------------------------------------------------
(setq *AC:ARROW-WORD* "ARROW") ; Arrow block word (AV - ARROW) at every line end on a port
(setq *AC:PORT-GAP* 0.5)   ; Port (attribute justification point) to the end of its line and arrow tip
(setq *AC:PILL-DIST* 12.0) ; Distance along the line from each port to the middle of its pill
(setq *AC:PILL-TEXT-W* 11.0) ; Widest line of LABEL text before it stacks (12" pill, 1/2" each end)

;; ----------------------------------------------------------------------------
;; 2. AVCOMMON CHECK
;; Loads AVCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun AC:CheckCommon (/ path)
  (if (and (not *AD:LOADED*)
           (setq path (findfile "AVCommon.lsp")))
    (load path nil))
  (if *AD:LOADED*
    T
    (progn
      (princ "\nAVCONNECT needs AVCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. ATTRIBUTE HELPERS
;; ----------------------------------------------------------------------------
;; Attribute text for tag (ALL CAPS) on obj, trimmed, or nil when missing.
(defun AC:GetAtt (obj tag / val)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (= (strcase (vla-get-TagString a)) tag)
      (setq val (vl-string-trim " " (vla-get-TextString a)))))
  val)

;; Splits s at each d: ("A" "B" "C") for "A|B|C".
(defun AC:Split (s d / i out)
  (while (setq i (vl-string-search d s))
    (setq out (cons (substr s 1 i) out)
          s   (substr s (+ i 2))))
  (reverse (cons s out)))

;; ----------------------------------------------------------------------------
;; 3B. EQUIPMENT ITEM
;; Item per block: (TAG handle ports srcs type srcNum name model ename box).
;; ports from AD:BuildBlockCache (side num signal pt tag); srcs are (inputNum FROM fromPort
;; SIGNAL), one per feed in the filled SRC_n; type and srcNum from AVGRID's xdata ("" when
;; missing). model is DEVICE_MODEL, or the block name's (MODEL) when it has none.
;; ----------------------------------------------------------------------------
;; Returns the item, or nil when DEVICE_TAG is blank.
(defun AC:EquipItem (ename / obj tag info atag parts srcs model)
  (setq obj (vlax-ename->vla-object ename)
        tag (AC:GetAtt obj "DEVICE_TAG"))
  (if (and tag (/= tag ""))
    (progn
      (setq info  (AD:GetXdataStrings ename *AD:INFO-APP*)
            model (AC:GetAtt obj "DEVICE_MODEL"))
      (foreach a (vlax-invoke obj 'GetAttributes)
        (setq atag (strcase (vla-get-TagString a)))
        ;; SRC_1 = "PRO AUDIO 1|2|SPEAKER;PRO AUDIO 1|3|SPEAKER" -> one entry per feed
        (if (wcmatch atag "SRC_#*")
          (foreach feed (AC:Split (vla-get-TextString a) ";")
            (if (= (length (setq parts (AC:Split feed "|"))) 3)
              (setq srcs (cons (list (atoi (substr atag 5))
                                     (strcase (vl-string-trim " " (car parts)))
                                     (atoi (cadr parts))
                                     (strcase (vl-string-trim " " (caddr parts))))
                               srcs))))))
      (list (strcase tag) (AD:Handle ename) (AD:BuildBlockCache ename) (reverse srcs)
            (strcase (cond ((car info)) (""))) (cond ((caddr info)) (""))
            (cond ((AC:GetAtt obj "DEVICE_NAME")) (""))
            (if model model (AD:ModelOf (AD:EffName ename)))
            ename (AD:BlockBox ename)))))

;; Port (side num signal pt tag) of item for side ("IN"/"OUT") and num, or nil.
(defun AC:Port (item side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) p)) (nth 2 item)))

;; ----------------------------------------------------------------------------
;; 4. PAIRING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. PILL TEXT
;; (outPill inPill) for a run from f's output num, nil = no pill there. Source runs get
;; SOURCE #n and the source's name (its model for the Pro Host); Marantz and B&W outputs
;; get the fixed text in *AD:OUT-PILLS*; every other run gets none.
;; ----------------------------------------------------------------------------
(defun AC:PillTexts (f num)
  (if (AD:SourceP (nth 4 f))
    (list (strcat "SOURCE #" (nth 5 f))
          (if (= (nth 4 f) "PRO HOST") (nth 7 f) (nth 6 f)))
    (list (AD:OutPill (strcase (nth 7 f)) num) nil)))

;; ----------------------------------------------------------------------------
;; 4B. PAIRS
;; Matches each feed to its FROM block's output by number. Returns (pairs skipped notes).
;; Pair: (run layer label outPill inPill); run is (fromHandle toHandle outPt inPt outBox
;; inBox fromType toType) for AD:RouteRuns. The signal and layer come from the output's
;; tag; notes list runs whose SRC_n signal differs from it. skipped = report strings.
;; ----------------------------------------------------------------------------
(defun AC:PairPorts (items / from f op ip lbl why pairs skipped notes)
  (foreach to items
    (foreach src (nth 3 to)
      (setq from (vl-remove-if-not '(lambda (x) (= (car x) (cadr src))) items)
            f    (car from)
            op   (if (and f (not (cdr from))) (AC:Port f "OUT" (caddr src)))
            ip   (AC:Port to "IN" (car src))
            lbl  (strcat (cadr src) " OUT " (itoa (caddr src)) " > " (car to) " IN " (itoa (car src)))
            why  (cond
                   ((not from) (strcat (cadr src) " is not selected"))
                   ((cdr from) (strcat "more than one selected block is tagged " (cadr src)))
                   ((not op) "no output with that number")
                   ((not ip) "no input with that number")
                   ((not (and (nth 9 f) (nth 9 to))) "a block's size can't be read")))
      (if why
        (setq skipped (cons (strcat lbl ": " why) skipped))
        (progn
          (if (/= (caddr op) (cadddr src))
            (setq notes (cons (strcat lbl ": SRC_" (itoa (car src)) " says " (cadddr src)
                                      ", output tag says " (caddr op))
                              notes)))
          (setq pairs (cons (append
                              (list (list (cadr f) (cadr to) (nth 3 op) (nth 3 ip)
                                          (nth 9 f) (nth 9 to) (nth 4 f) (nth 4 to))
                                    (AD:LayerForSignal (caddr op))
                                    lbl)
                              (AC:PillTexts f (caddr src)))
                            pairs))))))
  (list (reverse pairs) (reverse skipped) (reverse notes)))

;; ----------------------------------------------------------------------------
;; 5. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. PILLS
;; Inserts an AV - TAG with its LABEL at dist along pline, on the line's layer,
;; tagged like the line plus "PILL" so a rerun deletes it. Skipped when the
;; drawing has no AV - TAG block.
;; ----------------------------------------------------------------------------
;; Width of txt in attribute a's text style and height.
(defun AC:TextWidth (a txt / sty box)
  (setq sty (vla-get-StyleName a)
        box (textbox (list (cons 1 txt)
                           (cons 7 sty)
                           (cons 40 (vla-get-Height a))
                           (cons 41 (cdr (assoc 41 (tblsearch "STYLE" sty)))))))
  (- (caadr box) (caar box)))

;; Fills LABEL attribute a, starting a new line (\P) at a space when a line would pass
;; *AC:PILL-TEXT-W*, or a's own text width when that is set and narrower.
;; A single-line LABEL is filled as is, since it would show the \P.
(defun AC:StackLabel (a txt / own w i word line new out)
  (if (= (vla-get-MTextAttribute a) :vlax-true)
    (progn
      (setq own (vla-get-MTextBoundaryWidth a)
            w   (if (< 0.0 own *AC:PILL-TEXT-W*) own *AC:PILL-TEXT-W*)
            out "")
      (while (/= txt "")
        (setq i    (vl-string-search " " txt)
              word (if i (substr txt 1 i) txt)
              txt  (if i (substr txt (+ i 2)) "")
              new  (if line (strcat line " " word) word))
        (if (and line (> (AC:TextWidth a new) w))
          (setq out  (strcat out line "\\P")
                line word)
          (setq line new)))
      (setq txt (strcat out (if line line "")))))
  (vla-put-TextString a txt))

(defun AC:Pill (space pline dist text tags / name pt obj box)
  (setq name (AD:BlockName *AD:PILL-WORD*))
  (if (and (tblsearch "BLOCK" name)
           (setq pt (vlax-curve-getPointAtDist pline dist)))
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point pt) name 1.0 1.0 1.0 0.0))
      (vla-put-Layer obj (vla-get-Layer pline))
      (foreach a (vlax-invoke obj 'GetAttributes)
        (if (= (strcase (vla-get-TagString a)) "LABEL")
          (AC:StackLabel a (strcase text))))
      ;; Centers the pill on pt left to right, wherever the block's insertion point is
      (if (setq box (AD:BlockBox (vlax-vla-object->ename obj)))
        (vla-Move obj (vlax-3d-point (/ (+ (AD:Left box) (AD:Right box)) 2.0) 0.0 0.0)
                  (vlax-3d-point (car pt) 0.0 0.0)))
      (AD:PutXdata (vlax-vla-object->ename obj) *AD:XDATA-APP* (append tags '("PILL"))))))

;; ----------------------------------------------------------------------------
;; 5B. ARROWS
;; An AV - ARROW at each port end of a line, on the line's layer, tagged like the line plus
;; "ARROW" so a rerun deletes it. Skipped when the drawing has no AV - ARROW block.
;; ----------------------------------------------------------------------------
;; Arrow with its tip on pt, pointing away from prev (the line's next point in). The block is
;; drawn pointing right with its insertion point at the tip.
(defun AC:Arrow (space prev pt layer tags / name obj)
  (setq name (AD:BlockName *AC:ARROW-WORD*))
  (if (tblsearch "BLOCK" name)
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point (car pt) (cadr pt) 0.0) name
                                 1.0 1.0 1.0 (angle prev pt)))
      (vla-put-Layer obj layer)
      (AD:PutXdata (vlax-vla-object->ename obj) *AD:XDATA-APP* (append tags '("ARROW"))))))

;; pts with the first point moved *AC:PORT-GAP* along the line, clear of its port.
(defun AC:OffPort (pts)
  (cons (polar (car pts) (angle (car pts) (cadr pts)) *AC:PORT-GAP*) (cdr pts)))

;; ----------------------------------------------------------------------------
;; 5C. DRAWING
;; Routes every pair in one AD:RouteRuns call, draws each on its signal layer tagged
;; (fromHandle toHandle), then adds its arrows and pills. A line that joins another one
;; has no gap, arrow or pill at that end. Returns (count failedLabels).
;; ----------------------------------------------------------------------------
(defun AC:DrawPairs (space pairs equip / routes pts joined pline tags len d count failed)
  (setq routes (AD:RouteRuns (mapcar 'car pairs) equip)
        count  0)
  (foreach pr pairs
    (setq pts    (car (car routes))
          joined (cadr (car routes))
          routes (cdr routes))
    (if pts
      (progn
        (setq pts (AC:OffPort pts))
        (if (not joined) (setq pts (reverse (AC:OffPort (reverse pts)))))
        (setq pline (AD:CreateLWPolyline space pts (cadr pr))
              tags  (list (car (car pr)) (cadr (car pr)))
              len   (vlax-curve-getDistAtParam pline (vlax-curve-getEndParam pline))
              ;; PILL-DIST is from the port. Short lines put a pill halfway, or two a third in
              d     (min (- *AC:PILL-DIST* *AC:PORT-GAP*) (/ len (if (nth 4 pr) 3.0 2.0))))
        (AD:PutXdata (vlax-vla-object->ename pline) *AD:XDATA-APP* tags)
        (AC:Arrow space (cadr pts) (car pts) (cadr pr) tags)
        (if (not joined) (AC:Arrow space (cadr (reverse pts)) (last pts) (cadr pr) tags))
        (if (nth 3 pr) (AC:Pill space pline d (nth 3 pr) tags))
        (if (and (nth 4 pr) (not joined)) (AC:Pill space pline (- len d) (nth 4 pr) tags))
        (setq count (1+ count)))
      (setq failed (cons (nth 2 pr) failed))))
  (list count (reverse failed)))

;; ----------------------------------------------------------------------------
;; 5D. OLD LINE CLEANUP
;; Deletes AVCONNECT lines, pills and arrows into a selected block, or with either end gone.
;; Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun AC:DeleteOldLines (handles)
  (if handles
    (AD:DeleteTagged *AD:XDATA-APP*
                     '(lambda (vals) ; vals = (from to), plus "PILL" or "ARROW"
                        (or (member (cadr vals) handles)
                            (not (AD:LiveEnt (car vals)))
                            (not (AD:LiveEnt (cadr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 5E. PILLS IN FRONT
;; Brings every AVCONNECT pill in model space to the front of the draw order, earlier runs'
;; included, so no line shows over a pill. The TAG block's mask hides the line behind it.
;; ----------------------------------------------------------------------------
(defun AC:PillsToFront (space / ss i e pills dict tbl)
  (if (setq ss (ssget "_X" (list '(0 . "INSERT") '(410 . "Model") (list -3 (list *AD:XDATA-APP*)))))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (setq e (ssname ss i)
              i (1+ i))
        (if (member "PILL" (AD:GetXdataStrings e *AD:XDATA-APP*))
          (setq pills (cons (vlax-ename->vla-object e) pills))))))
  (if pills
    (progn
      ;; The draw order table is made the first time a drawing needs one
      (setq dict (vla-GetExtensionDictionary space)
            tbl  (vl-catch-all-apply 'vla-GetObject (list dict "ACAD_SORTENTS")))
      (if (vl-catch-all-error-p tbl)
        (setq tbl (vla-AddObject dict "ACAD_SORTENTS" "AcDbSortentsTable")))
      (vlax-invoke tbl 'MoveToTop pills)
      (vla-Regen (vla-get-ActiveDocument (vlax-get-acad-object)) acActiveViewport))))

;; ----------------------------------------------------------------------------
;; 6. CONNECT AND MASTER COMMAND
;; AC:Run connects the blocks in ss inside its own undo mark and prints the
;; report. AVGRID calls it on the blocks it just placed; AVCONNECT on a selection.
;; ----------------------------------------------------------------------------
(defun AC:Run (ss / olderr markStarted space pill arrow i e x hs items untagged removed res drawn)
  (AD:StartCmd "AVCONNECT")
  (setq space    (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        pill     (AD:BlockName *AD:PILL-WORD*)
        arrow    (AD:BlockName *AC:ARROW-WORD*)
        i        0
        untagged 0)
  ;; Any block with a DEVICE_TAG is audio equipment
  (repeat (sslength ss)
    (setq e (ssname ss i)
          i (1+ i))
    (cond
      ;; Pills and arrows from an earlier run are not equipment
      ((member (AD:EffName e) (list pill arrow)))
      ((setq x (AC:EquipItem e))
       (setq items (cons x items)
             hs    (cons (cadr x) hs)))
      (T (setq untagged (1+ untagged)))))

  (setq items   (reverse items)
        removed (AC:DeleteOldLines hs)
        res     (AC:PairPorts items)
        drawn   (AC:DrawPairs space (car res)
                               (mapcar '(lambda (x) (list (nth 4 x) (nth 9 x))) items)))
  (AC:PillsToFront space)
  (AD:EndCmd)

  (if (> removed 0)
    (princ (strcat "\nRemoved " (itoa removed) " old line(s), pill(s) and arrow(s).")))
  (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) between " (itoa (length items)) " block(s)."))
  (if (and (> (car drawn) 0) (not (tblsearch "BLOCK" pill)))
    (princ (strcat "\nNo " pill " block in this drawing, so no pills were added.")))
  (if (and (> (car drawn) 0) (not (tblsearch "BLOCK" arrow)))
    (princ (strcat "\nNo " arrow " block in this drawing, so no arrows were added.")))
  (if (cadr drawn)
    (progn
      (princ (strcat "\nNo line for " (itoa (length (cadr drawn))) " connection(s) whose ports are at the same point:"))
      (foreach f (cadr drawn) (princ (strcat "\n  " f)))))
  (if (> untagged 0)
    (princ (strcat "\nIgnored " (itoa untagged) " block(s) with no DEVICE_TAG (not audio equipment).")))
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
(defun C:AVCONNECT (/ ss)
  (cond
    ((not (AC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect audio blocks to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)
  (cond
    (ss (AC:Run ss))
    (*AD:LOADED* (princ "\nNo blocks selected.")))
  (princ))

;; Last line: set only when the whole file has loaded
(setq *AC:LOADED* T)
