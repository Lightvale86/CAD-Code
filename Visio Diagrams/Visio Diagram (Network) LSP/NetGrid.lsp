;; NetGrid.lsp: command NETGRID. Reads one diagram sheet (one row per device), places the
;; modem, router, switches and devices in closet and room frames laid out like
;; 1100 Uptown Network.pdf, fills their attributes, then runs NetConnect on them.
;; Needs NetCommon.lsp.

(vl-load-com)
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches, scaled from the PDF to a 42 x 15 NET - DEVICE block.
;; ----------------------------------------------------------------------------
(setq *NG:DEV-W* 42.0) ; Width of the NET - DEVICE block

;; Closet
(setq *NG:CLOSET-LEFT* 22.0)   ; Closet frame's left edge to the hub column (router lines run here)
(setq *NG:CLOSET-RIGHT* 22.0)  ; Right device column to the closet frame's right edge
(setq *NG:CLOSET-PAD* 6.0)     ; Top of the closet's contents up to its frame
(setq *NG:CLOSET-TEXT-H* 4.5)  ; EQUIPMENT CLOSET title height
(setq *NG:MODEM-GAP* 2.0)      ; Modem down to the router
(setq *NG:ROUTER-GAP* 16.0)    ; Router down to the first switch
(setq *NG:SWITCH-GAP* 42.0)    ; Switch down to the next switch
(setq *NG:DEV-X1* 200.0)       ; Hub column's left edge to the left device column
(setq *NG:DEV-X2* 245.0)       ; Hub column's left edge to the right device column
(setq *NG:DEV-STEP* 14.0)      ; Drop from one device to the next, right column then left
(setq *NG:GROUP-GAP* 28.0)     ; Below one switch's devices before the next switch
(setq *NG:ISP-TEXT-H* 4.5)     ; Height of the TO ISP WAN text (*ND:ISP-TEXT*)
(setq *NG:ISP-X* 8.0)          ; Hub column's left edge to the text
(setq *NG:ISP-GAP* 5.0)        ; Modem up to the text

;; AVB switch (Motu) and its devices
(setq *NG:AVB-RIGHT* 28.0)     ; AVB switch to the closet frame's right edge
(setq *NG:AVB-DEV-X* 42.0)     ; Closet frame's right edge to the AVB devices
(setq *NG:AVB-DEV-GAP* 5.0)    ; Gap between stacked AVB devices
(setq *NG:AVB-DROP* 12.0)      ; Top of the last room row down to the first AVB device

;; Rooms
(setq *NG:ROOM-X* 28.0)        ; Closet frame to the first room column
(setq *NG:ROOM-COL-GAP* 32.0)  ; Gap between room columns
(setq *NG:ROOM-ROW-GAP* 18.0)  ; Gap below a row of rooms (lines run here)
(setq *NG:WIFI-ROW-GAP* 8.0)   ; Gap between rows of WiFi-only rooms
(setq *NG:WIFI-ROOM-GAP* 14.0) ; Last WiFi-only row down to the first wired row (its lines clear the closet devices)
(setq *NG:ROOM-LEFT* 30.0)     ; Room frame's left edge to its wired devices (line and pill room)
(setq *NG:ROOM-RIGHT* 11.0)    ; Wired devices to the room frame's right edge
(setq *NG:ROOM-PAD* 6.0)       ; Top of a frame, and the sides of a WiFi-only frame, to the blocks
(setq *NG:ROOM-DEV-GAP* 5.5)   ; Gap between wired devices
(setq *NG:WIFI-DEV-GAP* 5.0)   ; Gap between WiFi devices
(setq *NG:WIFI-WIRED-GAP* 7.0) ; Last WiFi device down to the first wired device
(setq *NG:WIFI-GAP* 6.0)       ; NET - WIFI bubble to its device
(setq *NG:ROOM-TITLE-GAP* 6.0) ; Lowest wired device down to its room's title
(setq *NG:ROOM-TEXT-H* 3.0)    ; Room title height
(setq *NG:ROOM-COLS* 2)        ; Room columns when the sheet has no ROOM BANK

;; All frames
(setq *NG:TITLE-GAP* 2.0)      ; Lowest block down to the title (closet and WiFi-only rooms)
(setq *NG:TEXT-GAP* 1.5)       ; Title down to the frame's bottom edge

;; Blocks
(setq *NG:WRAP-PAD* 1.0)       ; Clear space each side of a multiple-line attribute inside its block

