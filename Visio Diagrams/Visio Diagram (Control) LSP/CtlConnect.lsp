;; CtlConnect.lsp: command CTLCONNECT. Draws a line from each control output to the input it
;; feeds, as named by the hidden SRC_n attributes CTLGRID writes (FROM|PORT|SIGNAL), with a
;; CTRL - ARROW at each end and no pills. Needs CtlCommon.lsp, which also holds the routing.

(vl-load-com)
(setq *CC:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (prefix, signal layers, line distances, xdata app) are in CtlCommon.lsp.
;; ----------------------------------------------------------------------------
(setq *CC:ARROW-WORD* "ARROW") ; Arrow block word (CTRL - ARROW) at both ends of every line
(setq *CC:PORT-GAP* 0.5) ; Port (attribute justification point) to the end of its line and arrow tip

;; ----------------------------------------------------------------------------
;; 2. CTLCOMMON CHECK
;; Loads CtlCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun CC:CheckCommon (/ path)
  (if (and (not *CD:LOADED*) (setq path (findfile "CtlCommon.lsp")))
    (load path nil))
  (if *CD:LOADED*
    T
    (progn
      (princ "\nCTLCONNECT needs CtlCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; Item per block: (TAG handle ports srcs ename). ports from CD:BuildBlockCache (side num
;; signal pt tag); srcs are (inputNum FROM fromPort SIGNAL), one per filled SRC_n.
;; ----------------------------------------------------------------------------
;; Splits s at each d: ("A" "B" "C") for "A|B|C".
(defun CC:Split (s d / i out)
  (while (setq i (vl-string-search d s))
    (setq out (cons (substr s 1 i) out)
          s   (substr s (+ i 2))))
  (reverse (cons s out)))

;; Returns the item, or nil when DEVICE_TAG is blank or missing.
(defun CC:EquipItem (ename / tag atag txt parts srcs)
  (foreach a (vlax-invoke (vlax-ename->vla-object ename) 'GetAttributes)
    (setq atag (strcase (vla-get-TagString a))
          txt  (strcase (vl-string-trim " " (vla-get-TextString a))))
    (cond
      ((= atag "DEVICE_TAG") (setq tag txt))
      ;; SRC_1 = "SIPA 1|2|IR" -> (1 "SIPA 1" 2 "IR")
      ((and (wcmatch atag "SRC_#*")
            (= (length (setq parts (CC:Split txt "|"))) 3))
       (setq srcs (cons (list (atoi (substr atag 5))
                              (vl-string-trim " " (car parts))
                              (atoi (cadr parts))
                              (vl-string-trim " " (caddr parts)))
                        srcs)))))
  (if (and tag (/= tag ""))
    (list tag (CD:Handle ename) (CD:BuildBlockCache ename) (reverse srcs) ename)))

;; Port (side num signal pt tag) of item for side ("IN"/"OUT") and num, or nil.
(defun CC:Port (item side num)
  (vl-some '(lambda (p) (if (and (= (car p) side) (= (cadr p) num)) p)) (nth 2 item)))

;; ----------------------------------------------------------------------------
;; 4. PAIRING
;; Matches each SRC_n to its FROM block's output by number. Returns (pairs skipped notes).
;; Pair: (run layer label); run is (fromHandle toHandle outNum signal outPt inPt) for
;; CD:RouteRuns. The signal and layer come from the output's tag; notes list runs whose
;; SRC_n signal differs from it. skipped = report strings.
;; ----------------------------------------------------------------------------
(defun CC:PairPorts (items / from f op ip lbl why pairs skipped notes)
  (foreach to items
    (foreach src (nth 3 to)
      (setq from (vl-remove-if-not '(lambda (x) (= (car x) (cadr src))) items)
            f    (car from)
            op   (if (and f (not (cdr from))) (CC:Port f "OUT" (caddr src)))
            ip   (CC:Port to "IN" (car src))
            lbl  (strcat (cadr src) " OUT " (itoa (caddr src)) " > " (car to) " IN " (itoa (car src)))
            why  (cond
                   ((not from) (strcat (cadr src) " is not selected"))
                   ((cdr from) (strcat "more than one selected block is tagged " (cadr src)))
                   ((not op) "no control output with that number")
                   ((not ip) "no control input with that number")))
      (if why
        (setq skipped (cons (strcat lbl ": " why) skipped))
        (progn
          (if (/= (caddr op) (cadddr src))
            (setq notes (cons (strcat lbl ": SRC_" (itoa (car src)) " says " (cadddr src)
                                      ", output tag says " (caddr op))
                              notes)))
          (setq pairs (cons (list (list (cadr f) (cadr to) (caddr src) (caddr op) (nth 3 op) (nth 3 ip))
                                  (CD:LayerForSignal (caddr op))
                                  lbl)
                            pairs))))))
  (list (reverse pairs) (reverse skipped) (reverse notes)))

;; ----------------------------------------------------------------------------
;; 5. LINE DRAWING
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. ARROWS
;; A CTRL - ARROW at each end of a line, on the line's layer, tagged like the line plus
;; "ARROW" so a rerun deletes it. Skipped when the drawing has no CTRL - ARROW block.
;; ----------------------------------------------------------------------------
;; Arrow with its tip on pt, pointing away from prev (the line's next point in). The block is
;; drawn pointing right with its insertion point at the tip.
(defun CC:Arrow (space prev pt layer tags / name obj)
  (setq name (CD:BlockName *CC:ARROW-WORD*))
  (if (tblsearch "BLOCK" name)
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point (car pt) (cadr pt) 0.0) name
                                 1.0 1.0 1.0 (angle prev pt)))
      (vla-put-Layer obj layer)
      (CD:PutXdata (vlax-vla-object->ename obj) *CD:XDATA-APP* (append tags '("ARROW"))))))

;; pts with the first point moved *CC:PORT-GAP* along the line, clear of its port.
(defun CC:OffPort (pts)
  (cons (polar (car pts) (angle (car pts) (cadr pts)) *CC:PORT-GAP*) (cdr pts)))

;; ----------------------------------------------------------------------------
;; 5B. DRAWING
;; Routes every pair in one CD:RouteRuns call, so lines keep apart, and draws each on its
;; signal layer, tagged (fromHandle toHandle), with an arrow at both ends.
;; Returns (count failedLabels).
;; ----------------------------------------------------------------------------
(defun CC:DrawPairs (space pairs boxes / routes pts tags count failed)
  (setq routes (CD:RouteRuns (mapcar 'car pairs) boxes)
        count  0)
  (foreach pr pairs
    (setq pts    (car routes)
          routes (cdr routes))
    (if pts
      (progn
        (setq pts  (reverse (CC:OffPort (reverse (CC:OffPort pts))))
              tags (list (car (car pr)) (cadr (car pr))))
        (CD:PutXdata (vlax-vla-object->ename (CD:CreateLWPolyline space pts (cadr pr)))
                     *CD:XDATA-APP* tags)
        (CC:Arrow space (cadr pts) (car pts) (cadr pr) tags)
        (CC:Arrow space (cadr (reverse pts)) (last pts) (cadr pr) tags)
        (setq count (1+ count)))
      (setq failed (cons (caddr pr) failed))))
  (list count (reverse failed)))

;; ----------------------------------------------------------------------------
;; 5C. OLD LINE CLEANUP
;; Deletes CTLCONNECT lines and arrows into a selected block, or with either end gone.
;; Locked layers skipped. Returns count.
;; ----------------------------------------------------------------------------
(defun CC:DeleteOldLines (handles)
  (if handles
    (CD:DeleteTagged *CD:XDATA-APP*
                     '(lambda (vals) ; vals = (from to), plus "ARROW"
                        (or (member (cadr vals) handles)
                            (not (CD:LiveEnt (car vals)))
                            (not (CD:LiveEnt (cadr vals))))))
    0))

;; ----------------------------------------------------------------------------
;; 6. CONNECT AND MASTER COMMAND
;; CC:Run connects the blocks in ss inside its own undo mark and prints the report.
;; CTLGRID calls it on the blocks it just placed; CTLCONNECT on a selection.
;; ----------------------------------------------------------------------------
;; Prints a heading with a count, then one line per string. Nothing when lst is empty.
(defun CC:List (head lst)
  (if lst
    (progn
      (princ (strcat "\n" head " (" (itoa (length lst)) "):"))
      (foreach s lst (princ (strcat "\n  " s))))))

(defun CC:Run (ss / olderr markStarted space arrow i e x items untagged removed res drawn)
  (CD:StartCmd "CTLCONNECT")
  (setq space    (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        arrow    (strcase (CD:BlockName *CC:ARROW-WORD*))
        i        0
        untagged 0)
  ;; Any block with a DEVICE_TAG is control equipment
  (repeat (sslength ss)
    (setq e (ssname ss i)
          i (1+ i))
    (cond
      ;; Arrows from an earlier run are not equipment
      ((= (CD:EffName e) arrow))
      ((setq x (CC:EquipItem e)) (setq items (cons x items)))
      (T (setq untagged (1+ untagged)))))

  (setq items   (reverse items)
        removed (CC:DeleteOldLines (mapcar 'cadr items))
        res     (CC:PairPorts items)
        drawn   (CC:DrawPairs space (car res)
                              (vl-remove nil (mapcar '(lambda (x) (CD:BlockBox (nth 4 x))) items))))
  (CD:EndCmd)

  (if (> removed 0)
    (princ (strcat "\nRemoved " (itoa removed) " old line(s) and arrow(s).")))
  (princ (strcat "\nDrew " (itoa (car drawn)) " line(s) between " (itoa (length items)) " block(s)."))
  (if (and (> (car drawn) 0) (not (tblsearch "BLOCK" arrow)))
    (princ (strcat "\nNo " arrow " block in this drawing, so no arrows were added.")))
  (if (> untagged 0)
    (princ (strcat "\nIgnored " (itoa untagged) " block(s) with no DEVICE_TAG (not control equipment).")))
  (CC:List "Ports are at the same point, so no line for" (cadr drawn))
  (CC:List "Skipped connections" (cadr res))
  (CC:List "Drawn with the output tag's signal, which differs from SRC_n" (caddr res))
  (princ))

;; Manual run: load check, then selection (supports pre-selection).
(defun C:CTLCONNECT (/ ss)
  (cond
    ((not (CC:CheckCommon)))
    ((setq ss (ssget "_I" '((0 . "INSERT"))))
     (princ "\nUsing pre-selected blocks."))
    (T
     (princ "\nSelect all the blocks of one control diagram: ")
     (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)
  (cond
    (ss (CC:Run ss))
    (*CD:LOADED* (princ "\nNo blocks selected.")))
  (princ))

;; Last line: set only when the whole file has loaded
(setq *CC:LOADED* T)
