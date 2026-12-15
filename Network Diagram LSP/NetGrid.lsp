;;; ============================================================================
;;; NetGrid.lsp
;;; Command: NETGRID
;;; Reads the Devices sheet, stacks SWITCH blocks from 0,0,0 and places a
;;; DEVICE block for each row. Needs NetCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches. Columns are measured from block edges.
;; ----------------------------------------------------------------------------
(setq *NG:SW-W* 42.0)        ; SWITCH block width
(setq *NG:SW-GAP* 48.0)      ; Gap between stacked switches
(setq *NG:DEV-W* 30.0)       ; DEVICE block width
(setq *NG:DEV-H* 19.0)       ; DEVICE block height
(setq *NG:COL-GAP* 120.0)    ; Clear gap: switches to column 1, column 1 to column 2
(setq *NG:DEV-STEP* 36.0)    ; Y step inside one sub-column; 2nd sub-column sits half a step lower
(setq *NG:SUB-GAP* 48.0)     ; X distance between the two sub-columns of column 1
(setq *NG:GROUP-GAP-X* 60.0) ; Clear gap between the two room groups in a row
(setq *NG:GROUP-GAP-Y* 48.0) ; Clear gap between rows of room groups
(setq *NG:SW-ROW-GAP* 24.0)  ; Min clear gap between one switch's room groups and the next switch's

