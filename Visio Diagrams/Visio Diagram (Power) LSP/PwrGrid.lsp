;; PwrGrid.lsp: command PWRGRID. Reads one power sheet (one row per device, each SURGE row
;; starts a new diagram), places the blocks in one closet frame per diagram, fills their
;; attributes, then runs PwrConnect on them. Needs PwrCommon.lsp.

(vl-load-com)
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches, measured between block edges. Line distances are in PwrCommon.
;; ----------------------------------------------------------------------------
(setq *PG:SURGE-GAP* 12.0)   ; SURGE down to the block it feeds
(setq *PG:HUB-GAP* 18.0)     ; Smallest gap between stacked hubs
(setq *PG:LANE-CLEAR* 12.0)  ; Last line below a hub to the next hub
(setq *PG:LOAD-GAP-X* 75.0)  ; Hub to the near loads
(setq *PG:FAR-GAP* 7.0)      ; Near loads to the far loads
(setq *PG:LOAD-STEP* 17.0)   ; Drop from one load to the next in the other column
(setq *PG:GROUP-GAP* 18.0)   ; One hub's loads to the next hub's loads
(setq *PG:BOTTOM-GAP-Y* 24.0) ; Lowest block to a load at the bottom
(setq *PG:BOTTOM-GAP-X* 54.0) ; Hubs to a load at the bottom
(setq *PG:BOTTOM-STEP* 15.0) ; Gap between loads at the bottom
(setq *PG:FRAME-PAD* 12.0)   ; Gap from blocks and lines to the frame, and down to its title
(setq *PG:TEXT-H* 4.5)       ; Frame title text height
(setq *PG:TEXT-GAP* 3.0)     ; Frame's bottom edge up to its title
(setq *PG:FRAME-GAP* 48.0)   ; One diagram's frame to the next

