;;; ============================================================================
;;; NetConnect.lsp
;;; Command: NETCONNECT
;;; Draws a line from each selected DEVICE's NETWORK point to the PORT OUT n
;;; named by its hidden NET_SWITCH / NET_PORT attributes on a selected SWITCH.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (block names, stub, lane step, xdata app) are in NetCommon.lsp.
;; ----------------------------------------------------------------------------
(setq *NC:FAR-DIST* 24.0) ; A device more than this (inches) past the switch's top or bottom uses the far lane band
(setq *NC:LANE-TRIES* 4) ; Lanes outward a pair tries when its lane would touch another line

;; ----------------------------------------------------------------------------
;; 2. NETCOMMON CHECK
;; Loads NetCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun NC:CheckCommon (/ path)
  (if (and (not *NT:COMMON-LOADED*)
           (setq path (findfile "NetCommon.lsp")))
    (load path nil))
  (if *NT:COMMON-LOADED*
    T
    (progn
      (princ "\nNETCONNECT needs NetCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; Reads the selected SWITCH and DEVICE inserts into lists used for pairing.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. SWITCH READING
;; Item per SWITCH: (NAME handle ports minY maxY). NAME = EQUIP_NAME_n of its
;; state in caps, trimmed. Ports above the visibility state are dropped.
;; ----------------------------------------------------------------------------
;; Attribute text for tag (ALL CAPS) on obj, trimmed, or nil when missing.
(defun NC:GetAtt (obj tag / val)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (= (strcase (vla-get-TagString a)) tag)
      (setq val (vl-string-trim " " (vla-get-TextString a)))))
  val)

;; Port count from the visibility state ("8" "16" "24" "48"); 48 when not found.
(defun NC:StatePorts (obj / n v)
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (if (and (not n)
             (member (setq v (vl-princ-to-string (vlax-get p 'Value))) '("8" "16" "24" "48")))
      (setq n (atoi v))))
  (if n n 48))

;; Returns the switch item, or nil when the switch has no name.
(defun NC:SwitchItem (ename / obj n name ports res minPt maxPt)
  (setq obj  (vlax-ename->vla-object ename)
        n    (NC:StatePorts obj)
        name (NC:GetAtt obj (strcat "EQUIP_NAME_" (itoa n))))
  ;; Fall back to any filled name attribute
  (foreach s '(8 16 24 48)
    (if (or (not name) (= name ""))
      (setq name (NC:GetAtt obj (strcat "EQUIP_NAME_" (itoa s))))))
  ;; "PORT OUT 12" -> 12; keep only ports the state shows
  (setq ports (vl-remove-if-not
                '(lambda (p) (and (wcmatch (car p) "PORT OUT #*")
                                  (<= (atoi (substr (car p) 10)) n)))
                (NT:BuildBlockCache ename)))
  (setq res (vl-catch-all-apply 'vla-GetBoundingBox (list obj 'minPt 'maxPt)))
  (if (and name (/= name "") (not (vl-catch-all-error-p res)))
    (list (strcase name) (NT:Handle ename) ports
          (cadr (vlax-safearray->list minPt)) (cadr (vlax-safearray->list maxPt)))))

;; ----------------------------------------------------------------------------
;; 3B. DEVICE READING
;; Item per DEVICE: (SWITCH port netPt handle layer label). SWITCH in caps
;; ("" when blank), port 0 when blank or not a number, netPt nil when the
;; block has no P_NETWORK point. Step 3C reports these as skipped.
;; ----------------------------------------------------------------------------
(defun NC:DeviceItem (ename / obj sw port)
  (setq obj  (vlax-ename->vla-object ename)
        sw   (NC:GetAtt obj "NET_SWITCH")
        port (NC:GetAtt obj "NET_PORT"))
  (list (if sw (strcase sw) "")
        ;; One or two digits only, so "12A" or "" become 0
        (if (and port (wcmatch port "#,##")) (atoi port) 0)
        (cdr (assoc "NETWORK" (NT:BuildBlockCache ename)))
        (NT:Handle ename)
        (vla-get-Layer obj)
        (NC:GetAtt obj "EQUIP_NAME")))

;; ----------------------------------------------------------------------------
;; 3C. PAIRING
;; Matches each device to PORT OUT n on the selected switch named by NET_SWITCH.
;; Returns (pairs skipped). Pair: (portPt netPt layer swHandle devHandle
;; portName portNum swItem). skipped = "LABEL: reason" strings.
;; ----------------------------------------------------------------------------
;; Device's EQUIP_NAME, or "DEVICE <handle>" when blank.
(defun NC:Label (d)
  (if (and (nth 5 d) (/= (nth 5 d) "")) (nth 5 d) (strcat "DEVICE " (nth 3 d))))

(defun NC:PairDevices (switches devices / d key keys sws port why pairs skipped)
  ;; Count each SWITCH|port so a port claimed by two devices skips both
  (foreach d devices
    (setq key  (strcat (car d) "|" (itoa (cadr d)))
          keys (if (assoc key keys)
                 (subst (cons key (1+ (cdr (assoc key keys)))) (assoc key keys) keys)
                 (cons (cons key 1) keys))))
  (foreach d devices
    (setq sws  (vl-remove-if-not '(lambda (s) (= (car s) (car d))) switches)
          port (if (= (length sws) 1)
                 (assoc (strcat "PORT OUT " (itoa (cadr d))) (caddr (car sws))))
          why  (cond
                 ((not (caddr d)) "no NETWORK point")
                 ((= (car d) "") "NET_SWITCH is blank")
                 ((= (cadr d) 0) "NET_PORT is blank or not a number")
                 ((not sws) (strcat "switch " (car d) " is not selected"))
                 ((cdr sws) (strcat "more than one selected switch is named " (car d)))
                 ((not port) (strcat "port " (itoa (cadr d)) " is not shown on " (car d)))
                 ((> (cdr (assoc (strcat (car d) "|" (itoa (cadr d))) keys)) 1)
                  (strcat "port " (itoa (cadr d)) " of " (car d) " is used by more than one device"))))
    (if why
      (setq skipped (cons (strcat (NC:Label d) ": " why) skipped))
      (setq pairs (cons (list (cdr port) (caddr d) (nth 4 d) (cadr (car sws))
                              (nth 3 d) (car port) (cadr d) (car sws))
                        pairs))))
  (list (reverse pairs) (reverse skipped)))

;; ----------------------------------------------------------------------------
;; 4. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. LANE ORDER
;; Near lines (device within *NC:FAR-DIST* of the switch's top or bottom) get
;; lanes counted per switch. Far lines share one band past the widest near band.
;; In each band, lines going down turn lowest port first and lines going up turn
;; highest port first, so they nest instead of crossing (like the 1100 example).
;; ----------------------------------------------------------------------------
;; Sorts prs by (fn pr) with pred, keeping equal keys (vl-sort-i).
(defun NC:SortBy (prs fn pred)
  (mapcar '(lambda (n) (nth n prs)) (vl-sort-i (mapcar fn prs) pred)))

;; T when the device is more than *NC:FAR-DIST* past its switch's top or bottom.
(defun NC:IsFar (pr / y sw)
  (setq y  (cadr (cadr pr))
        sw (nth 7 pr))
  (or (< y (- (nth 3 sw) *NC:FAR-DIST*)) (> y (+ (nth 4 sw) *NC:FAR-DIST*))))

;; Lines going down (lowest port first), then lines going up (highest port first).
(defun NC:LaneOrder (prs / down up)
  (foreach pr prs
    (if (< (cadr (cadr pr)) (cadr (car pr)))
      (setq down (cons pr down))
      (setq up (cons pr up))))
  (append (NC:SortBy down '(lambda (p) (cadr (car p))) '<)
          (NC:SortBy up   '(lambda (p) (cadr (car p))) '>)))

;; ----------------------------------------------------------------------------
;; 4B. DRAWING
;; Per switch, lines going down then lines going up each nest out from lane 0.
;; A pair whose lane touches a drawn line or a block tries up to *NC:LANE-TRIES*
;; lanes farther out. Lines go on the device's layer, tagged
;; (portName>NETWORK swHandle devHandle).
;; ----------------------------------------------------------------------------
;; Draws one pair in lane idx (0 = first), clear of drawn. Returns its points or nil.
(defun NC:DrawOne (space pr idx boxes drawn / pts pline)
  (if (setq pts (NT:ComputeClearRoute (car pr) (cadr pr)
                                      (+ *NT:STUB-LEN* (* idx *NT:LANE-STEP*)) boxes drawn))
    (progn
      (setq pline (NT:CreateLWPolyline space pts (nth 2 pr)))
      (NT:PutXdata (vlax-vla-object->ename pline) *NT:XDATA-APP*
                   (list (strcat (nth 5 pr) ">NETWORK") (nth 3 pr) (nth 4 pr)))
      pts)))

;; T when the device is below its port.
(defun NC:GoesDown (pr) (< (cadr (cadr pr)) (cadr (car pr))))

;; Draws every pair. Returns (count unroutedPairs).
(defun NC:DrawPairs (space pairs / boxes sws grp idx try pts drawn count failed)
  (setq boxes (NT:BlockBoxes (list *NT:SWITCH-NAME* *NT:DEVICE-NAME*))
        count 0)
  (foreach p pairs
    (if (not (member (nth 3 p) sws)) (setq sws (cons (nth 3 p) sws))))
  (foreach sw sws
    (setq grp (vl-remove-if-not '(lambda (p) (= (nth 3 p) sw)) pairs))
    ;; Down lines and up lines each start at lane 0; farthest device turns first
    (foreach dir (list (vl-remove-if-not 'NC:GoesDown grp) (vl-remove-if 'NC:GoesDown grp))
      (setq idx 0)
      (foreach pr (NC:LaneOrder dir)
        (setq try 0
              pts nil)
        (while (and (not pts) (< try *NC:LANE-TRIES*))
          (setq pts (NC:DrawOne space pr (+ idx try) boxes drawn)
                try (1+ try)))
        (if pts
          (setq drawn (cons pts drawn)
                count (1+ count)
                ;; Next pair starts past the lane used; a level line uses none
                idx   (if (equal (cadr (car pr)) (cadr (cadr pr)) 1e-6) idx (+ idx try)))
          (setq failed (cons pr failed))))))
  (list count (reverse failed)))

;; ----------------------------------------------------------------------------
;; 4C. OLD LINE CLEANUP
;; Deletes NETCONNECT lines whose device handle is in handles or whose device is
;; gone, so lines to unselected devices stay. Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun NC:DeleteOldLines (handles)
  (if handles
    (NT:DeleteTagged *NT:XDATA-APP*
                     '(lambda (vals) ; vals = (rule switch device)
                        (or (member (caddr vals) handles) (not (NT:LiveEnt (caddr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 5. MASTER COMMAND
;; ----------------------------------------------------------------------------
(defun C:NETCONNECT ( / olderr markStarted space ss i e x hs switches devices
                        unnamed removed res drawn)
  ;; Load check, then selection (supports pre-selection)
  (cond
    ((not (NC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect switches and devices to connect: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)

  (if ss
    (progn
      (NT:StartCmd "NETCONNECT")
      (setq space   (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
            i       0
            unnamed 0)
      ;; Sort the selection into switch and device items; other blocks are ignored
      (repeat (sslength ss)
        (setq e (ssname ss i)
              i (1+ i))
        (cond
          ((NT:IsBlockNamed e (list *NT:SWITCH-NAME*))
           (if (setq x (NC:SwitchItem e))
             (setq switches (cons x switches))
             (setq unnamed (1+ unnamed))))
          ((NT:IsBlockNamed e (list *NT:DEVICE-NAME*))
           (setq hs      (cons (NT:Handle e) hs)
                 devices (cons (NC:DeviceItem e) devices)))))

      ;; Remove old lines that touch any selected switch or device, then redraw
      (setq removed (NC:DeleteOldLines hs)
            res     (NC:PairDevices switches devices)
            drawn   (NC:DrawPairs space (car res)))
      (NT:EndCmd)

      (if (> removed 0)
        (princ (strcat "\nRemoved " (itoa removed) " old line(s).")))
      ;; drawn = (count unroutedPairs)
      (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) from " (itoa (length switches))
                     " switch(es) to " (itoa (length devices)) " device(s)."))
      (if (cadr drawn)
        (progn
          (princ (strcat "\nCould not route " (itoa (length (cadr drawn)))
                         " pair(s) without touching another line or block:"))
          (foreach pr (cadr drawn)
            (princ (strcat "\n  " (car (nth 7 pr)) " " (nth 5 pr) " > "
                           (NC:Label (car (vl-remove-if-not '(lambda (d) (= (nth 3 d) (nth 4 pr)))
                                                            devices))))))))
      (if (> unnamed 0)
        (princ (strcat "\nIgnored " (itoa unnamed) " switch(es) with no EQUIP_NAME or no readable outline.")))
      (if (cadr res)
        (progn
          (princ (strcat "\nSkipped " (itoa (length (cadr res))) " device(s):"))
          (foreach s (cadr res) (princ (strcat "\n  " s))))))
    (if *NT:COMMON-LOADED* (princ "\nNo blocks selected.")))
  (princ))

(princ)