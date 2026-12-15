;;; AVGRID - grid of ROOMS blocks with a per-block IN/OUT choice
;;; Row numbers used by the block property table: 0=ORIGIN 1=HDMI IN 2=OPTICAL IN 3=CAT6 IN
;;; Needs AVCommon.lsp loaded (hub names and AP: block helpers).

;; Loads AVCommon.lsp from the support path if needed. T when ready, else nil
(defun BG:CheckCommon (/ path)
  (if (and (not *AP:COMMON-LOADED*)
           (setq path (findfile "AVCommon.lsp")))
    (load path nil))
  (if *AP:COMMON-LOADED*
    T
    (progn
      (princ "\nAVGRID needs AVCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; Set a dynamic block property by name, keeping the property's own value type
(defun BG:SetDynProp (ent propName value)
  (foreach prop (vlax-invoke (vlax-ename->vla-object ent) 'GetDynamicBlockProperties)
    (if (= (strcase (vla-get-propertyname prop)) (strcase propName))
      (vla-put-value prop (vlax-make-variant value (vlax-variant-type (vla-get-value prop))))))
)

;; Fill a popup_list tile and select an item
(defun BG:Fill (key names sel)
  (start_list key)
  (foreach n names (add_list n))
  (end_list)
  (set_tile key (itoa sel))
)

;; Lowest bottom edge (Y) of any ROOMS, hub (*AP:HUB-NAMES*) or SPEAKER in the current space (nil if none)
(defun BG:LowestY (/ ss n e y low res minPt maxPt)
  (setq ss (ssget "_X" (list '(0 . "INSERT")
                             (cons 2 (apply 'strcat
                                            (cons "ROOMS,SPEAKER,`*U*"
                                                  (mapcar '(lambda (h) (strcat "," h)) *AP:HUB-NAMES*))))
                             (cons 410 (getvar "CTAB"))))
        n  0)
  (if ss
    (repeat (sslength ss)
      (setq e (ssname ss n)
            n (1+ n))
      (if (AP:IsBlockNamed e (append '("ROOMS" "SPEAKER") *AP:HUB-NAMES*))
        (progn
          ;; Bounding box bottom, so the next grid clears a tall hub (nil if it fails)
          (setq res (vl-catch-all-apply 'vla-GetBoundingBox
                                        (list (vlax-ename->vla-object e) 'minPt 'maxPt))
                y   (if (not (vl-catch-all-error-p res))
                      (cadr (vlax-safearray->list minPt))))
          (if (and y (or (null low) (< y low)))
            (setq low y))))))
  low
)

;; Insert a block by name in the current space on the current layer (nil if not defined)
(defun BG:InsertBlk (name pt / doc spc obj)
  (if (tblsearch "BLOCK" name)
    (progn
      (setq doc (vla-get-activedocument (vlax-get-acad-object))
            spc (if (= (getvar "CVPORT") 1)
                  (vla-get-paperspace doc)
                  (vla-get-modelspace doc))
            obj (vla-insertblock spc (vlax-3d-point pt) name 1.0 1.0 1.0 0.0))
      (vlax-vla-object->ename obj)))
)
;; Hub groups from the Hub dropdowns: list of (first-row row-count hub-column), rows 0-based.
;; Row 1 list: End of row, Replace Block 2...; other rows: Same hub as above, End of row, Replace Block 1...
(defun BG:Groups (hubs cols / i hc grps)
  (setq i 0)
  (foreach h hubs
    (setq hc (cond ((= i 0) (if (= h 0) cols h))
                   ((= h 0) nil)              ; same hub as above
                   ((= h 1) cols)             ; end of row
                   (T (- h 2))))              ; replace block (h - 1)
    (if hc
      (setq grps (cons (list i 1 hc) grps))
      ;; Join the group above: one more row
      (setq grps (cons (list (caar grps) (1+ (cadar grps)) (caddar grps)) (cdr grps))))
    (setq i (1+ i)))
  (reverse grps)
)

(defun c:AVGRID (/ inspt cols rows i j k xsp ysp names order vals acc
                      dclResult newent ok dcl lns
                      hubnm hubok hubmiss hc hubs hnames lowy
                      spkok spkmiss sx r g gy grp groups
                      spk spknames sv c)
  ;; Fixed settings (INSUNITS 1 = inches): 3'-6" across, 2'-1" down
  (setq xsp 42.0
        ysp 25.0
        names '("ORIGIN" "HDMI IN" "OPTICAL IN" "CAT6 IN")
        spknames '("SPEAKER IN" "SUB IN" "LEFT/RIGHT IN" "LEFT/RIGHT/SUB IN")
        ok T)

  ;; ---- AVCommon and units checks ----
  (if (not (BG:CheckCommon))
    (setq ok nil))
  (if (and ok (/= (getvar "INSUNITS") 1))
    (progn
      (princ "\nINSUNITS must be set to 1 (inches) to use this command.")
      (setq ok nil)))

   ;; ---- 1. Check for ROOMS and find the start point ----
  (if ok
    (if (not (tblsearch "BLOCK" "ROOMS"))
      (progn
        (princ "\nROOMS is not defined in this drawing.")
        (setq ok nil))
      (progn
        ;; Start at 0,0, or ysp below the lowest edge of any existing grid block
        (setq lowy (BG:LowestY))
        (setq inspt (if lowy
                      (list 0.0 (- lowy ysp) 0.0)
                      (list 0.0 0.0 0.0))))))

  ;; ---- Dialog 1: grid size and starting order ----
  (if ok
    (progn
      ;; DCL lines: grid size boxes, then one Starting Order dropdown per block type
      (setq lns (list "bg_main : dialog {"
                      "  label = \"Block Grid Array Settings\";"
                      "  : boxed_column {"
                      "    label = \"Grid Size\";"
                      "    : edit_box {"
                      "      label = \"Number of Columns:\";"
                      "      key = \"cols\";"
                      "      edit_width = 8;"
                      "    }"
                      "    : edit_box {"
                      "      label = \"Number of Rows:\";"
                      "      key = \"rows\";"
                      "      edit_width = 8;"
                      "    }"
                      "  }"
                      "  : boxed_column {"
                      "    label = \"Starting Order (each row, left to right)\";")
            k   0)
      (repeat 4
        (setq lns (append lns (list (strcat "    : popup_list { label = \"Block " (itoa (1+ k))
                                            ":\"; key = \"o" (itoa k) "\"; edit_width = 16; }")))
              k   (1+ k)))
      (setq dcl (AP:LoadTempDcl "avgrd" (append lns (list "  }" "  ok_cancel;" "}"))))
      (if (null dcl)
        (setq ok nil)
        (progn
          (if (not (new_dialog "bg_main" (car dcl)))
            (progn
              (AP:FreeTempDcl dcl)
              (princ "\nError loading DCL dialog.")
              (setq ok nil))
            (progn
              (set_tile "cols" "4")
              (set_tile "rows" "1")
              (setq k 0)
              (repeat 4
                (BG:Fill (strcat "o" (itoa k)) names k)
                (setq k (1+ k)))
              (action_tile "accept"
                (strcat
                  "(progn "
                  "(setq cols (atoi (get_tile \"cols\"))) "
                  "(setq rows (atoi (get_tile \"rows\"))) "
                  "(setq order (list (atoi (get_tile \"o0\")) "
                  "(atoi (get_tile \"o1\")) "
                  "(atoi (get_tile \"o2\")) "
                  "(atoi (get_tile \"o3\")))) "
                  "(done_dialog 1))"))
              (action_tile "cancel" "(done_dialog 0)")
              (setq dclResult (start_dialog))
              (AP:FreeTempDcl dcl)
              (cond
                ((/= dclResult 1)
                 (princ "\nCommand cancelled.")
                 (setq ok nil))
                ((or (null cols) (null rows) (< cols 1) (< rows 1))
                 (princ "\nInvalid number of columns or rows.")
                 (setq ok nil)))))))))

  ;; ---- Dialog 2: one dropdown per block ----
  (if ok
    (progn
      ;; DCL lines: one IN/OUT dropdown per block, then a Hub dropdown, per grid row
      (setq lns (list "bg_blocks : dialog {"
                      "  label = \"IN/OUT for Each Block\";"
                      "  : column {")
            i   0)
      (repeat rows
        (setq lns (append lns (list "    : row {"
                                    (strcat "      : text { label = \"Row " (itoa (1+ i)) "\"; width = 7; }")))
              j   0)
        (repeat cols
          (setq lns (append lns (list (strcat "      : popup_list { key = \"b_" (itoa i) "_" (itoa j)
                                              "\"; edit_width = 14; }")))
                j   (1+ j)))
        (setq lns (append lns (list (strcat "      : popup_list { label = \"Hub:\"; key = \"h_" (itoa i)
                                            "\"; edit_width = 16; }")
                                    "    }"))
              i   (1+ i)))
      (setq dcl (AP:LoadTempDcl "avgrd" (append lns (list "  }" "  ok_cancel_err;" "}"))))
      (if (null dcl)
        (setq ok nil)
        (progn
          (if (not (new_dialog "bg_blocks" (car dcl)))
            (progn
              (AP:FreeTempDcl dcl)
              (princ "\nError loading DCL dialog.")
              (setq ok nil))
            (progn
              ;; Pre-fill each dropdown from the starting order (wraps after 4 rows)
              (setq i 0)
              (repeat rows
                (setq j 0)
                (repeat cols
                  (BG:Fill (strcat "b_" (itoa i) "_" (itoa j))
                           names
                           (nth (rem j 4) order))
                  (setq j (1+ j)))
                (setq i (1+ i)))

              ;; Fill each row's Hub dropdown. Row 1 always starts a hub (can't replace Block 1);
              ;; other rows join the hub above or start one. Rows 5, 9, ... default to a new hub
              (setq i 0)
              (repeat rows
                (setq hnames (if (= i 0) (list "End of row") (list "Same hub as above" "End of row"))
                      j      (if (= i 0) 2 1))
                (while (<= j cols)
                  (setq hnames (append hnames (list (strcat "Replace Block " (itoa j))))
                        j      (1+ j)))
                (BG:Fill (strcat "h_" (itoa i)) hnames (if (and (> i 0) (= (rem i 4) 0)) 1 0))
                (setq i (1+ i)))
              
              ;; Accept action reads every dropdown, row by row
              (setq acc "(progn (setq vals (list ")
              (setq i 0)
              (repeat rows
                (setq j 0)
                (repeat cols
                  (setq acc (strcat acc "(atoi (get_tile \"b_" (itoa i) "_" (itoa j) "\")) "))
                  (setq j (1+ j)))
                (setq i (1+ i)))
              ;; Accept action also reads each row's Hub dropdown
              (setq acc (strcat acc ")) (setq hubs (list ")
                    i   0)
              (repeat rows
                (setq acc (strcat acc "(atoi (get_tile \"h_" (itoa i) "\")) ")
                      i   (1+ i)))
              ;; OK only when no hub has more than 4 rows
              (setq acc (strcat acc ")) (if (vl-some '(lambda (g) (> (cadr g) 4)) (BG:Groups hubs "
                                    (itoa cols) "))"
                                    " (set_tile \"error\" \"A hub can have at most 4 rows. Start a new hub on the 5th row.\")"
                                    " (done_dialog 1)))"))
              (action_tile "accept" acc)
              (action_tile "cancel" "(done_dialog 0)")
              (setq dclResult (start_dialog))
              (AP:FreeTempDcl dcl)
              (if (/= dclResult 1)
                (progn
                  (princ "\nCommand cancelled.")
                  (setq ok nil))
                (setq groups (BG:Groups hubs cols)))))))))

    ;; ---- Dialog 3: SPEAKER spots, one 2x2 per hub group ----
  ;;      Skipped when SPEAKER is not defined
  (if (and ok groups (tblsearch "BLOCK" "SPEAKER"))
    (progn
      ;; DCL lines: one boxed 2x2 per group; key s_N matches the order read in 2E
      (setq lns (list "bg_speakers : dialog {"
                      "  label = \"SPEAKER for Each Hub\";"
                      "  : column {")
            g   0)
      (foreach grp groups
        (setq lns (append lns (list (strcat "    : boxed_column { label = \""
                                            (if (> (cadr grp) 1)
                                              (strcat "Rows " (itoa (1+ (car grp)))
                                                      "-" (itoa (+ (car grp) (cadr grp))))
                                              (strcat "Row " (itoa (1+ (car grp)))))
                                            "\";")))
              r   0)
        (repeat 2
          (setq lns (append lns (list "      : row {"))
                c   0)
          (repeat 2
            (setq lns (append lns (list (strcat "        : popup_list { key = \"s_"
                                                (itoa (+ (* 4 g) (* 2 r) c))
                                                "\"; edit_width = 20; }")))
                  c   (1+ c)))
          (setq lns (append lns (list "      }"))
                r   (1+ r)))
        (setq lns (append lns (list "    }"))
              g   (1+ g)))
      (setq dcl (AP:LoadTempDcl "avgrd" (append lns (list "  }" "  ok_cancel;" "}"))))
      (if (null dcl)
        (setq ok nil)
        (progn
          (if (not (new_dialog "bg_speakers" (car dcl)))
            (progn
              (AP:FreeTempDcl dcl)
              (princ "\nError loading DCL dialog.")
              (setq ok nil))
            (progn
              ;; Every spot starts on Empty
              (setq k 0)
              (repeat (* 4 (length groups))
                (BG:Fill (strcat "s_" (itoa k)) (cons "Empty" spknames) 0)
                (setq k (1+ k)))

              ;; Accept action reads every spot in order
              (setq acc "(progn (setq spk (list ")
              (setq k 0)
              (repeat (* 4 (length groups))
                (setq acc (strcat acc "(atoi (get_tile \"s_" (itoa k) "\")) ")
                      k   (1+ k)))
              (setq acc (strcat acc ")) (done_dialog 1))"))
              (action_tile "accept" acc)
              (action_tile "cancel" "(done_dialog 0)")
              (setq dclResult (start_dialog))
              (AP:FreeTempDcl dcl)
              (if (/= dclResult 1)
                (progn
                  (princ "\nCommand cancelled.")
                  (setq ok nil)))))))))
  
   ;; ---- 2. Place each hub group: ROOMS rows, hub, then a 2x2 of SPEAKER spots ----
  (if ok
    (progn
      (setq hubnm   (car *AP:HUB-NAMES*)   ; hub model; the DCL choice will set this later
            hubok   (tblsearch "BLOCK" hubnm)
            spkok   (tblsearch "BLOCK" "SPEAKER")
            hubmiss nil
            spkmiss nil
            g       0)
      (AP:StartCmd "AVGRID")

      (foreach grp groups
        ;; 2A. Group top: 4 rows plus 2'-0" (10'-4") below the last group's top, leaving 3'-4" under that 7'-0" hub
        (setq hc (caddr grp)
              gy (- (cadr inspt) (* g (+ (* 4 ysp) 24.0)))
              r  0)
        ;; 2B. ROOMS rows of this group, only before the hub column (later spots stay blank)
        (repeat (cadr grp)
          (setq i (+ (car grp) r)
                j 0)
          (repeat cols
            (if (< j hc)
              (progn
                (setq newent (BG:InsertBlk "ROOMS"
                                           (list (+ (car inspt) (* j xsp))
                                                 (- gy (* r ysp))
                                                 (caddr inspt))))
                (if newent
                  (BG:SetDynProp newent "IN/OUT" (nth (+ (* i cols) j) vals)))))
            (setq j (1+ j)))
          (setq r (1+ r)))

        ;; 2C. Hub (hubnm) level with the group's first row, shifted 21" right so the gap to the last ROOMS block is 1'-0" (hub is wider)
        (setq sx (+ (car inspt) (* hc xsp) 21.0))
        (if hubok
          (BG:InsertBlk hubnm (list sx gy (caddr inspt)))
          (setq hubmiss T))

        ;; 2D. SPEAKER 2x2 (max 4 per hub), top row level with the group's first row. Speakers at 9'-0" and 17'-0" right of the hub (centers):
        ;;     4'-0" hub-to-speaker gap fits 6 stub lanes, 4'-0" between columns
        (if spkok
          (progn
            (setq r 0)
            (repeat 2
              (setq c 0)
              (foreach dx '(108.0 204.0)
                ;; 2E. Spot choice from Dialog 3: 0 = Empty (skip), 1-4 = SPEAKER COMBOS state
                (setq sv (nth (+ (* 4 g) (* 2 r) c) spk))
                (if (and sv (> sv 0))
                  (progn
                    (setq newent (BG:InsertBlk "SPEAKER"
                                               (list (+ sx dx) (- gy (* r ysp)) (caddr inspt))))
                    (if newent
                      (BG:SetDynProp newent "SPEAKER COMBOS" (nth (1- sv) spknames)))))
                (setq c (1+ c)))
              (setq r (1+ r))))
          (setq spkmiss T))
        (setq g (1+ g)))
      (AP:EndCmd)
      (if hubmiss
        (princ (strcat "\n" hubnm " is not defined in this drawing. Hubs were skipped.")))
      (if spkmiss
        (princ "\nSPEAKER is not defined in this drawing. Speakers were skipped."))
      (princ (strcat "\nBlock grid created: " (itoa cols) " column(s) x "
                     (itoa rows) " row(s)."))))

  (princ)
)