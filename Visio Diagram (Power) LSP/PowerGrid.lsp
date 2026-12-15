;;; ============================================================================
;;; PowerGrid.lsp
;;; Command: PWRGRID
;;; Reads the Power sheet, stacks SOURCE and DIST blocks from 0,0,0 and places a
;;; POWER DEVICE block for each device row. Needs PowerCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches. Placeholders until the blocks are drawn.
;; ----------------------------------------------------------------------------
(setq *PG:DIST-W* 42.0)     ; POWER DIST block width
(setq *PG:DIST-GAP* 48.0)   ; Gap between stacked SOURCE / DIST blocks
(setq *PG:DEV-W* 30.0)      ; POWER DEVICE block width
(setq *PG:DEV-H* 19.0)      ; POWER DEVICE block height
(setq *PG:COL-GAP* 120.0)   ; Clear gap: DIST stack to the device columns
(setq *PG:DEV-STEP* 36.0)   ; Y step inside one sub-column; 2nd sub-column sits half a step lower
(setq *PG:SUB-GAP* 48.0)    ; X distance between the two device sub-columns
(setq *PG:ROW-GAP* 24.0)    ; Min clear gap from a DIST's lowest device to the next DIST

;; ----------------------------------------------------------------------------
;; 2. POWERCOMMON CHECK
;; Loads PowerCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun PG:CheckCommon (/ path)
  (if (and (not *PW:COMMON-LOADED*)
           (setq path (findfile "PowerCommon.lsp")))
    (load path nil))
  (if *PW:COMMON-LOADED*
    T
    (progn
      (princ "\nPWRGRID needs PowerCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. SHEET CHECKS
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. ROW CHECKS
;; Splits sheet rows into (good . bad). Bad items are (rowNum . reason).
;; Row: (rowNum name model type outlets fedFrom outlet), see PW:ReadPowerList.
;; ----------------------------------------------------------------------------
;; Row whose Name matches name (any case), or nil.
(defun PG:RowNamed (name rows)
  (car (vl-remove-if-not '(lambda (r) (= (strcase (nth 1 r)) (strcase name))) rows)))

;; T when following Fed From up from r comes back to r or never ends.
(defun PG:Loops (r rows / cur n)
  (setq cur r n 0)
  (while (and cur (/= (nth 5 cur) "") (<= n (length rows)))
    (setq cur (PG:RowNamed (nth 5 cur) rows) n (1+ n)))
  (> n (length rows)))

(defun PG:CheckRows (rows / good bad names used key up why)
  (foreach r rows
    (setq up  (if (/= (nth 5 r) "") (PG:RowNamed (nth 5 r) rows))
          key (if (nth 6 r) (strcat (strcase (nth 5 r)) "|" (itoa (nth 6 r))))
          why (cond
                ((member (strcase (nth 1 r)) names) (strcat "duplicate Name " (nth 1 r)))
                ((not (member (nth 3 r) *PW:TYPES*))
                 (strcat "Type \"" (nth 3 r) "\" is not SOURCE, DIST or DEVICE"))
                ((and (/= (nth 3 r) "DEVICE") (not (nth 4 r))) "Outlets is blank or not a number")
                ((and (nth 4 r) (not (PW:StateFor (nth 4 r))))
                 (strcat "Outlets " (itoa (nth 4 r)) " is more than any block state"))
                ;; A SOURCE starts a chain; everything else needs a feed
                ((= (nth 3 r) "SOURCE")
                 (if (/= (nth 5 r) "") "a SOURCE cannot have Fed From"))
                ((= (nth 5 r) "") "no Fed From")
                ((not up) (strcat "Fed From " (nth 5 r) " is not in the sheet"))
                ((= (nth 3 up) "DEVICE") (strcat "Fed From " (nth 5 r) " is a DEVICE"))
                ((not (nth 6 r)) "Outlet is blank or not a number")
                ((> (nth 6 r) (cond ((nth 4 up)) (0)))
                 (strcat "Outlet " (itoa (nth 6 r)) " is more than " (nth 5 r) " has"))
                ((member key used) (strcat (nth 5 r) " outlet " (itoa (nth 6 r)) " is used twice"))
                ((PG:Loops r rows) "Fed From loops back on itself")))
    ;; Bad rows are kept for the end report; good names and outlets are remembered
    (if why
      (setq bad (cons (cons (car r) why) bad))
      (setq good  (cons r good)
            names (cons (strcase (nth 1 r)) names)
            used  (if key (cons key used) used))))
  (cons (reverse good) (reverse bad)))

;; ----------------------------------------------------------------------------
;; 3B. FEED TREE ORDER
;; Orders SOURCE and DIST rows top to bottom: each SOURCE, then what it feeds,
;; depth first by outlet number. Rows whose feed was skipped are dropped.
;; ----------------------------------------------------------------------------
(defun PG:FeedOrder (rows)
  ;; TODO: waits on Decision 5 (placement layout)
  nil)

;; ----------------------------------------------------------------------------
;; 4. PLACEMENT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. INSERT HELPERS
;; Insert a block in model space, fill attributes by tag, set the visibility state.
;; ----------------------------------------------------------------------------
(defun PG:Insert (name pt layer / obj)
  (setq obj (vla-InsertBlock
              (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
              (vlax-3d-point pt) name 1.0 1.0 1.0 0.0))
  (if layer (vla-put-Layer obj layer))
  obj)

;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored.
(defun PG:SetAtts (obj pairs / hit)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
      (vla-put-TextString a (cdr hit)))))

;; Sets the first dynamic property that allows state as a value (the visibility list)
(defun PG:SetVis (obj state / done)
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (if (and (not done)
             (= (vla-get-ReadOnly p) :vlax-false)
             (member state (vlax-get p 'AllowedValues)))
      (progn
        (vla-put-Value p (vlax-make-variant state vlax-vbString))
        (setq done T))))
  done)

;; ----------------------------------------------------------------------------
;; 4B. PLACE SOURCES AND DISTS
;; Stacks SOURCE and DIST blocks in feed order. Returns ((NAME . topY) ...).
;; ----------------------------------------------------------------------------
(defun PG:PlaceDists (dists rows)
  ;; TODO: waits on Decisions 3 and 5 (block states, placement layout)
  nil)

;; ----------------------------------------------------------------------------
;; 4C. PLACE DEVICES
;; Places each DIST's devices beside it in two staggered sub-columns. Returns count.
;; ----------------------------------------------------------------------------
(defun PG:PlaceDevices (devs tops)
  ;; TODO: waits on Decisions 4 and 5 (device block, placement layout)
  0)

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; Reads the sheet, skips bad rows, places sources, dists and devices inside
;; one undo mark, then lists the skipped rows.
;; ----------------------------------------------------------------------------
(defun C:PWRGRID (/ olderr markStarted rows chk good bad tops nDev)
  (cond
    ((not (PG:CheckCommon)))
    ((not (and (tblsearch "BLOCK" *PW:SOURCE-NAME*) (tblsearch "BLOCK" *PW:DIST-NAME*)
               (tblsearch "BLOCK" *PW:DEVICE-NAME*)))
     (princ (strcat "\nPWRGRID needs the " *PW:SOURCE-NAME* ", " *PW:DIST-NAME* " and "
                    *PW:DEVICE-NAME* " blocks in this drawing.")))
    ((not (setq rows (PW:ReadPowerList)))
     (princ "\nNo power list read."))
    (T
     (setq chk (PG:CheckRows rows) good (car chk) bad (cdr chk))
     (PW:StartCmd "PWRGRID")
     (setq tops (PG:PlaceDists (PG:FeedOrder good) good)
           nDev (PG:PlaceDevices (vl-remove-if-not '(lambda (r) (= (nth 3 r) "DEVICE")) good) tops))
     (PW:EndCmd)
     (princ (strcat "\nPlaced " (itoa (length tops)) " source/distribution block(s) and "
                    (itoa nDev) " device(s)."))
     (if bad
       (progn
         (princ (strcat "\nSkipped " (itoa (length bad)) " row(s):"))
         (foreach b bad (princ (strcat "\n  Row " (itoa (car b)) ": " (cdr b))))))))
  (princ))
