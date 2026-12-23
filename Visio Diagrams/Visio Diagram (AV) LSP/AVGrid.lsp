;; AVGrid.lsp: command AVGRID. Reads the Audio and Speakers tabs, places the closet
;; equipment and the speakers, fills their attributes, then runs AVConnect on them.
;; Needs AVCommon.lsp.

(vl-load-com)
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches, measured between block edges.
;; ----------------------------------------------------------------------------
(setq *AG:SRC-GAP* 6.0)        ; Between stacked sources
(setq *AG:SRC-HUB-GAP* 60.0)   ; Sources to the matrix
(setq *AG:HUB-AMP-GAP* 42.0)   ; Matrix to the amps
(setq *AG:HUB-GAP* 6.0)        ; Between stacked matrices and stacked Pro Audio amps
(setq *AG:SURROUND-GAP* 24.0)  ; Above the Marantz and the B&W, room for the lines between them
(setq *AG:AMP-ROOM-GAP* 96.0)  ; Amps to the left room column
(setq *AG:ROOM-COL-GAP* 24.0)  ; Left to right room column
(setq *AG:ROOM-ROW-GAP* 12.0)  ; Between room rows
(setq *AG:GROUP-GAP* 12.0)     ; Between the stacked groups of a framed room
(setq *AG:SUB-GAP* 24.0)       ; Left to right sub
(setq *AG:FRAME-PAD* 18.0)     ; Closet blocks to the closet frame: left, top and above the title
(setq *AG:FRAME-RIGHT* 60.0)   ; Amps to the closet frame's right side, room for pills and turns
(setq *AG:FRAME-GAP* 24.0)     ; Closet frame to the Media Room frame
(setq *AG:ROOM-PAD* 12.0)      ; Blocks to a room frame, and above its title
(setq *AG:TEXT-H* 4.5)         ; Frame title text height
(setq *AG:TEXT-GAP* 3.0)       ; Frame's bottom edge up to its title

