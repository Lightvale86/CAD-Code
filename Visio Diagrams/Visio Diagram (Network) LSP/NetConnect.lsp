;; NetConnect.lsp: command NETCONNECT. Draws a line from each hub port to the device it feeds,
;; as named by the hidden SRC_1 attribute NETGRID writes (FROM|PORT|SIGNAL), with a NET - TAG
;; pill and a NET - ARROW at each end. Needs NetCommon.lsp, which also holds the routing (Section 4).

(vl-load-com)
(setq *NC:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; In inches. Shared settings (layers, pill names, routing, xdata apps) are in NetCommon.lsp.
;; ----------------------------------------------------------------------------
(setq *NC:ARROW-WORD* "ARROW") ; Arrow block word (NET - ARROW) at both ends of every line
(setq *NC:PORT-GAP* 0.5)  ; Port (attribute justification point) to the end of its line and arrow tip
(setq *NC:PILL-GAP* 3.5)  ; Port to the near end of its pill (PORT-GAP plus the arrow's length)
(setq *NC:PILL-TAIL* 2.0) ; Straight line kept past a pill before a turn
(setq *NC:ISP-X* 20.0)    ; TO ISP WAN text (or the modem, if wider) to the vertical on its right
(setq *NC:ISP-GAP* 4.0)   ; TO ISP WAN text to the end of its line
(setq *NC:WIFI-REACH* 24.0) ; Farthest a WiFi device can be from its NET - WIFI bubble

;; ----------------------------------------------------------------------------
;; 2. NETCOMMON CHECK
;; Loads NetCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun NC:CheckCommon (/ path)
  (if (and (not *ND:LOADED*) (setq path (findfile "NetCommon.lsp")))
    (load path nil))
  (if *ND:LOADED*
    T
    (progn
      (princ "\nNETCONNECT needs NetCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; An item is (TAG (key . value) ...), read with ND:Get: HANDLE, KIND (MODEM, HUB, DEVICE,
;; WIFI DEVICE), AVB (T for an AVB switch), LABEL (its name on a pill), PORTS (from
;; ND:BuildBlockCache), SRCS ((inputNum FROM port SIGNAL) ...) and BOX.
;; ----------------------------------------------------------------------------
;; Splits s at each d: ("A" "B" "C") for "A|B|C".
(defun NC:Split (s d / i out)
  (while (setq i (vl-string-search d s))
    (setq out (cons (substr s 1 i) out)
          s   (substr s (+ i 2))))
  (reverse (cons s out)))

;; Attributes of ename as (("TAG" . "TEXT") ...), trimmed and in capitals.
(defun NC:Atts (ename / obj)
  (setq obj (vlax-ename->vla-object ename))
  (if (= (vla-get-HasAttributes obj) :vlax-true)
    (mapcar '(lambda (a) (cons (strcase (vla-get-TagString a))
                               (strcase (vl-string-trim " " (vla-get-TextString a)))))
            (vlax-invoke obj 'GetAttributes))))

;; T when block name eff (in capitals) is the hub block for model.
(defun NC:IsModel (eff model / blk)
  (and (setq blk (ND:HubBlock model)) (= (strcase blk) eff)))

;; Item for a block, or nil when DEVICE_TAG is blank or missing.
(defun NC:Item (ename / atts tag eff box kind parts srcs label)
  (setq atts (NC:Atts ename)
        tag  (cdr (assoc "DEVICE_TAG" atts)))
  (if (and tag (/= tag "") (setq box (ND:BlockBox ename)))
    (progn
      (setq eff   (ND:EffName ename)
            kind  (car (ND:GetXdataStrings ename *ND:INFO-APP*))
            label tag)
      (foreach n *ND:PILL-NAMES* (if (NC:IsModel eff (car n)) (setq label (cdr n))))
      (foreach a atts
        ;; SRC_1 = "POE SWITCH 1|5|POE" -> (1 "POE SWITCH 1" 5 "POE")
        (if (and (wcmatch (car a) "SRC_#*") (= (length (setq parts (NC:Split (cdr a) "|"))) 3))
          (setq srcs (cons (list (atoi (substr (car a) 5)) (car parts) (atoi (cadr parts)) (caddr parts))
                           srcs))))
      (list tag
            (cons "HANDLE" (ND:Handle ename))
            (cons "KIND" (if kind (strcase kind) ""))
            (cons "AVB" (if (vl-some '(lambda (m) (NC:IsModel eff m)) *ND:AVB-MODELS*) T))
            (cons "LABEL" label)
            (cons "PORTS" (ND:BuildBlockCache ename))
            (cons "SRCS" srcs)
            (cons "BOX" box)))))

;; Port (side num signal pt tag) of item for side ("IN"/"OUT") and num, or nil.
(defun NC:Port (item side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) p)) (ND:Get item "PORTS")))

;; ----------------------------------------------------------------------------
;; 4. PAIRING
;; Matches each SRC_n to its hub's port. Returns (runs skipped). A run is the one described in
;; NetCommon Section 4, plus TO (device handle), LAYER, NAME (for the report), OUTPILL and
;; INPILL (pill text, nil for none) and LINE (nil for pills only). The layer comes from
;; SRC_n's signal, since a POE run leaves from a plain PORT output.
;; ----------------------------------------------------------------------------
;; Pill text at the device end: the hub's name on another hub, otherwise the hub port.
(defun NC:InText (from to num)
  (if (and (= (ND:Get to "KIND") "HUB") (not (ND:Get to "AVB")))
    (ND:Get from "LABEL")
    (strcat "PORT " (itoa num))))

(defun NC:Pairs (items / from f op ip name why n pills runs skipped)
  (setq n 0)
  (foreach to items
    (foreach src (ND:Get to "SRCS")
      (setq from (vl-remove-if-not '(lambda (x) (= (car x) (cadr src))) items)
            f    (car from)
            op   (if f (NC:Port f "OUT" (caddr src)))
            ip   (NC:Port to "IN" (car src))
            name (strcat (cadr src) " PORT " (itoa (caddr src)) " > " (car to))
            why  (cond
                   ((not from) (strcat (cadr src) " is not selected"))
                   ((cdr from) (strcat "more than one selected block is tagged " (cadr src)))
                   ((not op) "no output with that number")
                   ((not ip) (strcat "no input " (itoa (car src)) " on its block"))))
      (if why
        (setq skipped (cons (strcat name ": " why) skipped))
        (setq n     (1+ n)
              pills (/= (ND:Get f "KIND") "MODEM")
              runs  (cons (list n
                                (cons "FROM" (ND:Get f "HANDLE"))
                                (cons "TO" (ND:Get to "HANDLE"))
                                (cons "OP" (nth 3 op))
                                (cons "IP" (nth 3 ip))
                                (cons "FB" (ND:Get f "BOX"))
                                (cons "TB" (ND:Get to "BOX"))
                                (cons "AVB" (ND:Get f "AVB"))
                                (cons "LAYER" (ND:LayerForSignal (cadddr src)))
                                (cons "NAME" name)
                                (cons "OUTPILL" (if pills (ND:Get to "LABEL")))
                                (cons "INPILL" (if pills (NC:InText f to (caddr src))))
                                (cons "LINE" (not (ND:Get to "AVB"))))
                          runs)))))
  (list (reverse runs) (reverse skipped)))

;; ----------------------------------------------------------------------------
;; 5. DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. PILLS
;; Labels are plain one-line text: never stacked or shrunk.
;; ----------------------------------------------------------------------------
;; Left and right edges of the pill block measured from its insertion point, or nil without
;; the block.
(defun NC:PillEdges (space / name obj box)
  (setq name (ND:BlockName *ND:PILL-WORD*))
  (if (tblsearch "BLOCK" name)
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point 0.0 0.0 0.0) name 1.0 1.0 1.0 0.0)
            box (ND:BlockBox (vlax-vla-object->ename obj)))
      (vla-Delete obj)
      (if box (list (caar box) (caadr box))))))

;; Pill beside port pt of the block with box, on whichever side the port is. tags are the
;; line's; "PILL" is added.
(defun NC:Pill (space edges pt box text layer tags / x obj)
  (if (and edges text)
    (progn
      (setq x   (if (ND:OnRight pt box)
                  (- (+ (car pt) *NC:PILL-GAP*) (car edges))
                  (- (car pt) *NC:PILL-GAP* (cadr edges)))
            obj (vla-InsertBlock space (vlax-3d-point x (cadr pt) 0.0) (ND:BlockName *ND:PILL-WORD*)
                                 1.0 1.0 1.0 0.0))
      (vla-put-Layer obj layer)
      (foreach a (vlax-invoke obj 'GetAttributes)
        (if (= (strcase (vla-get-TagString a)) "LABEL") (vla-put-TextString a text)))
      (ND:PutXdata (vlax-vla-object->ename obj) *ND:XDATA-APP* (append tags '("PILL"))))))

;; ----------------------------------------------------------------------------
;; 5B. LINES AND ARROWS
;; Every line is drawn by NC:Line, so each one gets an arrow at both ends.
;; ----------------------------------------------------------------------------
;; Arrow with its tip on pt, pointing away from prev (the line's next point in). The block is
;; drawn pointing right with its insertion point at the tip. tags are the line's; "ARROW" is added.
(defun NC:Arrow (space prev pt layer tags / name obj)
  (setq name (ND:BlockName *NC:ARROW-WORD*))
  (if (tblsearch "BLOCK" name)
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point (car pt) (cadr pt) 0.0) name
                                 1.0 1.0 1.0 (angle prev pt)))
      (vla-put-Layer obj layer)
      (ND:PutXdata (vlax-vla-object->ename obj) *ND:XDATA-APP* (append tags '("ARROW"))))))

;; pts with the first point moved *NC:PORT-GAP* along the line, clear of its port.
(defun NC:OffPort (pts)
  (cons (polar (car pts) (angle (car pts) (cadr pts)) *NC:PORT-GAP*) (cdr pts)))

;; Polyline through pts with its arrows, tagged (fromHandle toHandle) so a rerun can replace it.
(defun NC:Line (space pts layer tags / rev)
  (ND:PutXdata (vlax-vla-object->ename (ND:CreateLWPolyline space pts layer)) *ND:XDATA-APP* tags)
  (setq rev (reverse pts))
  (NC:Arrow space (cadr pts) (car pts) layer tags)
  (NC:Arrow space (cadr rev) (car rev) layer tags))

;; Routes every run at once so lines from all hubs stay apart, then draws lines and pills.
;; Returns (lineCount failedNames).
(defun NC:DrawRuns (space runs / edges routes pts tags count failed)
  (setq edges  (NC:PillEdges space)
        count  0
        routes (ND:RouteRuns (vl-remove-if-not '(lambda (r) (ND:Get r "LINE")) runs)
                             (ND:TaggedBoxes "LWPOLYLINE")
                             (ND:TaggedBoxes "INSERT")
                             (+ *NC:PILL-GAP* *NC:PILL-TAIL* (if edges (- (cadr edges) (car edges)) 0.0))))
  (foreach r runs
    (setq pts  (cdr (assoc (car r) routes))
          tags (list (ND:Get r "FROM") (ND:Get r "TO")))
    (cond
      ((not (ND:Get r "LINE")))
      ((cdr pts)
       ;; Both ends are ports
       (NC:Line space (reverse (NC:OffPort (reverse (NC:OffPort pts)))) (ND:Get r "LAYER") tags)
       (setq count (1+ count)))
      (T (setq failed (cons (ND:Get r "NAME") failed))))
    (NC:Pill space edges (ND:Get r "OP") (ND:Get r "FB") (ND:Get r "OUTPILL") (ND:Get r "LAYER") tags)
    (NC:Pill space edges (ND:Get r "IP") (ND:Get r "TB") (ND:Get r "INPILL") (ND:Get r "LAYER") tags))
  (list count (reverse failed)))

;; Modem's WAN port out right, up and back left to the nearest TO ISP WAN text. Returns T when drawn.
(defun NC:IspLine (space modem / port pt box ss i b d best bestd x y)
  (setq port (NC:Port modem "IN" 1)
        box  (ND:Get modem "BOX")
        ss   (ssget "_X" (list '(0 . "TEXT") '(410 . "Model") (cons 1 *ND:ISP-TEXT*)))
        i    0)
  (if (and port ss)
    (progn
      (setq pt (nth 3 port))
      (repeat (sslength ss)
        (if (setq b (ND:BlockBox (ssname ss i)))
          (progn
            (setq d (distance (car b) (list (caar box) (cadadr box))))
            (if (or (not best) (< d bestd)) (setq best b bestd d))))
        (setq i (1+ i)))
      (if best
        (progn
          (setq x (+ (max (caadr best) (caadr box)) *NC:ISP-X*)
                y (/ (+ (cadar best) (cadadr best)) 2.0))
          (NC:Line space
                   (NC:OffPort (list pt (list x (cadr pt)) (list x y)
                                     (list (+ (caadr best) *NC:ISP-GAP*) y)))
                   (ND:LayerForSignal "LAN")
                   (list (ND:Get modem "HANDLE") (ND:Get modem "HANDLE")))
          T)))))

;; ----------------------------------------------------------------------------
;; 5C. WIFI LINES
;; A short straight line from each WiFi device to the NET - WIFI bubble on its left, on the
;; network layer. Bubbles have no attributes, so the nearest one is used.
;; ----------------------------------------------------------------------------
;; Every NET - WIFI bubble in model space as (handle box).
(defun NC:Bubbles (/ name ss i e box out)
  (setq name (ND:BlockFor "WIFI")
        ss   (ssget "_X" '((0 . "INSERT") (410 . "Model")))
        i    0)
  (if ss
    (repeat (sslength ss)
      (setq e (ssname ss i)
            i (1+ i))
      (if (and (= (ND:EffName e) name) (setq box (ND:BlockBox e)))
        (setq out (cons (list (ND:Handle e) box) out)))))
  out)

;; Joins WiFi item dev to its bubble. Returns T when drawn.
(defun NC:WifiLine (space dev bubbles / box x y b d best bestd)
  (setq box (ND:Get dev "BOX")
        x   (caar box)
        y   (/ (+ (cadar box) (cadadr box)) 2.0))
  (foreach w bubbles
    (setq b (cadr w)
          d (- x (caadr b)))
    ;; Left of the device, level with it and within reach
    (if (and (< 0.0 d *NC:WIFI-REACH*)
             (< (cadar b) y (cadadr b))
             (or (not best) (< d bestd)))
      (setq best  w
            bestd d)))
  (if best
    (progn
      (NC:Line space
               (list (list (caadr (cadr best)) y) (list x y))
               (ND:LayerForSignal "PORT")
               (list (car best) (ND:Get dev "HANDLE")))
      T)))

;; ----------------------------------------------------------------------------
;; 5D. OLD LINE CLEANUP
;; Deletes NETCONNECT lines, pills and arrows into a selected block, or with either end gone.
;; Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun NC:DeleteOldLines (handles)
  (if handles
    (ND:DeleteTagged *ND:XDATA-APP*
                     '(lambda (vals) ; vals = (from to), plus "PILL" or "ARROW"
                        (or (member (cadr vals) handles)
                            (not (ND:LiveEnt (car vals)))
                            (not (ND:LiveEnt (cadr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 5E. PILLS IN FRONT
;; Brings every NETCONNECT pill in model space to the front of the draw order, earlier runs'
;; included, so no line shows over a pill. The TAG block's mask hides the line behind it.
;; ----------------------------------------------------------------------------
(defun NC:PillsToFront (space / ss i e pills dict tbl)
  (if (setq ss (ssget "_X" (list '(0 . "INSERT") '(410 . "Model") (list -3 (list *ND:XDATA-APP*)))))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (setq e (ssname ss i)
              i (1+ i))
        (if (member "PILL" (ND:GetXdataStrings e *ND:XDATA-APP*))
          (setq pills (cons (vlax-ename->vla-object e) pills))))))
  (if pills
    (progn
      ;; The draw order table is made the first time a drawing needs one
      (setq dict (vla-GetExtensionDictionary space)
            tbl  (vl-catch-all-apply 'vla-GetObject (list dict "ACAD_SORTENTS")))
      (if (vl-catch-all-error-p tbl)
        (setq tbl (vla-AddObject dict "ACAD_SORTENTS" "AcDbSortentsTable")))
      (vlax-invoke tbl 'MoveToTop pills)
      (vla-Regen (vla-get-ActiveDocument (vlax-get-acad-object)) acActiveViewport))))

;; ----------------------------------------------------------------------------
;; 6. CONNECT AND MASTER COMMAND
;; NC:Run connects the blocks in ss inside its own undo mark and prints the report. NETGRID
;; calls it on the blocks it just placed; NETCONNECT on a selection.
;; ----------------------------------------------------------------------------
(defun NC:List (title lst)
  (if lst
    (progn
      (princ (strcat "\n" title " " (itoa (length lst)) " connection(s):"))
      (foreach s lst (princ (strcat "\n  " s))))))

(defun NC:Run (ss / olderr markStarted space skip i e x items untagged removed res drawn count bubbles)
  (ND:StartCmd "NETCONNECT")
  (setq space    (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        ;; Pills, WiFi bubbles and arrows are not equipment
        skip     (list (ND:BlockName *ND:PILL-WORD*) (ND:BlockFor "WIFI") (ND:BlockName *NC:ARROW-WORD*))
        i        0
        untagged 0)
  (repeat (sslength ss)
    (setq e (ssname ss i)
          i (1+ i))
    (cond
      ((member (ND:EffName e) skip))
      ((setq x (NC:Item e)) (setq items (cons x items)))
      (T (setq untagged (1+ untagged)))))

  (setq items   (reverse items)
        removed (NC:DeleteOldLines (mapcar '(lambda (x) (ND:Get x "HANDLE")) items))
        res     (NC:Pairs items)
        drawn   (NC:DrawRuns space (car res))
        count   (car drawn))
  (setq bubbles (NC:Bubbles))
  (foreach m items
    (if (cond ((= (ND:Get m "KIND") "MODEM") (NC:IspLine space m))
              ((= (ND:Get m "KIND") "WIFI DEVICE") (NC:WifiLine space m bubbles)))
      (setq count (1+ count))))
  (NC:PillsToFront space)
  (ND:EndCmd)

  (if (> removed 0)
    (princ (strcat "\nRemoved " (itoa removed) " old line(s), pill(s) and arrow(s).")))
  (princ (strcat "\nDrew " (itoa count) " line(s) between " (itoa (length items)) " block(s)."))
  (if (and (car res) (not (tblsearch "BLOCK" (car skip))))
    (princ (strcat "\nNo " (car skip) " block in this drawing, so no pills were added.")))
  (if (and (> count 0) (not (tblsearch "BLOCK" (caddr skip))))
    (princ (strcat "\nNo " (caddr skip) " block in this drawing, so no arrows were added.")))
  (if (and (car res) (not (ND:TaggedBoxes "LWPOLYLINE")))
    (princ "\nNo frames from the current NETGRID found, so lines were not kept clear of the rooms. Rerun NETGRID."))
  (if (> untagged 0)
    (princ (strcat "\nIgnored " (itoa untagged) " block(s) with no DEVICE_TAG (not network equipment).")))
  (NC:List "Ports are at the same point, so no line for" (cadr drawn))
  (NC:List "Skipped" (cadr res))
  (princ))

;; Manual run: load check, then selection (supports pre-selection).
(defun C:NETCONNECT (/ ss)
  (cond
    ((not (NC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect network blocks to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)
  (cond
    (ss (NC:Run ss))
    (*ND:LOADED* (princ "\nNo blocks selected.")))
  (princ))

;; Last line: set only when the whole file has loaded
(setq *NC:LOADED* T)
