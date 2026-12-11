;;; AVGRID - grid of ROOM CONNECTIONS-style blocks with a per-block IN/OUT choice
;;; Row numbers used by the block property table: 0=ORIGIN 1=HDMI IN 2=OPTICAL IN 3=CAT6 IN
;;; Needs AVCommon.lsp loaded (hub names and AP: block helpers).

;; T when the AVCommon helpers AVGRID uses are loaded
(defun BG:CommonLoaded ()
  (and AP:IsBlockNamed *AP:HUB-NAMES*))

;; Loads AVCommon.lsp from the support path if needed. T when ready, else nil
(defun BG:CheckCommon (/ path)
  (if (and (not (BG:CommonLoaded))
           (setq path (findfile "AVCommon.lsp")))
    (load path nil))
  (if (BG:CommonLoaded)
    T
    (progn
      (princ "\nAVGRID needs AVCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; Set the IN/OUT block property table parameter of a block reference by row number
(defun BG:SetState (ent idx / obj)
  (setq obj (vlax-ename->vla-object ent))
  (foreach prop (vlax-safearray->list
                  (vlax-variant-value (vla-getdynamicblockproperties obj)))
    (if (= (strcase (vla-get-propertyname prop)) "IN/OUT")
      (vla-put-value prop (vlax-make-variant idx vlax-vbinteger))))
)

;; Fill a popup_list tile and select an item
(defun BG:Fill (key names sel)
  (start_list key)
  (foreach n names (add_list n))
  (end_list)
  (set_tile key (itoa sel))
)

;; Lowest Y of any ROOM CONNECTIONS, hub (*AP:HUB-NAMES*) or SPEAKERS in the current space (nil if none)
(defun BG:LowestY (/ ss n e y low)
  (setq ss (ssget "_X" (list '(0 . "INSERT")
                             (cons 2 (apply 'strcat
                                            (cons "ROOM CONNECTIONS,SPEAKERS,`*U*"
                                                  (mapcar '(lambda (h) (strcat "," h)) *AP:HUB-NAMES*))))
                             (cons 410 (getvar "CTAB"))))
        n  0)
  (if ss
    (repeat (sslength ss)
      (setq e (ssname ss n)
            n (1+ n))
      (if (AP:IsBlockNamed e (append '("ROOM CONNECTIONS" "SPEAKERS") *AP:HUB-NAMES*))
        (progn
          (setq y (cadr (vlax-get (vlax-ename->vla-object e) 'InsertionPoint)))
          (if (or (null low) (< y low))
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

;; Set the SPEAKER COMBOS visibility state of a block reference by state name
(defun BG:SetVis (ent state / obj)
  (setq obj (vlax-ename->vla-object ent))
  (foreach prop (vlax-safearray->list
                  (vlax-variant-value (vla-getdynamicblockproperties obj)))
    (if (= (strcase (vla-get-propertyname prop)) "SPEAKER COMBOS")
      (vla-put-value prop (vlax-make-variant state vlax-vbstring))))
)

(defun c:AVGRID (/ inspt cols rows i j k xsp ysp names order vals acc
                      dclFile fileId dclId dclResult newent pt ok
                      doc hubnm hubok hubmiss hc hubs hnames lowy
                      hubx spkok spkmiss sx r
                      spk spknames sv c)

  (vl-load-com)

  ;; Fixed settings (INSUNITS 1 = inches): 8'-0" across, 4'-6" down
  (setq xsp 96.0
        ysp 54.0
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

   ;; ---- 1. Check for ROOM CONNECTIONS and find the start point ----
  (if ok
    (if (not (tblsearch "BLOCK" "ROOM CONNECTIONS"))
      (progn
        (princ "\nROOM CONNECTIONS is not defined in this drawing.")
        (setq ok nil))
      (progn
        ;; Start at 0,0, or one row below the lowest existing grid block
        (setq lowy (BG:LowestY))
        (setq inspt (if lowy
                      (list 0.0 (- lowy ysp) 0.0)
                      (list 0.0 0.0 0.0))))))

  ;; ---- Dialog 1: grid size and starting order ----
  (if ok
    (progn
      (setq dclFile (strcat (getenv "TEMP") "\\avgrid_main.dcl")
            fileId  (open dclFile "w"))
      (if (null fileId)
        (progn
          (princ "\nCould not create temporary DCL file.")
          (setq ok nil))
        (progn
          (write-line "bg_main : dialog {" fileId)
          (write-line "  label = \"Block Grid Array Settings\";" fileId)
          (write-line "  : boxed_column {" fileId)
          (write-line "    label = \"Grid Size\";" fileId)
          (write-line "    : edit_box {" fileId)
          (write-line "      label = \"Number of Columns:\";" fileId)
          (write-line "      key = \"cols\";" fileId)
          (write-line "      edit_width = 8;" fileId)
          (write-line "    }" fileId)
          (write-line "    : edit_box {" fileId)
          (write-line "      label = \"Number of Rows:\";" fileId)
          (write-line "      key = \"rows\";" fileId)
          (write-line "      edit_width = 8;" fileId)
          (write-line "    }" fileId)
          (write-line "  }" fileId)
          (write-line "  : boxed_column {" fileId)
          (write-line "    label = \"Starting Order (each row, left to right)\";" fileId)
          (setq k 0)
          (repeat 4
            (write-line
              (strcat "    : popup_list { label = \"Block " (itoa (1+ k))
                      ":\"; key = \"o" (itoa k) "\"; edit_width = 16; }")
              fileId)
            (setq k (1+ k)))
          (write-line "  }" fileId)
          (write-line "  ok_cancel;" fileId)
          (write-line "}" fileId)
          (close fileId)

          (setq dclId (load_dialog dclFile))
          (if (not (new_dialog "bg_main" dclId))
            (progn
              (unload_dialog dclId)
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
              (unload_dialog dclId)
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
      (setq dclFile (strcat (getenv "TEMP") "\\avgrid_blocks.dcl")
            fileId  (open dclFile "w"))
      (if (null fileId)
        (progn
          (princ "\nCould not create temporary DCL file.")
          (setq ok nil))
        (progn
          (write-line "bg_blocks : dialog {" fileId)
          (write-line "  label = \"IN/OUT for Each Block\";" fileId)
          (write-line "  : column {" fileId)
          (setq i 0)
          (repeat rows
            (write-line "    : row {" fileId)
            (write-line
              (strcat "      : text { label = \"Row " (itoa (1+ i)) "\"; width = 7; }")
              fileId)
            (setq j 0)
            (repeat cols
              (write-line
                (strcat "      : popup_list { key = \"b_" (itoa i) "_" (itoa j)
                        "\"; edit_width = 14; }")
                fileId)
              (setq j (1+ j)))
                        ;; Hub dropdown at the end of each row
            (write-line
              (strcat "      : popup_list { label = \"Hub:\"; key = \"h_" (itoa i)
                      "\"; edit_width = 16; }")
              fileId)
            (write-line "    }" fileId)
            (setq i (1+ i)))
          (write-line "  }" fileId)
          (write-line "  ok_cancel;" fileId)
          (write-line "}" fileId)
          (close fileId)

          (setq dclId (load_dialog dclFile))
          (if (not (new_dialog "bg_blocks" dclId))
            (progn
              (unload_dialog dclId)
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
              (unload_dialog dclId)
              (if (/= dclResult 1)
                (progn
                  (princ "\nCommand cancelled.")
                  (setq ok nil)))))))))

  ;; ---- Dialog 3: SPEAKERS spots, one 2x2 per pair of rows ----
  ;;      Skipped when SPEAKERS is not defined or no row has a hub
  (if (and ok
           (tblsearch "BLOCK" "SPEAKERS")
           (vl-some '(lambda (h) (/= h 0)) hubs))
    (progn
      (setq dclFile (strcat (getenv "TEMP") "\\avgrid_speakers.dcl")
            fileId  (open dclFile "w"))
      (if (null fileId)
        (progn
          (princ "\nCould not create temporary DCL file.")
          (setq ok nil))
        (progn
          (write-line "bg_speakers : dialog {" fileId)
          (write-line "  label = \"SPEAKERS for Each Grid\";" fileId)
          (write-line "  : column {" fileId)
          ;; One boxed 2x2 per pair of rows; key s_N matches the order read in 2G
          (setq i 0)
          (while (< i rows)
            (write-line
              (strcat "    : boxed_column { label = \""
                      (if (< (1+ i) rows)
                        (strcat "Rows " (itoa (1+ i)) "-" (itoa (+ i 2)))
                        (strcat "Row " (itoa (1+ i))))
                      "\";")
              fileId)
            (setq r 0)
            (repeat 2
              (write-line "      : row {" fileId)
              (setq c 0)
              (repeat 2
                (write-line
                  (strcat "        : popup_list { key = \"s_"
                          (itoa (+ (* 2 i) (* 2 r) c))
                          "\"; edit_width = 20; }")
                  fileId)
                (setq c (1+ c)))
              (write-line "      }" fileId)
              (setq r (1+ r)))
            (write-line "    }" fileId)
            (setq i (+ i 2)))
          (write-line "  }" fileId)
          (write-line "  ok_cancel;" fileId)
          (write-line "}" fileId)
          (close fileId)

          (setq dclId (load_dialog dclFile))
          (if (not (new_dialog "bg_speakers" dclId))
            (progn
              (unload_dialog dclId)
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
              (unload_dialog dclId)
              (if (/= dclResult 1)
                (progn
                  (princ "\nCommand cancelled.")
                  (setq ok nil)))))))))
  
   ;; ---- 2. Place the blocks, set IN/OUT, and add hubs ----
  (if ok
    (progn
      (setq doc     (vla-get-activedocument (vlax-get-acad-object))
            hubnm   (car *AP:HUB-NAMES*)   ; hub model; the DCL choice will set this later
            hubok   (tblsearch "BLOCK" hubnm)
            hubmiss nil
            hubx    nil
            spkmiss nil
            i 0
            k 0)
  (vla-startundomark doc)

      (repeat rows
        ;; 2A. Hub column for this row: -1 = none, cols = right of the last block
        (setq hc (nth i hubs)
              hc (cond ((= hc 0) -1)
                       ((= hc 1) cols)
                       ((= i 0) (1- hc))      ; row 1 list starts at Replace Block 2
                       (T (- hc 2))))         ; other rows start at Replace Block 1
        (setq j 0)
        (repeat cols
          ;; 2B. ROOM CONNECTIONS only before the hub column (later spots stay blank)
          (if (or (= hc -1) (< j hc))
            (progn
              (setq pt (list (+ (car inspt) (* j xsp))
                             (- (cadr inspt) (* i ysp))
                             (caddr inspt))
                    newent (BG:InsertBlk "ROOM CONNECTIONS" pt))
              (if newent
                (BG:SetState newent (nth k vals)))))
          (setq k (1+ k)
                j (1+ j)))

        ;; 2C. Hub block (hubnm) at its column, shifted 12" right so the gap
        ;;     to the last ROOM CONNECTIONS block is 4'-0" (hub is wider).
        ;;     Each row's hub X is saved in hubx for the speakers (nil = no hub)
        (if (/= hc -1)
          (progn
            (setq hubx (append hubx (list (+ (car inspt) (* hc xsp) 12.0))))
            (if hubok
              (BG:InsertBlk hubnm
                            (list (last hubx)
                                  (- (cadr inspt) (* i ysp))
                                  (caddr inspt)))
              (setq hubmiss T)))
          (setq hubx (append hubx (list nil))))
        (setq i (1+ i)))

      ;; 2D. SPEAKERS: one 2x2 grid per pair of rows (an odd last row gets its own)
      (setq spkok (tblsearch "BLOCK" "SPEAKERS")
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
              ;; 2F. Top row level with the pair's first row, bottom row 4'-6" lower.
              ;;     Speakers at 10'-0" and 20'-0" right of the farthest-right hub in the pair
              ;;     (4'-0" gap between columns so routed lines have room to drop between them)
              (setq r 0)
              (repeat 2
                (setq c 0)
                (foreach dx '(120.0 240.0)
                  ;; 2G. Spot choice from Dialog 3: 0 = Empty (skip), 1-4 = SPEAKER COMBOS state
                  (setq sv (nth (+ (* 2 i) (* 2 r) c) spk))
                  (if (and sv (> sv 0))
                    (progn
                      (setq newent (BG:InsertBlk "SPEAKERS"
                                                 (list (+ sx dx)
                                                       (- (cadr inspt) (* (+ i r) ysp))
                                                       (caddr inspt))))
                      (if newent
                        (BG:SetVis newent (nth (1- sv) spknames)))))
                  (setq c (1+ c)))
                (setq r (1+ r))))
            (setq spkmiss T)))
        (setq i (+ i 2)))
      (vla-endundomark doc)
      (if hubmiss
        (princ (strcat "\n" hubnm " is not defined in this drawing. Hubs were skipped.")))
      (if spkmiss
        (princ "\nSPEAKERS is not defined in this drawing. Speakers were skipped."))
      (princ (strcat "\nBlock grid created: " (itoa cols) " column(s) x "
                     (itoa rows) " row(s)."))))

  (princ)
)