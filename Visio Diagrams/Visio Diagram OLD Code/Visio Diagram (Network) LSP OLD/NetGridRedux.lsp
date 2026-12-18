;;; ============================================================================
;;; NetGridRedux.lsp
;;; Command: NETGRID
;;; Reads one diagram sheet (one row per used switch port), places the modem,
;;; router, switches and devices in closet and room frames, fills their
;;; attributes, then connects them. Needs NetCommonRedux.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches, measured between visible block edges.
;; ----------------------------------------------------------------------------
(setq *NG:CLOSET-GAP* 48.0)    ; Gap between the stacked modem, router and switches
(setq *NG:COL-GAP* 120.0)      ; Gap from the switch column to the closet device columns
(setq *NG:DEV-COLS* 2)         ; Closet device columns beside each switch
(setq *NG:DEV-GAP-X* 48.0)     ; Gap between closet device columns
(setq *NG:DEV-STEP* 24.0)      ; Stagger: each closet device's top sits at least this far below the one before
(setq *NG:DEV-GAP-Y* 24.0)     ; Gap between devices in the same closet column
(setq *NG:GROUP-GAP* 48.0)     ; Gap between one switch's device group and the next
(setq *NG:FRAME-PAD* 12.0)     ; Gap from blocks to their frame
(setq *NG:TEXT-H* 4.5)         ; Frame title text height
(setq *NG:TEXT-GAP* 3.0)       ; Gap from a frame's bottom to its title
(setq *NG:ROOM-COLS* 2)        ; Room frame columns, filled across then down
(setq *NG:ROOM-GAP-X* 240.0)   ; Gap from the closet frame to the first room column
(setq *NG:ROOM-COL-GAP* 120.0) ; Gap between room frame columns
(setq *NG:ROOM-GAP-Y* 24.0)    ; Gap between room frame rows (below the title)
(setq *NG:ROOM-DEV-GAP* 36.0)  ; Gap between devices stacked in a room
(setq *NG:PILL-DIST* 12.0)     ; Pill-only rows: distance from the switch port to the pill

