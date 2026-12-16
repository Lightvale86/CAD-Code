;;; ============================================================================
;;; PowerGrid.lsp
;;; Command: PWRGRID
;;; Reads one power sheet (one row per hub outlet), places the wall surge, UPS,
;;; PDUs and loads in one Equipment Closet frame, fills their attributes, then
;;; runs the PowerConnect step on them. Needs PowerCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Frame sizes in inches. Spine and load spacing are in PowerCommon section 1.
;; ----------------------------------------------------------------------------
(setq *PG:FRAME-PAD* 12.0)    ; Gap from blocks to the closet frame
(setq *PG:TEXT-H* 4.5)        ; Frame title text height
(setq *PG:TEXT-GAP* 3.0)      ; Gap from the frame's bottom to its title

;; ----------------------------------------------------------------------------
;; 2. POWERCOMMON CHECK
;; Loads PowerCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun PG:CheckCommon (/ path)
  (if (and (not *PW:COMMON-LOADED*)
           (setq path (findfile "PowerCommon.lsp")))
    (load path nil))
  (if *PW:COMMON-LOADED*
    T
    (progn
      (princ "\nPWRGRID needs PowerCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET ROWS
;; Turns each hub-outlet row into devices and links.
;; Device: (KEY (field . value) ...), fields BLOCK (SOURCE/HUB/LOAD) BLKNAME (hubs)
;; MODEL NAME LABEL STATE PILL (LOAD LABEL of the feeding row), IN, OUT, TAGS (3C).
;; Link: (fromKey fromPort toKey toPort signal).
;; ----------------------------------------------------------------------------
;; "Row n: reason"
(defun PG:Bad (r why) (strcat "Row " (itoa (car r)) ": " why))

;; a, or b when a is "".
(defun PG:Or (a b) (if (= a "") b a))

;; Field of dev, or nil.
(defun PG:Get (dev key) (cdr (assoc key (cdr dev))))

;; dev with key set to val.
(defun PG:Put (dev key val)
  (cons (car dev) (cons (cons key val) (vl-remove (assoc key (cdr dev)) (cdr dev)))))

;; ----------------------------------------------------------------------------
;; 3A. DEVICES AND LINKS
;; PG:AddDev adds or updates a device; the first non-empty value wins per field.
;; PG:Link adds a link and marks its ports used. Both set PG:Build's devs, links,
;; used and bad, which PG:Build declares as locals.
;; ----------------------------------------------------------------------------
(defun PG:AddDev (key fields / dev)
  (setq dev (cond ((assoc key devs)) ((list key (cons "IN" 0) (cons "OUT" 0)))))
  (foreach f fields
    (if (and (/= (cdr f) "") (not (PG:Get dev (car f))))
      (setq dev (PG:Put dev (car f) (cdr f)))))
  (setq devs (if (assoc key devs)
               (subst dev (assoc key devs) devs)
               (append devs (list dev)))))

;; Raises side ("IN"/"OUT") of key to at least n.
(defun PG:UsePort (key side n / dev)
  (setq dev  (assoc key devs)
        devs (subst (PG:Put dev side (max n (PG:Get dev side))) dev devs)))

;; Link type ("HUB>LOAD") picks the signal from *PW:LINK-SIGNALS*.
(defun PG:Link (r fk fp tk tp linkType / inKey outKey)
  (setq inKey  (strcat tk "<" (itoa tp))
        outKey (strcat fk ">" (itoa fp)))
  (cond
    ((member inKey used) (setq bad (cons (PG:Bad r (strcat tk " input " (itoa tp) " is already fed")) bad)))
    ((member outKey used) (setq bad (cons (PG:Bad r (strcat fk " outlet " (itoa fp) " is already used")) bad)))
    (T
     (setq used  (cons inKey (cons outKey used))
           links (cons (list fk fp tk tp (cdr (assoc linkType *PW:LINK-SIGNALS*))) links))
     (PG:UsePort fk "OUT" fp)
     (PG:UsePort tk "IN" tp))))

;; ----------------------------------------------------------------------------
;; 3B. ROW READING
;; Each row: FEED -> hub input 1 (first row); hub outlet PORT -> LOAD input 1, or
;; -> that hub's input 1 when LOAD is a HUB name. LOAD LABEL goes on the fed
;; device as PILL. Returns (devs links bad).
;; ----------------------------------------------------------------------------
(defun PG:Build (rows / hubs devs links used bad hub port feed ld lk hk old why)
  (foreach r rows
    (if (/= (PW:Col r "HUB") "") (setq hubs (cons (strcase (PW:Col r "HUB")) hubs))))
  (foreach r rows
    (setq hub  (strcase (PW:Col r "HUB"))
          port (PW:PosInt (PW:Col r "PORT"))
          feed (strcase (PW:Col r "FEED"))
          ld   (PW:Col r "LOAD")
          lk   (strcase ld)
          ;; LOAD naming a hub: hub to hub
          hk   (if (member lk hubs) lk)
          old  (if (and (/= lk "") (not hk)) (PG:Get (assoc lk devs) "BLOCK"))
          why  nil)
    (cond
      ((= hub "") (setq why "no HUB"))
      ((not port) (setq why "PORT is blank or not a whole number"))
      ((vl-string-search "|" (strcat hub feed lk)) (setq why "a name cannot contain |"))
      ((member feed hubs) (setq why (strcat "FEED " feed " is also a HUB")))
      ((and (/= feed "") (assoc feed devs) (/= (PG:Get (assoc feed devs) "BLOCK") "SOURCE"))
       (setq why (strcat "FEED " feed " is already a LOAD")))
      ((= hk hub) (setq why "LOAD names this row's own HUB"))
      ((and (/= lk "") (= lk feed)) (setq why "LOAD and FEED are the same name"))
      ((and old (/= old "LOAD")) (setq why (strcat "LOAD " lk " is already the FEED"))))
    (if why
      (setq bad (cons (PG:Bad r why) bad))
      (progn
        ;; Hub: HUB MODEL is its block name; the HUB text is the name when HUB NAME is blank
        (PG:AddDev hub (list (cons "BLOCK" "HUB") (cons "BLKNAME" (PW:Col r "HUB MODEL"))
                             (cons "MODEL" (PW:Col r "HUB MODEL")) (cons "NAME" (PW:Col r "HUB NAME"))
                             (cons "LABEL" (PW:Col r "HUB")) (cons "STATE" (PW:Col r "HUB STATE"))))
        ;; Feed: one outlet, so a second hub on the same FEED is reported; a repeat on this hub is not
        (if (and (/= feed "")
                 (not (vl-some '(lambda (k) (and (= (car k) feed) (= (caddr k) hub))) links)))
          (progn
            (PG:AddDev feed (list (cons "BLOCK" "SOURCE") (cons "NAME" (PW:Col r "FEED"))
                                  (cons "MODEL" (PW:Col r "FEED MODEL"))))
            (PG:Link r feed 1 hub 1 "SOURCE>HUB")))
        (cond
          (hk
           (PG:AddDev hk (list (cons "PILL" (PW:Col r "LOAD LABEL"))))
           (PG:Link r hub port hk 1 "HUB>HUB"))
          ((/= lk "")
           (PG:AddDev lk (list (cons "BLOCK" "LOAD") (cons "NAME" ld) (cons "MODEL" (PW:Col r "LOAD MODEL"))
                               (cons "PILL" (PW:Col r "LOAD LABEL"))))
           (PG:Link r hub port lk 1 "HUB>LOAD"))))))
  (list devs (reverse links) (reverse bad)))

;; ----------------------------------------------------------------------------
;; 3C. DEVICE AND PORT CHECKS
;; Every device needs its block in the drawing; each link end needs a matching
;; P_IN_n / P_OUT_n attribute on that block.
;; ----------------------------------------------------------------------------
;; Block name for dev: HUB MODEL for hubs, *PW:BLOCKS* for the rest.
(defun PG:BlockName (dev)
  (if (= (PG:Get dev "BLOCK") "HUB")
    (PG:Get dev "BLKNAME")
    (PW:BlockFor (PG:Get dev "BLOCK"))))

;; Attribute tags (ALL CAPS) defined in block name.
(defun PG:BlockTags (name / tags)
  (vlax-for o (vla-item (vla-get-Blocks (vla-get-ActiveDocument (vlax-get-acad-object))) name)
    (if (= (vla-get-ObjectName o) "AcDbAttributeDefinition")
      (setq tags (cons (strcase (vla-get-TagString o)) tags))))
  tags)

;; Why dev cannot be placed, or nil.
(defun PG:DevProblem (dev / blk)
  (setq blk (PG:BlockName dev))
  (cond
    ;; A hub named only in LOAD, whose own rows were all skipped
    ((not (PG:Get dev "BLOCK")) "every row of this hub was skipped")
    ((and (= (PG:Get dev "BLOCK") "HUB") (not blk)) "hub has no HUB MODEL")
    ((not blk) (strcat "type " (PG:Get dev "BLOCK") " is not in *PW:BLOCKS*"))
    ((not (tblsearch "BLOCK" blk)) (strcat "no block named " blk " in this drawing"))))

;; Checks every device and stores its block's tags. Returns (goodDevs droppedKeys badStrings).
(defun PG:CheckDevs (devs / ok dropped bad why)
  (foreach d devs
    (if (setq why (PG:DevProblem d))
      (setq bad     (cons (strcat (car d) ": " why) bad)
            dropped (cons (car d) dropped))
      (setq ok (cons (PG:Put d "TAGS" (PG:BlockTags (PG:BlockName d))) ok))))
  (list (reverse ok) dropped (reverse bad)))

;; Why link k cannot be drawn (skipped device or missing port), or nil.
(defun PG:LinkProblem (k devs / f to)
  (setq f  (assoc (car k) devs)
        to (assoc (caddr k) devs))
  (cond
    ((or (not f) (not to))
     (strcat (car k) " > " (caddr k) ": skipped, a device on it was skipped"))
    ((not (member (strcat "P_OUT_" (itoa (cadr k))) (PG:Get f "TAGS")))
     (strcat (car k) ": no P_OUT_" (itoa (cadr k)) " on block " (PG:BlockName f)))
    ((not (member (strcat "P_IN_" (itoa (cadddr k))) (PG:Get to "TAGS")))
     (strcat (caddr k) ": no P_IN_" (itoa (cadddr k)) " on block " (PG:BlockName to)))))

;; ----------------------------------------------------------------------------
;; 4. PLACEMENT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. INSERT HELPERS
;; Insert a block in model space, fill attributes by tag, set the visibility state.
;; ----------------------------------------------------------------------------
(defun PG:Insert (name pt layer / obj)
  (setq obj (vla-InsertBlock
              (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
              (vlax-3d-point pt) name 1.0 1.0 1.0 0.0))
  (if layer (vla-put-Layer obj layer))
  obj)

;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored.
(defun PG:SetAtts (obj pairs / hit)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
      (vla-put-TextString a (cdr hit)))))

;; Sets the first dynamic property that allows state as a value (the visibility list)
(defun PG:SetVis (obj state / done)
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (if (and (not done)
             (= (vla-get-ReadOnly p) :vlax-false)
             (member state (vlax-get p 'AllowedValues)))
      (progn
        (vla-put-Value p (vlax-make-variant state vlax-vbString))
        (setq done T))))
  done)

;; ----------------------------------------------------------------------------
;; 4B. FILL ONE BLOCK
;; Writes EQUIP_TAG, EQUIP_MODEL, EQUIP_NAME and hidden SRC_n ("FROM|outlet|SIGNAL")
;; for each fed input. Port labels keep the block defaults.
;; ----------------------------------------------------------------------------
(defun PG:FillEquip (obj dev links / pairs)
  (setq pairs (list (cons "EQUIP_TAG" (car dev))
                    (cons "EQUIP_MODEL" (cond ((PG:Get dev "MODEL")) ("")))
                    (cons "EQUIP_NAME" (cond ((PG:Get dev "NAME")) ((PG:Get dev "LABEL")) ("")))))
  (foreach k links
    (if (= (caddr k) (car dev))
      (setq pairs (cons (cons (strcat "SRC_" (itoa (cadddr k)))
                              (strcat (car k) "|" (itoa (cadr k)) "|" (nth 4 k)))
                        pairs))))
  (PG:SetAtts obj pairs))

;; ----------------------------------------------------------------------------
;; 4C. PLACE BY CORNER AND FRAME
;; PG:PlaceTL inserts a device and moves it so its visible box's top-left is at pt.
;; PG:Frame draws a closed box around a box with its title centered under it.
;; Boxes are ((minX minY) (maxX maxY)).
;; ----------------------------------------------------------------------------
;; Smallest box holding a and b (either may be nil).
(defun PG:Union (a b)
  (cond
    ((not a) b)
    ((not b) a)
    (T (list (list (min (caar a) (caar b)) (min (cadar a) (cadar b)))
             (list (max (caadr a) (caadr b)) (max (cadadr a) (cadadr b)))))))

;; Inserts dev, sets a typed HUB STATE, fills it and tags it (type pill) for
;; PowerConnect, then moves it to pt by its top-left. Returns its box. Adds the
;; block to C:PWRGRID's placed list.
(defun PG:PlaceTL (dev pt links / obj st box dx dy)
  (setq obj (PG:Insert (PG:BlockName dev) '(0.0 0.0 0.0) nil))
  (if (and (setq st (PG:Get dev "STATE")) (not (PG:SetVis obj st)))
    (princ (strcat "\nPWRGRID: no visibility state \"" st "\" on " (car dev))))
  (PG:FillEquip obj dev links)
  (setq placed (cons (vlax-vla-object->ename obj) placed))
  (PW:PutXdata (vlax-vla-object->ename obj) *PW:INFO-APP*
               (list (PG:Get dev "BLOCK") (cond ((PG:Get dev "PILL")) (""))))
  ;; Measured after the state is set; a block with no readable box counts as 1" square
  (setq box (cond ((PW:VisibleBox (vlax-vla-object->ename obj))) ('((0.0 -1.0) (1.0 0.0))))
        dx  (- (car pt) (caar box))
        dy  (- (cadr pt) (cadadr box)))
  (vla-Move obj (vlax-3d-point 0.0 0.0 0.0) (vlax-3d-point dx dy 0.0))
  (mapcar '(lambda (p) (list (+ (car p) dx) (+ (cadr p) dy))) box))

;; Draws the frame on the current layer. Returns the box of frame plus title.
(defun PG:Frame (box title / space p lo hi pl txt pt)
  (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        p     *PG:FRAME-PAD*
        lo    (list (- (caar box) p) (- (cadar box) p))
        hi    (list (+ (caadr box) p) (+ (cadadr box) p))
        pl    (PW:CreateLWPolyline space (list lo (list (car hi) (cadr lo)) hi (list (car lo) (cadr hi)))
                                   (getvar "CLAYER"))
        pt    (vlax-3d-point (/ (+ (car lo) (car hi)) 2.0) (- (cadr lo) *PG:TEXT-GAP*) 0.0))
  (vla-put-Closed pl :vlax-true)
  (setq txt (vla-AddText space title pt *PG:TEXT-H*))
  (vla-put-Alignment txt acAlignmentTopCenter)
  (vla-put-TextAlignmentPoint txt pt)
  (list (list (car lo) (- (cadr lo) *PG:TEXT-GAP* *PG:TEXT-H*)) hi))

;; ----------------------------------------------------------------------------
;; 4D. PLACE DEVICES
;; Spine at X 0 from the top: surge, then hubs in feed order. Each hub's loads sit
;; to its right, odd outlets in the near column and even outlets in the far column
;; half a row lower. Loads of a hub that also feeds hubs (UPS) go below the last
;; hub in the near column. One closet frame. Returns count.
;; ----------------------------------------------------------------------------
;; T when hub h is fed by another hub.
(defun PG:HubFed (h hubs links)
  (vl-some '(lambda (k) (and (= (caddr k) (car h)) (assoc (car k) hubs))) links))

;; Links from h into a device in devs, by outlet number.
(defun PG:LinksFrom (h devs links)
  (vl-sort (vl-remove-if-not '(lambda (k) (and (= (car k) (car h)) (assoc (caddr k) devs))) links)
           '(lambda (a b) (< (cadr a) (cadr b)))))

;; Hub h followed by the hubs it feeds, depth first by outlet. seen stops loops.
(defun PG:HubTree (h hubs links seen / out)
  (if (not (member (car h) seen))
    (progn
      (setq seen (cons (car h) seen)
            out  (list h))
      (foreach k (PG:LinksFrom h hubs links)
        (setq out (append out (PG:HubTree (assoc (caddr k) hubs) hubs links seen))))
      out)))

;; Spine order; hubs left out by a loop go last.
(defun PG:HubOrder (hubs links / out)
  (foreach h (vl-remove-if '(lambda (h) (PG:HubFed h hubs links)) hubs)
    (setq out (append out (PG:HubTree h hubs links nil))))
  (append out (vl-remove-if '(lambda (h) (member h out)) hubs)))

(defun PG:PlaceAll (devs links / srcs hubs loads late box closet y top bot n odd k)
  (setq n 0 y 0.0)
  (foreach d devs
    (cond
      ((= (PG:Get d "BLOCK") "SOURCE") (setq srcs (append srcs (list d))))
      ((= (PG:Get d "BLOCK") "HUB") (setq hubs (append hubs (list d))))
      ;; Loads with no drawn feed are placed with the late loads
      ((not (vl-some '(lambda (k) (= (caddr k) (car d))) links)) (setq late (append late (list d))))
      (T (setq loads (append loads (list d))))))
  ;; Spine: surge first
  (foreach d srcs
    (setq box    (PG:PlaceTL d (list 0.0 y) links)
          closet (PG:Union closet box)
          y      (- (cadar box) *PW:HUB-GAP*)
          n      (1+ n)))
  (foreach h (PG:HubOrder hubs links)
    (setq box    (PG:PlaceTL h (list 0.0 y) links)
          closet (PG:Union closet box)
          top    (cadadr box)
          bot    (cadar box)
          n      (1+ n))
    (if (PG:LinksFrom h hubs links)
      ;; Feeds hubs: its loads wait for the bottom
      (foreach k (PG:LinksFrom h loads links)
        (setq late (append late (list (assoc (caddr k) loads)))))
      ;; Outlets 1-2 share row 0, 3-4 row 1, and so on
      (foreach k (PG:LinksFrom h loads links)
        (setq odd    (= (rem (cadr k) 2) 1)
              box    (PG:PlaceTL (assoc (caddr k) loads)
                                 (list (if odd *PW:NEAR-X* *PW:FAR-X*)
                                       (- top (* (/ (1- (cadr k)) 2) *PW:ROW-STEP*)
                                          (if odd 0.0 (/ *PW:ROW-STEP* 2.0))))
                                 links)
              closet (PG:Union closet box)
              bot    (min bot (cadar box))
              n      (1+ n))))
    (setq y (- bot *PW:HUB-GAP*)))
  ;; Late loads: near column, one row each
  (foreach d late
    (setq box    (PG:PlaceTL d (list *PW:NEAR-X* y) links)
          closet (PG:Union closet box)
          y      (- y *PW:ROW-STEP*)
          n      (1+ n)))
  (if closet (PG:Frame closet *PW:HEADEND-NAME*))
  n)

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the picked sheet, builds and checks devices, places them inside one
;; undo mark, lists what was skipped, then runs PowerConnect on the placed blocks.
;; ----------------------------------------------------------------------------
(defun C:PWRGRID (/ olderr markStarted sheet res devs links bad dropped why ok n placed ss path)
  (cond
    ((not (PG:CheckCommon)))
    ((not (setq sheet (PW:ReadWorkbook)))
     (princ "\nNo diagram sheet read."))
    (T
     (setq res     (PG:Build (cdr sheet))
           links   (cadr res)
           bad     (caddr res)
           res     (PG:CheckDevs (car res))
           devs    (car res)
           dropped (cadr res)
           bad     (append bad (caddr res)))
     ;; Links to a skipped device or a missing port are reported and dropped
     (foreach k links
       (if (setq why (PG:LinkProblem k devs))
         (setq bad (append bad (list why)))
         (setq ok (cons k ok))))
     (setq links (reverse ok))
     (PW:StartCmd "PWRGRID")
     (setq n (PG:PlaceAll devs links))
     (PW:EndCmd)
     (princ (strcat "\nPlaced " (itoa n) " block(s) from sheet " (car sheet)
                    " with " (itoa (length links)) " link(s)."))
     (if bad
       (progn
         (princ (strcat "\nSkipped " (itoa (length bad)) " item(s):"))
         (foreach b bad (princ (strcat "\n  " b)))))
     ;; Connect what was placed; PowerConnect.lsp is loaded from the support path if needed
     (if (and (not PC:Run) (setq path (findfile "PowerConnect.lsp")))
       (load path nil))
     (cond
       ((not placed))
       ((not PC:Run) (princ "\nPowerConnect.lsp not found, so nothing was connected. Load it and run PWRCONNECT."))
       (T
        (setq ss (ssadd))
        (foreach e placed (ssadd e ss))
        (PC:Run ss)))))
  (princ))