;; ----------------------------------------------------------------------------
;; 2. AVCOMMON CHECK
;; Loads AVCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun AG:CheckCommon (/ path)
  (if (and (not *AD:LOADED*) (setq path (findfile "AVCommon.lsp")))
    (load path nil))
  (if *AD:LOADED*
    T
    (progn
      (princ "\nAVGRID needs AVCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET ROWS
;; Turns the rows into devices and links.
;; Device: (KEY (field . value) ...). KEY is the DEVICE_TAG. Fields TYPE MODEL NAME LOCATION,
;; SRCNUM (sources), LAYOUT GROUP ROOMNUM (speakers), BLKNAME and PORTS (set by 3D).
;; Link: (fromKey fromPort toKey toPort), signal added by 3D.
;; ----------------------------------------------------------------------------
;; "Audio row n: reason". tab is set by the calling build.
(defun AG:Bad (r why) (setq bad (cons (strcat tab " row " (itoa (car r)) ": " why) bad)))

;; Field of dev, or nil.
(defun AG:Get (dev key) (cdr (assoc key (cdr dev))))

;; dev with key set to val.
(defun AG:Put (dev key val)
  (cons (car dev) (cons (cons key val) (vl-remove (assoc key (cdr dev)) (cdr dev)))))

;; T when s holds | or ;, the separators inside SRC_n.
(defun AG:HasSep (s) (if (or (vl-string-search "|" s) (vl-string-search ";" s)) T))

;; T for a blank or undecided (?) uplink or amp.
(defun AG:Open (s) (if (member s '("" "?")) T))

;; Upper-case text under hdr in r.
(defun AG:UCol (r hdr) (strcase (AD:Col r hdr)))

(defun AG:AmpP (typ) (if (member typ '("HUB" "SURROUND")) T))

;; ----------------------------------------------------------------------------
;; 3A. LINKS
;; Adds output fp of fk > input tp of tk to links. An output feeds one input. An input takes
;; one feed, except a speaker's and those in *AD:MERGE-INPUTS*, which take several from one block.
;; ----------------------------------------------------------------------------
(defun AG:Link (r fk fp tk tp / to old)
  (setq to  (assoc tk devs)
        old (vl-remove-if-not '(lambda (k) (and (= (caddr k) tk) (= (cadddr k) tp))) links))
  (cond
    ((member (list fk fp tk tp) old)
     (AG:Bad r (strcat fk " output " (itoa fp) " already feeds " tk " input " (itoa tp))))
    ((and old
          (not (and (= (car (car old)) fk)
                    (or (= (AG:Get to "TYPE") "SPEAKER")
                        (member (cons (AG:Get to "MODEL") tp) *AD:MERGE-INPUTS*)))))
     (AG:Bad r (strcat tk " input " (itoa tp) " is already fed")))
        ;; An output feeds one input
    ((vl-some '(lambda (k) (and (= (car k) fk) (= (cadr k) fp))) links)
     (AG:Bad r (strcat fk " output " (itoa fp) " is already used")))
    (T (setq links (append links (list (list fk fp tk tp)))))))

;; ----------------------------------------------------------------------------
;; 3B. AUDIO TAB
;; One row per run. A row with a TYPE adds the device; a row with only its name adds
;; another run. SOURCE and PRO HOST feed AUDIO UPLINK; HUB and SURROUND are fed by it.
;; Sets C:AVGRID's devs, links and bad.
;; ----------------------------------------------------------------------------
(defun AG:BuildAudio (rows / tab hubs typ name model up outTxt outp inp more srcN why)
  (setq tab  "Audio"
        srcN 0)
  (foreach r rows
    (if (AG:AmpP (AG:UCol r "TYPE")) (setq hubs (cons (AG:UCol r "DEVICE NAME") hubs))))
  (foreach r rows
    (setq typ    (AG:UCol r "TYPE")
          name   (AG:UCol r "DEVICE NAME")
          model  (AG:UCol r "DEVICE MODEL")
          up     (AG:UCol r "AUDIO UPLINK")
          outTxt (AD:Col r "AUDIO OUTPUT")
          outp   (AD:PosInt outTxt)
          inp    (AD:PosInt (AD:Col r "AUDIO INPUT"))
          more   (= typ "")
          why    nil)
    ;; Another run of a device: its type comes from the first row
    (if (and more (assoc name devs)) (setq typ (AG:Get (assoc name devs) "TYPE")))
    (if (and (AD:SourceP typ) (= outTxt "")) (setq outp 1))
    (cond
      ;; IP table only
      ((and (= typ "") (= name "")) (setq why ""))
      ((= name "") (setq why "no DEVICE NAME"))
      ((and more (= typ "")) (setq why (strcat "no TYPE, and no row above adds " name)))
      ((not (or (AD:SourceP typ) (AG:AmpP typ)))
       (setq why "TYPE must be SOURCE, PRO HOST, HUB or SURROUND"))
      ((AG:HasSep (strcat name model up)) (setq why "a name or model cannot contain | or ;"))
      ((and (not more) (or (assoc name devs) (and (AD:SourceP typ) (member name hubs))))
       (setq why (strcat "the name " name " is already used")))
      ((and (AG:AmpP typ) (not more) (= model ""))
       (setq why (strcat typ " needs DEVICE MODEL (its block name ends in (MODEL))")))
      ;; The model is part of the block name, and block names cannot hold /
      ((and (AG:AmpP typ) (vl-string-search "/" model))
       (setq why (strcat "a " typ "'s DEVICE MODEL cannot contain / (write - instead)")))
      ;; An undecided source is left out without a report
      ((and (AD:SourceP typ) (AG:Open up)) (setq why "")))
    ;; A bad run drops a source, but a hub is still placed
    (if (not why)
      (progn
        (setq why (cond
                    ((AG:Open up) "")
                    ((not (member up hubs)) (strcat "AUDIO UPLINK " up " is not a HUB or SURROUND"))
                    ((= up name) "a device cannot feed itself")
                    ((not outp) "AUDIO OUTPUT is not a number")
                    ((not inp) "AUDIO INPUT is not a number")))
        (if (and (not more) (or (not why) (AG:AmpP typ)))
          (setq devs (append devs
                       (list (list name
                                   (cons "TYPE" typ)
                                   (cons "NAME" name)
                                   (cons "MODEL" (if (= model "OFE") *AD:OFE-TEXT* model))
                                   (cons "LOCATION" closetName)
                                   (cons "SRCNUM" (if (AD:SourceP typ) (setq srcN (1+ srcN)))))))))
        (if (not why)
          (if (AD:SourceP typ)
            (AG:Link r name outp up inp)
            (AG:Link r up outp name inp)))))
    (if (and why (/= why "")) (AG:Bad r why))))

;; ----------------------------------------------------------------------------
;; 3C. SPEAKERS TAB
;; One row per amp output. A row with only OUTPUTS is another output for the speaker above.
;; A group with no OUTPUTS takes them from *AD:GROUPS*. Sets C:AVGRID's devs, links and bad.
;; ----------------------------------------------------------------------------
(defun AG:BuildSpeakers (rows / tab amp grp room num lay model outTxt outs key dev cur curAmp why)
  (setq tab "Speakers")
  ;; cur: tag of the speaker above, "" when it was left out as undecided, nil when skipped
  (foreach r rows
    (setq amp    (AG:UCol r "AMP")
          grp    (AG:UCol r "GROUP")
          room   (AG:UCol r "ROOM NAME")
          num    (AD:PosInt (AD:Col r "ROOM #"))
          lay    (AG:UCol r "LAYOUT")
          model  (AG:UCol r "SPEAKER MODEL")
          outTxt (AD:Col r "OUTPUTS")
          outs   (if (AD:PosInt outTxt) (list (AD:PosInt outTxt)))
          why    nil)
    (if (= (strcat amp grp room (AD:Col r "ROOM #") lay model) "")
      ;; Another output for the speaker above
      (cond
        ((= cur ""))
        ((= outTxt ""))
        ((not cur) (AG:Bad r "the speaker row above it was skipped"))
        ((not outs) (AG:Bad r "OUTPUTS is not a number"))
        (T (AG:Link r curAmp (car outs) cur 1)))
      (progn
        (setq key    (if (= grp "") room (strcat room " " grp))
              cur    nil
              curAmp amp
              dev    (assoc amp devs))
        (if (and (= outTxt "") (/= grp "") dev)
          (setq outs (AD:GroupOuts (AG:Get dev "MODEL") grp)))
        (setq why
          (cond
            ((AG:Open amp) (setq cur ""))
            ((AG:HasSep (strcat room grp model)) "a name or model cannot contain | or ;")
            ((not (and dev (AG:AmpP (AG:Get dev "TYPE"))))
             (strcat "AMP " amp " is not a placed HUB or SURROUND on the Audio tab"))
            ((= room "") "no ROOM NAME")
            ((not num) "ROOM # is not a number")
            ((not (member lay *AD:LAYOUTS*)) (strcat "LAYOUT " lay " is not one of the speaker blocks"))
            ((vl-some '(lambda (d) (and (= (AG:Get d "TYPE") "SPEAKER") (= (AG:Get d "ROOMNUM") num)
                                        (= (AG:Get d "GROUP") grp)))
                      devs)
             (strcat "room " (itoa num) (if (= grp "") "" (strcat " " grp)) " already has a speaker row"))
            ((assoc key devs) (strcat "the name " key " is already used"))
            (outs nil)
            ((/= outTxt "") "OUTPUTS is not a number")
            ((/= grp "") (strcat "OUTPUTS is blank and GROUP " grp " is not in the fixed list for " amp))
            (T "no OUTPUTS")))
        (cond
          ((= why ""))
          (why (AG:Bad r why))
          (T
           (setq cur  key
                 devs (append devs
                        (list (list key
                                    (cons "TYPE" "SPEAKER")
                                    (cons "NAME" (if (= grp "") room grp))
                                    (cons "MODEL" model)
                                    (cons "LOCATION" room)
                                    (cons "LAYOUT" lay)
                                    (cons "GROUP" grp)
                                    (cons "ROOMNUM" num)))))
           (foreach o outs (AG:Link r amp o key 1))))))))

;; ----------------------------------------------------------------------------
;; 3D. BLOCK AND PORT CHECKS
;; Every device needs its block in the drawing. Each link needs the feeding block's
;; P_<SIGNAL>_OUT_n and the fed block's P_<SIGNAL>_IN_n; the output's word is the signal.
;; ----------------------------------------------------------------------------
;; Block name for dev: by model for hubs, by layout for speakers, by type for sources.
(defun AG:FindBlock (dev / typ)
  (setq typ (AG:Get dev "TYPE"))
  (cond
    ((AG:AmpP typ) (AD:HubBlock (AG:Get dev "MODEL")))
    ((= typ "SPEAKER") (AD:BlockName (strcat "SPEAKERS (" (AG:Get dev "LAYOUT") ")")))
    (T (AD:BlockFor typ))))

;; Ports defined in block name: ((side num signal) ...) from AD:ParseTag.
(defun AG:BlockPorts (name / port ports)
  (vlax-for o (vla-item (vla-get-Blocks (vla-get-ActiveDocument (vlax-get-acad-object))) name)
    (if (and (= (vla-get-ObjectName o) "AcDbAttributeDefinition")
             (setq port (AD:ParseTag (vla-get-TagString o))))
      (setq ports (cons port ports))))
  ports)

;; Port (side num signal) of dev, or nil.
(defun AG:Port (dev side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) p)) (AG:Get dev "PORTS")))

;; Keeps the devices whose block is in the drawing, with BLKNAME and PORTS. Adds to bad.
(defun AG:CheckDevs (/ ok blk)
  (foreach d devs
    (setq blk (AG:FindBlock d))
    (cond
      ((not blk)
       (setq bad (cons (strcat (car d) ": no block named " (AD:BlockName "<WORD>")
                               " (" (AG:Get d "MODEL") ") in this drawing") bad)))
      ((not (tblsearch "BLOCK" blk))
       (setq bad (cons (strcat (car d) ": no block named " blk " in this drawing") bad)))
      (T (setq ok (cons (AG:Put (AG:Put d "BLKNAME" blk) "PORTS" (AG:BlockPorts blk)) ok)))))
  (setq devs (reverse ok)))

;; Keeps the links whose ends and ports exist, with the signal added. Adds to bad.
(defun AG:CheckLinks (/ ok f to port)
  (foreach k links
    (setq f  (assoc (car k) devs)
          to (assoc (caddr k) devs))
    (cond
      ((or (not f) (not to))
       (setq bad (cons (strcat (car k) " > " (caddr k) ": no line, a device on it was skipped") bad)))
      ((not (setq port (AG:Port f "OUT" (cadr k))))
       (setq bad (cons (strcat (car k) ": no P_<SIGNAL>_OUT_" (itoa (cadr k)) " on block "
                               (AG:Get f "BLKNAME")) bad)))
      ((not (AG:Port to "IN" (cadddr k)))
       (setq bad (cons (strcat (caddr k) ": no P_<SIGNAL>_IN_" (itoa (cadddr k)) " on block "
                               (AG:Get to "BLKNAME")) bad)))
      (T (setq ok (cons (append k (list (caddr port))) ok)))))
  (setq links (reverse ok)))

;; ----------------------------------------------------------------------------
;; 4. PLACEMENT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. INSERT AND FILL
;; AG:Make inserts a device at 0,0, fills it and adds (KEY obj box) to made.
;; AG:MoveTL moves it so its box's top-left is at x,y and returns the new box.
;; ----------------------------------------------------------------------------
;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored.
(defun AG:SetAtts (obj pairs / hit)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
      (vla-put-TextString a (cdr hit)))))

;; Fills DEVICE_TAG, DEVICE_MODEL, DEVICE_NAME, ROOM and one hidden SRC_n per fed input
;; ("FROM|port|SIGNAL", several feeds split by ;). Port labels keep the block defaults.
(defun AG:FillEquip (obj dev / pairs tag txt hit)
  (setq pairs (list (cons "DEVICE_TAG" (car dev))
                    (cons "DEVICE_MODEL" (AG:Get dev "MODEL"))
                    (cons "DEVICE_NAME" (AG:Get dev "NAME"))))
  (if (AG:Get dev "ROOMNUM")
    (setq pairs (cons (cons "ROOM" (strcat "ROOM #" (itoa (AG:Get dev "ROOMNUM")))) pairs)))
  (foreach k links
    (if (= (caddr k) (car dev))
      (setq tag   (strcat "SRC_" (itoa (cadddr k)))
            txt   (strcat (car k) "|" (itoa (cadr k)) "|" (nth 4 k))
            pairs (if (setq hit (assoc tag pairs))
                    (subst (cons tag (strcat (cdr hit) ";" txt)) hit pairs)
                    (cons (cons tag txt) pairs)))))
  (AG:SetAtts obj pairs))

(defun AG:Make (dev / obj ename)
  (setq obj   (vla-InsertBlock
                (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
                (vlax-3d-point 0.0 0.0 0.0) (AG:Get dev "BLKNAME") 1.0 1.0 1.0 0.0)
        ename (vlax-vla-object->ename obj))
  (AG:FillEquip obj dev)
  (setq placed (cons ename placed))
  (AD:PutXdata ename *AD:INFO-APP*
               (list (AG:Get dev "TYPE") (AG:Get dev "LOCATION")
                     (if (AG:Get dev "SRCNUM") (itoa (AG:Get dev "SRCNUM")) "")))
  ;; A block with no readable box counts as 1" square
  (setq made (cons (list (car dev) obj (cond ((AD:BlockBox ename)) ('((0.0 -1.0) (1.0 0.0))))) made)))

;; Box width and height of dev, as inserted.
(defun AG:Wid (dev / b) (setq b (caddr (assoc (car dev) made))) (- (AD:Right b) (AD:Left b)))
(defun AG:Hgt (dev / b) (setq b (caddr (assoc (car dev) made))) (- (AD:Top b) (AD:Bottom b)))

(defun AG:MoveTL (dev x y / m dx dy box)
  (setq m  (assoc (car dev) made)
        dx (- x (AD:Left (caddr m)))
        dy (- y (AD:Top (caddr m))))
  (vla-Move (cadr m) (vlax-3d-point 0.0 0.0 0.0) (vlax-3d-point dx dy 0.0))
  (setq box  (mapcar '(lambda (p) (list (+ (car p) dx) (+ (cadr p) dy))) (caddr m))
        made (subst (list (car m) (cadr m) box) m made))
  box)

;; ----------------------------------------------------------------------------
;; 4B. STACKS AND FRAMES
;; Boxes are ((minX minY) (maxX maxY)).
;; ----------------------------------------------------------------------------
;; Smallest box holding a and b (either may be nil).
(defun AG:Union (a b)
  (cond
    ((not a) b)
    ((not b) a)
    (T (list (list (min (AD:Left a) (AD:Left b)) (min (AD:Bottom a) (AD:Bottom b)))
             (list (max (AD:Right a) (AD:Right b)) (max (AD:Top a) (AD:Top b)))))))

;; Stacks list down from x,y, gap apart, each centered in width w (nil = left aligned).
;; Returns the box around them, or nil.
(defun AG:Stack (lst x y gap w / b box)
  (foreach d lst
    (setq b   (AG:MoveTL d (if w (+ x (/ (- w (AG:Wid d)) 2.0)) x) y)
          box (AG:Union box b)
          y   (- (AD:Bottom b) gap)))
  box)

;; Draws a frame on the current layer, pad from the blocks (right on the right side), with
;; the title centered inside along the bottom. Returns the frame's box.
(defun AG:Frame (box title pad right / space lo hi pl txt pt)
  (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        lo    (list (- (AD:Left box) pad) (- (AD:Bottom box) pad *AG:TEXT-H* *AG:TEXT-GAP*))
        hi    (list (+ (AD:Right box) right) (+ (AD:Top box) pad))
        pl    (AD:CreateLWPolyline space (list lo (list (car hi) (cadr lo)) hi (list (car lo) (cadr hi)))
                                   (getvar "CLAYER"))
        pt    (vlax-3d-point (/ (+ (car lo) (car hi)) 2.0) (+ (cadr lo) *AG:TEXT-GAP*) 0.0))
  (vla-put-Closed pl :vlax-true)
  (setq txt (vla-AddText space (strcase title) pt *AG:TEXT-H*))
  (vla-put-Alignment txt acAlignmentBottomCenter)
  (vla-put-TextAlignmentPoint txt pt)
  (list lo hi))

;; ----------------------------------------------------------------------------
;; 4C. SORTING THE DEVICES
;; ----------------------------------------------------------------------------
;; Devices of TYPE typ, sheet order.
(defun AG:OfType (typ) (vl-remove-if-not '(lambda (d) (= (AG:Get d "TYPE") typ)) devs))

;; T when hub d feeds another HUB: it goes in the matrix column.
(defun AG:FeedsHub (d)
  (vl-some '(lambda (k) (and (= (car k) (car d)) (= (AG:Get (assoc (caddr k) devs) "TYPE") "HUB"))) links))

;; Rooms as (roomNumber framed dev ...), by number. framed is T when a row has a GROUP.
(defun AG:Rooms (/ rooms num hit fr)
  (foreach d (AG:OfType "SPEAKER")
    (setq num (AG:Get d "ROOMNUM")
          fr  (/= (AG:Get d "GROUP") "")
          hit (assoc num rooms))
    (setq rooms (if hit
                  (subst (append (list num (or fr (cadr hit))) (cddr hit) (list d)) hit rooms)
                  (cons (list num fr d) rooms))))
  (vl-sort rooms '(lambda (a b) (< (car a) (car b)))))

;; Top of the placed amp that feeds dev, or nil. tops is AG:PlaceAll's (KEY . y) list.
(defun AG:AmpTop (dev / k)
  (if (setq k (vl-some '(lambda (k) (if (= (caddr k) (car dev)) k)) links))
    (cdr (assoc (car k) tops))))

;; ----------------------------------------------------------------------------
;; 4D. ROOMS
;; ----------------------------------------------------------------------------
;; Single rooms: odd numbers in the left column, even in the right, a row per pair. A row
;; starts no higher than the amp that feeds it. Returns the bottom of the last row, or nil.
(defun AG:PlaceRooms (rooms x y / rows key hit colW odd even h yt bottom)
  (foreach rm rooms
    (setq key (/ (1+ (car rm)) 2)
          hit (assoc key rows)
          rows (if hit
                 (subst (append hit (list rm)) hit rows)
                 (append rows (list (list key rm))))))
  (setq colW (apply 'max (cons 0.0 (mapcar '(lambda (rm) (if (= (rem (car rm) 2) 1) (AG:Wid (caddr rm)) 0.0)) rooms))))
  (foreach row rows
    (setq odd nil even nil)
    (foreach rm (cdr row)
      (if (= (rem (car rm) 2) 1) (setq odd (caddr rm)) (setq even (caddr rm))))
    (setq h  (max (if odd (AG:Hgt odd) 0.0) (if even (AG:Hgt even) 0.0))
          yt (AG:AmpTop (if odd odd even))
          y  (if yt (min y yt) y))
    (if odd (AG:MoveTL odd x (- y (/ (- h (AG:Hgt odd)) 2.0))))
    (if even (AG:MoveTL even (+ x colW (if (> colW 0.0) *AG:ROOM-COL-GAP* 0.0))
                        (- y (/ (- h (AG:Hgt even)) 2.0))))
    (setq bottom (- y h)
          y      (- bottom *AG:ROOM-ROW-GAP*)))
  bottom)

;; Framed room (Media Room): groups stacked in sheet order, subs side by side below them.
;; x is the frame's left side, y the top of the first block. Returns the frame's box.
(defun AG:PlaceFramed (rm x y / subs groups w subW sx b box)
  (setq subs   (vl-remove-if-not '(lambda (d) (wcmatch (AG:Get d "LAYOUT") "SUB*")) (cddr rm))
        groups (vl-remove-if '(lambda (d) (member d subs)) (cddr rm))
        ;; SUB L first
        subs   (vl-sort subs '(lambda (a b) (< (AG:Get a "LAYOUT") (AG:Get b "LAYOUT"))))
        subW   (if subs (+ (apply '+ (mapcar 'AG:Wid subs)) (* *AG:SUB-GAP* (1- (length subs)))) 0.0)
        w      (apply 'max (cons subW (mapcar 'AG:Wid groups)))
        x      (+ x *AG:ROOM-PAD*)
        box    (AG:Stack groups x y *AG:GROUP-GAP* w)
        sx     (+ x (/ (- w subW) 2.0)))
  (if box (setq y (- (AD:Bottom box) *AG:GROUP-GAP*)))
  (foreach d subs
    (setq b   (AG:MoveTL d sx y)
          box (AG:Union box b)
          sx  (+ (AD:Right b) *AG:SUB-GAP*)))
  (AG:Frame box (AG:Get (caddr rm) "LOCATION") *AG:ROOM-PAD* *AG:ROOM-PAD*))

;; ----------------------------------------------------------------------------
;; 4E. PLACE EVERYTHING
;; Closet from 0,0: sources, matrix, then the amps with the Marantz and B&W below them.
;; Single rooms go right of the amps, framed rooms below those, level with the Marantz.
;; ----------------------------------------------------------------------------
(defun AG:PlaceAll (/ made tops srcs mats amps surs rooms single framed closet box x y right bottom fb)
  (foreach d devs (AG:Make d))
  (setq srcs   (vl-remove-if-not '(lambda (d) (AD:SourceP (AG:Get d "TYPE"))) devs)
        mats   (vl-remove-if-not 'AG:FeedsHub (AG:OfType "HUB"))
        amps   (vl-remove-if 'AG:FeedsHub (AG:OfType "HUB"))
        surs   (AG:OfType "SURROUND")
        rooms  (AG:Rooms)
        single (vl-remove-if 'cadr rooms)
        framed (vl-remove-if-not 'cadr rooms)
        x      0.0
        y      0.0)
  (if (setq box (AG:Stack srcs x 0.0 *AG:SRC-GAP* nil))
    (setq closet box
          x      (+ (AD:Right box) *AG:SRC-HUB-GAP*)))
  (if (setq box (AG:Stack mats x 0.0 *AG:HUB-GAP* nil))
    (setq closet (AG:Union closet box)
          x      (+ (AD:Right box) *AG:HUB-AMP-GAP*)))
  (if (setq box (AG:Stack amps x 0.0 *AG:HUB-GAP* nil))
    (setq closet (AG:Union closet box)
          y      (- (AD:Bottom box) *AG:SURROUND-GAP*)))
  (setq tops   (mapcar '(lambda (d) (cons (car d) (AD:Top (caddr (assoc (car d) made))))) amps)
        right  (+ x (apply 'max (cons 0.0 (mapcar 'AG:Wid (append amps surs)))))
        bottom (AG:PlaceRooms single (+ right *AG:AMP-ROOM-GAP*) 0.0))
  ;; Clear of the last room row, so the framed room can sit level with the Marantz
  (if (and framed bottom) (setq y (min y (- bottom *AG:SURROUND-GAP*))))
  (setq closet (AG:Union closet (AG:Stack surs x y *AG:SURROUND-GAP* nil)))
  (if closet (setq x (+ (AD:Right closet) *AG:FRAME-RIGHT* *AG:FRAME-GAP*)))
  (foreach rm framed
    (setq fb     (AG:PlaceFramed rm x y)
          bottom (+ (AD:Bottom fb) *AG:ROOM-PAD* *AG:TEXT-H* *AG:TEXT-GAP*)
          y      (- (AD:Bottom fb) *AG:FRAME-GAP* *AG:ROOM-PAD*)))
  ;; The closet frame reaches down past the last speaker, so lines cross only its right side
  (if closet
    (AG:Frame (if bottom
                (list (list (AD:Left closet) (min (AD:Bottom closet) bottom)) (cadr closet))
                closet)
              closetName *AG:FRAME-PAD* *AG:FRAME-RIGHT*))
  (length made))

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the workbook, builds and checks devices and links, places them inside one undo
;; mark, lists what was skipped, then runs AVConnect on the placed blocks.
;; ----------------------------------------------------------------------------
(defun C:AVGRID (/ olderr markStarted book closetName devs links bad placed n ss path)
  (cond
    ((not (AG:CheckCommon)))
    ((not (setq book (AD:ReadWorkbook)))
     (princ "\nNo audio workbook read."))
    (T
     (setq closetName (car book))
     (AG:BuildAudio (cadr book))
     (AG:BuildSpeakers (caddr book))
     (AG:CheckDevs)
     (AG:CheckLinks)
     (AD:StartCmd "AVGRID")
     (setq n (AG:PlaceAll))
     (AD:EndCmd)
     (princ (strcat "\nPlaced " (itoa n) " block(s) with " (itoa (length links)) " link(s)."))
     (if bad
       (progn
         (princ (strcat "\nSkipped " (itoa (length bad)) " item(s):"))
         (foreach b (reverse bad) (princ (strcat "\n  " b)))))
     ;; Connect what was placed; AVConnect.lsp is loaded from the support path if needed
     (if (and (not *AC:LOADED*) (setq path (findfile "AVConnect.lsp")))
       (load path nil))
     (cond
       ((not placed))
       ((not *AC:LOADED*) (princ "\nAVConnect.lsp not found, so nothing was connected. Load it and run AVCONNECT."))
       (T
        (setq ss (ssadd))
        (foreach e placed (ssadd e ss))
        (AC:Run ss)))))
  (princ))
