;; VidGrid.lsp: command VIDGRID. Reads one diagram sheet (one row per device), places the
;; sources, hubs, baluns and displays in closet and room frames, fills their attributes,
;; then runs VidConnect on them. Needs VidCommon.lsp.

(vl-load-com)
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches, measured between block edges.
;; ----------------------------------------------------------------------------
(setq *VG:SRC-GAP* 6.0)       ; Gap between stacked sources
(setq *VG:COL-GAP* 60.0)      ; Gap from the sources column to the hub column
(setq *VG:HUB-GAP* 24.0)      ; Gap between stacked hubs
(setq *VG:FRAME-PAD* 12.0)    ; Gap from blocks to the EQUIPMENT CLOSET frame
(setq *VG:ROOM-PAD* 6.0)      ; Gap from blocks to each room frame
(setq *VG:TEXT-H* 4.5)        ; EQUIPMENT CLOSET title text height
(setq *VG:ROOM-TEXT-H* 3.0)   ; Room frame title text height
(setq *VG:ROOM-TITLE-GAP* 3.0) ; Gap from a room's blocks down to its title
(setq *VG:TEXT-GAP* 3.0)      ; Gap from a frame's bottom edge up to its title (inside the frame)
(setq *VG:ROOM-GAP-X* 132.0)  ; Gap from the closet blocks to the room blocks
(setq *VG:ROOM-GAP-Y* 27.0)   ; Gap between the blocks of stacked rooms
(setq *VG:ROOM-DEV-GAP* 46.0) ; Gap between blocks inside a room