;; ----------------------------------------------------------------------------
;; 2. NETCOMMONREDUX CHECK
;; Loads NetCommonRedux.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun NG:CheckCommon (/ path)
  (if (and (not *NT:COMMON-LOADED*)
           (setq path (findfile "NetCommonRedux.lsp")))
    (load path nil))
  (if *NT:COMMON-LOADED*
    T
    (progn
      (princ "\nNETGRID needs NetCommonRedux.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET ROWS
;; Switch: (KEY (field . value) ...), fields NAME MODEL PORTS MAX STATE.
;; Device: (KEY ...), fields NAME MODEL ROOM CLOSET SIGNAL SWITCH PORT LABEL ROW,
;; plus PILL for pill-only rows (*NT:PILL-ONLY*). KEY is the name in capitals.
;; ----------------------------------------------------------------------------
;; "Row n: reason"
(defun NG:Bad (n why) (strcat "Row " (itoa n) ": " why))

;; a, or b when a is "".
(defun NG:Or (a b) (if (= a "") b a))

;; Field of rec, or nil.
(defun NG:Get (rec key) (cdr (assoc key (cdr rec))))

;; rec with key set to val.
(defun NG:Put (rec key val)
  (cons (car rec) (cons (cons key val) (vl-remove (assoc key (cdr rec)) (cdr rec)))))

;; lst with key's record added or updated; the first non-empty value wins per field.
(defun NG:AddRec (lst key fields / rec)
  (setq rec (cond ((assoc key lst)) ((list key))))
  (foreach f fields
    (if (and (cdr f) (/= (cdr f) "") (not (NG:Get rec (car f))))
      (setq rec (NG:Put rec (car f) (cdr f)))))
  (if (assoc key lst)
    (subst rec (assoc key lst) lst)
    (append lst (list rec))))

;; ----------------------------------------------------------------------------
;; 3A. ROW READING
;; Each row is one used switch port feeding one device. Switch details come from
;; the first row that has them. Returns (switches devices bad).
;; ----------------------------------------------------------------------------
(defun NG:Build (rows / sws devs used bad sw port name sig room closet pill key why)
  (foreach r rows
    (setq sw     (strcase (NT:Col r "SWITCH"))
          port   (NT:PosInt (NT:Col r "PORT"))
          name   (NT:Col r "DEVICE NAME")
          sig    (NT:SignalOr (NT:Col r "SIGNAL"))
          room   (NT:Col r "ROOM")
          closet (= (strcase (NT:Col r "CLOSET")) "Y")
          pill   (wcmatch (strcase name) *NT:PILL-ONLY*)
          key    (strcat sw ">" (if port (itoa port) ""))
          why    nil)
    ;; Switch details count even when the rest of the row is skipped
    (if (/= sw "")
      (setq sws (NG:AddRec sws sw (list (cons "NAME" (NT:Col r "SWITCH"))
                                        (cons "MODEL" (NT:Col r "SWITCH MODEL"))
                                        (cons "PORTS" (NT:Col r "SWITCH PORTS"))))))
    (cond
      ((= sw "") (setq why "no SWITCH"))
      ((not port) (setq why "PORT is not a number"))
      ((= name "") (setq why "no DEVICE NAME"))
      ((= port *NT:UPLINK-PORT*) (setq why (strcat "port " (itoa port) " is kept for the router uplink")))
      ((not (member sig *NT:SHEET-SIGNALS*)) (setq why (strcat "SIGNAL " sig " is not NET or POE")))
      ((member key used) (setq why (strcat sw " port " (itoa port) " is already used")))
      (pill)
      ((and (not closet) (= room "")) (setq why "no ROOM and CLOSET is not Y"))
      ((assoc (strcase name) devs) (setq why (strcat "DEVICE NAME " name " is already used"))))
    (if why
      (setq bad (cons (NG:Bad (car r) why) bad))
      (setq used (cons key used)
            sws  (subst (NG:Put (assoc sw sws) "MAX" (max port (cond ((NG:Get (assoc sw sws) "MAX")) (0))))
                        (assoc sw sws) sws)
            ;; Pill-only rows are keyed by switch port, so two can share a name
            devs (NG:AddRec devs (if pill (strcat "PILL:" key) (strcase name))
                            (list (cons "NAME" name) (cons "MODEL" (NT:Col r "DEVICE MODEL"))
                                  (cons "ROOM" room) (cons "CLOSET" (if closet "Y" ""))
                                  (cons "SIGNAL" sig) (cons "SWITCH" sw) (cons "PORT" port)
                                  (cons "LABEL" (NT:Col r "PORT LABEL")) (cons "ROW" (car r))
                                  (cons "PILL" (if pill "Y" "")))))))
  (setq bad (reverse bad))
  (NG:States sws devs bad))

;; ----------------------------------------------------------------------------
;; 3B. SWITCH STATES
;; SWITCH PORTS picks the smallest state with at least that many ports; blank uses
;; the highest PORT. The state is never raised to fit: ports above it are skipped.
;; Returns (switches devices bad).
;; ----------------------------------------------------------------------------
(defun NG:States (sws devs bad / out ports n st big nums ok)
  (setq big (cdr (last *NT:SWITCH-STATES*)))
  (foreach s sws
    (setq ports (cond ((NG:Get s "PORTS")) (""))
          n     (NT:PosInt ports)
          st    nil)
    (cond
      ((and (/= ports "") (not n))
       (setq bad (append bad (list (strcat (NG:Get s "NAME") ": SWITCH PORTS " ports " is not a number; using the highest PORT"))))))
    (if (not n) (setq n (cond ((NG:Get s "MAX")) (1))))
    (if (not (setq st (NT:SwitchState n)))
      (setq st  big
            bad (append bad (list (strcat (NG:Get s "NAME") ": " (itoa n) " ports is above every PORT AMOUNT state; using " big)))))
    (setq out (cons (NG:Put s "STATE" st) out)))
  (setq sws (reverse out))
  ;; Ports above the switch's state
  (foreach d devs
    (if (> (NG:Get d "PORT") (NT:StatePorts (NG:Get (assoc (NG:Get d "SWITCH") sws) "STATE")))
      (setq bad (append bad (list (NG:Bad (NG:Get d "ROW")
                                          (strcat (NG:Get d "SWITCH") " port " (itoa (NG:Get d "PORT"))
                                                  " is above its " (NG:Get (assoc (NG:Get d "SWITCH") sws) "STATE")
                                                  "-port state")))))
      (setq ok (cons d ok))))
  ;; Switch numbers drive the router uplinks
  (foreach s sws
    (setq n (NT:NameNum (NG:Get s "NAME")))
    (cond
      ((not n) (setq bad (append bad (list (strcat (NG:Get s "NAME") ": no number in the name, so no router uplink")))))
      ((member n nums) (setq bad (append bad (list (strcat (NG:Get s "NAME") ": another switch has number " (itoa n) ", so neither gets a router uplink")))))
      (T (setq nums (cons n nums)))))
  (list sws (reverse ok) bad))

;; ----------------------------------------------------------------------------
;; 3C. BLOCK AND PORT CHECKS
;; The SWITCH block needs the state's EQUIP_NAME_n and each used P_PORT_OUT_n;
;; DEVICE needs P_NETWORK. Returns (switches devices bad).
;; ----------------------------------------------------------------------------
;; Attribute tags (ALL CAPS) defined in block name.
(defun NG:BlockTags (name / tags)
  (vlax-for o (vla-item (vla-get-Blocks (vla-get-ActiveDocument (vlax-get-acad-object))) name)
    (if (= (vla-get-ObjectName o) "AcDbAttributeDefinition")
      (setq tags (cons (strcase (vla-get-TagString o)) tags))))
  tags)

(defun NG:Check (sws devs / swBlk devBlk swTags devTags okS okD bad ptag why)
  (setq swBlk  (NT:BlockFor "SWITCH")
        devBlk (NT:BlockFor "DEVICE"))
  (if (tblsearch "BLOCK" swBlk) (setq swTags (NG:BlockTags swBlk)))
  (if (tblsearch "BLOCK" devBlk) (setq devTags (NG:BlockTags devBlk)))
  (foreach k '("MODEM" "ROUTER")
    (if (not (tblsearch "BLOCK" (NT:BlockFor k)))
      (setq bad (cons (strcat k ": no block named " (NT:BlockFor k) " in this drawing, so it was not placed") bad))))
  (foreach s sws
    (cond
      ((not (tblsearch "BLOCK" swBlk))
       (setq bad (cons (strcat (NG:Get s "NAME") ": no block named " swBlk " in this drawing") bad)))
      ((not (member (NT:NameTag (NG:Get s "STATE")) swTags))
       (setq bad (cons (strcat (NG:Get s "NAME") ": no " (NT:NameTag (NG:Get s "STATE")) " on block " swBlk) bad)))
      (T (setq okS (cons s okS)))))
  (foreach d devs
    (setq ptag (strcat "P_PORT_OUT_" (itoa (NG:Get d "PORT")))
          why  (cond
                 ((not (assoc (NG:Get d "SWITCH") okS)) (strcat "switch " (NG:Get d "SWITCH") " was skipped"))
                 ((not (member ptag swTags)) (strcat "no " ptag " on block " swBlk))
                 ((= (NG:Get d "PILL") "Y") nil)
                 ((not (tblsearch "BLOCK" devBlk)) (strcat "no block named " devBlk " in this drawing"))
                 ((not (member "P_NETWORK" devTags)) (strcat "no P_NETWORK on block " devBlk))))
    (if why
      (setq bad (cons (NG:Bad (NG:Get d "ROW") (strcat (NG:Get d "NAME") ": " why)) bad))
      (setq okD (cons d okD))))
  (list (reverse okS) (reverse okD) (reverse bad)))

;; ----------------------------------------------------------------------------
;; 4. PLACEMENT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. INSERT HELPERS
;; Copied from VidGrid 4A: insert in model space, fill attributes by tag, set visibility.
;; ----------------------------------------------------------------------------
(defun NG:Insert (name pt layer / obj)
  (setq obj (vla-InsertBlock
              (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
              (vlax-3d-point pt) name 1.0 1.0 1.0 0.0))
  (if layer (vla-put-Layer obj layer))
  obj)

;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored.
(defun NG:SetAtts (obj pairs / hit)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
      (vla-put-TextString a (cdr hit)))))

;; Sets the first dynamic property that allows state as a value (the visibility list)
(defun NG:SetVis (obj state / done)
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (if (and (not done)
             (= (vla-get-ReadOnly p) :vlax-false)
             (member state (vlax-get p 'AllowedValues)))
      (progn
        (vla-put-Value p (vlax-make-variant state vlax-vbString))
        (setq done T))))
  done)

;; ----------------------------------------------------------------------------
;; 4B. ATTRIBUTE VALUES
;; SWITCH: EQUIP_DESIG and the state's EQUIP_NAME_n. DEVICE: EQUIP_DESIG,
;; EQUIP_NAME and hidden NET_SWITCH / NET_PORT / NET_SIGNAL. Port text keeps the defaults.
;; ----------------------------------------------------------------------------
(defun NG:SwitchAtts (s)
  (list (cons "EQUIP_DESIG" (cond ((NG:Get s "MODEL")) ("")))
        (cons (NT:NameTag (NG:Get s "STATE")) (NG:Get s "NAME"))))

(defun NG:DeviceAtts (d sws)
  (list (cons "EQUIP_DESIG" (cond ((NG:Get d "MODEL")) ("")))
        (cons "EQUIP_NAME" (NG:Get d "NAME"))
        (cons "NET_SWITCH" (NG:Get (assoc (NG:Get d "SWITCH") sws) "NAME"))
        (cons "NET_PORT" (itoa (NG:Get d "PORT")))
        (cons "NET_SIGNAL" (NG:Get d "SIGNAL"))))

;; ----------------------------------------------------------------------------
;; 4C. PLACE BY CORNER AND FRAMES
;; NG:PlaceTL inserts a block and moves it so its visible box's top-left is at pt.
;; NG:Frame draws a closed box around a box with its title centered under it.
;; Boxes are ((minX minY) (maxX maxY)).
;; ----------------------------------------------------------------------------
;; Smallest box holding a and b (either may be nil).
(defun NG:Union (a b)
  (cond
    ((not a) b)
    ((not b) a)
    (T (list (list (min (caar a) (caar b)) (min (cadar a) (cadar b)))
             (list (max (caadr a) (caadr b)) (max (cadadr a) (cadadr b)))))))

;; Inserts blk, sets state, fills pairs and tags it with info (type room portLabel)
;; for NetConnect, then moves it to pt by its top-left. Returns (box obj). Adds the
;; block to C:NETGRID's placed list.
(defun NG:PlaceTL (blk state pairs info pt / obj box dx dy)
  (setq obj (NG:Insert blk '(0.0 0.0 0.0) nil))
  (if (and state (not (NG:SetVis obj state)))
    (princ (strcat "\nNETGRID: no visibility state \"" state "\" on block " blk)))
  (if pairs (NG:SetAtts obj pairs))
  (setq placed (cons (vlax-vla-object->ename obj) placed))
  (NT:PutXdata (vlax-vla-object->ename obj) *NT:INFO-APP* info)
  ;; Measured after the state is set; a block with no readable box counts as 1" square
  (setq box (cond ((NT:VisibleBox (vlax-vla-object->ename obj))) ('((0.0 -1.0) (1.0 0.0))))
        dx  (- (car pt) (caar box))
        dy  (- (cadr pt) (cadadr box)))
  (vla-Move obj (vlax-3d-point 0.0 0.0 0.0) (vlax-3d-point dx dy 0.0))
  (list (mapcar '(lambda (p) (list (+ (car p) dx) (+ (cadr p) dy))) box) obj))

;; Draws the frame on the current layer. Returns the box of frame plus title.
(defun NG:Frame (box title / space p lo hi pl txt pt)
  (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        p     *NG:FRAME-PAD*
        lo    (list (- (caar box) p) (- (cadar box) p))
        hi    (list (+ (caadr box) p) (+ (cadadr box) p))
        pl    (NT:CreateLWPolyline space (list lo (list (car hi) (cadr lo)) hi (list (car lo) (cadr hi)))
                                   (getvar "CLAYER"))
        pt    (vlax-3d-point (/ (+ (car lo) (car hi)) 2.0) (- (cadr lo) *NG:TEXT-GAP*) 0.0))
  (vla-put-Closed pl :vlax-true)
  (setq txt (vla-AddText space title pt *NG:TEXT-H*))
  (vla-put-Alignment txt acAlignmentTopCenter)
  (vla-put-TextAlignmentPoint txt pt)
  (list (list (car lo) (- (cadr lo) *NG:TEXT-GAP* *NG:TEXT-H*)) hi))

;; ----------------------------------------------------------------------------
;; 4D. ORDER AND PILL-ONLY ROWS
;; Switches by the number in their name (no number last, sheet order); devices by
;; switch, then port. Pill-only rows get a NET TAG beside their switch port, with
;; no NETCONNECT tag so a rerun never deletes it.
;; ----------------------------------------------------------------------------
;; lst sorted by (fn item), lowest first; equal values keep their order.
(defun NG:SortBy (lst fn)
  (mapcar '(lambda (n) (nth n lst)) (vl-sort-i (mapcar fn lst) '<)))

;; lst with item i replaced by v.
(defun NG:SetNth (lst i v / k)
  (setq k -1)
  (mapcar '(lambda (x) (if (= (setq k (1+ k)) i) v x)) lst))

(defun NG:SortSwitches (sws / k)
  (setq k 0)
  (NG:SortBy sws '(lambda (s) (+ (cond ((NT:NameNum (NG:Get s "NAME"))) (100000)) (* 1e-4 (setq k (1+ k)))))))

;; sws must already be sorted.
(defun NG:SortDevs (devs sws)
  (NG:SortBy devs '(lambda (d) (+ (* 1000 (vl-position (assoc (NG:Get d "SWITCH") sws) sws)) (NG:Get d "PORT")))))

;; Inserts the pill for pill-only device d beside its port on switch ename. T when placed.
(defun NG:PortPill (ename d sws / pt obj)
  (if (and (tblsearch "BLOCK" *NT:TAG-NAME*)
           (setq pt (cdr (assoc (strcat "PORT OUT " (itoa (NG:Get d "PORT"))) (NT:BuildBlockCache ename)))))
    (progn
      (setq obj (NG:Insert *NT:TAG-NAME* (list (+ (car pt) *NG:PILL-DIST*) (cadr pt) (caddr pt))
                           (NT:LayerForSignal (NG:Get d "SIGNAL"))))
      (NG:SetAtts obj (list (cons "LABEL" (NG:Or (cond ((NG:Get d "LABEL")) ("")) (strcase (NG:Get d "NAME"))))))
      T)))

;; ----------------------------------------------------------------------------
;; 4E. PLACE EVERYTHING
;; Closet frame at 0,0: modem, router, then switches in one column; each switch's
;; closet devices to its right in staggered columns, starting level with the
;; switch or below the group above. Room frames in a grid to the right of the
;; closet, across then down, by first feeding port. Returns (blocks pills).
;; ----------------------------------------------------------------------------
(defun NG:PlaceAll (sws devs / swBlk devBlk res box closet swPlaced x0 y gTop gBot colY lastTop
                                top c w rooms fb rx x y0 rowBot rb i n np key)
  (setq swBlk  (NT:BlockFor "SWITCH")
        devBlk (NT:BlockFor "DEVICE")
        sws    (NG:SortSwitches sws)
        devs   (NG:SortDevs devs sws)
        y      0.0
        n      0
        np     0)
  ;; Left column: modem, router, switches
  (foreach k '("MODEM" "ROUTER")
    (if (tblsearch "BLOCK" (NT:BlockFor k))
      (setq res    (NG:PlaceTL (NT:BlockFor k) nil nil (list k *NT:CLOSET-NAME* "") (list 0.0 y))
            closet (NG:Union closet (car res))
            y      (- (cadar (car res)) *NG:CLOSET-GAP*)
            n      (1+ n))))
  (foreach s sws
    (setq res      (NG:PlaceTL swBlk (NG:Get s "STATE") (NG:SwitchAtts s) (list "SWITCH" *NT:CLOSET-NAME* "") (list 0.0 y))
          closet   (NG:Union closet (car res))
          swPlaced (append swPlaced (list (list (car s) (car res) (vlax-vla-object->ename (cadr res)))))
          y        (- (cadar (car res)) *NG:CLOSET-GAP*)
          n        (1+ n)))
  ;; Closet devices, one group per switch
  (setq x0 (if closet (+ (caadr closet) *NG:COL-GAP*) 0.0))
  (foreach sp swPlaced
    (setq gTop    (if gBot (min (cadadr (cadr sp)) (- gBot *NG:GROUP-GAP*)) (cadadr (cadr sp)))
          colY    nil
          lastTop nil
          i       0)
    (repeat *NG:DEV-COLS* (setq colY (cons gTop colY)))
    (foreach d (vl-remove-if-not '(lambda (d) (and (= (NG:Get d "SWITCH") (car sp))
                                                   (= (NG:Get d "CLOSET") "Y")
                                                   (/= (NG:Get d "PILL") "Y")))
                                 devs)
      (setq c   (rem i *NG:DEV-COLS*)
            top (if lastTop (min (nth c colY) (- lastTop *NG:DEV-STEP*)) gTop)
            res (NG:PlaceTL devBlk nil (NG:DeviceAtts d sws)
                            (list "DEVICE" (cond ((NG:Get d "ROOM")) ("")) (cond ((NG:Get d "LABEL")) ("")))
                            (list (+ x0 (* c (+ (cond (w) (0.0)) *NG:DEV-GAP-X*))) top))
            box (car res)
            w   (cond (w) ((- (caadr box) (caar box))))
            colY    (NG:SetNth colY c (- (cadar box) *NG:DEV-GAP-Y*))
            lastTop top
            gBot    (if gBot (min gBot (cadar box)) (cadar box))
            closet  (NG:Union closet box)
            i       (1+ i)
            n       (1+ n))))
  ;; Pill-only rows
  (foreach d devs
    (if (and (= (NG:Get d "PILL") "Y")
             (NG:PortPill (caddr (assoc (NG:Get d "SWITCH") swPlaced)) d sws))
      (setq np (1+ np))))
  (if closet (setq fb (NG:Frame closet *NT:CLOSET-NAME*)))
  ;; Rooms: (KEY title), first appearance in port order
  (foreach d devs
    (if (and (/= (NG:Get d "CLOSET") "Y")
             (/= (NG:Get d "PILL") "Y")
             (not (assoc (setq key (strcase (NG:Get d "ROOM"))) rooms)))
      (setq rooms (append rooms (list (list key (NG:Get d "ROOM")))))))
  ;; Room grid, first row's frames level with the closet frame's top
  (setq rx (+ (if fb (caadr fb) 0.0) *NG:ROOM-GAP-X* *NG:FRAME-PAD*)
        y0 (- (if fb (cadadr fb) 0.0) *NG:FRAME-PAD*)
        i  0)
  (foreach rm rooms
    (setq c (rem i *NG:ROOM-COLS*))
    ;; New row: below the lowest frame title of the row above
    (if (and (= c 0) rowBot)
      (setq y0     (- rowBot *NG:ROOM-GAP-Y* *NG:FRAME-PAD*)
            rowBot nil))
    (setq x  (+ rx (* c (+ (cond (w) (0.0)) (* 2 *NG:FRAME-PAD*) *NG:ROOM-COL-GAP*)))
          y  y0
          rb nil)
    (foreach d (vl-remove-if-not '(lambda (d) (and (/= (NG:Get d "CLOSET") "Y")
                                                   (/= (NG:Get d "PILL") "Y")
                                                   (= (strcase (NG:Get d "ROOM")) (car rm))))
                                 devs)
      (setq res (NG:PlaceTL devBlk nil (NG:DeviceAtts d sws)
                            (list "DEVICE" (cond ((NG:Get d "ROOM")) ("")) (cond ((NG:Get d "LABEL")) (""))) (list x y))
            box (car res)
            w   (cond (w) ((- (caadr box) (caar box))))
            rb  (NG:Union rb box)
            y   (- (cadar box) *NG:ROOM-DEV-GAP*)
            n   (1+ n)))
    (setq box    (NG:Frame rb (cadr rm))
          rowBot (if rowBot (min rowBot (cadar box)) (cadar box))
          i      (1+ i)))
  (list n np))

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the picked sheet, builds and checks switches and devices, places them
;; inside one undo mark, lists what was skipped, then runs NETCONNECT on the
;; placed blocks.
;; ----------------------------------------------------------------------------
(defun C:NETGRID (/ olderr markStarted sheet res sws devs bad n placed ss path)
  (cond
    ((not (NG:CheckCommon)))
    ((not (setq sheet (NT:ReadWorkbook)))
     (princ "\nNo diagram sheet read."))
    (T
     (setq res  (NG:Build (cdr sheet))
           bad  (caddr res)
           res  (NG:Check (car res) (cadr res))
           sws  (car res)
           devs (cadr res)
           bad  (append bad (caddr res)))
     (NT:StartCmd "NETGRID")
     (setq n (NG:PlaceAll sws devs))
     (NT:EndCmd)
     (princ (strcat "\nPlaced " (itoa (car n)) " block(s) and " (itoa (cadr n))
                    " pill-only port(s) from sheet " (car sheet) "."))
     (if (and (vl-some '(lambda (d) (= (NG:Get d "PILL") "Y")) devs)
              (not (tblsearch "BLOCK" *NT:TAG-NAME*)))
       (princ (strcat "\nNo " *NT:TAG-NAME* " block in this drawing, so pill-only rows got no pill.")))
     (if bad
       (progn
         (princ (strcat "\nSkipped or flagged " (itoa (length bad)) " item(s):"))
         (foreach b bad (princ (strcat "\n  " b)))))
     ;; Connect what was placed; NetConnectRedux.lsp is loaded from the support path if needed
     (if (and (not NC:Run) (setq path (findfile "NetConnectRedux.lsp")))
       (load path nil))
     (cond
       ((not placed))
       ((not NC:Run) (princ "\nNetConnectRedux.lsp not found, so nothing was connected. Load it and run NETCONNECT."))
       (T
        (setq ss (ssadd))
        (foreach e placed (ssadd e ss))
        (NC:Run ss)))))
  (princ))
