;;; ============================================================================
;;; PowerConnect.lsp
;;; Command: PWRCONNECT
;;; Draws a line from each selected DIST or DEVICE's POWER IN point to the OUT n
;;; named by its hidden PWR_FROM / PWR_OUTLET attributes on a selected SOURCE or DIST.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (block names, stub, lane step, xdata app) are in PowerCommon.lsp.
;; ----------------------------------------------------------------------------
(setq *PC:LANE-TRIES* 4) ; Lanes outward a pair tries when its lane would touch another line

;; ----------------------------------------------------------------------------
;; 2. POWERCOMMON CHECK
;; Loads PowerCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun PC:CheckCommon (/ path)
  (if (and (not *PW:COMMON-LOADED*)
           (setq path (findfile "PowerCommon.lsp")))
    (load path nil))
  (if *PW:COMMON-LOADED*
    T
    (progn
      (princ "\nPWRCONNECT needs PowerCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; Reads the selected SOURCE, DIST and DEVICE inserts into lists used for pairing.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. FEEDER READING
;; Item per SOURCE or DIST: (NAME handle outlets). NAME = its EQUIP_NAME in caps.
;; Outlets above the visibility state are dropped.
;; ----------------------------------------------------------------------------
;; Attribute text for tag (ALL CAPS) on obj, trimmed, or nil when missing.
(defun PC:GetAtt (obj tag / val)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (= (strcase (vla-get-TagString a)) tag)
      (setq val (vl-string-trim " " (vla-get-TextString a)))))
  val)

(defun PC:FeederItem (ename)
  ;; TODO: waits on Decision 3 (DIST outlet states and name attribute)
  nil)

;; ----------------------------------------------------------------------------
;; 3B. FED BLOCK READING
;; Item per DIST or DEVICE: (FROM outlet inPt handle label). FROM in caps
;; ("" when blank), outlet 0 when blank or not a number, inPt nil when the
;; block has no P_POWER_IN point.
;; ----------------------------------------------------------------------------
(defun PC:FedItem (ename / obj from outlet)
  (setq obj    (vlax-ename->vla-object ename)
        from   (PC:GetAtt obj "PWR_FROM")
        outlet (PC:GetAtt obj "PWR_OUTLET"))
  (list (if from (strcase from) "")
        (if (and outlet (wcmatch outlet "#,##")) (atoi outlet) 0)
        (cdr (assoc "POWER IN" (PW:BuildBlockCache ename)))
        (PW:Handle ename)
        (PC:GetAtt obj "EQUIP_NAME")))

;; ----------------------------------------------------------------------------
;; 3C. PAIRING
;; Matches each fed block to OUT n on the selected feeder named by PWR_FROM.
;; Returns (pairs skipped). skipped = "LABEL: reason" strings.
;; ----------------------------------------------------------------------------
(defun PC:PairFed (feeders fed)
  ;; TODO: same checks as NC:PairDevices, with OUT n in place of PORT OUT n
  (list nil nil))

;; ----------------------------------------------------------------------------
;; 4. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. DRAWING
;; Per feeder, lines nest out from lane 0 like NC:DrawPairs. Lines go on
;; *PW:LAYER*, tagged (OUT n>POWER IN feederHandle fedHandle).
;; ----------------------------------------------------------------------------
(defun PC:DrawPairs (space pairs)
  ;; TODO: waits on Decision 6 (arrowheads, wire tags, layer)
  (list 0 nil))

;; ----------------------------------------------------------------------------
;; 4B. OLD LINE CLEANUP
;; Deletes PWRCONNECT lines whose fed block handle is in handles or whose fed
;; block is gone. Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun PC:DeleteOldLines (handles)
  (if handles
    (PW:DeleteTagged *PW:XDATA-APP*
                     '(lambda (vals) ; vals = (rule feeder fed)
                        (or (member (caddr vals) handles) (not (PW:LiveEnt (caddr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; ----------------------------------------------------------------------------
(defun C:PWRCONNECT ( / olderr markStarted space ss i e x hs feeders fed removed res drawn)
  ;; Load check, then selection (supports pre-selection)
  (cond
    ((not (PC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect power blocks to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)

  (if ss
    (progn
      (PW:StartCmd "PWRCONNECT")
      (setq space (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
            i     0)
      ;; A DIST is both a feeder and fed; a SOURCE only feeds; a DEVICE is only fed
      (repeat (sslength ss)
        (setq e (ssname ss i)
              i (1+ i))
        (if (and (PW:IsBlockNamed e (list *PW:SOURCE-NAME* *PW:DIST-NAME*))
                 (setq x (PC:FeederItem e)))
          (setq feeders (cons x feeders)))
        (if (PW:IsBlockNamed e (list *PW:DIST-NAME* *PW:DEVICE-NAME*))
          (setq hs  (cons (PW:Handle e) hs)
                fed (cons (PC:FedItem e) fed))))

      ;; Remove old lines into any selected fed block, then redraw
      (setq removed (PC:DeleteOldLines hs)
            res     (PC:PairFed feeders fed)
            drawn   (PC:DrawPairs space (car res)))
      (PW:EndCmd)

      (if (> removed 0)
        (princ (strcat "\nRemoved " (itoa removed) " old line(s).")))
      (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) from " (itoa (length feeders))
                     " feeder(s) to " (itoa (length fed)) " block(s)."))
      (if (cadr res)
        (progn
          (princ (strcat "\nSkipped " (itoa (length (cadr res))) " block(s):"))
          (foreach s (cadr res) (princ (strcat "\n  " s))))))
    (if *PW:COMMON-LOADED* (princ "\nNo blocks selected.")))
  (princ))

(princ)
