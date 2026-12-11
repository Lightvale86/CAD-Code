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

(defun c:AVGRID (/ inspt cols rows i j k xsp ysp names order vals acc
                      dclResult newent pt ok dcl lns
                      olderr markStarted hubnm hubok hubmiss hc hubs hnames lowy
                      hubx spkok spkmiss sx r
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
      (setq dcl (AP:LoadTempDcl "avgrd" (append lns (list "  }" "  ok_cancel;" "}"))))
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

              ;; Fill each row's Hub dropdown (row 1 can't replace Block 1)
              (setq i 0)
              (repeat rows
                (setq hnames (list "None" "End of row")
                      j      (if (= i 0) 2 1))
                (while (<= j cols)
                  (setq hnames (append hnames (list (strcat "Replace Block " (itoa j))))
                        j      (1+ j)))
                (BG:Fill (strcat "h_" (itoa i)) hnames 0)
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
              (setq acc (strcat acc ")) (done_dialog 1))"))
              (action_tile "accept" acc)
              (action_tile "cancel" "(done_dialog 0)")
              (setq dclResult (start_dialog))
              (AP:FreeTempDcl dcl)
              (if (/= dclResult 1)
                (progn
                  (princ "\nCommand cancelled.")
                  (setq ok nil)))))))))

  ;; ---- Dialog 3: SPEAKERS spots, one 2x2 per pair of rows ----
  ;;      Skipped when SPEAKERS is not defined or no row has a hub
  (if (and ok
           (tblsearch "BLOCK" "SPEAKER")
           (vl-some '(lambda (h) (/= h 0)) hubs))
    (progn
      ;; DCL lines: one boxed 2x2 per pair of rows; key s_N matches the order read in 2G
      (setq lns (list "bg_speakers : dialog {"
                      "  label = \"SPEAKERS for Each Grid\";"
                      "  : column {")
            i   0)
      (while (< i rows)
        (setq lns (append lns (list (strcat "    : boxed_column { label = \""
                                            (if (< (1+ i) rows)
                                              (strcat "Rows " (itoa (1+ i)) "-" (itoa (+ i 2)))
                                              (strcat "Row " (itoa (1+ i))))
                                            "\";")))
              r   0)
        (repeat 2
          (setq lns (append lns (list "      : row {"))
                c   0)
          (repeat 2
            (setq lns (append lns (list (strcat "        : popup_list { key = \"s_"
                                                (itoa (+ (* 2 i) (* 2 r) c))
                                                "\"; edit_width = 20; }")))
                  c   (1+ c)))
          (setq lns (append lns (list "      }"))
                r   (1+ r)))
        (setq lns (append lns (list "    }"))
              i   (+ i 2)))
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
              ;; Every spot starts on Empty; a pair of rows with no hub at all is greyed out
              (setq i 0)
              (while (< i rows)
                (setq r 0)
                (repeat 2
                  (setq c 0)
                  (repeat 2
                    (setq k (+ (* 2 i) (* 2 r) c))
                    (BG:Fill (strcat "s_" (itoa k)) (cons "Empty" spknames) 0)
                    (if (and (= (nth i hubs) 0)
                             (or (>= (1+ i) rows) (= (nth (1+ i) hubs) 0)))
                      (mode_tile (strcat "s_" (itoa k)) 1))
                    (setq c (1+ c)))
                  (setq r (1+ r)))
                (setq i (+ i 2)))

              ;; Accept action reads every spot in order
              (setq acc "(progn (setq spk (list ")
              (setq k 0)
              (repeat (* 2 (+ rows (rem rows 2)))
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
  
   ;; ---- 2. Place the blocks, set IN/OUT, and add hubs ----
  (if ok
    (progn
      (setq hubnm   (car *AP:HUB-NAMES*)   ; hub model; the DCL choice will set this later
            hubok   (tblsearch "BLOCK" hubnm)
            hubmiss nil
            hubx    nil
            spkmiss nil
            i 0
            k 0)
      (AP:StartCmd "AVGRID")

      (repeat rows
        ;; 2A. Hub column for this row: -1 = none, cols = right of the last block
        (setq hc (nth i hubs)
              hc (cond ((= hc 0) -1)
                       ((= hc 1) cols)
                       ((= i 0) (1- hc))      ; row 1 list starts at Replace Block 2
                       (T (- hc 2))))         ; other rows start at Replace Block 1
        (setq j 0)
        (repeat cols
          ;; 2B. ROOMS only before the hub column (later spots stay blank)
          (if (or (= hc -1) (< j hc))
            (progn
              (setq pt (list (+ (car inspt) (* j xsp))
                             (- (cadr inspt) (* i ysp))
                             (caddr inspt))
                    newent (BG:InsertBlk "ROOMS" pt))
              (if newent
                (BG:SetDynProp newent "IN/OUT" (nth k vals)))))
          (setq k (1+ k)
                j (1+ j)))

        ;; 2C. Hub block (hubnm) at its column, shifted 21" right so the gap
        ;;     to the last ROOMS block is 1'-0" (hub is wider).
        ;;     Each row's hub X is saved in hubx for the speakers (nil = no hub)
        (if (/= hc -1)
          (progn
            (setq hubx (append hubx (list (+ (car inspt) (* hc xsp) 21.0))))
            (if hubok
              (BG:InsertBlk hubnm
                            (list (last hubx)
                                  (- (cadr inspt) (* i ysp))
                                  (caddr inspt)))
              (setq hubmiss T)))
          (setq hubx (append hubx (list nil))))
        (setq i (1+ i)))

      ;; 2D. SPEAKERS: one 2x2 grid per pair of rows (an odd last row gets its own)
      (setq spkok (tblsearch "BLOCK" "SPEAKER")
            i     0)
      (while (< i rows)
        ;; 2E. Grid X follows the farthest-right hub in the pair
        (setq sx nil)
        (foreach hx (list (nth i hubx) (nth (1+ i) hubx))
          (if (and hx (or (null sx) (> hx sx)))
            (setq sx hx)))
        (if sx
          (if spkok
            (progn
              ;; 2F. Top row level with the pair's first row, bottom row 2'-1" lower.
              ;;     Speakers at 9'-0" and 17'-0" right of the farthest-right hub (centers):
              ;;     4'-0" hub-to-speaker gap fits 6 stub lanes, 4'-0" between columns
              (setq r 0)
              (repeat 2
                (setq c 0)
                (foreach dx '(108.0 204.0)
                  ;; 2G. Spot choice from Dialog 3: 0 = Empty (skip), 1-4 = SPEAKER COMBOS state
                  (setq sv (nth (+ (* 2 i) (* 2 r) c) spk))
                  (if (and sv (> sv 0))
                    (progn
                      (setq newent (BG:InsertBlk "SPEAKER"
                                                 (list (+ sx dx)
                                                       (- (cadr inspt) (* (+ i r) ysp))
                                                       (caddr inspt))))
                      (if newent
                        (BG:SetDynProp newent "SPEAKER COMBOS" (nth (1- sv) spknames)))))
                  (setq c (1+ c)))
                (setq r (1+ r))))
            (setq spkmiss T)))
        (setq i (+ i 2)))
      (AP:EndCmd)
      (if hubmiss
        (princ (strcat "\n" hubnm " is not defined in this drawing. Hubs were skipped.")))
      (if spkmiss
        (princ "\nSPEAKER is not defined in this drawing. Speakers were skipped."))
      (princ (strcat "\nBlock grid created: " (itoa cols) " column(s) x "
                     (itoa rows) " row(s)."))))

  (princ)
)