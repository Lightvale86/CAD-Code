;;; ============================================================================
;;; VidGrid.lsp
;;; Command: VIDGRID
;;; Reads one diagram sheet (one row per hub port), places the sources, hubs,
;;; receivers and displays it names, and fills their attributes. Needs VidCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches. Placeholder layout until the placement rules are set.
;; ----------------------------------------------------------------------------
(setq *VG:HUB-X* 240.0)        ; X of the hub column (sources at 0)
(setq *VG:ROOM-X* 600.0)       ; X where the room column starts
(setq *VG:EQUIP-STEP-X* 120.0) ; X step between blocks in one room
(setq *VG:SRC-STEP-Y* 48.0)    ; Y step between sources
(setq *VG:HUB-STEP-Y* 240.0)   ; Y step between hubs
(setq *VG:ROOM-STEP-Y* 96.0)   ; Y step between rooms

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
;; P_IN_n / P_OUT_n attribute on that block. Non-hub states come from *VD:STATES*.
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

;; State name to set: HUB STATE for hubs (nil = block default), else the smallest
;; *VD:STATES* entry that holds the highest input and output used.
(defun VG:StateName (dev)
  (if (= (VG:Get dev "BLOCK") "HUB")
    (VG:Get dev "STATE")
    (car (car (vl-remove-if-not '(lambda (s) (and (>= (cadr s) (VG:Get dev "IN"))
                                                  (>= (caddr s) (VG:Get dev "OUT"))))
                                (cdr (assoc (VG:Get dev "BLOCK") *VD:STATES*)))))))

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

;; Inserts dev at pt, sets its state and fills it.
(defun VG:PlaceDev (dev pt links / obj st)
  (setq obj (VG:Insert (VG:BlockName dev) pt nil))
  (if (and (setq st (VG:StateName dev)) (not (VG:SetVis obj st)))
    (princ (strcat "\nVIDGRID: no visibility state \"" st "\" on " (car dev))))
  (VG:FillEquip obj dev links))

;; ----------------------------------------------------------------------------
;; 4C. PLACE DEVICES
;; Placeholder layout: sources stack down at X 0; hubs at *VG:HUB-X*, main hubs
;; first and hubs fed by a hub under them; each room is one row from *VG:ROOM-X*,
;; rooms in first-appearance order. Returns count.
;; ----------------------------------------------------------------------------
;; T when dev is a hub fed by another hub.
(defun VG:HubFed (dev links / hit)
  (foreach k links
    (if (and (= (caddr k) (car dev)) (= (VG:Get (assoc (car k) devs) "BLOCK") "HUB")) (setq hit T)))
  hit)

(defun VG:PlaceAll (devs links / sy hy ry x hubs rooms n)
  (setq sy 0.0 hy 0.0 ry 0.0 n 0)
  (foreach d devs
    (cond
      ((= (VG:Get d "BLOCK") "SOURCE")
       (VG:PlaceDev d (list 0.0 sy 0.0) links)
       (setq sy (- sy *VG:SRC-STEP-Y*) n (1+ n)))
      ((= (VG:Get d "BLOCK") "HUB") (setq hubs (append hubs (list d))))
      ((not (member (strcase (VG:Get d "LOCATION")) rooms))
       (setq rooms (append rooms (list (strcase (VG:Get d "LOCATION"))))))))
  (foreach d (append (vl-remove-if '(lambda (h) (VG:HubFed h links)) hubs)
                     (vl-remove-if-not '(lambda (h) (VG:HubFed h links)) hubs))
    (VG:PlaceDev d (list *VG:HUB-X* hy 0.0) links)
    (setq hy (- hy *VG:HUB-STEP-Y*) n (1+ n)))
  (foreach rm rooms
    (setq x *VG:ROOM-X*)
    (foreach d (vl-remove-if-not '(lambda (d) (= (strcase (VG:Get d "LOCATION")) rm)) devs)
      (VG:PlaceDev d (list x ry 0.0) links)
      (setq x (+ x *VG:EQUIP-STEP-X*) n (1+ n)))
    (setq ry (- ry *VG:ROOM-STEP-Y*)))
  n)

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the picked sheet, builds and checks devices, places them inside one
;; undo mark, then lists what was skipped.
;; ----------------------------------------------------------------------------
(defun C:VIDGRID (/ olderr markStarted sheet res devs links bad dropped why ok n)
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
         (foreach b bad (princ (strcat "\n  " b)))))))
  (princ))