;; ----------------------------------------------------------------------------
;; 2. NETCOMMON CHECK
;; Loads NetCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun NG:CheckCommon (/ path)
  (if (and (not *ND:LOADED*) (setq path (findfile "NetCommon.lsp")))
    (load path nil))
  (if *ND:LOADED*
    T
    (progn
      (princ "\nNETGRID needs NetCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET ROWS
;; Turns each row into a device: (KEY (field . value) ...). KEY is DEVICE_TAG.
;; Fields: KIND (MODEM, HUB, DEVICE, WIFI DEVICE), MODEL, ZONE (closet name for
;; anything in the closet), UP (feeding hub, "" for none), PORT, POE and ROW from 3A;
;; BLKNAME and PORTS from 3B; SIGNAL from 3C.
;; ----------------------------------------------------------------------------
;; Field of dev, or nil.
(defun NG:Get (dev key) (cdr (assoc key (cdr dev))))

;; dev with key set to val.
(defun NG:Put (dev key val)
  (cons (car dev) (cons (cons key val) (vl-remove (assoc key (cdr dev)) (cdr dev)))))

;; "Row n: reason"
(defun NG:Bad (n why) (strcat "Row " (itoa n) ": " why))

;; Upper-case text under hdr in r.
(defun NG:UCol (r hdr) (strcase (ND:Col r hdr)))

;; T when s holds | or ;, the separators inside SRC_n.
(defun NG:HasSep (s) (if (or (vl-string-search "|" s) (vl-string-search ";" s)) T))

;; T when s starts with pre.
(defun NG:Starts (s pre) (= (substr s 1 (strlen pre)) pre))

;; ----------------------------------------------------------------------------
;; 3A. ROW READING
;; Names are matched in capitals. Room devices are named zone + name, everything in
;; the closet by name only. Returns (devs bad).
;; ----------------------------------------------------------------------------
;; T for a row that is left out without being listed: empty rows, *ND:SKIP-MODELS*
;; and devices whose uplink is blank or ?.
(defun NG:Ignore (typ name up model)
  (or (and (= typ "") (= name ""))
      (vl-some '(lambda (m) (NG:Starts model m)) *ND:SKIP-MODELS*)
      (and (= typ "DEVICE") (member up '("" "?")))))

(defun NG:Build (rows / hubs devs bad typ name zone up port model wifi closet key undecided why)
  (foreach r rows
    (if (member (NG:UCol r "TYPE") '("MODEM" "HUB"))
      (setq hubs (cons (NG:UCol r "DEVICE NAME") hubs))))
  (foreach r rows
    (setq typ    (NG:UCol r "TYPE")
          name   (NG:UCol r "DEVICE NAME")
          zone   (NG:UCol r "ZONE DESCRIPTION")
          up     (NG:UCol r "NETWORK UPLINK")
          port   (ND:PosInt (ND:Col r "NETWORK PORT"))
          model  (NG:UCol r "DEVICE MODEL")
          wifi   (and (= typ "DEVICE") (= up *ND:WIFI-UPLINK*))
          closet (or (/= typ "DEVICE") (NG:Starts zone *ND:CLOSET-NAME*))
          key    (if closet name (strcat zone " " name)))
    (if (not (NG:Ignore typ name up model))
      (progn
        (setq undecided (and (= typ "HUB") (= up "?")))
        (if (or wifi (= up "?")) (setq up ""))
        (setq why
          (cond
            ((not (member typ '("MODEM" "HUB" "DEVICE"))) "TYPE must be MODEM, HUB or DEVICE")
            ((= name "") "no DEVICE NAME")
            ((NG:HasSep (strcat name zone model)) "a name or model cannot contain | or ;")
            ((and (= typ "HUB") (= model "")) "HUB needs DEVICE MODEL (its block name ends in (MODEL))")
            ;; The model is part of the hub's block name, and block names cannot hold /
            ((and (= typ "HUB") (vl-string-search "/" model)) "a HUB's DEVICE MODEL cannot contain / (write - instead)")
            ((and (= typ "DEVICE") (= zone "")) "no ZONE DESCRIPTION")
            ((or (assoc key devs) (and (= typ "DEVICE") (member key hubs))) (strcat "name " key " is already used"))
            ((and (/= up "") (not (member up hubs))) (strcat "NETWORK UPLINK " up " is not a HUB or MODEM"))
            ((and (/= up "") (= up key)) "a hub cannot feed itself")
            ((and (/= up "") (not port)) "NETWORK PORT is not a number")))
        (if why
          (setq bad (cons (NG:Bad (car r) why) bad))
          (setq devs (cons (list key
                                 (cons "KIND" (if wifi "WIFI DEVICE" typ))
                                 (cons "MODEL" model)
                                 (cons "ZONE" (if closet *ND:CLOSET-NAME* zone))
                                 (cons "UP" up)
                                 (cons "PORT" port)
                                 (cons "POE" (= (NG:UCol r "POE") *ND:POE-MARK*))
                                 (cons "ROW" (car r)))
                           devs)))
        ;; Still drawn, but listed so the missing line isn't a surprise
        (if (and undecided (not why))
          (setq bad (cons (NG:Bad (car r) (strcat key ": NETWORK UPLINK is ?, so no line feeds it")) bad))))))
  (list (reverse devs) (reverse bad)))

;; ----------------------------------------------------------------------------
;; 3B. BLOCK CHECK
;; Every device needs its block in the drawing: hubs by model, the rest by kind.
;; Stores the block name and its ports. Returns (goodDevs bad).
;; ----------------------------------------------------------------------------
;; Ports defined in block name: ((side num signal) ...) from ND:ParseTag.
(defun NG:BlockPorts (name / port ports)
  (vlax-for o (vla-item (vla-get-Blocks (vla-get-ActiveDocument (vlax-get-acad-object))) name)
    (if (and (= (vla-get-ObjectName o) "AcDbAttributeDefinition")
             (setq port (ND:ParseTag (vla-get-TagString o))))
      (setq ports (cons port ports))))
  ports)

;; Port (side num signal) of dev, or nil.
(defun NG:Port (dev side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) p)) (NG:Get dev "PORTS")))

(defun NG:CheckBlocks (devs / hub blk ok bad)
  (foreach d devs
    (setq hub (= (NG:Get d "KIND") "HUB")
          blk (if hub (ND:HubBlock (NG:Get d "MODEL")) (ND:BlockFor (NG:Get d "KIND"))))
    (if (and blk (tblsearch "BLOCK" blk))
      (setq ok (cons (NG:Put (NG:Put d "BLKNAME" blk) "PORTS" (NG:BlockPorts blk)) ok))
      (setq bad (cons (NG:Bad (NG:Get d "ROW")
                              (strcat (car d) ": no block named "
                                      (if hub
                                        (strcat (ND:BlockName "<WORD>") " (" (NG:Get d "MODEL") ")")
                                        blk)
                                      " in this drawing"))
                      bad))))
  (list (reverse ok) (reverse bad)))

;; ----------------------------------------------------------------------------
;; 3C. LINK CHECK
;; Each uplink needs a free output with that number on its hub and an input 1 of its
;; own. A bad row is dropped, then its own devices, until nothing changes. Stores
;; SIGNAL: POE for a row marked POE, else the output tag's word. Returns (goodDevs bad).
;; ----------------------------------------------------------------------------
;; Reason dev's uplink cannot be used, or nil. used is ((slot . KEY) ...).
(defun NG:LinkFault (dev hub slot used / up n)
  (setq up (NG:Get dev "UP")
        n  (NG:Get dev "PORT"))
  (cond
    ((not hub) (strcat "its uplink " up " was skipped"))
    ((NG:Port hub "OUT" n)
     (cond
       ((not (NG:Port dev "IN" 1)) (strcat "no P_<SIGNAL>_IN_1 on block " (NG:Get dev "BLKNAME")))
       ((assoc slot used) (strcat up " port " (itoa n) " is already used by " (cdr (assoc slot used))))))
    ((NG:Port hub "IN" n) (strcat up " port " (itoa n) " is kept for its uplink"))
    (T (strcat up " has no port " (itoa n)))))

(defun NG:CheckLinks (devs / again ok used bad up hub slot why)
  (setq again T)
  (while again
    (setq again nil
          ok    nil
          used  nil)
    (foreach d devs
      (setq up (NG:Get d "UP"))
      (if (= up "")
        (setq ok (cons d ok))
        (progn
          (setq hub  (assoc up devs)
                slot (strcat up ">" (itoa (NG:Get d "PORT")))
                why  (NG:LinkFault d hub slot used))
          (if why
            (setq again T
                  bad   (cons (NG:Bad (NG:Get d "ROW") (strcat (car d) ": " why)) bad))
            (setq used (cons (cons slot (car d)) used)
                  ok   (cons (NG:Put d "SIGNAL"
                                     (if (NG:Get d "POE")
                                       *ND:POE-MARK*
                                       (caddr (NG:Port hub "OUT" (NG:Get d "PORT")))))
                             ok))))))
    (setq devs (reverse ok)))
  (list devs (reverse bad)))

;; ----------------------------------------------------------------------------
;; 4. INSERT AND FRAME HELPERS
;; Boxes are ((minX minY) (maxX maxY)). An item is (vlaObject box).
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. INSERT AND FILL
;; NG:Insert puts a block at 0,0; NG:MoveTL moves an item by its box's top-left.
;; NG:NewDev inserts a device, fills DEVICE_TAG, DEVICE_MODEL, DEVICE_NAME and SRC_1
;; (FROM|PORT|SIGNAL), tags it (kind zone) and adds it to C:NETGRID's placed list.
;; ----------------------------------------------------------------------------
(defun NG:Space () (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object))))

(defun NG:Insert (name / obj)
  (setq obj (vla-InsertBlock (NG:Space) (vlax-3d-point 0.0 0.0 0.0) name 1.0 1.0 1.0 0.0))
  ;; A block with no readable box counts as 1" square
  (list obj (cond ((ND:BlockBox (vlax-vla-object->ename obj))) ('((0.0 -1.0) (1.0 0.0))))))

;; Moves item so its box's top-left is at x, y. Returns its new box.
(defun NG:MoveTL (item x y / box dx dy)
  (setq box (cadr item)
        dx  (- x (caar box))
        dy  (- y (cadadr box)))
  (vla-Move (car item) (vlax-3d-point 0.0 0.0 0.0) (vlax-3d-point dx dy 0.0))
  (mapcar '(lambda (p) (list (+ (car p) dx) (+ (cadr p) dy))) box))

;; Width of txt in attribute a's text style and height.
(defun NG:TextWidth (a txt / sty box)
  (setq sty (vla-get-StyleName a)
        box (textbox (list (cons 1 txt)
                           (cons 7 sty)
                           (cons 40 (vla-get-Height a))
                           (cons 41 (cdr (assoc 41 (tblsearch "STYLE" sty)))))))
  (- (caadr box) (caar box)))

;; Fills multiple-line attribute a, starting a new line (\P) at a space when a line would pass its
;; own width, or w when its own is 0 or wider than w.
(defun NG:SetWrapped (a txt w / own i word line new out)
  (setq own (vla-get-MTextBoundaryWidth a)
        w   (if (< 0.0 own w) own w)
        out "")
  (while (/= txt "")
    (setq i    (vl-string-search " " txt)
          word (if i (substr txt 1 i) txt)
          txt  (if i (substr txt (+ i 2)) "")
          new  (if line (strcat line " " word) word))
    (if (and line (> (NG:TextWidth a new) w))
      (setq out  (strcat out line "\\P")
            line word)
      (setq line new)))
  (vla-put-TextString a (strcat out (if line line ""))))

;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored. w = widest wrapped line.
(defun NG:SetAtts (obj pairs w / hit)
  (if (= (vla-get-HasAttributes obj) :vlax-true)
    (foreach a (vlax-invoke obj 'GetAttributes)
      (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
        (if (= (vla-get-MTextAttribute a) :vlax-true)
          (NG:SetWrapped a (cdr hit) w)
          (vla-put-TextString a (cdr hit)))))))

;; Puts obj's input port text (NETWORK) on the POE layer, so it matches its line.
(defun NG:PoeText (obj / port)
  (if (= (vla-get-HasAttributes obj) :vlax-true)
    (foreach a (vlax-invoke obj 'GetAttributes)
      (if (and (setq port (ND:ParseTag (vla-get-TagString a))) (= (car port) "IN"))
        (progn
          (vla-put-Layer a (ND:LayerForSignal *ND:POE-MARK*))
          (vla-put-Color a acByLayer))))))

(defun NG:NewDev (dev / item ename)
  (setq item  (NG:Insert (NG:Get dev "BLKNAME"))
        ename (vlax-vla-object->ename (car item)))
  (NG:SetAtts (car item)
              (list (cons "DEVICE_TAG" (car dev))
                    (cons "DEVICE_MODEL" (NG:Get dev "MODEL"))
                    (cons "DEVICE_NAME" (car dev))
                    (cons "SRC_1" (if (= (NG:Get dev "UP") "")
                                    ""
                                    (strcat (NG:Get dev "UP") "|" (itoa (NG:Get dev "PORT"))
                                            "|" (NG:Get dev "SIGNAL")))))
              (- (NG:Width (cadr item)) (* 2.0 *NG:WRAP-PAD*)))
  (if (and (NG:Get dev "POE") (= (NG:Get dev "KIND") "DEVICE")) (NG:PoeText (car item)))
  (ND:PutXdata ename *ND:INFO-APP* (list (NG:Get dev "KIND") (NG:Get dev "ZONE")))
  (setq placed (cons ename placed))
  item)

;; Inserts dev with its top-left at x, y. Returns its box.
(defun NG:PlaceTL (dev x y) (NG:MoveTL (NG:NewDev dev) x y))

;; Places a WiFi device with its NET - WIFI bubble on the left, tops at y. x is the
;; pair's center, or its right edge when right is T. Returns the pair's box.
(defun NG:PlaceWifi (dev x y right / name bub item w1 w2 h1 h2 gap h box)
  (setq name (ND:BlockFor "WIFI")
        item (NG:NewDev dev)
        bub  (if (tblsearch "BLOCK" name) (NG:Insert name))
        w1   (if bub (NG:Width (cadr bub)) 0.0)
        h1   (if bub (NG:Height (cadr bub)) 0.0)
        gap  (if bub *NG:WIFI-GAP* 0.0)
        w2   (NG:Width (cadr item))
        h2   (NG:Height (cadr item))
        h    (max h1 h2)
        x    (- x (if right (+ w1 gap w2) (/ (+ w1 gap w2) 2.0)))
        ;; The shorter block is centered on the taller one
        box  (NG:MoveTL item (+ x w1 gap) (- y (/ (- h h2) 2.0))))
  (if bub
    (NG:Union box (NG:MoveTL bub x (- y (/ (- h h1) 2.0))))
    box))

;; ----------------------------------------------------------------------------
;; 4B. BOXES, TEXT AND FRAMES
;; ----------------------------------------------------------------------------
(defun NG:Width (box) (- (caadr box) (caar box)))
(defun NG:Height (box) (- (cadadr box) (cadar box)))

;; Smallest box holding a and b (either may be nil).
(defun NG:Union (a b)
  (cond
    ((not a) b)
    ((not b) a)
    (T (list (list (min (caar a) (caar b)) (min (cadar a) (cadar b)))
             (list (max (caadr a) (caadr b)) (max (cadadr a) (cadadr b)))))))

;; Lower of y and box's bottom (y may be nil).
(defun NG:Low (y box) (if y (min y (cadar box)) (cadar box)))

;; Closed square-cornered rectangle on the current layer, title centered inside along the bottom.
;; Tagged so NetConnect can find the gaps between frames.
(defun NG:Frame (x1 y1 x2 y2 title th / pl txt pt)
  (setq pl (ND:CreateLWPolyline (NG:Space) (list (list x1 y1) (list x2 y1) (list x2 y2) (list x1 y2))
                                (getvar "CLAYER")))
  (vla-put-Closed pl :vlax-true)
  (ND:PutXdata (vlax-vla-object->ename pl) *ND:INFO-APP* (list "FRAME" title))
  (setq pt  (vlax-3d-point (/ (+ x1 x2) 2.0) (+ y1 *NG:TEXT-GAP*) 0.0)
        txt (vla-AddText (NG:Space) title pt th))
  (vla-put-Alignment txt acAlignmentBottomCenter)
  (vla-put-TextAlignmentPoint txt pt))

;; Bottom edge of a frame whose lowest block is at y, with a title th high gap below it.
(defun NG:FrameBottom (y gap th) (- y gap th *NG:TEXT-GAP*))

;; ----------------------------------------------------------------------------
;; 5. CLOSET
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. CLOSET LISTS
;; ----------------------------------------------------------------------------
;; T when dev is an AVB switch (*ND:AVB-MODELS*).
(defun NG:Avb (dev) (and (= (NG:Get dev "KIND") "HUB") (member (NG:Get dev "MODEL") *ND:AVB-MODELS*)))

;; Closet devices wired to hub, in port order.
(defun NG:FedBy (hub devs)
  (vl-sort (vl-remove-if-not '(lambda (d) (and (= (NG:Get d "KIND") "DEVICE")
                                               (= (NG:Get d "ZONE") *ND:CLOSET-NAME*)
                                               (= (NG:Get d "UP") (car hub))))
                             devs)
           '(lambda (a b) (< (NG:Get a "PORT") (NG:Get b "PORT")))))

;; 0 modem, 1 router (a hub fed by a modem or by nothing), 2 any other hub.
(defun NG:HubRank (hub devs)
  (cond
    ((= (NG:Get hub "KIND") "MODEM") 0)
    ((= (NG:Get hub "UP") "") 1)
    ((= (NG:Get (assoc (NG:Get hub "UP") devs) "KIND") "MODEM") 1)
    (T 2)))

;; Left column: modem, router, then switches in sheet order. AVB switches are left out.
(defun NG:HubColumn (devs / hubs)
  (setq hubs (vl-remove-if-not '(lambda (d) (and (member (NG:Get d "KIND") '("MODEM" "HUB")) (not (NG:Avb d)))) devs))
  (apply 'append
         (mapcar '(lambda (n) (vl-remove-if-not '(lambda (h) (= (NG:HubRank h devs) n)) hubs)) '(0 1 2))))

;; ----------------------------------------------------------------------------
;; 5B. PLACE THE CLOSET
;; Hub column at x 0, first hub's top at y 0. Each hub's devices drop down two staggered
;; columns to its right, starting in the right one. The first group starts level with
;; the hub above its switch (the router), later groups level with their own switch.
;; Returns (topOfFrame lowestBlock lowestDevice switchTops); lowestDevice is nil with no
;; devices, and switchTops is ((KEY . y) ...) from the top down.
;; ----------------------------------------------------------------------------
(defun NG:PlaceCloset (devs / hubs y top low grpLow prev prevTop box grp i x start tops)
  (setq y    0.0
        top  0.0
        hubs (NG:HubColumn devs))
  (if (and hubs (= (NG:Get (car hubs) "KIND") "MODEM"))
    (progn
      (NG:IspText)
      (setq top (+ *NG:ISP-GAP* *NG:ISP-TEXT-H*))))
  (foreach h hubs
    ;; Below the hub above it, and below that hub's devices
    (if prev
      (setq y (- low (nth (NG:HubRank prev devs) (list *NG:MODEM-GAP* *NG:ROUTER-GAP* *NG:SWITCH-GAP*)))))
    (if grpLow (setq y (min y (- grpLow *NG:GROUP-GAP*))))
    (setq box   (NG:PlaceTL h 0.0 y)
          low   (cadar box)
          grp   (NG:FedBy h devs)
          start (if (and prev (not grpLow) (= (NG:Get prev "KIND") "HUB")) prevTop y)
          i     0)
    (foreach d grp
      (setq x      (if (= (rem i 2) 0) *NG:DEV-X2* *NG:DEV-X1*)
            grpLow (NG:Low grpLow (NG:PlaceTL d x (- start (* i *NG:DEV-STEP*))))
            i      (1+ i)))
    (if (= (NG:HubRank h devs) 2) (setq tops (cons (cons (car h) y) tops)))
    (setq prev    h
          prevTop y))
  ;; WiFi devices in the closet go under the right device column
  (foreach d devs
    (if (and (= (NG:Get d "KIND") "WIFI DEVICE") (= (NG:Get d "ZONE") *ND:CLOSET-NAME*))
      (setq grpLow (NG:Low nil (NG:PlaceWifi d (+ *NG:DEV-X2* (/ *NG:DEV-W* 2.0))
                                             (if grpLow (- grpLow *NG:WIFI-WIRED-GAP*) 0.0) nil)))))
  (list (+ top *NG:CLOSET-PAD*)
        (cond ((and low grpLow) (min low grpLow)) (low) (grpLow) (0.0))
        grpLow
        (reverse tops)))

;; TO ISP WAN above the modem, on the network layer.
(defun NG:IspText (/ txt)
  (setq txt (vla-AddText (NG:Space) *ND:ISP-TEXT* (vlax-3d-point *NG:ISP-X* *NG:ISP-GAP* 0.0) *NG:ISP-TEXT-H*))
  (vla-put-Layer txt (ND:LayerForSignal "LAN")))

;; X of the closet frame's right edge.
(defun NG:ClosetRight () (+ *NG:DEV-X2* *NG:DEV-W* *NG:CLOSET-RIGHT*))

;; ----------------------------------------------------------------------------
;; 5C. AVB SWITCH
;; The switch goes in the closet's bottom right corner, its devices just outside the
;; frame in port order, bottoms level. y is the first device's top; limit is the lowest
;; closet device, which the switch must clear. Returns the lowest block.
;; ----------------------------------------------------------------------------
(defun NG:PlaceAvb (hub devs y limit / item grp items h hh low top)
  (setq item  (NG:NewDev hub)
        hh    (NG:Height (cadr item))
        items (mapcar 'NG:NewDev (NG:FedBy hub devs))
        h     (if items
                (+ (apply '+ (mapcar '(lambda (i) (NG:Height (cadr i))) items))
                   (* (1- (length items)) *NG:AVB-DEV-GAP*))
                hh)
        top   (+ (- y h) hh))
  (if (and limit (> top (- limit *NG:GROUP-GAP*)))
    (setq y (- y (- top (- limit *NG:GROUP-GAP*)))))
  (setq low (- y h))
  (NG:MoveTL item (- (NG:ClosetRight) *NG:AVB-RIGHT* (NG:Width (cadr item))) (+ low hh))
  (foreach i items
    (setq y (- (cadar (NG:MoveTL i (+ (NG:ClosetRight) *NG:AVB-DEV-X*) y)) *NG:AVB-DEV-GAP*)))
  low)

;; ----------------------------------------------------------------------------
;; 6. ROOMS
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 6A. ROOM LIST AND ROWS
;; A room is (ZONE wifiDevs wiredDevs), WiFi in sheet order and wired by hub and port.
;; ----------------------------------------------------------------------------
;; Sort number of a wired device: its hub's place on the sheet, then its port.
(defun NG:PortRank (dev devs)
  (+ (* 1000 (vl-position (NG:Get dev "UP") (mapcar 'car devs))) (NG:Get dev "PORT")))

;; Every room with something to draw, in first-appearance order.
(defun NG:Rooms (devs / zones z)
  (foreach d devs
    (setq z (NG:Get d "ZONE"))
    (if (not (or (= z *ND:CLOSET-NAME*) (member z zones)))
      (setq zones (cons z zones))))
  (mapcar '(lambda (z / in)
             (setq in (vl-remove-if-not '(lambda (d) (= (NG:Get d "ZONE") z)) devs))
             (list z
                   (vl-remove-if-not '(lambda (d) (= (NG:Get d "KIND") "WIFI DEVICE")) in)
                   (vl-sort (vl-remove-if '(lambda (d) (= (NG:Get d "KIND") "WIFI DEVICE")) in)
                            '(lambda (a b) (< (NG:PortRank a devs) (NG:PortRank b devs))))))
          (reverse zones)))

;; lst cut into rows of n, the last one padded with nil.
(defun NG:Chunk (lst n / row out)
  (while lst
    (setq row nil)
    (repeat n (setq row (cons (car lst) row)
                    lst (cdr lst)))
    (setq out (cons (reverse row) out)))
  (reverse out))

;; Rows of rooms, nil for an empty spot: the room bank's rows with nothing-to-draw rows closed
;; up. Rooms not in the bank go above it (WiFi only) or below it by hub and port, and are
;; added to C:NETGRID's bad list when the sheet has a bank.
(defun NG:RoomRows (devs bank / rooms cols rows row rm used extra)
  (setq rooms (NG:Rooms devs)
        cols  (if bank (length (car bank)) *NG:ROOM-COLS*))
  (foreach names bank
    (setq row nil)
    (foreach nm names
      (setq rm   (if (not (member nm used)) (assoc nm rooms))
            row  (cons rm row)
            used (cons nm used)))
    (if (vl-some '(lambda (r) r) row)
      (setq rows (cons (reverse row) rows))))
  (setq extra (vl-remove-if '(lambda (r) (member (car r) used)) rooms))
  (if bank
    (foreach r extra
      (setq bad (append bad (list (strcat "Room " (car r) " is not in the " *ND:BANK-TITLE* ", so it was placed "
                                          (if (caddr r) "below" "above") " the others"))))))
  (append (NG:Chunk (vl-remove-if 'caddr extra) cols)
          (reverse rows)
          (NG:Chunk (vl-sort (vl-remove-if-not 'caddr extra)
                             '(lambda (a b) (< (NG:PortRank (car (caddr a)) devs)
                                               (NG:PortRank (car (caddr b)) devs))))
                    cols)))

;; ----------------------------------------------------------------------------
;; 6B. DRAW ROOMS
;; WiFi devices on top, centered over the wired devices below. A WiFi-only room gets a
;; small frame against the right edge of its column.
;; ----------------------------------------------------------------------------
(defun NG:RoomWidth () (+ *NG:ROOM-LEFT* *NG:DEV-W* *NG:ROOM-RIGHT*))

;; Draws room with its frame's top at y and its column's left edge at x. Returns the frame's bottom.
(defun NG:DrawRoom (room x y / wired right cx yy box low)
  (setq wired (caddr room)
        right (+ x (NG:RoomWidth))
        cx    (if wired (+ x *NG:ROOM-LEFT* (/ *NG:DEV-W* 2.0)) (- right *NG:ROOM-PAD*))
        yy    (- y *NG:ROOM-PAD*))
  (foreach d (cadr room)
    (setq box (NG:Union box (NG:PlaceWifi d cx yy (not wired)))
          yy  (- (cadar box) *NG:WIFI-DEV-GAP*)))
  (if (and box wired) (setq yy (- (cadar box) *NG:WIFI-WIRED-GAP*)))
  (foreach d wired
    (setq box (NG:Union box (NG:PlaceTL d (+ x *NG:ROOM-LEFT*) yy))
          yy  (- (cadar box) *NG:ROOM-DEV-GAP*)))
  (setq low (NG:FrameBottom (cadar box) (if wired *NG:ROOM-TITLE-GAP* *NG:TITLE-GAP*) *NG:ROOM-TEXT-H*))
  (NG:Frame (if wired x (- (caar box) *NG:ROOM-PAD*)) low right y (car room) *NG:ROOM-TEXT-H*)
  low)

;; T when a room in row has a wired device fed by one of the hubs in keys.
(defun NG:RowFed (row keys)
  (vl-some '(lambda (rm) (vl-some '(lambda (d) (if (member (NG:Get d "UP") keys) T)) (caddr rm))) row))

;; Rows that start level with a switch, as ((rowIndex . y) ...). Each switch after the first gets
;; the first row it feeds that has no row below it fed by a switch above. tops is NG:PlaceCloset's.
(defun NG:RowStarts (rows tops / prior i from hit out)
  (setq prior (list (caar tops)))
  (foreach sw (cdr tops)
    (setq i    0
          from 0
          hit  nil)
    (foreach row rows
      (if (NG:RowFed row prior) (setq from i))
      (setq i (1+ i)))
    (setq i 0)
    (foreach row rows
      (if (and (not hit) (>= i from) (NG:RowFed row (list (car sw)))) (setq hit i))
      (setq i (1+ i)))
    (if hit (setq out (cons (cons hit (cdr sw)) out)))
    (setq prior (cons (car sw) prior)))
  out)

;; Draws the rows down from top, moving a row down to its switch when NG:RowStarts gives one, so
;; each switch's lines have room to run in port order. Returns the first AVB device's top: beside
;; the last room when the last row's left spot is empty, else below the last row.
(defun NG:DrawRows (rows top tops / starts i y x low spot)
  (setq starts (NG:RowStarts rows tops)
        i      0
        y      top
        spot   top)
  (foreach row rows
    (foreach s starts (if (= (car s) i) (setq y (min y (cdr s)))))
    (setq i   (1+ i)
          x   (+ (NG:ClosetRight) *NG:ROOM-X*)
          low nil)
    (foreach rm row
      (if rm (setq low (if low (min low (NG:DrawRoom rm x y)) (NG:DrawRoom rm x y))))
      (setq x (+ x (NG:RoomWidth) *NG:ROOM-COL-GAP*)))
    (setq spot (if (car row) (- low *NG:ROOM-ROW-GAP*) (- y *NG:AVB-DROP*))
          ;; i is already the next row's index
          y    (- low (cond ((vl-some 'caddr row) *NG:ROOM-ROW-GAP*)
                            ((vl-some 'caddr (nth i rows)) *NG:WIFI-ROOM-GAP*)
                            (T *NG:WIFI-ROW-GAP*)))))
  spot)

;; ----------------------------------------------------------------------------
;; 6C. PLACE EVERYTHING
;; Closet blocks, rooms level with the closet's top, AVB switches, then the closet frame.
;; ----------------------------------------------------------------------------
(defun NG:PlaceAll (devs bank / res top low limit y)
  (setq res   (NG:PlaceCloset devs)
        top   (car res)
        low   (cadr res)
        limit (caddr res)
        y     (NG:DrawRows (NG:RoomRows devs bank) top (cadddr res)))
  (foreach h (vl-remove-if-not 'NG:Avb devs)
    (setq limit (NG:PlaceAvb h devs y limit)
          low   (min low limit)
          y     (- limit *NG:ROOM-ROW-GAP*)))
  (if (vl-some '(lambda (d) (= (NG:Get d "ZONE") *ND:CLOSET-NAME*)) devs)
    (NG:Frame (- *NG:CLOSET-LEFT*) (NG:FrameBottom low *NG:TITLE-GAP* *NG:CLOSET-TEXT-H*) (NG:ClosetRight) top
              *ND:CLOSET-NAME* *NG:CLOSET-TEXT-H*)))

;; ----------------------------------------------------------------------------
;; 7. MASTER COMMAND
;; Reads the picked sheet, checks its rows, places everything inside one undo mark,
;; lists what was skipped, then runs NetConnect on the placed blocks.
;; ----------------------------------------------------------------------------
(defun C:NETGRID (/ olderr markStarted sheet res devs bad placed ss path)
  (cond
    ((not (NG:CheckCommon)))
    ((not (setq sheet (ND:ReadWorkbook)))
     (princ "\nNo diagram sheet read."))
    (T
     (setq res  (NG:Build (cddr sheet))
           bad  (cadr res)
           res  (NG:CheckBlocks (car res))
           bad  (append bad (cadr res))
           res  (NG:CheckLinks (car res))
           bad  (append bad (cadr res))
           devs (car res))
     (if (and (vl-some '(lambda (d) (= (NG:Get d "KIND") "WIFI DEVICE")) devs)
              (not (tblsearch "BLOCK" (ND:BlockFor "WIFI"))))
       (setq bad (append bad (list (strcat "No " (ND:BlockFor "WIFI") " block in this drawing, so no bubbles were added")))))
     (if devs
       (progn
         (ND:StartCmd "NETGRID")
         (NG:PlaceAll devs (cadr sheet))
         (ND:EndCmd)))
     (princ (strcat "\nPlaced " (itoa (length placed)) " device(s) from sheet " (car sheet) "."))
     (if bad
       (progn
         (princ (strcat "\nCheck " (itoa (length bad)) " item(s):"))
         (foreach b bad (princ (strcat "\n  " b)))))
     ;; Connect what was placed; NetConnect.lsp is loaded from the support path if needed
     (if (and placed (not *NC:LOADED*) (setq path (findfile "NetConnect.lsp")))
       (load path nil))
     (cond
       ((not placed))
       ((not *NC:LOADED*) (princ "\nNetConnect.lsp not found, so nothing was connected. Load it and run NETCONNECT."))
       (T
        (setq ss (ssadd))
        (foreach e placed (ssadd e ss))
        (NC:Run ss)))))
  (princ))
