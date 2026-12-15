;;; ============================================================================
;;; VidGrid.lsp
;;; Command: VIDGRID
;;; Reads one diagram sheet (one row per hub port), places the sources, hubs,
;;; receivers and displays it names in closet and room frames, and fills their
;;; attributes. Needs VidCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches, measured between visible block edges.
;; ----------------------------------------------------------------------------
(setq *VG:SRC-GAP* 12.0)      ; Gap between stacked sources
(setq *VG:COL-GAP* 120.0)     ; Gap from the sources column to the hub column
(setq *VG:HUB-GAP* 48.0)      ; Gap between stacked hubs
(setq *VG:FRAME-PAD* 12.0)    ; Gap from blocks to their frame
(setq *VG:TEXT-H* 4.5)        ; Frame title text height
(setq *VG:TEXT-GAP* 3.0)      ; Gap from a frame's bottom to its title
(setq *VG:ROOM-GAP-X* 240.0)  ; Gap from the closet frame to the room column
(setq *VG:ROOM-GAP-Y* 24.0)   ; Gap between room frames (below the title)
(setq *VG:ROOM-DEV-GAP* 36.0) ; Gap between blocks inside a room

;; ----------------------------------------------------------------------------
;; 2. VIDCOMMON CHECK
;; Loads VidCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun VG:CheckCommon (/ path)
  (if (and (not *VD:COMMON-LOADED*)
           (setq path (findfile "VidCommon.lsp")))
    (load path nil))
  (if *VD:COMMON-LOADED*
    T
    (progn
      (princ "\nVIDGRID needs VidCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET ROWS
;; Turns each hub-port row into devices and links.
;; Device: (KEY (field . value) ...), fields BLOCK (type) BLKNAME (hubs) MODEL NAME
;; LABEL LOCATION OFE STATE, IN and OUT (highest port used), TAGS (set by 3C).
;; Link: (fromKey fromPort toKey toPort signal).
;; ----------------------------------------------------------------------------
;; "Row n: reason"
(defun VG:Bad (r why) (strcat "Row " (itoa (car r)) ": " why))

;; a, or b when a is "".
(defun VG:Or (a b) (if (= a "") b a))

;; Field of dev, or nil.
(defun VG:Get (dev key) (cdr (assoc key (cdr dev))))

;; dev with key set to val.
(defun VG:Put (dev key val)
  (cons (car dev) (cons (cons key val) (vl-remove (assoc key (cdr dev)) (cdr dev)))))

;; ----------------------------------------------------------------------------
;; 3A. DEVICES AND LINKS
;; VG:AddDev adds or updates a device; the first non-empty value wins per field.
;; VG:Link adds a link and marks its ports used. Both set VG:Build's devs, links,
;; used and bad, which VG:Build declares as locals.
;; ----------------------------------------------------------------------------
(defun VG:AddDev (key fields / dev)
  (setq dev (cond ((assoc key devs)) ((list key (cons "IN" 0) (cons "OUT" 0)))))
  (foreach f fields
    (if (and (/= (cdr f) "") (not (VG:Get dev (car f))))
      (setq dev (VG:Put dev (car f) (cdr f)))))
  (setq devs (if (assoc key devs)
               (subst dev (assoc key devs) devs)
               (append devs (list dev)))))

;; Raises side ("IN"/"OUT") of key to at least n.
(defun VG:UsePort (key side n / dev)
  (setq dev  (assoc key devs)
        devs (subst (VG:Put dev side (max n (VG:Get dev side))) dev devs)))

;; Link type ("HUB>RECEIVER") picks the signal from *VD:LINK-SIGNALS*.
(defun VG:Link (r fk fp tk tp linkType / inKey outKey)
  (setq inKey  (strcat tk "<" (itoa tp))
        outKey (strcat fk ">" (itoa fp)))
  (cond
    ((member inKey used) (setq bad (cons (VG:Bad r (strcat tk " input " (itoa tp) " is already fed")) bad)))
    ((member outKey used) (setq bad (cons (VG:Bad r (strcat fk " output " (itoa fp) " is already used")) bad)))
    (T
     (setq used  (cons inKey (cons outKey used))
           links (cons (list fk fp tk tp (cdr (assoc linkType *VD:LINK-SIGNALS*))) links))
     (VG:UsePort fk "OUT" fp)
     (VG:UsePort tk "IN" tp))))

;; ----------------------------------------------------------------------------
;; 3B. ROW READING
;; Each row: SOURCE -> hub input PORT; hub output PORT -> RECEIVER -> DISPLAY in
;; ROOM (or straight to the display with no RECEIVER MODEL); a ROOM that is a HUB
;; name links to that hub's input 1 and makes no room. Returns (devs links bad).
;; ----------------------------------------------------------------------------
(defun VG:Build (rows / hubs devs links used bad hub port src room hk rk dk why)
  (foreach r rows
    (if (/= (VD:Col r "HUB") "") (setq hubs (cons (strcase (VD:Col r "HUB")) hubs))))
  (foreach r rows
    (setq hub  (strcase (VD:Col r "HUB"))
          port (VD:PosInt (VD:Col r "PORT"))
          src  (strcase (VD:Col r "SOURCE"))
          room (VD:Col r "ROOM")
          ;; ROOM naming a hub: hub to hub, no room devices
          hk   (if (member (strcase room) hubs) (strcase room))
          rk   (if (and (/= room "") (not hk) (/= (VD:Col r "RECEIVER MODEL") ""))
                 (strcase (VG:Or (VD:Col r "RECEIVER NAME") (strcat room " A/V BALUN"))))
          dk   (if (and (/= room "") (not hk)) (strcase (VG:Or (VD:Col r "DISPLAY NAME") (strcat room " HDTV"))))
          why  nil)
    (cond
      ((= hub "") (setq why "no HUB"))
      ((not port) (setq why "PORT is not a number"))
      ((vl-string-search "|" (strcat hub src (if rk rk "") (if dk dk ""))) (setq why "a name cannot contain |"))
      ((member src hubs) (setq why (strcat "SOURCE " src " is also a HUB")))
      ((= hk hub) (setq why "ROOM names this row's own HUB"))
      ((and hk (vl-some '(lambda (c) (/= (VD:Col r c) ""))
                        '("RECEIVER MODEL" "RECEIVER NAME" "DISPLAY MODEL" "DISPLAY NAME")))
       (setq why (strcat "ROOM " hk " is a HUB, so the receiver and display columns must be blank")))
      ((or (and rk (or (assoc rk devs) (member rk hubs))) (and dk (or (assoc dk devs) (member dk hubs))))
       (setq why (strcat "room device name " (if (and rk (or (assoc rk devs) (member rk hubs))) rk dk) " is already used"))))
    (if why
      (setq bad (cons (VG:Bad r why) bad))
      (progn
;; Hub: HUB MODEL is its block name; LABEL (the HUB text) is the name when HUB NAME is blank
        (VG:AddDev hub (list (cons "BLOCK" "HUB") (cons "BLKNAME" (VD:Col r "HUB MODEL"))
                             (cons "MODEL" (VD:Col r "HUB MODEL")) (cons "NAME" (VD:Col r "HUB NAME"))
                             (cons "LABEL" (VD:Col r "HUB")) (cons "STATE" (VD:Col r "HUB STATE"))
                             (cons "LOCATION" *VD:HEADEND-NAME*)))
        ;; Source: a second row for the same source uses its next output
        (if (/= src "")
          (progn
            (VG:AddDev src (list (cons "BLOCK" "SOURCE") (cons "NAME" (VD:Col r "SOURCE"))
                                 (cons "MODEL" (VD:Col r "SOURCE MODEL")) (cons "OFE" (VD:Col r "OFE"))
                                 (cons "LOCATION" *VD:HEADEND-NAME*)))
            (VG:Link r src (1+ (VG:Get (assoc src devs) "OUT")) hub port "SOURCE>HUB")))
        (cond
          (rk
           (VG:AddDev rk (list (cons "BLOCK" "RECEIVER") (cons "MODEL" (VD:Col r "RECEIVER MODEL"))
                               (cons "NAME" (VG:Or (VD:Col r "RECEIVER NAME") (strcat room " A/V BALUN")))
                               (cons "LOCATION" room)))
           (VG:AddDev dk (list (cons "BLOCK" "DISPLAY") (cons "MODEL" (VD:Col r "DISPLAY MODEL"))
                               (cons "NAME" (VG:Or (VD:Col r "DISPLAY NAME") (strcat room " HDTV")))
                               (cons "LOCATION" room)))
           (VG:Link r hub port rk 1 "HUB>RECEIVER")
           (VG:Link r rk 1 dk 1 "RECEIVER>DISPLAY"))
          (dk
           (VG:AddDev dk (list (cons "BLOCK" "DISPLAY") (cons "MODEL" (VD:Col r "DISPLAY MODEL"))
                               (cons "NAME" (VG:Or (VD:Col r "DISPLAY NAME") (strcat room " HDTV")))
                               (cons "LOCATION" room)))
           (VG:Link r hub port dk 1 "HUB>DISPLAY"))
          ;; Hub to hub: always that hub's input 1
          (hk (VG:Link r hub port hk 1 "HUB>HUB"))))))
  (list devs (reverse links) (reverse bad)))

;; ----------------------------------------------------------------------------
;; 3C. DEVICE AND PORT CHECKS
;; Every device needs its block in the drawing; each link end needs a matching
;; P_IN_n / P_OUT_n attribute on that block.
;; ----------------------------------------------------------------------------
;; Block name for dev: HUB MODEL for hubs, *VD:BLOCKS* for the rest.
(defun VG:BlockName (dev)
  (if (= (VG:Get dev "BLOCK") "HUB")
    (VG:Get dev "BLKNAME")
    (VD:BlockFor (VG:Get dev "BLOCK"))))

;; Attribute tags (ALL CAPS) defined in block name.
(defun VG:BlockTags (name / tags)
  (vlax-for o (vla-item (vla-get-Blocks (vla-get-ActiveDocument (vlax-get-acad-object))) name)
    (if (= (vla-get-ObjectName o) "AcDbAttributeDefinition")
      (setq tags (cons (strcase (vla-get-TagString o)) tags))))
  tags)

;; Why dev cannot be placed, or nil.
(defun VG:DevProblem (dev / blk)
  (setq blk (VG:BlockName dev))
  (cond
    ((and (= (VG:Get dev "BLOCK") "HUB") (not blk)) "hub has no HUB MODEL")
    ((not blk) (strcat "type " (VG:Get dev "BLOCK") " is not in *VD:BLOCKS*"))
    ((not (tblsearch "BLOCK" blk)) (strcat "no block named " blk " in this drawing"))))

;; Checks every device and stores its block's tags. Returns (goodDevs droppedKeys badStrings).
(defun VG:CheckDevs (devs / ok dropped bad why)
  (foreach d devs
    (if (setq why (VG:DevProblem d))
      (setq bad     (cons (strcat (car d) ": " why) bad)
            dropped (cons (car d) dropped))
      (setq ok (cons (VG:Put d "TAGS" (VG:BlockTags (VG:BlockName d))) ok))))
  (list (reverse ok) dropped (reverse bad)))

;; Why link k cannot be drawn (skipped device or missing port), or nil.
(defun VG:LinkProblem (k devs / f to)
  (setq f  (assoc (car k) devs)
        to (assoc (caddr k) devs))
  (cond
    ((or (not f) (not to))
     (strcat (car k) " > " (caddr k) ": skipped, a device on it was skipped"))
    ((not (member (strcat "P_OUT_" (itoa (cadr k))) (VG:Get f "TAGS")))
     (strcat (car k) ": no P_OUT_" (itoa (cadr k)) " on block " (VG:BlockName f)))
    ((not (member (strcat "P_IN_" (itoa (cadddr k))) (VG:Get to "TAGS")))
     (strcat (caddr k) ": no P_IN_" (itoa (cadddr k)) " on block " (VG:BlockName to)))))

;; ----------------------------------------------------------------------------
;; 4. PLACEMENT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. INSERT HELPERS
;; Copied from NetGrid 4A: insert in model space, fill attributes by tag, set visibility.
;; ----------------------------------------------------------------------------
(defun VG:Insert (name pt layer / obj)
  (setq obj (vla-InsertBlock
              (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
              (vlax-3d-point pt) name 1.0 1.0 1.0 0.0))
  (if layer (vla-put-Layer obj layer))
  obj)

;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored.
(defun VG:SetAtts (obj pairs / hit)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
      (vla-put-TextString a (cdr hit)))))

;; Sets the first dynamic property that allows state as a value (the visibility list)
(defun VG:SetVis (obj state / done)
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (if (and (not done)
             (= (vla-get-ReadOnly p) :vlax-false)
             (member state (vlax-get p 'AllowedValues)))
      (progn
        (vla-put-Value p (vlax-make-variant state vlax-vbString))
        (setq done T))))
  done)

;; State to set, or nil to keep the block's default. Only hubs with a HUB STATE get one:
;; a number picks the first *VD:STATE-PORTS* state for the block with at least that many
;; ports; other text is used as typed. Prints a warning when the table has no match.
(defun VG:PickState (dev / st n blk hit)
  (setq st  (VG:Get dev "STATE")
        n   (if st (VD:PosInt st))
        blk (strcase (cond ((VG:Get dev "BLKNAME")) (""))))
  (cond
    ((or (/= (VG:Get dev "BLOCK") "HUB") (not st)) nil)
    ((not n) st)
    (T
     (foreach b *VD:STATE-PORTS*
       (if (= (strcase (car b)) blk)
         (foreach s (cdr b)
           (if (and (not hit) (>= (car s) n)) (setq hit (cdr s))))))
     (if (not hit)
       (princ (strcat "\nVIDGRID: no *VD:STATE-PORTS* state for " blk " has " st
                      " ports; " (car dev) " left at its default.")))
     hit)))

;; ----------------------------------------------------------------------------
;; 4B. FILL ONE BLOCK
;; Writes EQUIP_TAG, EQUIP_MODEL, EQUIP_NAME, EQUIP_OFE and hidden SRC_n
;; ("FROM|port|SIGNAL") for each fed input. Port labels keep the block defaults.
;; ----------------------------------------------------------------------------
(defun VG:FillEquip (obj dev links / pairs)
  (setq pairs (list (cons "EQUIP_TAG" (car dev))
                    (cons "EQUIP_MODEL" (cond ((VG:Get dev "MODEL")) ("")))
                    (cons "EQUIP_NAME" (cond ((VG:Get dev "NAME")) ((VG:Get dev "LABEL")) ("")))
                    (cons "EQUIP_OFE" (if (= (strcase (cond ((VG:Get dev "OFE")) (""))) "Y") "OFE Equipment" ""))))
  (foreach k links
    (if (= (caddr k) (car dev))
      (setq pairs (cons (cons (strcat "SRC_" (itoa (cadddr k)))
                              (strcat (car k) "|" (itoa (cadr k)) "|" (nth 4 k)))
                        pairs))))
  (VG:SetAtts obj pairs))

;; ----------------------------------------------------------------------------
;; 4C. PLACE BY CORNER AND FRAMES
;; VG:PlaceTL inserts a device and moves it so its visible box's top-left is at pt.
;; VG:Frame draws a closed box around a box with its title centered under it.
;; Boxes are ((minX minY) (maxX maxY)).
;; ----------------------------------------------------------------------------
;; Smallest box holding a and b (either may be nil).
(defun VG:Union (a b)
  (cond
    ((not a) b)
    ((not b) a)
    (T (list (list (min (caar a) (caar b)) (min (cadar a) (cadar b)))
             (list (max (caadr a) (caadr b)) (max (cadadr a) (cadadr b)))))))

;; Inserts dev, sets its state, fills it and tags it (type location) for VidConnect,
;; then moves it to pt by its top-left. Returns its box. Adds the block to
;; C:VIDGRID's placed list.
(defun VG:PlaceTL (dev pt links / obj st box dx dy)
  (setq obj (VG:Insert (VG:BlockName dev) '(0.0 0.0 0.0) nil))
  (if (and (setq st (VG:PickState dev)) (not (VG:SetVis obj st)))
    (princ (strcat "\nVIDGRID: no visibility state \"" st "\" on " (car dev))))
  (VG:FillEquip obj dev links)
  (setq placed (cons (vlax-vla-object->ename obj) placed))
  (VD:PutXdata (vlax-vla-object->ename obj) *VD:INFO-APP*
               (list (VG:Get dev "BLOCK") (cond ((VG:Get dev "LOCATION")) (""))))
  ;; Measured after the state is set; a block with no readable box counts as 1" square
  (setq box (cond ((VD:VisibleBox (vlax-vla-object->ename obj))) ('((0.0 -1.0) (1.0 0.0))))
        dx  (- (car pt) (caar box))
        dy  (- (cadr pt) (cadadr box)))
  (vla-Move obj (vlax-3d-point 0.0 0.0 0.0) (vlax-3d-point dx dy 0.0))
  (mapcar '(lambda (p) (list (+ (car p) dx) (+ (cadr p) dy))) box))

;; Draws the frame on the current layer. Returns the box of frame plus title.
(defun VG:Frame (box title / space p lo hi pl txt pt)
  (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        p     *VG:FRAME-PAD*
        lo    (list (- (caar box) p) (- (cadar box) p))
        hi    (list (+ (caadr box) p) (+ (cadadr box) p))
        pl    (VD:CreateLWPolyline space (list lo (list (car hi) (cadr lo)) hi (list (car lo) (cadr hi)))
                                   (getvar "CLAYER"))
        pt    (vlax-3d-point (/ (+ (car lo) (car hi)) 2.0) (- (cadr lo) *VG:TEXT-GAP*) 0.0))
  (vla-put-Closed pl :vlax-true)
  (setq txt (vla-AddText space title pt *VG:TEXT-H*))
  (vla-put-Alignment txt acAlignmentTopCenter)
  (vla-put-TextAlignmentPoint txt pt)
  (list (list (car lo) (- (cadr lo) *VG:TEXT-GAP* *VG:TEXT-H*)) hi))

;; ----------------------------------------------------------------------------
;; 4D. PLACE DEVICES
;; Closet frame at 0,0: sources in one column (sheet order), hubs to the right,
;; each hub followed by the hubs it feeds. Room frames stack down to the right of
;; the closet in first-appearance order, blocks left to right. Returns count.
;; ----------------------------------------------------------------------------
;; T when hub h is fed by another hub.
(defun VG:HubFed (h hubs links)
  (vl-some '(lambda (k) (and (= (caddr k) (car h)) (assoc (car k) hubs))) links))

;; Hub h followed by the hubs it feeds, depth first. seen stops loops.
(defun VG:HubTree (h hubs links seen / out)
  (if (not (member (car h) seen))
    (progn
      (setq seen (cons (car h) seen)
            out  (list h))
      (foreach f (vl-remove-if-not '(lambda (x) (vl-some '(lambda (k) (and (= (car k) (car h)) (= (caddr k) (car x)))) links))
                                   hubs)
        (setq out (append out (VG:HubTree f hubs links seen))))
      out)))

;; Hub column order; hubs left out by a loop go last.
(defun VG:HubOrder (hubs links / out)
  (foreach h (vl-remove-if '(lambda (h) (VG:HubFed h hubs links)) hubs)
    (setq out (append out (VG:HubTree h hubs links nil))))
  (append out (vl-remove-if '(lambda (h) (member h out)) hubs)))

(defun VG:PlaceAll (devs links / srcs hubs rooms key closet box rb fb x y n)
  (setq n 0)
  (foreach d devs
    (cond
      ((= (VG:Get d "BLOCK") "SOURCE") (setq srcs (append srcs (list d))))
      ((= (VG:Get d "BLOCK") "HUB") (setq hubs (append hubs (list d))))
      ;; Rooms: (KEY title), first appearance
      ((not (assoc (setq key (strcase (VG:Get d "LOCATION"))) rooms))
       (setq rooms (append rooms (list (list key (VG:Get d "LOCATION"))))))))
  ;; Sources column
  (setq y 0.0)
  (foreach d srcs
    (setq box    (VG:PlaceTL d (list 0.0 y) links)
          closet (VG:Union closet box)
          y      (- (cadar box) *VG:SRC-GAP*)
          n      (1+ n)))
  ;; Hub column
  (setq x (if closet (+ (caadr closet) *VG:COL-GAP*) 0.0)
        y 0.0)
  (foreach d (VG:HubOrder hubs links)
    (setq box    (VG:PlaceTL d (list x y) links)
          closet (VG:Union closet box)
          y      (- (cadar box) *VG:HUB-GAP*)
          n      (1+ n)))
  (if closet (setq fb (VG:Frame closet *VD:HEADEND-NAME*)))
  ;; Room column, top level with the closet frame's top
  (setq y (if fb (cadadr fb) 0.0))
  (foreach rm rooms
    (setq x  (+ (if fb (caadr fb) 0.0) *VG:ROOM-GAP-X* *VG:FRAME-PAD*)
          rb nil)
    (foreach d (vl-remove-if-not '(lambda (d) (= (strcase (VG:Get d "LOCATION")) (car rm))) devs)
      (setq box (VG:PlaceTL d (list x (- y *VG:FRAME-PAD*)) links)
            rb  (VG:Union rb box)
            x   (+ (caadr box) *VG:ROOM-DEV-GAP*)
            n   (1+ n)))
    (setq y (- (cadar (VG:Frame rb (cadr rm))) *VG:ROOM-GAP-Y*)))
  n)

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the picked sheet, builds and checks devices, places them inside one
;; undo mark, lists what was skipped, then runs VIDCONNECT on the placed blocks.
;; ----------------------------------------------------------------------------
(defun C:VIDGRID (/ olderr markStarted sheet res devs links bad dropped why ok n placed ss path)
  (cond
    ((not (VG:CheckCommon)))
    ((not (setq sheet (VD:ReadWorkbook)))
     (princ "\nNo diagram sheet read."))
    (T
     (setq res     (VG:Build (cdr sheet))
           links   (cadr res)
           bad     (caddr res)
           res     (VG:CheckDevs (car res))
           devs    (car res)
           dropped (cadr res)
           bad     (append bad (caddr res)))
     ;; Links to a skipped device or a missing port are reported and dropped
     (foreach k links
       (if (setq why (VG:LinkProblem k devs))
         (setq bad (append bad (list why)))
         (setq ok (cons k ok))))
     (setq links (reverse ok))
     (VD:StartCmd "VIDGRID")
     (setq n (VG:PlaceAll devs links))
     (VD:EndCmd)
     (princ (strcat "\nPlaced " (itoa n) " block(s) from sheet " (car sheet)
                    " with " (itoa (length links)) " link(s)."))
     (if bad
       (progn
         (princ (strcat "\nSkipped " (itoa (length bad)) " item(s):"))
         (foreach b bad (princ (strcat "\n  " b)))))
     ;; Connect what was placed; VidConnect.lsp is loaded from the support path if needed
     (if (and (not VC:Run) (setq path (findfile "VidConnect.lsp")))
       (load path nil))
     (cond
       ((not placed))
       ((not VC:Run) (princ "\nVidConnect.lsp not found, so nothing was connected. Load it and run VIDCONNECT."))
       (T
        (setq ss (ssadd))
        (foreach e placed (ssadd e ss))
        (VC:Run ss)))))
  (princ))