;; ----------------------------------------------------------------------------
;; 2. NETCOMMON CHECK
;; Loads NetCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun NG:CheckCommon (/ path)
  (if (and (not *NT:COMMON-LOADED*)
           (setq path (findfile "NetCommon.lsp")))
    (load path nil))
  (if *NT:COMMON-LOADED*
    T
    (progn
      (princ "\nNETGRID needs NetCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3A. ROW CHECKS
;; Splits sheet rows into (good . bad). Bad items are (rowNum . reason).
;; ----------------------------------------------------------------------------
(defun NG:CheckRows (rows / good bad seen key sw port why)
  (foreach r rows
    (setq sw (strcase (nth 1 r)) port (nth 2 r) why nil)
    (setq key (if port (strcat sw "|" (itoa port))))
    (cond
      ((= sw "") (setq why "no Switch"))
      ((not port) (setq why "Port is not a number"))
      ((or (< port 1) (> port 48))
       (setq why (strcat "Port " (itoa port) " is outside 1-48")))
      ((member key seen) (setq why (strcat "duplicate " (nth 1 r) " port " (itoa port))))
      ((not (assoc (nth 6 r) *NT:TYPE-LAYERS*))
       (setq why (strcat "Type \"" (nth 6 r) "\" is not NET or POE"))))
    ;; Bad rows are kept for the end report; good keys are remembered for duplicates
    (if why
      (setq bad (cons (cons (car r) why) bad))
      (setq good (cons r good) seen (cons key seen))))
  (cons (reverse good) (reverse bad)))

;; ----------------------------------------------------------------------------
;; 3B. SWITCH LIST
;; One item per switch in order of first appearance: (KEY name state model).
;; ----------------------------------------------------------------------------
;; Visibility state name for the highest port used
(defun NG:StateFor (n)
  (cond ((<= n 8) "8") ((<= n 16) "16") ((<= n 24) "24") (T "48")))

(defun NG:SwitchList (rows / sws key hit)
  ;; Build (KEY name maxPort model); first non-empty Switch Model wins
  (foreach r rows
    (setq key (strcase (nth 1 r)))
    (if (setq hit (assoc key sws))
      (setq sws (subst (list key (cadr hit)
                             (max (caddr hit) (nth 2 r))
                             (if (= (cadddr hit) "") (nth 7 r) (cadddr hit)))
                       hit sws))
      (setq sws (cons (list key (nth 1 r) (nth 2 r) (nth 7 r)) sws))))
  ;; Swap the highest port for its state
  (mapcar '(lambda (s) (list (car s) (cadr s) (NG:StateFor (caddr s)) (cadddr s)))
          (reverse sws)))

;; ----------------------------------------------------------------------------
;; 4A. INSERT HELPERS
;; Insert a block in model space, fill attributes by tag, set the visibility state.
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
;; 4B. PLACE SWITCHES
;; Stacks one SWITCH per item of NG:SwitchList down from 0,0,0. Returns ((KEY . topY) ...).
;; ----------------------------------------------------------------------------
;; Depth from a switch's top to the bottom of its lowest device, in either column
(defun NG:SwitchDepth (key rows / n1 d1 d2 rowH col)
  (setq key (strcase key)
        n1  (length (vl-remove-if-not '(lambda (r) (and (= (nth 5 r) "") (= (strcase (nth 1 r)) key))) rows))
        d1  (if (> n1 0)
              (+ (* (/ (1- n1) 2) *NG:DEV-STEP*) (* (rem (1- n1) 2) 0.5 *NG:DEV-STEP*) *NG:DEV-H*)
              0.0)
        d2  0.0 rowH 0.0 col 0)
  ;; Column 2: this switch's groups two wide; the taller of a pair sets the row
  (foreach g (NG:GroupRooms (vl-remove-if '(lambda (r) (= (nth 5 r) "")) rows))
    (if (= (strcase (nth 1 (car g))) key)
      (progn
        (setq rowH (max rowH (+ (* (1- (length g)) *NG:DEV-STEP*) *NG:DEV-H*)))
        (if (= col 1)
          (setq d2 (+ d2 rowH *NG:GROUP-GAP-Y*) rowH 0.0 col 0)
          (setq col 1)))))
  ;; A half row adds its height; a full last row already added one gap too many
  (max d1 (if (> rowH 0) (+ d2 rowH) (- d2 *NG:GROUP-GAP-Y*))))
(defun NG:PlaceSwitches (sws / y nm obj tops)
  (setq y 0.0)
  (foreach s sws
    (setq nm  (cadr s)
          obj (NG:Insert *NT:SWITCH-NAME* (list (/ *NG:SW-W* 2.0) y 0.0) nil))
    (setq tops (cons (cons (car s) y) tops))
    (if (not (NG:SetVis obj (caddr s)))
      (princ (strcat "\nNETGRID: no visibility state \"" (caddr s) "\" on switch " nm)))
    (NG:SetAtts obj (list (cons "EQUIP_DESIG" (cadddr s))
                          (cons "EQUIP_NAME_8" nm)  (cons "EQUIP_NAME_16" nm)
                          (cons "EQUIP_NAME_24" nm) (cons "EQUIP_NAME_48" nm)))
    ;; Outline height is 6N+12; the next switch starts one gap below it
    (setq y (- y (+ (* 6 (atoi (caddr s))) 12) *NG:SW-GAP*)))
  (reverse tops))

;; ----------------------------------------------------------------------------
;; 4C. PLACE DEVICES (COLUMN 1)
;; NG:PlaceDevice inserts one DEVICE for a sheet row. NG:PlaceColumn1 places the
;; no-room rows in two sub-columns, the second half a step lower. Returns count.
;; ----------------------------------------------------------------------------
(defun NG:PlaceDevice (r pt / obj)
  ;; Layer from Type: NET -> NETWORK, POE -> POE (current layer if missing)
  (setq obj (NG:Insert *NT:DEVICE-NAME* (list (+ (car pt) (/ *NG:DEV-W* 2.0)) (cadr pt) 0.0) (NT:LayerForType (nth 6 r))))
  ;; NET inserts white (P_NETWORK is ByBlock); POE stays ByLayer so its text shows orange
  (if (= (strcase (nth 6 r)) "NET") (vla-put-Color obj 7))
  (NG:SetAtts obj (list (cons "EQUIP_NAME" (nth 3 r)) (cons "EQUIP_DESIG" (nth 4 r))
                        (cons "NET_SWITCH" (nth 1 r)) (cons "NET_PORT" (itoa (nth 2 r)))))
  obj)

(defun NG:PlaceColumn1 (rows tops / x y0 y i n sw nextY)
  ;; Each switch's devices start level with its top, or one step below the last device if lower
  (setq x (+ *NG:SW-W* *NG:COL-GAP*) i 0 n 0 nextY 0.0)
  (foreach r rows
    (if (/= (strcase (nth 1 r)) sw)
      (setq sw (strcase (nth 1 r))
            y0 (min (cond ((cdr (assoc sw tops))) (0.0)) nextY)
            i  0))
    ;; Even rows in sub-column A, odd rows in B; B sits half a step lower
    (setq y (- y0 (* (/ i 2) *NG:DEV-STEP*) (* (rem i 2) 0.5 *NG:DEV-STEP*)))
    (NG:PlaceDevice r (list (+ x (* (rem i 2) *NG:SUB-GAP*)) y 0.0))
    (setq i (1+ i) n (1+ n) nextY (- y *NG:DEV-STEP*)))
  n)

;; ----------------------------------------------------------------------------
;; 4D. PLACE DEVICES (COLUMN 2)
;; Groups room rows by Room (first appearance, sheet order inside) and places them
;; two wide. Each switch's groups start a new row, level with the switch's top.
;; ----------------------------------------------------------------------------
(defun NG:GroupRooms (rows / groups key hit)
  (foreach r rows
    (setq key (strcase (nth 5 r)))
    (if (setq hit (assoc key groups))
      (setq groups (subst (cons key (cons r (cdr hit))) hit groups))
      (setq groups (cons (list key r) groups))))
  (reverse (mapcar '(lambda (g) (reverse (cdr g))) groups)))

(defun NG:PlaceColumn2 (rows n1 tops / x0 y col rowH k n sw top)
  ;; Column 2 starts one gap right of column 1, or right of the switches if column 1 is empty
  (setq x0 (if (> n1 0)
             (+ *NG:SW-W* *NG:COL-GAP* *NG:SUB-GAP* *NG:DEV-W* *NG:COL-GAP*)
             (+ *NG:SW-W* *NG:COL-GAP*))
        y 0.0 col 0 rowH 0.0 n 0)
  (foreach g (NG:GroupRooms rows)
    ;; New switch: finish a half row, then start level with its top unless the last row runs past it
    (if (/= (strcase (nth 1 (car g))) sw)
      (progn
        (if (= col 1) (setq y (- y rowH *NG:GROUP-GAP-Y*) rowH 0.0 col 0))
        (setq sw  (strcase (nth 1 (car g)))
              top (cond ((cdr (assoc sw tops))) (0.0)))
        ;; y + gap is the last row's bottom; start at the switch top, or one switch-gap below that bottom if lower
        (setq y (min top (- (+ y *NG:GROUP-GAP-Y*) *NG:SW-ROW-GAP*)))))
    (setq k 0)
    (foreach r g
      (NG:PlaceDevice r (list (+ x0 (* col (+ *NG:DEV-W* *NG:GROUP-GAP-X*)))
                              (- y (* k *NG:DEV-STEP*)) 0.0))
      (setq k (1+ k) n (1+ n)))
    (setq rowH (max rowH (+ (* (1- k) *NG:DEV-STEP*) *NG:DEV-H*)))
    ;; After the right-hand group, drop to the next row of groups
    (if (= col 1)
      (setq y (- y rowH *NG:GROUP-GAP-Y*) rowH 0.0 col 0)
      (setq col 1)))
  n)

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the sheet, skips bad rows, places switches and both device columns
;; inside one undo mark, then lists the skipped rows.
;; ----------------------------------------------------------------------------
(defun C:NETGRID (/ olderr markStarted rows chk good bad tops nSw n1 n2)
  (cond
    ((not (NG:CheckCommon)))
    ((not (and (tblsearch "BLOCK" *NT:SWITCH-NAME*) (tblsearch "BLOCK" *NT:DEVICE-NAME*)))
     (princ (strcat "\nNETGRID needs the " *NT:SWITCH-NAME* " and "
                    *NT:DEVICE-NAME* " blocks in this drawing.")))
    ((not (setq rows (NT:ReadDeviceList)))
     (princ "\nNo device list read."))
    (T
     (setq chk (NG:CheckRows rows) good (car chk) bad (cdr chk))
     (NT:StartCmd "NETGRID")
     ;; Blank Room -> column 1, filled Room -> column 2
     (setq tops (NG:PlaceSwitches (NG:SwitchList good))
           nSw  (length tops)
           n1   (NG:PlaceColumn1 (vl-remove-if-not '(lambda (r) (= (nth 5 r) "")) good) tops)
           n2   (NG:PlaceColumn2 (vl-remove-if '(lambda (r) (= (nth 5 r) "")) good) n1 tops))
     (NT:EndCmd)
     (princ (strcat "\nPlaced " (itoa nSw) " switch(es), " (itoa n1)
                    " device(s) without a room and " (itoa n2) " room device(s)."))
     (if bad
       (progn
         (princ (strcat "\nSkipped " (itoa (length bad)) " row(s):"))
         (foreach b bad (princ (strcat "\n  Row " (itoa (car b)) ": " (cdr b))))))))
  (princ))