;; ----------------------------------------------------------------------------
;; 2. PWRCOMMON CHECK
;; Loads PwrCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun PG:CheckCommon (/ path)
  (if (and (not *PW:LOADED*) (setq path (findfile "PwrCommon.lsp")))
    (load path nil))
  (if *PW:LOADED*
    T
    (progn
      (princ "\nPWRGRID needs PwrCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET ROWS
;; Turns each row into a device: (KEY (field . value) ...), fields ROW TYPE MODEL NAME
;; DIAG (diagram number) UP (uplink's key) PORT BLKNAME PORTS. KEY is "<DIAG>-<NAME>",
;; written to DEVICE_TAG, so a name can repeat in another diagram.
;; Link: (fromKey fromPort toKey toPort SIGNAL).
;; ----------------------------------------------------------------------------
;; Field of dev, or nil.
(defun PG:Get (dev key) (cdr (assoc key (cdr dev))))

;; "Row n (NAME): reason"
(defun PG:Bad (row name why)
  (strcat "Row " (itoa row) (if (= name "") "" (strcat " (" name ")")) ": " why))

;; T when s holds | or ;, the separators inside SRC_n.
(defun PG:HasSep (s) (if (or (vl-string-search "|" s) (vl-string-search ";" s)) T))

;; ----------------------------------------------------------------------------
;; 3A. ROW CHECKS
;; Each row on its own: TYPE, name, characters, block. A LOAD with a blank or ? uplink is
;; left out without being listed. Returns (devs bad seen); bad is ((row . text) ...),
;; seen every named key, skipped ones included.
;; ----------------------------------------------------------------------------
(defun PG:ReadRows (rows / diag typ name model up key blk why devs bad seen)
  (setq diag 0)
  (foreach r rows
    (setq typ   (strcase (PW:Col r "TYPE"))
          name  (strcase (PW:Col r "DEVICE NAME"))
          model (strcase (PW:Col r "DEVICE MODEL"))
          up    (strcase (PW:Col r "POWER UPLINK"))
          why   nil)
    (if (= typ "SURGE") (setq diag (1+ diag)))
    (setq key (strcat (itoa diag) "-" name)
          blk (if (= typ "HUB") (PW:HubBlock model) (PW:BlockFor typ)))
    (cond
      ((not (member typ '("SURGE" "HUB" "LOAD"))) (setq why "TYPE must be SURGE, HUB or LOAD"))
      ((= diag 0) (setq why "it is above the first SURGE row"))
      ((= name "") (setq why "no DEVICE NAME"))
      ((member key seen) (setq why "DEVICE NAME is already used in this diagram"))
      ((PG:HasSep (strcat name model)) (setq why "a name or model cannot contain | or ;"))
      ((and (= typ "LOAD") (member up '("" "?"))) (setq why ""))
      ((and (= typ "HUB") (= model "")) (setq why "HUB needs DEVICE MODEL (its block name ends in (MODEL))"))
      ;; The model is part of the hub's block name, and block names cannot hold /
      ((and (= typ "HUB") (vl-string-search "/" model)) (setq why "a HUB's DEVICE MODEL cannot contain / (write - instead)"))
      ((and (= typ "HUB") (not blk))
       (setq why (strcat "no block named " (PW:BlockName "<WORD>") " (" model ") in this drawing")))
      ((not (tblsearch "BLOCK" blk)) (setq why (strcat "no block named " blk " in this drawing")))
      ((and (= typ "HUB") (member up '("" "?"))) (setq why "HUB needs a POWER UPLINK")))
    (if (and (/= name "") (> diag 0)) (setq seen (cons key seen)))
    (cond
      ((= why ""))
      (why (setq bad (cons (cons (car r) (PG:Bad (car r) name why)) bad)))
      (T
       (setq devs (cons (list key (cons "ROW" (car r)) (cons "TYPE" typ) (cons "MODEL" model)
                              (cons "NAME" name) (cons "DIAG" diag)
                              (cons "UP" (if (/= typ "SURGE") (strcat (itoa diag) "-" up)))
                              (cons "PORT" (PW:PosInt (PW:Col r "POWER PORT")))
                              (cons "BLKNAME" blk) (cons "PORTS" (PG:BlockPorts blk)))
                        devs)))))
  (list (reverse devs) bad seen))

;; Ports defined in block name: ((side num signal) ...) from PW:ParseTag.
(defun PG:BlockPorts (name / port ports)
  (vlax-for o (vla-item (vla-get-Blocks (vla-get-ActiveDocument (vlax-get-acad-object))) name)
    (if (and (= (vla-get-ObjectName o) "AcDbAttributeDefinition")
             (setq port (PW:ParseTag (vla-get-TagString o))))
      (setq ports (cons port ports))))
  ports)

;; Port (side num signal) of dev, or nil.
(defun PG:Port (dev side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) p)) (PG:Get dev "PORTS")))

;; ----------------------------------------------------------------------------
;; 3B. LINKS
;; Starts at the SURGE rows and adds each device once the one feeding it is in, so nothing
;; fed by a skipped row is placed. Outlets go to rows in sheet order.
;; Returns (devs links badStrings), all in sheet order.
;; ----------------------------------------------------------------------------
;; Why dev cannot be fed from src, or nil. used holds the outlets taken, as "KEY>n".
(defun PG:LinkWhy (dev src used / n)
  (setq n (PG:Get dev "PORT"))
  (cond
    ((not n) "POWER PORT is blank or not a number")
    ((not (PG:Port src "OUT" n))
     (strcat (PG:Get src "NAME") " has no outlet " (itoa n) " (P_<SIGNAL>_OUT_" (itoa n) " on " (PG:Get src "BLKNAME") ")"))
    ((member (strcat (car src) ">" (itoa n)) used)
     (strcat (PG:Get src "NAME") " outlet " (itoa n) " is already used"))
    ((not (PG:Port dev "IN" 1)) (strcat "no P_<SIGNAL>_IN_1 on block " (PG:Get dev "BLKNAME")))))

(defun PG:Build (rows / res wait seen bad in links used more src why n)
  (setq res  (PG:ReadRows rows)
        bad  (cadr res)
        seen (caddr res)
        in   (vl-remove-if-not '(lambda (d) (= (PG:Get d "TYPE") "SURGE")) (car res))
        wait (vl-remove-if '(lambda (d) (= (PG:Get d "TYPE") "SURGE")) (car res))
        more T)
  (while more
    (setq more nil)
    (foreach d wait
      (if (setq src (assoc (PG:Get d "UP") in))
        (progn
          (setq more T
                wait (vl-remove d wait)
                n    (PG:Get d "PORT"))
          (if (setq why (PG:LinkWhy d src used))
            (setq bad (cons (cons (PG:Get d "ROW") (PG:Bad (PG:Get d "ROW") (PG:Get d "NAME") why)) bad))
            (setq in    (cons d in)
                  used  (cons (strcat (car src) ">" (itoa n)) used)
                  links (cons (list (car src) n (car d) 1 (caddr (PG:Port src "OUT" n))) links)))))))
  ;; Whatever is left has no working feed
  (foreach d wait
    (setq bad (cons (cons (PG:Get d "ROW")
                          (PG:Bad (PG:Get d "ROW") (PG:Get d "NAME")
                                  (if (member (PG:Get d "UP") seen)
                                    "the device on its POWER UPLINK was skipped"
                                    "POWER UPLINK is not in this diagram")))
                    bad)))
  (list (vl-sort in '(lambda (a b) (< (PG:Get a "ROW") (PG:Get b "ROW"))))
        (reverse links)
        (mapcar 'cdr (vl-sort bad '(lambda (a b) (< (car a) (car b)))))))

;; ----------------------------------------------------------------------------
;; 4. PLACEMENT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. INSERT AND FILL
;; Writes DEVICE_TAG, DEVICE_MODEL (generic blocks only have it), DEVICE_NAME and the
;; hidden SRC_n ("FROM|port|SIGNAL"), all upper case. Port labels keep the defaults.
;; ----------------------------------------------------------------------------
(defun PG:Insert (name)
  (vla-InsertBlock (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
                   (vlax-3d-point 0.0 0.0 0.0) name 1.0 1.0 1.0 0.0))

;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored.
(defun PG:SetAtts (obj pairs / hit)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
      (vla-put-TextString a (cdr hit)))))

(defun PG:FillEquip (obj dev links / pairs)
  (setq pairs (list (cons "DEVICE_TAG" (car dev))
                    (cons "DEVICE_MODEL" (PG:Get dev "MODEL"))
                    (cons "DEVICE_NAME" (PG:Get dev "NAME"))))
  (foreach k links
    (if (= (caddr k) (car dev))
      (setq pairs (cons (cons (strcat "SRC_" (itoa (cadddr k)))
                              (strcat (car k) "|" (itoa (cadr k)) "|" (nth 4 k)))
                        pairs))))
  (PG:SetAtts obj pairs))

;; ----------------------------------------------------------------------------
;; 4B. PLACE AND FRAME
;; Boxes are ((minX minY) (maxX maxY)). A placed block is (ename box).
;; ----------------------------------------------------------------------------
;; Smallest box holding a and b (either may be nil).
(defun PG:Union (a b)
  (cond
    ((not a) b)
    ((not b) a)
    (T (list (list (min (caar a) (caar b)) (min (cadar a) (cadar b)))
             (list (max (caadr a) (caadr b)) (max (cadadr a) (cadadr b)))))))

;; Moves placed block b by dx dy. Returns it with its new box.
(defun PG:MoveBy (b dx dy)
  (vla-Move (vlax-ename->vla-object (car b)) (vlax-3d-point 0.0 0.0 0.0) (vlax-3d-point dx dy 0.0))
  (list (car b) (mapcar '(lambda (p) (list (+ (car p) dx) (+ (cadr p) dy))) (cadr b))))

;; Inserts dev with its box's top left at x y, fills it, tags it (type place) for PwrConnect
;; and adds it to C:PWRGRID's placed list. where = "BOTTOM" for a load under the hubs, else "".
(defun PG:Place (dev x y where links / obj ename box)
  (setq obj   (PG:Insert (PG:Get dev "BLKNAME"))
        ename (vlax-vla-object->ename obj))
  (PG:FillEquip obj dev links)
  (setq placed (cons ename placed))
  (PW:PutXdata ename *PW:INFO-APP* (list (PG:Get dev "TYPE") where))
  ;; A block with no readable box counts as 1" square
  (setq box (cond ((PW:BlockBox ename)) ('((0.0 -1.0) (1.0 0.0)))))
  (PG:MoveBy (list ename box) (- x (caar box)) (- y (cadadr box))))

;; Y of a placed block's port, as drawn.
(defun PG:PortY (b side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) (cadr (nth 3 p))))
           (PW:BuildBlockCache (car b))))

;; Draws the frame on the current layer around box, title centered inside along the bottom.
;; Returns the frame's box.
(defun PG:Frame (box title / space lo hi pl txt pt)
  (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        lo    (list (- (caar box) *PG:FRAME-PAD*)
                    (- (cadar box) *PG:FRAME-PAD* *PG:TEXT-H* *PG:TEXT-GAP*))
        hi    (list (+ (caadr box) *PG:FRAME-PAD*) (+ (cadadr box) *PG:FRAME-PAD*))
        pl    (PW:CreateLWPolyline space (list lo (list (car hi) (cadr lo)) hi (list (car lo) (cadr hi)))
                                   (getvar "CLAYER"))
        pt    (vlax-3d-point (/ (+ (car lo) (car hi)) 2.0) (+ (cadr lo) *PG:TEXT-GAP*) 0.0))
  (vla-put-Closed pl :vlax-true)
  (setq txt (vla-AddText space title pt *PG:TEXT-H*))
  (vla-put-Alignment txt acAlignmentBottomCenter)
  (vla-put-TextAlignmentPoint txt pt)
  (list lo hi))

;; ----------------------------------------------------------------------------
;; 4C. ORDER
;; What each device feeds, in outlet order, and where a load goes.
;; ----------------------------------------------------------------------------
;; Devices of TYPE typ fed by key, in outlet order.
(defun PG:Fed (key typ devs links)
  (mapcar 'cdr
          (vl-sort (vl-remove nil
                     (mapcar '(lambda (k / d)
                                (setq d (assoc (caddr k) devs))
                                (if (and (= (car k) key) d (= (PG:Get d "TYPE") typ)) (cons (cadr k) d)))
                             links))
                   '(lambda (a b) (< (car a) (car b))))))

;; Hubs fed from key, each followed by the hubs it feeds.
(defun PG:HubTree (key devs links)
  (apply 'append
         (mapcar '(lambda (h) (cons h (PG:HubTree (car h) devs links))) (PG:Fed key "HUB" devs links))))

;; T when dev's loads go at the bottom: a SURGE, or a hub on a SURGE that feeds other hubs (the UPS).
(defun PG:LoadsLow (dev devs links)
  (or (= (PG:Get dev "TYPE") "SURGE")
      (and (= (PG:Get (assoc (PG:Get dev "UP") devs) "TYPE") "SURGE")
           (PG:Fed (car dev) "HUB" devs links))))

;; Number of lines dev sends down the left side.
(defun PG:BackCount (dev devs links)
  (+ (length (PG:Fed (car dev) "HUB" devs links))
     (if (PG:LoadsLow dev devs links) (length (PG:Fed (car dev) "LOAD" devs links)) 0)))

;; ----------------------------------------------------------------------------
;; 4D. LOADS BESIDE A HUB
;; Two staggered columns in outlet order, odd outlets near and even outlets far. The middle
;; load sits level with its outlet.
;; ----------------------------------------------------------------------------
;; Places hub's loads. Returns them as (placedBlock ...).
(defun PG:SideLoads (hub loads links / x wid prev n drop mid lev out b y)
  (setq x    (+ (caadr (cadr hub)) *PG:LOAD-GAP-X*)
        drop 0.0)
  ;; At the hub's top first, each load one step down, or two when it stays in the same column
  (foreach d loads
    (setq n (PG:Get d "PORT"))
    (if prev (setq drop (+ drop (* *PG:LOAD-STEP* (if (= (rem n 2) (rem prev 2)) 2 1)))))
    (setq b    (PG:Place d x (- (cadadr (cadr hub)) drop) "" links)
          wid  (cond (wid) ((- (caadr (cadr b)) (caar (cadr b)))))
          b    (if (= (rem n 2) 0) (PG:MoveBy b (+ wid *PG:FAR-GAP*) 0.0) b)
          out  (cons b out)
          prev n))
  ;; Then all of them so the middle one is level with its outlet
  (setq out (reverse out)
        mid (/ (length loads) 2)
        lev (PG:PortY hub "OUT" (PG:Get (nth mid loads) "PORT"))
        y   (PG:PortY (nth mid out) "IN" 1))
  (mapcar '(lambda (b) (PG:MoveBy b 0.0 (- lev y))) out))

;; ----------------------------------------------------------------------------
;; 4E. ONE DIAGRAM
;; Frame's top left at x0 0: SURGE, then hubs down the left, loads to their right, the
;; UPS's own loads at the bottom. Returns the frame's box.
;; ----------------------------------------------------------------------------
(defun PG:PlaceDiagram (surge x0 devs links / left hubs top x y s b box all side limit over low n r)
  (setq hubs  (PG:HubTree (car surge) devs links)
        ;; Room on the left for the lines running down
        left  (+ *PW:LEFT-1* (* *PW:LEFT-STEP*
                                (1- (apply 'max (cons 1 (mapcar '(lambda (d) (PG:BackCount d devs links))
                                                                (cons surge hubs)))))))
        x     (+ x0 *PG:FRAME-PAD* left)
        top   (- *PG:FRAME-PAD*)
        s     (PG:Place surge x top "" links)
        y     (- (cadar (cadr s)) *PG:SURGE-GAP*)
        limit top) ; Highest the next hub's loads may start
  (if hubs (setq r x))
  (foreach h hubs
    (setq b (PG:Place h x y "" links))
    ;; SURGE centered over the first hub
    (if (not box)
      (setq s (PG:MoveBy s (/ (- (+ (caar (cadr b)) (caadr (cadr b))) (caar (cadr s)) (caadr (cadr s))) 2.0) 0.0)))
    (setq side nil)
    (if (and (not (PG:LoadsLow h devs links)) (setq side (PG:Fed (car h) "LOAD" devs links)))
      (progn
        (setq side (PG:SideLoads b side links)
              all  nil)
        (foreach l side (setq all (PG:Union all (cadr l))))
        ;; Loads that would touch the ones above move down with their hub
        (if (> (setq over (- (cadadr all) limit)) 0.0)
          (setq b    (PG:MoveBy b 0.0 (- over))
                side (mapcar '(lambda (l) (PG:MoveBy l 0.0 (- over))) side)
                all  (list (list (caar all) (- (cadar all) over)) (list (caadr all) (- (cadadr all) over)))))
        (setq box   (PG:Union box all)
              limit (- (cadar all) *PG:GROUP-GAP*))))
    (setq n   (PG:BackCount h devs links)
          box (PG:Union box (cadr b))
          r   (max r (caadr (cadr b)))
          y   (- (cadar (cadr b))
                 (max *PG:HUB-GAP*
                      (+ *PW:LANE-1* (* *PW:LANE-STEP* (1- n)) *PG:LANE-CLEAR*))))
    ;; The frame holds the turns to the right of a hub
    (if (> n 0)
      (setq box (PG:Union box (list (cadr (cadr b))
                                    (list (+ (caadr (cadr b)) *PW:TURN-1* (* *PW:TURN-STEP* (1- n)))
                                          (cadadr (cadr b))))))))
  (setq box (PG:Union box (cadr s)))
  ;; Loads fed by the SURGE or the UPS, under everything
  (foreach h (cons surge hubs)
    (if (PG:LoadsLow h devs links)
      (setq low (append low (PG:Fed (car h) "LOAD" devs links)))))
  (setq y (- (cadar box) *PG:BOTTOM-GAP-Y*)
        x (+ (cond (r) ((caadr (cadr s)))) *PG:BOTTOM-GAP-X*))
  (foreach d low
    (setq b   (PG:Place d x y "BOTTOM" links)
          box (PG:Union box (cadr b))
          y   (- (cadar (cadr b)) *PG:BOTTOM-STEP*)))
  (PG:Frame (PG:Union box (list (list (+ x0 *PG:FRAME-PAD*) (cadar box))
                                (list (+ (caadr (cadr s)) *PW:SURGE-OUT*) (cadadr box))))
            *PW:CLOSET-NAME*))

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the picked sheet, checks it, places each diagram to the right of the last inside
;; one undo mark, lists what was skipped, then runs PwrConnect on the placed blocks.
;; ----------------------------------------------------------------------------
(defun C:PWRGRID (/ olderr markStarted sheet res devs links bad x fr n placed ss path)
  (cond
    ((not (PG:CheckCommon)))
    ((not (setq sheet (PW:ReadWorkbook)))
     (princ "\nNo power sheet read."))
    (T
     (PW:StartCmd "PWRGRID")
     (setq res   (PG:Build (cdr sheet))
           devs  (car res)
           links (cadr res)
           bad   (caddr res)
           x     0.0
           n     0)
     (foreach d devs
       (if (= (PG:Get d "TYPE") "SURGE")
         (setq fr (PG:PlaceDiagram d x devs links)
               x  (+ (caadr fr) *PG:FRAME-GAP*)
               n  (1+ n))))
     (PW:EndCmd)
     (princ (strcat "\nPlaced " (itoa (length placed)) " block(s) in " (itoa n) " diagram(s) from sheet "
                    (car sheet) " with " (itoa (length links)) " link(s)."))
     (if bad
       (progn
         (princ (strcat "\nSkipped " (itoa (length bad)) " row(s):"))
         (foreach b bad (princ (strcat "\n  " b)))))
     ;; Connect what was placed; PwrConnect.lsp is loaded from the support path if needed
     (if (and (not *PC:LOADED*) (setq path (findfile "PwrConnect.lsp")))
       (load path nil))
     (cond
       ((not placed))
       ((not *PC:LOADED*) (princ "\nPwrConnect.lsp not found, so nothing was connected. Load it and run PWRCONNECT."))
       (T
        (setq ss (ssadd))
        (foreach e placed (ssadd e ss))
        (PC:Run ss)))))
  (princ))