;; ----------------------------------------------------------------------------
;; 2. VIDCOMMON CHECK
;; Loads VidCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun VG:CheckCommon (/ path)
  (if (and (not *VD:LOADED*) (setq path (findfile "VidCommon.lsp")))
    (load path nil))
  (if *VD:LOADED*
    T
    (progn
      (princ "\nVIDGRID needs VidCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET ROWS
;; Turns each device row into devices and links.
;; Device: (KEY (field . value) ...), fields BLOCK (type) MODEL NAME LOCATION,
;; plus BLKNAME and PORTS (set by 3C).
;; Link: (fromKey fromPort toKey toPort), signal added by 3C.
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

;; T when s holds | or ;, the separators inside SRC_n.
(defun VG:HasSep (s) (if (or (vl-string-search "|" s) (vl-string-search ";" s)) T))

;; ----------------------------------------------------------------------------
;; 3A. DEVICES AND LINKS
;; VG:AddDev adds a device or fills its empty fields. VG:Link adds a link once
;; each input and output is free. Both set VG:Build's devs, links, used and bad.
;; ----------------------------------------------------------------------------
(defun VG:AddDev (key fields / dev)
  (setq dev (cond ((assoc key devs)) ((list key))))
  (foreach f fields
    (if (and (/= (cdr f) "") (not (VG:Get dev (car f))))
      (setq dev (VG:Put dev (car f) (cdr f)))))
  (setq devs (if (assoc key devs)
               (subst dev (assoc key devs) devs)
               (append devs (list dev)))))

;; Output fp of fk feeds input tp of tk.
(defun VG:Link (r fk fp tk tp / inKey outKey)
  (setq inKey  (strcat tk "<" (itoa tp))
        outKey (strcat fk ">" (itoa fp)))
  (cond
    ((member inKey used) (setq bad (cons (VG:Bad r (strcat tk " input " (itoa tp) " is already fed")) bad)))
    ((member outKey used) (setq bad (cons (VG:Bad r (strcat fk " output " (itoa fp) " is already used")) bad)))
    (T
     (setq used  (cons inKey (cons outKey used))
           links (cons (list fk fp tk tp) links)))))

;; ----------------------------------------------------------------------------
;; 3B. ROW READING
;; One row per device, by TYPE. SOURCE output 1 feeds VIDEO UPLINK hub input VIDEO PORT.
;; HUB with an uplink is fed from that hub's output VIDEO PORT into its own input 1.
;; DISPLAY is fed from hub output VIDEO PORT through a BALUN in its zone.
;; Names are matched in capitals. Returns (devs links bad).
;; ----------------------------------------------------------------------------
;; Upper-case text under hdr in r.
(defun VG:UCol (r hdr) (strcase (VD:Col r hdr)))

(defun VG:Build (rows / hubs zones zoneN devs links used bad typ name zone up port model rcv
                        dk bk n why)
  ;; Pass 1: hub names, and how many default-named baluns each zone needs
  (foreach r rows
    (setq typ (VG:UCol r "TYPE"))
    (cond
      ((= typ "HUB")
       (if (/= (VG:UCol r "DEVICE NAME") "") (setq hubs (cons (VG:UCol r "DEVICE NAME") hubs))))
      ((and (= typ "DISPLAY") (= (VG:UCol r "RECEIVER NAME") ""))
       (setq zone  (VG:UCol r "ZONE DESCRIPTION")
             zones (if (assoc zone zones)
                     (subst (cons zone (1+ (cdr (assoc zone zones)))) (assoc zone zones) zones)
                     (cons (cons zone 1) zones))))))
  ;; Pass 2: devices and links
  (foreach r rows
    (setq typ   (VG:UCol r "TYPE")
          name  (VG:UCol r "DEVICE NAME")
          zone  (VG:UCol r "ZONE DESCRIPTION")
          up    (VG:UCol r "VIDEO UPLINK")
          port  (VD:PosInt (VD:Col r "VIDEO PORT"))
          model (VG:UCol r "DEVICE MODEL")
          rcv   (VG:UCol r "RECEIVER NAME")
          dk    (if (= typ "DISPLAY") (strcat zone " " name))
          bk    nil
          why   nil)
    ;; Default balun name, numbered when the zone has more than one
    (if (and dk (= rcv ""))
      (progn
        ;; zoneN counts placed default baluns; it only advances when the row is used
        (setq n  (1+ (cond ((cdr (assoc zone zoneN))) (0)))
              bk (strcat zone " AV BALUN"))
        (if (> (cdr (assoc zone zones)) 1) (setq bk (strcat bk " " (itoa n)))))
      (if dk (setq bk rcv)))
    (cond
      ;; Rows with no TYPE and no name (IP table only) are ignored
      ((and (= typ "") (= name "")) (setq why ""))
      ((not (member typ '("SOURCE" "HUB" "DISPLAY"))) (setq why "TYPE must be SOURCE, HUB or DISPLAY"))
      ((= name "") (setq why "no DEVICE NAME"))
      ((VG:HasSep (strcat name up zone rcv)) (setq why "a name cannot contain | or ;"))
      ((and (= typ "HUB") (= model "")) (setq why "HUB needs DEVICE MODEL (its block name ends in (MODEL))"))
      ;; The model is part of the hub's block name, and block names cannot hold /
      ((and (= typ "HUB") (vl-string-search "/" model)) (setq why "a HUB's DEVICE MODEL cannot contain / (write - instead)"))
      ((and (= typ "HUB") (assoc name devs)) (setq why (strcat "hub " name " is already used")))
      ((and (= typ "HUB") (= up name)) (setq why "hub cannot feed itself"))
      ((and (= typ "SOURCE") (member name hubs)) (setq why (strcat "SOURCE " name " is also a HUB")))
      ;; A video source has one output, so its name can be on one row only
      ((and (= typ "SOURCE") (assoc name devs)) (setq why (strcat name " is already used (a source has one output)")))
      ((and (= typ "DISPLAY") (= zone "")) (setq why "DISPLAY needs a ZONE DESCRIPTION"))
      ((and dk (or (assoc dk devs) (member dk hubs))) (setq why (strcat "display name " dk " is already used")))
      ((and bk (or (assoc bk devs) (member bk hubs) (= bk dk))) (setq why (strcat "balun name " bk " is already used")))
      ((and (= up "") (/= typ "HUB")) (setq why "no VIDEO UPLINK"))
      ((and (/= up "") (not (member up hubs))) (setq why (strcat "VIDEO UPLINK " up " is not a HUB")))
      ((and (/= up "") (not port)) (setq why "VIDEO PORT is not a number")))
    (cond
      ((= why ""))
      (why (setq bad (cons (VG:Bad r why) bad)))
      ;; Hub: block found by its model in 3C; a hub uplink lands on input 1
      ((= typ "HUB")
       (VG:AddDev name (list (cons "BLOCK" "HUB") (cons "MODEL" model) (cons "NAME" name)
                             (cons "LOCATION" *VD:HEADEND-NAME*)))
       (if (/= up "") (VG:Link r up port name 1)))
      ;; Source: its one output feeds the hub
      ((= typ "SOURCE")
       (VG:AddDev name (list (cons "BLOCK" "SOURCE") (cons "NAME" name)
                             (cons "MODEL" (if (= model "OFE") *VD:OFE-TEXT* model))
                             (cons "LOCATION" *VD:HEADEND-NAME*)))
       (VG:Link r name 1 up port))
      ;; Display: hub output -> balun -> display, both in the zone's room
      (T
       (if (= rcv "") (setq zoneN (cons (cons zone n) (vl-remove (assoc zone zoneN) zoneN))))
       (VG:AddDev bk (list (cons "BLOCK" "BALUN") (cons "NAME" bk)
                           (cons "MODEL" (VG:Or (VG:UCol r "RECEIVER MODEL") *VD:BALUN-MODEL*))
                           (cons "LOCATION" zone)))
       (VG:AddDev dk (list (cons "BLOCK" "DISPLAY") (cons "NAME" dk)
                           (cons "MODEL" (if (= model "OFE") *VD:OFE-TEXT* model))
                           (cons "LOCATION" zone)))
       (VG:Link r up port bk 1)
       (VG:Link r bk 1 dk 1))))
  (list devs (reverse links) (reverse bad)))

;; ----------------------------------------------------------------------------
;; 3C. BLOCK AND PORT CHECKS
;; Every device needs its block in the drawing. Each link needs the feeding block's
;; P_<SIGNAL>_OUT_n and the fed block's P_<SIGNAL>_IN_n; the output's word is the signal.
;; ----------------------------------------------------------------------------
;; Block name for dev: VD:HubBlock by model for hubs, VD:BlockFor by type for the rest.
(defun VG:FindBlock (dev)
  (if (= (VG:Get dev "BLOCK") "HUB")
    (VD:HubBlock (VG:Get dev "MODEL"))
    (VD:BlockFor (VG:Get dev "BLOCK"))))

;; Ports defined in block name: ((side num signal) ...) from VD:ParseTag.
(defun VG:BlockPorts (name / port ports)
  (vlax-for o (vla-item (vla-get-Blocks (vla-get-ActiveDocument (vlax-get-acad-object))) name)
    (if (and (= (vla-get-ObjectName o) "AcDbAttributeDefinition")
             (setq port (VD:ParseTag (vla-get-TagString o))))
      (setq ports (cons port ports))))
  ports)

;; Port (side num signal) of dev, or nil.
(defun VG:Port (dev side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) p)) (VG:Get dev "PORTS")))

;; Checks every device and stores its block name and ports. Returns (goodDevs badStrings).
(defun VG:CheckDevs (devs / ok bad blk)
  (foreach d devs
    (setq blk (VG:FindBlock d))
    (cond
      ((and (not blk) (= (VG:Get d "BLOCK") "HUB"))
       (setq bad (cons (strcat (car d) ": no block named " (VD:BlockName "<WORD>")
                               " (" (VG:Get d "MODEL") ") in this drawing") bad)))
      ((not blk)
       (setq bad (cons (strcat (car d) ": type " (VG:Get d "BLOCK") " is not in *VD:BLOCKS*") bad)))
      ((not (tblsearch "BLOCK" blk))
       (setq bad (cons (strcat (car d) ": no block named " blk " in this drawing") bad)))
      (T
       (setq ok (cons (VG:Put (VG:Put d "BLKNAME" blk) "PORTS" (VG:BlockPorts blk)) ok)))))
  (list (reverse ok) (reverse bad)))

;; Link k with its signal added, or a string saying why it cannot be drawn.
(defun VG:CheckLink (k devs / f to out)
  (setq f  (assoc (car k) devs)
        to (assoc (caddr k) devs))
  (cond
    ((or (not f) (not to))
     (strcat (car k) " > " (caddr k) ": skipped, a device on it was skipped"))
    ((not (setq out (VG:Port f "OUT" (cadr k))))
     (strcat (car k) ": no P_<SIGNAL>_OUT_" (itoa (cadr k)) " on block " (VG:Get f "BLKNAME")))
    ((not (VG:Port to "IN" (cadddr k)))
     (strcat (caddr k) ": no P_<SIGNAL>_IN_" (itoa (cadddr k)) " on block " (VG:Get to "BLKNAME")))
    (T (append k (list (caddr out))))))

;; ----------------------------------------------------------------------------
;; 4. PLACEMENT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. INSERT HELPERS
;; Insert in model space and fill attributes by tag.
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

;; ----------------------------------------------------------------------------
;; 4B. FILL ONE BLOCK
;; Writes DEVICE_TAG, DEVICE_MODEL (generic blocks only have it), DEVICE_NAME and
;; hidden SRC_n ("FROM|port|SIGNAL") per fed input, all upper case. Port labels keep the defaults.
;; ----------------------------------------------------------------------------
(defun VG:FillEquip (obj dev links / pairs)
  (setq pairs (list (cons "DEVICE_TAG" (strcase (car dev)))
                    (cons "DEVICE_MODEL" (strcase (cond ((VG:Get dev "MODEL")) (""))))
                    (cons "DEVICE_NAME" (strcase (cond ((VG:Get dev "NAME")) (""))))))
  (foreach k links
    (if (= (caddr k) (car dev))
      (setq pairs (cons (cons (strcat "SRC_" (itoa (cadddr k)))
                              (strcat (car k) "|" (itoa (cadr k)) "|" (nth 4 k)))
                        pairs))))
  (VG:SetAtts obj pairs))

;; ----------------------------------------------------------------------------
;; 4C. PLACE BY CORNER AND FRAMES
;; VG:PlaceTL inserts a device and moves it so its box's top-left is at pt.
;; VG:Frame draws a closed box around a box with its title centered inside, along the bottom.
;; Boxes are ((minX minY) (maxX maxY)).
;; ----------------------------------------------------------------------------
;; Smallest box holding a and b (either may be nil).
(defun VG:Union (a b)
  (cond
    ((not a) b)
    ((not b) a)
    (T (list (list (min (caar a) (caar b)) (min (cadar a) (cadar b)))
             (list (max (caadr a) (caadr b)) (max (cadadr a) (cadadr b)))))))

;; Inserts dev, fills it, tags it (type location) for VidConnect and adds it to
;; C:VIDGRID's placed list, then moves it to pt by its top-left. Returns its box.
(defun VG:PlaceTL (dev pt links / obj ename box dx dy)
  (setq obj   (VG:Insert (VG:Get dev "BLKNAME") '(0.0 0.0 0.0) nil)
        ename (vlax-vla-object->ename obj))
  (VG:FillEquip obj dev links)
  (setq placed (cons ename placed))
  (VD:PutXdata ename *VD:INFO-APP*
               (list (VG:Get dev "BLOCK") (cond ((VG:Get dev "LOCATION")) (""))))
  ;; A block with no readable box counts as 1" square
  (setq box (cond ((VD:BlockBox ename)) ('((0.0 -1.0) (1.0 0.0))))
        dx  (- (car pt) (caar box))
        dy  (- (cadr pt) (cadadr box)))
  (vla-Move obj (vlax-3d-point 0.0 0.0 0.0) (vlax-3d-point dx dy 0.0))
  (mapcar '(lambda (p) (list (+ (car p) dx) (+ (cadr p) dy))) box))

;; Draws the frame on the current layer, p from the blocks, title centered inside along the bottom.
;; th = title height, tb = gap from the blocks down to the title. Returns the frame's box.
(defun VG:Frame (box title p th tb / space lo hi pl txt pt)
  (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        ;; Bottom edge leaves room for the title under the blocks
        lo    (list (- (caar box) p) (- (cadar box) tb th *VG:TEXT-GAP*))
        hi    (list (+ (caadr box) p) (+ (cadadr box) p))
        pl    (VD:CreateLWPolyline space (list lo (list (car hi) (cadr lo)) hi (list (car lo) (cadr hi)))
                                   (getvar "CLAYER"))
        pt    (vlax-3d-point (/ (+ (car lo) (car hi)) 2.0) (+ (cadr lo) *VG:TEXT-GAP*) 0.0))
  (vla-put-Closed pl :vlax-true)
  (setq txt (vla-AddText space title pt th))
  (vla-put-Alignment txt acAlignmentBottomCenter)
  (vla-put-TextAlignmentPoint txt pt)
  (list lo hi))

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

(defun VG:PlaceAll (devs links / srcs hubs rooms key closet box rb x y n)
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
  (if closet (VG:Frame closet *VD:HEADEND-NAME* *VG:FRAME-PAD* *VG:TEXT-H* *VG:FRAME-PAD*))
  ;; Room column, top level with the closet's top block. Gaps are block to block
  (setq y (if closet (cadadr closet) 0.0))
  (foreach rm rooms
    (setq x  (+ (if closet (caadr closet) 0.0) *VG:ROOM-GAP-X*)
          rb nil)
    (foreach d (vl-remove-if-not '(lambda (d) (= (strcase (VG:Get d "LOCATION")) (car rm))) devs)
      (setq box (VG:PlaceTL d (list x y) links)
            rb  (VG:Union rb box)
            x   (+ (caadr box) *VG:ROOM-DEV-GAP*)
            n   (1+ n)))
    (VG:Frame rb (cadr rm) *VG:ROOM-PAD* *VG:ROOM-TEXT-H* *VG:ROOM-TITLE-GAP*)
    (setq y (- (cadar rb) *VG:ROOM-GAP-Y*)))
  n)

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the picked sheet, builds and checks devices and links, places them inside
;; one undo mark, lists what was skipped, then runs VidConnect on the placed blocks.
;; ----------------------------------------------------------------------------
(defun C:VIDGRID (/ olderr markStarted sheet res devs links bad chk ok n placed ss path)
  (cond
    ((not (VG:CheckCommon)))
    ((not (setq sheet (VD:ReadWorkbook)))
     (princ "\nNo diagram sheet read."))
    (T
     (setq res   (VG:Build (cdr sheet))
           links (cadr res)
           bad   (caddr res)
           res   (VG:CheckDevs (car res))
           devs  (car res)
           bad   (append bad (cadr res)))
     ;; Links to a skipped device or a missing port are reported and dropped
     (foreach k links
       (if (= (type (setq chk (VG:CheckLink k devs))) 'STR)
         (setq bad (append bad (list chk)))
         (setq ok (cons chk ok))))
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
     (if (and (not *VC:LOADED*) (setq path (findfile "VidConnect.lsp")))
       (load path nil))
     (cond
       ((not placed))
       ((not *VC:LOADED*) (princ "\nVidConnect.lsp not found, so nothing was connected. Load it and run VIDCONNECT."))
       (T
        (setq ss (ssadd))
        (foreach e placed (ssadd e ss))
        (VC:Run ss)))))
  (princ))
