;;; ============================================================================
;;; CtlGrid.lsp
;;; Command: CTLGRID
;;; Reads one diagram sheet (one row per control run), places every controller
;;; and device it names in one EQUIPMENT CLOSET column, fills their attributes
;;; and SRC_<SIGNAL>_n, then connects them. Needs CtlCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches, measured between visible block edges.
;; ----------------------------------------------------------------------------
(setq *CG:DEV-GAP* 24.0)   ; Gap between stacked blocks
(setq *CG:FRAME-PAD* 12.0) ; Gap from blocks and lanes to the frame
(setq *CG:TEXT-H* 4.5)     ; Frame title text height
(setq *CG:TEXT-GAP* 3.0)   ; Gap from the frame's bottom to its title

;; ----------------------------------------------------------------------------
;; 2. CTLCOMMON CHECK
;; Loads CtlCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun CG:CheckCommon (/ path)
  (if (and (not *CL:COMMON-LOADED*)
           (setq path (findfile "CtlCommon.lsp")))
    (load path nil))
  (if *CL:COMMON-LOADED*
    T
    (progn
      (princ "\nCTLGRID needs CtlCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET ROWS
;; Device: (KEY (field . value) ...), fields MODEL NAME LABEL OFE CTRL, then
;; BLKNAME and ATTS (3C) and STATE (3D). Run: (row ctlKey port devKey devPort).
;; Link: (fromKey outTag toKey inTag).
;; ----------------------------------------------------------------------------
;; "Row n: reason"
(defun CG:Bad (r why) (strcat "Row " (itoa (car r)) ": " why))

;; Field of dev, or nil.
(defun CG:Get (dev key) (cdr (assoc key (cdr dev))))

;; dev with key set to val.
(defun CG:Put (dev key val)
  (cons (car dev) (cons (cons key val) (vl-remove (assoc key (cdr dev)) (cdr dev)))))

;; s with every space removed.
(defun CG:NoSpaces (s)
  (while (vl-string-search " " s) (setq s (vl-string-subst "" " " s)))
  s)

;; ----------------------------------------------------------------------------
;; 3A. DEVICES
;; Adds or updates a device in CG:Build's devs (first appearance order);
;; the first non-empty value wins per field.
;; ----------------------------------------------------------------------------
(defun CG:AddDev (key fields / dev)
  (setq dev (cond ((assoc key devs)) ((list key))))
  (foreach f fields
    (if (and (/= (cdr f) "") (not (CG:Get dev (car f))))
      (setq dev (CG:Put dev (car f) (cdr f)))))
  (setq devs (if (assoc key devs)
               (subst dev (assoc key devs) devs)
               (append devs (list dev)))))

;; ----------------------------------------------------------------------------
;; 3B. ROW READING
;; Each row: CONTROLLER side, then DEVICE side, then the run between them when
;; both are filled. Returns (devs runs bad).
;; ----------------------------------------------------------------------------
(defun CG:Build (rows / devs runs bad ck dk port why)
  (foreach r rows
    (setq ck   (strcase (CL:Col r "CONTROLLER"))
          dk   (strcase (CL:Col r "DEVICE"))
          port (CL:Col r "PORT")
          why  nil)
    (cond
      ((and (= ck "") (= dk "")) (setq why "no CONTROLLER or DEVICE"))
      ((vl-string-search "|" (strcat ck dk)) (setq why "a name cannot contain |"))
      ((= ck dk) (setq why "CONTROLLER and DEVICE are the same"))
      ((and (/= ck "") (/= dk "") (= port "")) (setq why "no PORT")))
    (if why
      (setq bad (cons (CG:Bad r why) bad))
      (progn
        (if (/= ck "")
          (CG:AddDev ck (list (cons "MODEL" (CL:Col r "CONTROLLER MODEL")) (cons "NAME" (CL:Col r "CONTROLLER NAME"))
                              (cons "LABEL" (CL:Col r "CONTROLLER")) (cons "CTRL" "Y"))))
        (if (/= dk "")
          (CG:AddDev dk (list (cons "MODEL" (CL:Col r "DEVICE MODEL")) (cons "NAME" (CL:Col r "DEVICE NAME"))
                              (cons "LABEL" (CL:Col r "DEVICE")) (cons "OFE" (CL:Col r "OFE")))))
        (if (and (/= ck "") (/= dk ""))
          (setq runs (cons (list r ck port dk (CL:Col r "DEVICE PORT")) runs))))))
  (list devs (reverse runs) (reverse bad)))

;; ----------------------------------------------------------------------------
;; 3C. BLOCKS AND PORTS
;; Block name is CTL + model, or CTL OFE DEVICE with no model. ATTS holds the
;; block's (TAG . default text) pairs; ports are matched against them.
;; ----------------------------------------------------------------------------
(defun CG:BlockName (dev)
  (if (CG:Get dev "MODEL")
    (strcat *CL:BLOCK-PREFIX* (strcase (CG:Get dev "MODEL")))
    (strcase *CL:OFE-NAME*)))

;; (TAG . default text) of every attribute defined in block name.
(defun CG:BlockAtts (name / atts)
  (vlax-for o (vla-item (vla-get-Blocks (vla-get-ActiveDocument (vlax-get-acad-object))) name)
    (if (= (vla-get-ObjectName o) "AcDbAttributeDefinition")
      (setq atts (cons (cons (strcase (vla-get-TagString o)) (vl-string-trim " " (vla-get-TextString o))) atts))))
  (reverse atts))

;; Why dev cannot be placed, or nil.
(defun CG:DevProblem (dev / blk)
  (setq blk (CG:BlockName dev))
  (cond
    ((and (CG:Get dev "CTRL") (not (CG:Get dev "MODEL"))) "controller has no CONTROLLER MODEL")
    ((not (tblsearch "BLOCK" blk)) (strcat "no block named " blk " in this drawing"))))

;; Checks every device and stores its block name and attributes. Returns (goodDevs badStrings).
(defun CG:CheckDevs (devs / ok bad why)
  (foreach d devs
    (if (setq why (CG:DevProblem d))
      (setq bad (cons (strcat (car d) ": " why) bad))
      (setq ok (cons (CG:Put (CG:Put d "BLKNAME" (CG:BlockName d)) "ATTS" (CG:BlockAtts (CG:BlockName d))) ok))))
  (list (reverse ok) (reverse bad)))

;; Tag of dev's port named text on side dir ("OUT"/"IN"), or nil. Case-insensitive; tries the
;; attribute's default text, then header + number ("IR 1" = P_IR_OUT_1), then the tag itself.
(defun CG:FindPort (dev text dir / want i pre n p hit)
  (setq want (strcase (vl-string-trim " " text))
        i    (vl-string-position (ascii " ") want nil T)
        pre  (if i (CG:NoSpaces (substr want 1 i)))
        n    (if i (CL:PosInt (substr want (+ i 2)))))
  (foreach pass '(1 2 3)
    (foreach a (CG:Get dev "ATTS")
      (setq p (CL:ParsePort (car a)))
      (if (and (not hit) p (= (cadr p) dir)
               (cond ((= pass 1) (= (strcase (cdr a)) want))
                     ((= pass 2) (and n (= (car p) pre) (= (caddr p) n)))
                     (T (= (car a) want))))
        (setq hit (car a)))))
  hit)

;; ----------------------------------------------------------------------------
;; 3D. RUNS TO LINKS
;; Finds both port tags of each run and checks them (plan 3C rule 9). A CTL OFE
;; DEVICE with no DEVICE PORT uses P_<SIGNAL>_IN_1 and takes its state from the
;; signal. Unknown signal words are noted, not skipped. Returns (devs links bad notes).
;; ----------------------------------------------------------------------------
(defun CG:Links (runs devs / used links bad notes r c d ofe otag sig itag ip st why)
  (foreach run runs
    (setq r    (car run)
          c    (assoc (cadr run) devs)
          d    (assoc (nth 3 run) devs)
          ofe  (and d (= (CG:Get d "BLKNAME") (strcase *CL:OFE-NAME*)))
          otag (if c (CG:FindPort c (nth 2 run) "OUT"))
          sig  (if otag (car (CL:ParsePort otag)))
          itag (cond ((not (and d sig)) nil)
                     ((/= (nth 4 run) "") (CG:FindPort d (nth 4 run) "IN"))
                     ((and ofe (assoc (strcat "P_" sig "_IN_1") (CG:Get d "ATTS"))) (strcat "P_" sig "_IN_1")))
          ip   (if itag (CL:ParsePort itag))
          st   (if ofe (CG:Get d "STATE"))
          why  (cond
                 ((not c) (strcat (cadr run) " was skipped"))
                 ((not d) (strcat (nth 3 run) " was skipped"))
                 ((not otag) (strcat "PORT \"" (nth 2 run) "\" is not a control output on " (CG:Get c "BLKNAME")))
                 ((and (= (nth 4 run) "") (not ofe)) "no DEVICE PORT")
                 ((not itag) (strcat "DEVICE PORT \"" (if (= (nth 4 run) "") (strcat sig " (blank)") (nth 4 run))
                                     "\" is not a control input on " (CG:Get d "BLKNAME")))
                 ((/= (car ip) sig) (strcat "signals differ, " sig " to " (car ip)))
                 ((not (assoc (CL:SrcTag sig (caddr ip)) (CG:Get d "ATTS")))
                  (strcat "no " (CL:SrcTag sig (caddr ip)) " attribute on " (CG:Get d "BLKNAME")))
                 ((member (strcat (cadr run) ">" otag) used) (strcat (cadr run) " " otag " is already used"))
                 ((member (strcat (nth 3 run) "<" itag) used) (strcat (nth 3 run) " " itag " is already fed"))
                 ((and st (/= st sig)) (strcat (nth 3 run) " is a " *CL:OFE-NAME* " already set to " st))))
    (if why
      (setq bad (cons (CG:Bad r why) bad))
      (progn
        (setq used  (cons (strcat (cadr run) ">" otag) (cons (strcat (nth 3 run) "<" itag) used))
              links (cons (list (cadr run) otag (nth 3 run) itag) links))
        (if (and ofe (not st)) (setq devs (subst (CG:Put d "STATE" sig) d devs)))
        (if (not (CL:KnownSignal sig))
          (setq notes (cons (CG:Bad r (strcat "signal " sig " has no layer, so it is drawn on the current layer")) notes))))))
  (list devs (reverse links) (reverse bad) (reverse notes)))

;; ----------------------------------------------------------------------------
;; 4. PLACEMENT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. INSERT HELPERS
;; Copied from VidGrid 4A: insert in model space, fill attributes by tag, set visibility.
;; ----------------------------------------------------------------------------
(defun CG:Insert (name pt layer / obj)
  (setq obj (vla-InsertBlock
              (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
              (vlax-3d-point pt) name 1.0 1.0 1.0 0.0))
  (if layer (vla-put-Layer obj layer))
  obj)

;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored.
(defun CG:SetAtts (obj pairs / hit)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
      (vla-put-TextString a (cdr hit)))))

;; Sets the first dynamic property that allows state as a value (the visibility list)
(defun CG:SetVis (obj state / done)
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (if (and (not done)
             (= (vla-get-ReadOnly p) :vlax-false)
             (member state (vlax-get p 'AllowedValues)))
      (progn
        (vla-put-Value p (vlax-make-variant state vlax-vbString))
        (setq done T))))
  done)

;; State to set, or nil to keep the default. Only CTL OFE DEVICE has a STATE (its run's
;; signal), turned into a state name by *CL:OFE-STATES*.
(defun CG:PickState (dev / sig hit)
  (if (setq sig (CG:Get dev "STATE"))
    (if (setq hit (cdr (assoc sig *CL:OFE-STATES*)))
      hit
      (progn
        (princ (strcat "\nCTLGRID: no *CL:OFE-STATES* state for " sig "; " (car dev) " left at its default."))
        nil))))

;; ----------------------------------------------------------------------------
;; 4B. FILL ONE BLOCK
;; Writes EQUIP_TAG, EQUIP_MODEL, EQUIP_NAME, EQUIP_OFE and hidden SRC_<SIGNAL>_n
;; ("FROM|P_<SIGNAL>_OUT_n") for each fed input. Port labels keep the block defaults.
;; ----------------------------------------------------------------------------
(defun CG:FillEquip (obj dev links / pairs p)
  (setq pairs (list (cons "EQUIP_TAG" (car dev))
                    (cons "EQUIP_MODEL" (cond ((CG:Get dev "MODEL")) ("")))
                    (cons "EQUIP_NAME" (cond ((CG:Get dev "NAME")) ((CG:Get dev "LABEL")) ("")))
                    (cons "EQUIP_OFE" (if (= (strcase (cond ((CG:Get dev "OFE")) (""))) "Y") "OFE Equipment" ""))))
  (foreach k links
    (if (= (caddr k) (car dev))
      (setq p     (CL:ParsePort (cadddr k))
            pairs (cons (cons (CL:SrcTag (car p) (caddr p)) (strcat (car k) "|" (cadr k))) pairs))))
  (CG:SetAtts obj pairs))

;; ----------------------------------------------------------------------------
;; 4C. PLACE BY TOP-CENTER AND FRAME
;; CG:PlaceTC inserts a device and moves it so its visible box's top-center is at pt.
;; CG:Frame draws a closed box around a box with its title centered under it.
;; Boxes are ((minX minY) (maxX maxY)).
;; ----------------------------------------------------------------------------
;; Smallest box holding a and b (either may be nil).
(defun CG:Union (a b)
  (cond
    ((not a) b)
    ((not b) a)
    (T (list (list (min (caar a) (caar b)) (min (cadar a) (cadar b)))
             (list (max (caadr a) (caadr b)) (max (cadadr a) (cadadr b)))))))

;; Inserts dev, sets its state and fills it, then moves it to pt by its top-center.
;; Returns its box. Adds the block to C:CTLGRID's placed list.
(defun CG:PlaceTC (dev pt links / obj st box dx dy)
  (setq obj (CG:Insert (CG:Get dev "BLKNAME") '(0.0 0.0 0.0) nil))
  (if (and (setq st (CG:PickState dev)) (not (CG:SetVis obj st)))
    (princ (strcat "\nCTLGRID: no visibility state \"" st "\" on " (car dev))))
  (CG:FillEquip obj dev links)
  (setq placed (cons (vlax-vla-object->ename obj) placed))
  ;; Measured after the state is set; a block with no readable box counts as 1" square
  (setq box (cond ((CL:VisibleBox (vlax-vla-object->ename obj))) ('((-0.5 -1.0) (0.5 0.0))))
        dx  (- (car pt) (/ (+ (caar box) (caadr box)) 2.0))
        dy  (- (cadr pt) (cadadr box)))
  (vla-Move obj (vlax-3d-point 0.0 0.0 0.0) (vlax-3d-point dx dy 0.0))
  (mapcar '(lambda (p) (list (+ (car p) dx) (+ (cadr p) dy))) box))

;; Draws the frame on the current layer. Returns the box of frame plus title.
(defun CG:Frame (box title / space p lo hi pl txt pt)
  (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        p     *CG:FRAME-PAD*
        lo    (list (- (caar box) p) (- (cadar box) p))
        hi    (list (+ (caadr box) p) (+ (cadadr box) p))
        pl    (CL:CreateLWPolyline space (list lo (list (car hi) (cadr lo)) hi (list (car lo) (cadr hi)))
                                   (getvar "CLAYER"))
        pt    (vlax-3d-point (/ (+ (car lo) (car hi)) 2.0) (- (cadr lo) *CG:TEXT-GAP*) 0.0))
  (vla-put-Closed pl :vlax-true)
  (setq txt (vla-AddText space title pt *CG:TEXT-H*))
  (vla-put-Alignment txt acAlignmentTopCenter)
  (vla-put-TextAlignmentPoint txt pt)
  (list (list (car lo) (- (cadr lo) *CG:TEXT-GAP* *CG:TEXT-H*)) hi))

;; ----------------------------------------------------------------------------
;; 4D. PLACE DEVICES
;; One column centered on X = 0, top at 0,0, in first-appearance order with one
;; fixed gap. The frame's left side is widened by one lane per run plus the stub,
;; matching CtlConnect's lanes. Returns count.
;; ----------------------------------------------------------------------------
(defun CG:PlaceAll (devs links / col box y n)
  (setq y 0.0
        n 0)
  (foreach d devs
    (setq box (CG:PlaceTC d (list 0.0 y) links)
          col (CG:Union col box)
          y   (- (cadar box) *CG:DEV-GAP*)
          n   (1+ n)))
  (if col
    (CG:Frame (list (list (- (caar col)
                             (if links (+ *CL:STUB-LEN* (* (1- (length links)) *CL:LANE-STEP*)) 0.0))
                          (cadar col))
                    (cadr col))
              *CL:HEADEND-NAME*))
  n)

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the picked sheet, builds and checks devices and runs, places them inside
;; one undo mark, lists what was skipped, then runs the connect step on the placed blocks.
;; ----------------------------------------------------------------------------
(defun C:CTLGRID (/ olderr markStarted sheet res devs runs links bad notes n placed ss path)
  (cond
    ((not (CG:CheckCommon)))
    ((not (setq sheet (CL:ReadWorkbook)))
     (princ "\nNo diagram sheet read."))
    (T
     (setq res   (CG:Build (cdr sheet))
           runs  (cadr res)
           bad   (caddr res)
           res   (CG:CheckDevs (car res))
           devs  (car res)
           bad   (append bad (cadr res))
           res   (CG:Links runs devs)
           devs  (car res)
           links (cadr res)
           bad   (append bad (caddr res))
           notes (cadddr res))
     (CL:StartCmd "CTLGRID")
     (setq n (CG:PlaceAll devs links))
     (CL:EndCmd)
     (princ (strcat "\nPlaced " (itoa n) " block(s) from sheet " (car sheet)
                    " with " (itoa (length links)) " run(s)."))
     (if bad
       (progn
         (princ (strcat "\nSkipped " (itoa (length bad)) " item(s):"))
         (foreach b bad (princ (strcat "\n  " b)))))
     (if notes
       (progn
         (princ "\nNotes:")
         (foreach b notes (princ (strcat "\n  " b)))))
     ;; Connect what was placed; CtlConnect.lsp is loaded from the support path if needed
     (if (and (not CC:Run) (setq path (findfile "CtlConnect.lsp")))
       (load path nil))
     (cond
       ((not placed))
       ((not CC:Run) (princ "\nCtlConnect.lsp not found, so nothing was connected. Load it and run CTLCONNECT."))
       (T
        (setq ss (ssadd))
        (foreach e placed (ssadd e ss))
        (CC:Run ss)))))
  (princ))

(princ)
