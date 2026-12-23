;; CtlGrid.lsp: command CTLGRID. Reads one control sheet (one row per device), places every
;; device in one EQUIPMENT CLOSET column, fills their attributes, then runs CtlConnect on
;; them. Needs CtlCommon.lsp.

(vl-load-com)
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches, measured between block edges. Line distances are in CtlCommon.
;; ----------------------------------------------------------------------------
(setq *CG:LINK-GAP* 34.0) ; Hub down to a hub it is connected to
(setq *CG:HUB-GAP* 18.0)  ; Any other block down to a hub
(setq *CG:FEED-GAP* 16.0) ; Hub down to a DEVICE
(setq *CG:DEV-GAP* 5.0)   ; Between stacked DEVICE blocks
(setq *CG:FRAME-PAD* 12.0) ; Blocks and lines to the frame, and blocks down to its title
(setq *CG:TEXT-H* 4.5)    ; Frame title text height
(setq *CG:TEXT-GAP* 3.0)  ; Frame's bottom edge up to its title

;; ----------------------------------------------------------------------------
;; 2. CTLCOMMON CHECK
;; Loads CtlCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun CG:CheckCommon (/ path)
  (if (and (not *CD:LOADED*) (setq path (findfile "CtlCommon.lsp")))
    (load path nil))
  (if *CD:LOADED*
    T
    (progn
      (princ "\nCTLGRID needs CtlCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET ROWS
;; Turns each row into a device: (NAME (field . value) ...), fields ROW TYPE MODEL UP (uplink
;; name, "" for none) PORT BLKNAME TAGS. NAME is in capitals and is written to DEVICE_TAG.
;; Link: (fromName fromPort toName toPort SIGNAL).
;; ----------------------------------------------------------------------------
;; Field of dev, or nil.
(defun CG:Get (dev key) (cdr (assoc key (cdr dev))))

;; (row . "Row n (NAME): reason"), so the list can be sorted by row.
(defun CG:Bad (row name why)
  (cons row (strcat "Row " (itoa row) (if (= name "") "" (strcat " (" name ")")) ": " why)))

;; T when s holds | or ;, the separators inside SRC_n.
(defun CG:HasSep (s) (if (or (vl-string-search "|" s) (vl-string-search ";" s)) T))

;; Upper-case text under hdr in r.
(defun CG:UCol (r hdr) (strcase (CD:Col r hdr)))

;; ----------------------------------------------------------------------------
;; 3A. ROW CHECKS
;; Each row on its own. A DEVICE with a blank or ? uplink is left out without being listed;
;; a HUB with one is still drawn. Returns (devs bad).
;; ----------------------------------------------------------------------------
;; Block in the drawing for a row: by model for a HUB, by TYPE for the rest, or nil.
(defun CG:FindBlock (typ model / blk)
  (if (= typ "HUB")
    (CD:HubBlock model)
    (if (and (setq blk (CD:BlockFor typ)) (tblsearch "BLOCK" blk)) blk)))

;; Attribute tags defined in block name, in capitals.
(defun CG:BlockTags (name / tags)
  (vlax-for o (vla-item (vla-get-Blocks (vla-get-ActiveDocument (vlax-get-acad-object))) name)
    (if (= (vla-get-ObjectName o) "AcDbAttributeDefinition")
      (setq tags (cons (strcase (vla-get-TagString o)) tags))))
  tags)

(defun CG:ReadRows (rows / typ model name up port blk why seen devs bad)
  (foreach r rows
    (setq typ   (CG:UCol r "TYPE")
          model (CG:UCol r "DEVICE MODEL")
          name  (CG:UCol r "DEVICE NAME")
          up    (CG:UCol r "CONTROL UPLINK")
          port  (CD:PosInt (CD:Col r "CONTROL PORT"))
          blk   nil)
    (if (= up "?") (setq up ""))
    (setq why
      (cond
        ((= typ "") "no TYPE")
        ((not (or (= typ "HUB") (CD:BlockFor typ))) (strcat "TYPE " typ " is not HUB or DEVICE"))
        ((= name "") "no DEVICE NAME")
        ;; Undecided uplink: left out, not listed
        ((and (= up "") (/= typ "HUB")) 'SKIP)
        ((CG:HasSep (strcat name model up)) "a name or model cannot contain | or ;")
        ((and (= typ "HUB") (= model "")) "HUB needs a DEVICE MODEL (its block name ends in (MODEL))")
        ;; The model is part of the hub's block name, and block names cannot hold /
        ((and (= typ "HUB") (vl-string-search "/" model)) "a HUB's DEVICE MODEL cannot contain / (write - instead)")
        ((member name seen) "DEVICE NAME is already used")
        ((= up name) "CONTROL UPLINK is the device itself")
        ((and (/= up "") (= (CD:Col r "CONTROL PORT") "")) "no CONTROL PORT")
        ((and (/= up "") (not port)) "CONTROL PORT is not a whole number above 0")
        ((not (setq blk (CG:FindBlock typ model)))
         (strcat "no block named "
                 (if (= typ "HUB") (strcat (CD:BlockName "<WORD>") " (" model ")") (CD:BlockFor typ))
                 " in this drawing"))))
    (cond
      ((eq why 'SKIP))
      (why (setq bad (cons (CG:Bad (car r) name why) bad)))
      (T
       (setq devs (cons (list name
                              (cons "ROW" (car r))
                              (cons "TYPE" typ)
                              (cons "MODEL" (if (= model "OFE") *CD:OFE-TEXT* model))
                              (cons "UP" up)
                              (cons "PORT" port)
                              (cons "BLKNAME" blk)
                              (cons "TAGS" (CG:BlockTags blk)))
                        devs))))
    (if (and (/= name "") (not (eq why 'SKIP))) (setq seen (cons name seen))))
  (list (reverse devs) bad))

;; ----------------------------------------------------------------------------
;; 3B. LINK CHECKS
;; CONTROL UPLINK's output CONTROL PORT feeds this device's input 1. A device whose link
;; cannot be made is skipped and listed, and so is anything uplinked to it.
;; ----------------------------------------------------------------------------
;; Port (side num signal) of dev for side ("IN"/"OUT") and num, or nil.
(defun CG:Port (dev side num)
  (vl-some '(lambda (tag / p)
              (if (and (setq p (CD:ParseTag tag)) (= (car p) side) (= (cadr p) num)) p))
           (CG:Get dev "TAGS")))

;; Reason dev's link cannot be made, or nil. used holds the (uplink port) pairs already taken.
(defun CG:LinkWhy (dev devs used / up num f)
  (setq up  (CG:Get dev "UP")
        num (CG:Get dev "PORT"))
  (cond
    ((= up "") nil)
    ((not (setq f (assoc up devs))) (strcat "CONTROL UPLINK " up " is not on the sheet or was skipped"))
    ((not (CG:Port f "OUT" num))
     (strcat "no control output " (itoa num) " (P_<SIGNAL>_OUT_" (itoa num) ") on block " (CG:Get f "BLKNAME")))
    ((member (list up num) used) (strcat up " output " (itoa num) " is already used"))
    ((not (CG:Port dev "IN" 1)) (strcat "no P_<SIGNAL>_IN_1 on block " (CG:Get dev "BLKNAME")))
    ;; CtlConnect reads the link from SRC_1
    ((not (member "SRC_1" (CG:Get dev "TAGS"))) (strcat "no SRC_1 on block " (CG:Get dev "BLKNAME")))))

;; Repeats until no device is dropped, since a skipped device takes its links with it.
;; Returns (devs bad).
(defun CG:CheckLinks (devs / again keep used bad why)
  (setq again T)
  (while again
    (setq again nil
          keep  nil
          used  nil)
    (foreach d devs
      (if (setq why (CG:LinkWhy d devs used))
        (setq bad   (cons (CG:Bad (CG:Get d "ROW") (car d) why) bad)
              again T)
        (setq keep (cons d keep)
              used (cons (list (CG:Get d "UP") (CG:Get d "PORT")) used))))
    (setq devs (reverse keep)))
  (list devs bad))

;; Links of devs, the signal from the output's tag.
(defun CG:Links (devs / links num)
  (foreach d devs
    (if (/= (CG:Get d "UP") "")
      (setq num   (CG:Get d "PORT")
            links (cons (list (CG:Get d "UP") num (car d) 1
                              (caddr (CG:Port (assoc (CG:Get d "UP") devs) "OUT" num)))
                        links))))
  (reverse links))

;; ----------------------------------------------------------------------------
;; 4. PLACEMENT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. COLUMN ORDER
;; Sheet order, except that the DEVICE rows fed by one hub swap places among themselves so
;; the highest port comes first. Their lines then nest without crossing.
;; ----------------------------------------------------------------------------
(defun CG:ColumnOrder (devs / up q queues out)
  (foreach d devs
    (if (= (CG:Get d "TYPE") "HUB")
      (setq out (cons d out))
      (progn
        (setq up (CG:Get d "UP"))
        ;; First device of this hub: queue all of them, highest port first
        (if (not (setq q (assoc up queues)))
          (setq q      (cons up (vl-sort (vl-remove-if-not
                                           '(lambda (x) (and (/= (CG:Get x "TYPE") "HUB") (= (CG:Get x "UP") up)))
                                           devs)
                                         '(lambda (a b) (> (CG:Get a "PORT") (CG:Get b "PORT")))))
                queues (cons q queues)))
        (setq out    (cons (cadr q) out)
              queues (subst (cons up (cddr q)) q queues)))))
  (reverse out))

;; Gap between block a and block b under it.
(defun CG:Gap (a b)
  (cond
    ((/= (CG:Get b "TYPE") "HUB")
     (if (= (CG:Get a "TYPE") "HUB") *CG:FEED-GAP* *CG:DEV-GAP*))
    ((and (= (CG:Get a "TYPE") "HUB")
          (or (= (CG:Get b "UP") (car a)) (= (CG:Get a "UP") (car b))))
     *CG:LINK-GAP*)
    (T *CG:HUB-GAP*)))

;; ----------------------------------------------------------------------------
;; 4B. INSERT AND FILL
;; Writes DEVICE_TAG, DEVICE_MODEL (generic blocks only have it), DEVICE_NAME and hidden
;; SRC_n ("FROM|port|SIGNAL") per fed input. Port labels keep the block's defaults.
;; ----------------------------------------------------------------------------
;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored.
(defun CG:SetAtts (obj pairs / hit)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
      (vla-put-TextString a (cdr hit)))))

;; Inserts dev centered on X 0 with its top at y. Returns (name ename box).
(defun CG:Place (dev y links / obj ename pairs box dx dy)
  (setq obj   (vla-InsertBlock (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
                               (vlax-3d-point 0.0 0.0 0.0) (CG:Get dev "BLKNAME") 1.0 1.0 1.0 0.0)
        ename (vlax-vla-object->ename obj)
        pairs (list (cons "DEVICE_TAG" (car dev))
                    (cons "DEVICE_MODEL" (CG:Get dev "MODEL"))
                    (cons "DEVICE_NAME" (car dev))))
  (foreach k links
    (if (= (caddr k) (car dev))
      (setq pairs (cons (cons (strcat "SRC_" (itoa (cadddr k)))
                              (strcat (car k) "|" (itoa (cadr k)) "|" (nth 4 k)))
                        pairs))))
  (CG:SetAtts obj pairs)
  ;; A block with no readable box counts as 1" square
  (setq box (cond ((CD:BlockBox ename)) ('((0.0 -1.0) (1.0 0.0))))
        dx  (- (/ (+ (caar box) (caadr box)) 2.0))
        dy  (- y (cadadr box)))
  (vla-Move obj (vlax-3d-point 0.0 0.0 0.0) (vlax-3d-point dx dy 0.0))
  (list (car dev) ename
        (mapcar '(lambda (p) (list (+ (car p) dx) (+ (cadr p) dy))) box)))

;; ----------------------------------------------------------------------------
;; 4C. FRAME
;; Closed box on the current layer around the blocks and their lines, title centered inside
;; along the bottom. box is ((minX minY) (maxX maxY)).
;; ----------------------------------------------------------------------------
(defun CG:Frame (box title / space lo hi pl txt)
  (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        lo    (list (- (caar box) *CG:FRAME-PAD*)
                    (- (cadar box) *CG:FRAME-PAD* *CG:TEXT-H* *CG:TEXT-GAP*))
        hi    (list (+ (caadr box) *CG:FRAME-PAD*) (+ (cadadr box) *CG:FRAME-PAD*))
        pl    (CD:CreateLWPolyline space (list lo (list (car hi) (cadr lo)) hi (list (car lo) (cadr hi)))
                                   (getvar "CLAYER")))
  (vla-put-Closed pl :vlax-true)
  (setq txt (vla-AddText space title (vlax-3d-point 0.0 0.0 0.0) *CG:TEXT-H*))
  (vla-put-Alignment txt acAlignmentBottomCenter)
  (vla-put-TextAlignmentPoint txt
    (vlax-3d-point (/ (+ (car lo) (car hi)) 2.0) (+ (cadr lo) *CG:TEXT-GAP*) 0.0)))

;; ----------------------------------------------------------------------------
;; 4D. PLACE DEVICES
;; One column from 0,0 down, then the frame, which also holds the lines' lanes on the left.
;; Returns the placed enames.
;; ----------------------------------------------------------------------------
;; Port point of a placed block's port tag side and num, in WCS.
(defun CG:PortPt (item side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) (nth 3 p)))
           (CD:BuildBlockCache (cadr item))))

(defun CG:PlaceAll (devs links / y prev item items boxes runs xs)
  (setq y 0.0)
  (foreach d (CG:ColumnOrder devs)
    (if prev (setq y (- y (CG:Gap prev d))))
    (setq item  (CG:Place d y links)
          items (cons item items)
          y     (cadar (caddr item))
          prev  d))
  (if items
    (progn
      ;; The routes CtlConnect will draw, for the frame's left side
      (setq boxes (mapcar 'caddr items)
            runs  (mapcar '(lambda (k)
                             (list (car k) (caddr k) (cadr k) (nth 4 k)
                                   (CG:PortPt (assoc (car k) items) "OUT" (cadr k))
                                   (CG:PortPt (assoc (caddr k) items) "IN" (cadddr k))))
                          links)
            xs    (mapcar 'car (append (apply 'append (CD:RouteRuns runs boxes))
                                       (mapcar 'car boxes))))
      (CG:Frame (list (list (apply 'min xs) (apply 'min (mapcar 'cadar boxes)))
                      (list (apply 'max (mapcar 'caadr boxes)) (apply 'max (mapcar 'cadadr boxes))))
                *CD:CLOSET-NAME*)))
  (mapcar 'cadr (reverse items)))

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the picked sheet, checks rows and links, places the devices inside one undo mark,
;; lists what was skipped, then runs CtlConnect on the placed blocks.
;; ----------------------------------------------------------------------------
(defun C:CTLGRID (/ olderr markStarted sheet res devs links bad placed ss path)
  (cond
    ((not (CG:CheckCommon)))
    ((not (setq sheet (CD:ReadWorkbook)))
     (princ "\nNo control sheet read."))
    (T
     (setq res   (CG:ReadRows (cdr sheet))
           bad   (cadr res)
           res   (CG:CheckLinks (car res))
           devs  (car res)
           bad   (vl-sort (append bad (cadr res)) '(lambda (a b) (< (car a) (car b))))
           links (CG:Links devs))
     (CD:StartCmd "CTLGRID")
     (setq placed (CG:PlaceAll devs links))
     (CD:EndCmd)
     (princ (strcat "\nPlaced " (itoa (length placed)) " block(s) from sheet " (car sheet)
                    " with " (itoa (length links)) " link(s)."))
     (if bad
       (progn
         (princ (strcat "\nSkipped " (itoa (length bad)) " row(s):"))
         (foreach b bad (princ (strcat "\n  " (cdr b))))))
     ;; Connect what was placed; CtlConnect.lsp is loaded from the support path if needed
     (if (and (not *CC:LOADED*) (setq path (findfile "CtlConnect.lsp")))
       (load path nil))
     (cond
       ((not placed))
       ((not *CC:LOADED*) (princ "\nCtlConnect.lsp not found, so nothing was connected. Load it and run CTLCONNECT."))
       (T
        (setq ss (ssadd))
        (foreach e placed (ssadd e ss))
        (CC:Run ss)))))
  (princ))
