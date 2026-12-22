;; AVCommon.lsp: audio settings and shared functions used by AVGrid and AVConnect.
;; Sections are grouped by the commands that call them.
;; Never load with the old AVCommon/AVGrid/AVConnect: the names are the same.

(vl-load-com)
(setq *AD:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the audio commands, grouped by who reads them. Sizes in inches.
;; ----------------------------------------------------------------------------
;; AVGrid and AVConnect
(setq *AD:PREFIX* "AV") ; Every block name is "<PREFIX> - <WORD>" (AD:BlockName)
(setq *AD:PILL-WORD* "TAG")   ; Pill block word (AV - TAG)
(setq *AD:INFO-APP* "AVGRID") ; Xdata app on placed blocks: (type location sourceNumber)
;; TYPE -> block word. HUB and SURROUND are found by DEVICE MODEL (AD:HubBlock).
(setq *AD:BLOCKS*
  '(
    ("SOURCE"   . "SOURCE")
    ("PRO HOST" . "SOURCE (PRO HOST)")
   )
)
;; Signal word (from the output's port tag) -> template layer. Missing layers use the current layer.
(setq *AD:SIGNAL-LAYERS*
  '(
    ("HDMI"    . "HDMI")
    ("OPTICAL" . "HDMI") ; Toslink
    ("ANALOG"  . "Analog Audio")
    ("SPEAKER" . "IR - Speaker")
   )
)

;; AVGrid only
(setq *AD:HEADER-ROW* 2) ; Row 1 holds table titles and CLOSET NAME; headers on row 2, data from row 3
(setq *AD:AUDIO-TAB* "AUDIO")       ; Sheet tab names, any case
(setq *AD:SPEAKER-TAB* "SPEAKERS")
(setq *AD:AUDIO-COLS*               ; warned when missing
  '("TYPE" "DEVICE MODEL" "DEVICE NAME" "AUDIO UPLINK" "AUDIO OUTPUT" "AUDIO INPUT"))
(setq *AD:SPEAKER-COLS*
  '("AMP" "GROUP" "ROOM NAME" "ROOM #" "LAYOUT" "SPEAKER MODEL" "OUTPUTS"))
(setq *AD:LAYOUTS* '("LR" "LR2" "DT" "LCR" "SUB L" "SUB R")) ; Blocks AV - SPEAKERS (<LAYOUT>)
(setq *AD:OFE-TEXT* "OFE EQUIPMENT")        ; Model line when DEVICE MODEL is OFE
(setq *AD:CLOSET-LABEL* "CLOSET NAME")      ; Row 1 label; the closet title is in the next cell
(setq *AD:CLOSET-NAME* "EQUIPMENT CLOSET")  ; Closet title when the sheet's is blank
;; Speaker GROUP -> outputs that merge into one line, by the amp's DEVICE MODEL
(setq *AD:GROUPS*
  '(
    ("MARANTZ CINEMA 40"
      ("HEIGHT 1" 2 3)
      ("HEIGHT 2" 4 5)
      ("SURROUND BACK SPEAKERS" 6 7)
      ("SURROUND SPEAKERS" 8 9)
      ("FRONTS SPEAKERS" 10 11 12))
   )
)
;; Inputs that take several feeds: (DEVICE MODEL . input). Speaker inputs always do.
(setq *AD:MERGE-INPUTS* '(("B&W CDA-2HD" . 1)))

;; AVConnect only
(setq *AD:XDATA-APP* "AVCONNECT") ; Xdata app that tags AVCONNECT lines, pills and arrows
;; Pill text at an output, by DEVICE MODEL. Outputs not listed get no pill.
(setq *AD:OUT-PILLS*
  '(
    ("MARANTZ CINEMA 40"
      (2 . "HEIGHT 1 RIGHT")       (3 . "HEIGHT 1 LEFT")
      (4 . "HEIGHT 2 RIGHT")       (5 . "HEIGHT 2 LEFT")
      (6 . "SURROUND BACK RIGHT")  (7 . "SURROUND BACK LEFT")
      (8 . "SURROUND RIGHT")       (9 . "SURROUND LEFT")
      (10 . "FRONT RIGHT")         (11 . "FRONT LEFT")   (12 . "CENTER")
      (13 . "LEFT SUBWOOFER")      (14 . "RIGHT SUBWOOFER"))
    ("B&W CDA-2HD"
      (1 . "LEFT SUBWOOFER")       (2 . "RIGHT SUBWOOFER"))
   )
)
(setq *AD:TURN-OUT* 20.0)  ; First vertical this far from a block edge, clear of a pill
(setq *AD:TURN-STEP* 3.0)  ; Most space between neighboring verticals
(setq *AD:TURN-IN* 10.0)   ; Even rooms and right sub: last vertical this far left of the block
(setq *AD:ROW-DROP* 6.0)   ; Even rooms and right sub: lane this far below the row
(setq *AD:HUB-IN* 24.0)    ; Matrix to amp verticals stay this far left of the amps
(setq *AD:HUB-OUT* 8.0)    ; ... and this far right of the matrix
(setq *AD:BACK-STUB* 18.0) ; Amp to amp: last vertical this far left of the target
(setq *AD:LOOP-OUT* 8.0)   ; Pro Host loop: distance outside the sources and above the closet blocks
(setq *AD:LOOP-IN* 21.0)   ; Pro Host loop: last vertical this far left of the amp

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL AUDIO COMMANDS
;; Layer fallback, block names and handles. Called by AVGrid, AVConnect
;; and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun AD:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals.
(defun AD:EffName (ename)
  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))

;; Handle string of an ename.
(defun AD:Handle (ename)
  (cdr (assoc 5 (entget ename))))

;; Ename for a saved handle, or nil when the handle is nil or the entity is deleted.
(defun AD:LiveEnt (handle / e)
  (if (and handle (setq e (handent handle)) (entget e)) e))

;; Full block name for a word: "SOURCE" -> "AV - SOURCE".
(defun AD:BlockName (word)
  (strcat (strcase *AD:PREFIX*) " - " (strcase word)))

;; Block in the drawing named "AV - <WORD> (<MODEL>)" for model, or nil.
;; Plain string compares, since # . * ? are wildcards in wcmatch.
(defun AD:HubBlock (model / pre end blk name hit)
  (if (and model (/= (setq model (strcase (vl-string-trim " \t" model))) ""))
    (progn
      (setq pre (strcat (strcase *AD:PREFIX*) " - ")
            end (strcat "(" model ")"))
      ;; tblnext rewinds on the first pass only (blk is still nil)
      (while (and (not hit) (setq blk (tblnext "BLOCK" (not blk))))
        (setq name (strcase (cdr (assoc 2 blk))))
        (if (and (> (strlen name) (+ (strlen pre) (strlen end)))
                 (= (substr name 1 (strlen pre)) pre)
                 (= (substr name (1+ (- (strlen name) (strlen end)))) end))
          (setq hit (cdr (assoc 2 blk)))))))
  hit)

;; ----------------------------------------------------------------------------
;; 2A. COMMAND START AND END
;; Shared error handler and undo mark. The calling command must declare
;; olderr and markStarted as locals; these helpers set and read them.
;; ----------------------------------------------------------------------------
;; Saves *error*, installs AD:CmdError and starts an undo mark.
(defun AD:StartCmd (cmdName)
  (setq olderr   *error*
        *AD:CMD* cmdName
        *error*  AD:CmdError)
  (vla-StartUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
  (setq markStarted T))

;; Ends the open undo mark, restores *error*, and prints the error unless cancelled.
(defun AD:CmdError (msg)
  (if markStarted
    (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object))))
  (setq markStarted nil
        *error*     olderr)
  (if (not (member msg '("Function cancelled" "quit / exit abort")))
    (princ (strcat "\n" *AD:CMD* " Error: " msg)))
  (princ))

;; Ends the undo mark and restores *error*. Does nothing if AD:StartCmd never ran.
(defun AD:EndCmd ()
  (if markStarted
    (progn
      (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
      (setq markStarted nil
            *error*     olderr))))

;; ----------------------------------------------------------------------------
;; 3. SHARED BY AVGRID AND AVCONNECT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. PORT READING
;; AD:ParseTag splits a port tag P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n.
;; AD:BuildBlockCache returns an inserted block's ports as (side num signal pt tag), pt in WCS.
;; ----------------------------------------------------------------------------
;; ("OUT" 9 "HDMI") for "P_HDMI_OUT_9", or nil when tag is not a numbered port.
;; Underscores in the signal become spaces (P_RS232_NULL_OUT_1 -> "RS232 NULL").
(defun AD:ParseTag (tag / p num rest side)
  (setq tag (strcase tag)
        p   (vl-string-position (ascii "_") tag nil T)) ; last underscore
  (if p
    (setq num  (substr tag (+ p 2))
          rest (substr tag 1 p)
          side (cond ((wcmatch rest "P_?*_IN") "IN")
                     ((wcmatch rest "P_?*_OUT") "OUT"))))
  (if (and side
           (/= num "")
           (= (vl-string-trim "0123456789" num) "")
           (> (atoi num) 0))
    (list side
          (atoi num)
          (vl-string-translate "_" " " (substr rest 3 (- (strlen rest) 3 (strlen side)))))))

;; Justification point of an attribute's entget list. A multiple-line attribute keeps it as
;; the text's insertion point, the first 10 after its "Embedded Object" (101).
(defun AD:AttPoint (ad / own)
  (if (setq own (member (assoc 101 ad) ad))
    (cdr (assoc 10 own))
    ;; Left/baseline uses the insertion point; other justifications use the alignment point
    (cdr (assoc (if (and (member (cdr (assoc 72 ad)) '(nil 0))
                         (member (cdr (assoc 74 ad)) '(nil 0))) 10 11) ad))))

;; Ports of one INSERT: ("OUT" 9 "HDMI" pt "P_HDMI_OUT_9") per port tag, in attribute order.
(defun AD:BuildBlockCache (ename / obj att tag port ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (if (setq port (AD:ParseTag tag))
        (setq ad    (entget (vlax-vla-object->ename att))
              pt    (AD:AttPoint ad)
              ports (cons (append port (list (trans pt (cdr (assoc 210 ad)) 0) tag))
                          ports)))))
  (reverse ports))

;; ----------------------------------------------------------------------------
;; 3B. POLYLINE
;; Draws a lightweight polyline through WCS points on layerName, color ByLayer.
;; ----------------------------------------------------------------------------
(defun AD:CreateLWPolyline (space pts layerName / flatPts sa pline)
  (if pts
    (progn
      ;; Flatten 3D WCS points into the 2D X/Y safearray AddLightWeightPolyline needs
      (setq flatPts (apply 'append (mapcar '(lambda (p) (list (car p) (cadr p))) pts)))
      (setq sa (vlax-make-safearray vlax-vbDouble (cons 0 (1- (length flatPts)))))
      (vlax-safearray-fill sa flatPts)
      (setq pline (vla-AddLightWeightPolyline space sa))
      (vla-put-Layer pline layerName)
      (vla-put-Color pline acByLayer)
      pline)))

;; ----------------------------------------------------------------------------
;; 3C. XDATA HELPERS
;; Write, read and delete-by-tag for any xdata app name. Strings only (1000).
;; Locals start with xd so they never hide a variable the caller's testFn uses.
;; ----------------------------------------------------------------------------
;; Replaces app's xdata on ename with strings. An empty list clears it.
(defun AD:PutXdata (ename app strings)
  (regapp app) ; returns nil if already registered, which is fine
  (entmod
    (append (entget ename)
            (list (list -3 (cons app (mapcar '(lambda (s) (cons 1000 s)) strings)))))))

;; Returns app's 1000 strings on ename in order, or nil when untagged.
(defun AD:GetXdataStrings (ename app)
  (mapcar 'cdr
          (vl-remove-if-not '(lambda (g) (= (car g) 1000))
                            (cdr (assoc app (cdr (assoc -3 (entget ename (list app)))))))))

;; Deletes every polyline or block tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun AD:DeleteTagged (xdApp xdTest / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE,INSERT") (list -3 (list xdApp)))))
    (progn
      (setq xdI 0)
      (repeat (sslength xdSS)
        (setq xdE (ssname xdSS xdI))
        (if (and (apply xdTest (list (AD:GetXdataStrings xdE xdApp)))
                 (not (vl-catch-all-error-p
                        (vl-catch-all-apply 'vla-Delete
                          (list (vlax-ename->vla-object xdE))))))
          (setq xdN (1+ xdN)))
        (setq xdI (1+ xdI)))))
  xdN)

;; ----------------------------------------------------------------------------
;; 3D. BLOCK BOX
;; Box of one INSERT as ((minX minY) (maxX maxY)) in WCS, or nil.
;; GetBoundingBox only; blocks are never exploded (few or no dynamic blocks).
;; ----------------------------------------------------------------------------
(defun AD:BlockBox (ename / mn mx)
  (if (not (vl-catch-all-error-p
             (vl-catch-all-apply 'vla-GetBoundingBox
               (list (vlax-ename->vla-object ename) 'mn 'mx))))
    (progn
      (setq mn (vlax-safearray->list mn)
            mx (vlax-safearray->list mx))
      (list (list (car mn) (cadr mn)) (list (car mx) (cadr mx))))))

;; ----------------------------------------------------------------------------
;; 4. ROUTING
;; Routes for AVConnect, following 1100 Uptown Audio.pdf: out, vertical, in.
;; A run is (fromKey toKey outPt inPt outBox inBox fromType toType); boxes come from
;; AD:BlockBox. equip is every selected block as (type box).
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. BOX HELPERS
;; ----------------------------------------------------------------------------
(defun AD:Left (b) (caar b))
(defun AD:Bottom (b) (cadar b))
(defun AD:Right (b) (caadr b))
(defun AD:Top (b) (cadadr b))

(defun AD:SourceP (typ) (if (member typ '("SOURCE" "PRO HOST")) T))

;; Boxes of the closet blocks (speakers nil) or of the speakers (speakers T).
(defun AD:Boxes (equip speakers)
  (mapcar 'cadr
          (vl-remove-if '(lambda (e) (or (not (cadr e)) (not (eq (= (car e) "SPEAKER") speakers)))) equip)))

;; Boxes in the same column (shared X) or the same row (shared Y) as b.
(defun AD:SameCol (b boxes)
  (vl-remove-if '(lambda (x) (or (> (AD:Left x) (AD:Right b)) (< (AD:Right x) (AD:Left b)))) boxes))
(defun AD:SameRow (b boxes)
  (vl-remove-if '(lambda (x) (or (> (AD:Bottom x) (AD:Top b)) (< (AD:Top x) (AD:Bottom b)))) boxes))

;; ----------------------------------------------------------------------------
;; 4B. RUN SHAPES
;; ----------------------------------------------------------------------------
;; "BACK" amp to amp, "FAN" amp to speaker, "LOOP" source past another block (Pro Host),
;; "SRC" source to the next column, "HUB" matrix to amp.
(defun AD:RunShape (run equip)
  (cond
    ((< (car (nth 3 run)) (car (nth 2 run))) "BACK")
    ((= (nth 7 run) "SPEAKER") "FAN")
    ((not (AD:SourceP (nth 6 run))) "HUB")
    ;; A closet block stands between the source and its target
    ((vl-some '(lambda (b) (and (> (AD:Left b) (AD:Right (nth 4 run)))
                                (< (AD:Right b) (AD:Left (nth 5 run)))))
              (AD:Boxes equip nil))
     "LOOP")
    (T "SRC")))

;; Where a FAN run reaches its speaker: (y turnX). turnX is nil when the way in is clear;
;; otherwise y is a lane below the row and turnX the vertical up to the speaker.
(defun AD:FanEntry (run equip / b row)
  (setq b   (nth 5 run)
        row (AD:SameRow b (AD:Boxes equip T)))
  (if (vl-some '(lambda (x) (< (AD:Right x) (AD:Left b))) row)
    (list (- (apply 'min (mapcar 'AD:Bottom row)) *AD:ROW-DROP*)
          (- (AD:Left b) *AD:TURN-IN*))
    (list (cadr (nth 3 run)) nil)))

;; ----------------------------------------------------------------------------
;; 4C. LANES
;; Numbers the verticals that share a gap so lines in port order don't cross.
;; gs: (id highestOutY lowestOutY inY) per line. Returns ((id . lane) ...), 0 = nearest
;; the outputs. A line that passes another line's output turns outside it.
;; ----------------------------------------------------------------------------
(defun AD:Lanes (gs / lanes rest)
  (setq gs    (vl-sort gs '(lambda (a b) (> (cadr a) (cadr b))))
        lanes (mapcar '(lambda (g) (cons (car g) 0)) gs))
  (repeat (length gs)
    (setq rest gs)
    (foreach a gs
      (setq rest (cdr rest))
      ;; b leaves below a
      (foreach b rest
        (cond
          ((< (- (nth 3 a) 2.0) (cadr b)) (AD:LaneAfter (car a) (car b)))
          ((> (+ (nth 3 b) 2.0) (caddr a)) (AD:LaneAfter (car b) (car a)))))))
  lanes)

;; Moves line a at least one lane outside line b. Sets AD:Lanes' lanes.
(defun AD:LaneAfter (a b / la lb)
  (setq la (assoc a lanes)
        lb (cdr (assoc b lanes)))
  (if (<= (cdr la) lb)
    (setq lanes (subst (cons a (1+ lb)) la lanes))))

;; X per lane between x0 and x1: ((id . x) ...). center T centers the lanes in the gap.
(defun AD:LaneX (lanes x0 x1 center / n step)
  (setq n    (if lanes (apply 'max (mapcar 'cdr lanes)) 0)
        step (if (> n 0) (max 0.0 (min *AD:TURN-STEP* (/ (- x1 x0) (float n)))) 0.0))
  (if center (setq x0 (+ x0 (max 0.0 (/ (- x1 x0 (* n step)) 2.0)))))
  (mapcar '(lambda (l) (cons (car l) (+ x0 (* (cdr l) step)))) lanes))

;; ----------------------------------------------------------------------------
;; 4D. ALL ROUTES
;; Returns (points joined) per run, in the order given. joined T = the line ends on
;; another line of the same merged run, not at the port. nil = both ends are one point.
;; ----------------------------------------------------------------------------
(defun AD:RouteRuns (runs equip / i recs fan back loop k out)
  ;; Records: (id run shape)
  (setq i -1)
  (setq recs (mapcar '(lambda (r) (list (setq i (1+ i)) r (AD:RunShape r equip))) runs))
  (setq fan  (AD:Shape recs "FAN")
        back (AD:Shape recs "BACK")
        out  (append (AD:GapRoutes (AD:Shape recs "SRC") *AD:TURN-OUT* *AD:TURN-OUT*)
                     (AD:GapRoutes (AD:Shape recs "HUB") *AD:HUB-OUT* *AD:HUB-IN*)
                     (AD:BackRoutes back equip)
                     (AD:FanRoutes fan back equip))
        k    0)
  (foreach r (AD:Shape recs "LOOP")
    (setq out (cons (list (car r) (AD:LoopRoute (cadr r) k equip) nil) out)
          k   (1+ k)))
  (mapcar '(lambda (r / p)
             (setq p (AD:CleanPts (cadr (assoc (car r) out))))
             (if (cdr p) (list p (caddr (assoc (car r) out)))))
          recs))

(defun AD:Shape (recs shape)
  (vl-remove-if-not '(lambda (r) (= (caddr r) shape)) recs))

;; pts without repeated points.
(defun AD:CleanPts (pts / out)
  (foreach p pts
    (if (not (and out (equal (car p) (caar out) 1e-6) (equal (cadr p) (cadar out) 1e-6)))
      (setq out (cons (list (car p) (cadr p) 0.0) out))))
  (reverse out))

;; Records grouped by from and to block: ((rec ...) ...), first-appearance order.
(defun AD:Merged (recs / key groups hit)
  (foreach r recs
    (setq key (list (car (cadr r)) (cadr (cadr r))))
    (setq groups (if (setq hit (assoc key groups))
                   (subst (append hit (list r)) hit groups)
                   (append groups (list (list key r))))))
  (mapcar 'cdr groups))

;; ----------------------------------------------------------------------------
;; 4E. ONE GAP: SOURCES TO MATRIX, MATRIX TO AMPS
;; ----------------------------------------------------------------------------
(defun AD:GapRoutes (recs padOut padIn / xs o p)
  (if recs
    (progn
      (setq xs (AD:LaneX
                 (AD:Lanes (mapcar '(lambda (r)
                                      (list (car r) (cadr (nth 2 (cadr r))) (cadr (nth 2 (cadr r)))
                                            (cadr (nth 3 (cadr r)))))
                                   recs))
                 (+ (apply 'max (mapcar '(lambda (r) (AD:Right (nth 4 (cadr r)))) recs)) padOut)
                 (- (apply 'min (mapcar '(lambda (r) (AD:Left (nth 5 (cadr r)))) recs)) padIn)
                 T))
      (mapcar '(lambda (r / x)
                 (setq o (nth 2 (cadr r))
                       p (nth 3 (cadr r))
                       x (cdr (assoc (car r) xs)))
                 (list (car r) (list o (list x (cadr o)) (list x (cadr p)) p) nil))
              recs))))

;; ----------------------------------------------------------------------------
;; 4F. AMPS TO SPEAKERS
;; Runs from one amp into one speaker share a vertical. The output farthest from the
;; speaker's Y draws the whole line; the others stop where they meet it.
;; ----------------------------------------------------------------------------
(defun AD:FanRoutes (recs back equip / groups i gs ent xs x0 x1 out ys x y p main)
  (if recs
    (progn
      (setq groups (AD:Merged recs)
            i      -1)
      ;; gs: (id high low inY turnX), one per speaker
      (foreach g groups
        (setq ent (AD:FanEntry (cadr (car g)) equip)
              ys  (mapcar '(lambda (r) (cadr (nth 2 (cadr r)))) g)
              gs  (append gs (list (list (setq i (1+ i)) (apply 'max ys) (apply 'min ys)
                                         (car ent) (cadr ent))))))
      ;; Amp to amp runs keep the verticals nearest the amps
      (setq x0 (+ (apply 'max (mapcar '(lambda (r) (AD:Right (nth 4 (cadr r)))) (append recs back)))
                  *AD:TURN-OUT*
                  (* *AD:TURN-STEP* (apply 'max (cons 0 (mapcar 'length (AD:Merged back))))))
            x1 (- (apply 'min (mapcar '(lambda (r) (AD:Left (nth 5 (cadr r)))) recs)) *AD:TURN-IN*)
            xs (AD:LaneX (AD:Lanes gs) x0 x1 nil)
            i  -1)
      (foreach g groups
        (setq ent  (assoc (setq i (1+ i)) gs)
              x    (cdr (assoc i xs))
              y    (nth 3 ent)
              main nil)
        (foreach r g
          (if (or (not main)
                  (> (abs (- (cadr (nth 2 (cadr r))) y)) (abs (- (cadr (nth 2 (cadr main))) y))))
            (setq main r)))
        (foreach r g
          (setq p   (nth 2 (cadr r))
                out (cons
                      (cond
                        ((eq r main)
                         (list (car r)
                               (append (list p (list x (cadr p)) (list x y))
                                       (if (nth 4 ent)
                                         (list (list (nth 4 ent) y)
                                               (list (nth 4 ent) (cadr (nth 3 (cadr r))))))
                                       (list (nth 3 (cadr r))))
                               nil))
                        ;; Between the main output and the speaker: meets the vertical
                        ((>= (* (- (cadr (nth 2 (cadr main))) y) (- (cadr p) y)) 0.0)
                         (list (car r) (list p (list x (cadr p))) T))
                        ;; On the other side: runs along the vertical to the way in
                        (T (list (car r) (list p (list x (cadr p)) (list x y)) T)))
                      out))))
      out)))

;; ----------------------------------------------------------------------------
;; 4G. AMP TO AMP
;; Out right, down, back left just above the target, down, right into the input. Runs
;; into the same input meet just before it.
;; ----------------------------------------------------------------------------
(defun AD:BackRoutes (recs equip / closet box xr top above gap n k p o x1 x2 y first out)
  (setq closet (AD:Boxes equip nil))
  (foreach g (AD:Merged recs)
    ;; Lowest output first: it takes the inside vertical and the upper lane
    (setq g     (vl-sort g '(lambda (a b) (< (cadr (nth 2 (cadr a))) (cadr (nth 2 (cadr b))))))
          box   (nth 5 (cadr (car g)))
          xr    (apply 'max (mapcar 'AD:Right (cons (nth 4 (cadr (car g)))
                                                    (AD:SameCol (nth 4 (cadr (car g))) closet))))
          top   (AD:Top box)
          above (vl-remove-if '(lambda (b) (< (AD:Bottom b) top)) (AD:SameCol box closet))
          gap   (if above (- (apply 'min (mapcar 'AD:Bottom above)) top) *AD:HUB-IN*)
          n     (length g)
          k     0
          first nil)
    (foreach r g
      (setq o  (nth 2 (cadr r))
            p  (nth 3 (cadr r))
            x1 (+ xr *AD:TURN-OUT* (* k *AD:TURN-STEP*))
            x2 (+ (- (AD:Left box) *AD:BACK-STUB*) (* k *AD:TURN-STEP*))
            y  (+ top (* gap (/ (float (- n k)) (1+ n)))))
      (setq out (cons (if (and first (equal p first 1e-6))
                        (list (car r) (list o (list x1 (cadr o)) (list x1 y) (list x2 y) (list x2 (cadr p))) T)
                        (list (car r) (list o (list x1 (cadr o)) (list x1 y) (list x2 y) (list x2 (cadr p)) p) nil))
                      out))
      (if (not first) (setq first p))
      (setq k (1+ k))))
  out)

;; ----------------------------------------------------------------------------
;; 4H. PRO HOST LOOP
;; Out, down below the sources, left around them, over the top, down and in. Each extra
;; loop (k) sits one step farther out.
;; ----------------------------------------------------------------------------
(defun AD:LoopRoute (run k equip / o p closet col d x1 yb xl yt xr)
  (setq o      (nth 2 run)
        p      (nth 3 run)
        closet (AD:Boxes equip nil)
        col    (cons (nth 4 run) (AD:SameCol (nth 4 run) closet))
        d      (* k *AD:TURN-STEP*)
        x1     (+ (apply 'max (mapcar 'AD:Right col)) *AD:TURN-OUT* d)
        yb     (- (apply 'min (mapcar 'AD:Bottom col)) *AD:LOOP-OUT* d)
        xl     (- (apply 'min (mapcar 'AD:Left col)) *AD:LOOP-OUT* d)
        yt     (+ (apply 'max (mapcar 'AD:Top (cons (nth 5 run) closet))) *AD:LOOP-OUT* d)
        xr     (- (AD:Left (nth 5 run)) *AD:LOOP-IN* d))
  (list o (list x1 (cadr o)) (list x1 yb) (list xl yb) (list xl yt) (list xr yt) (list xr (cadr p)) p))

;; ----------------------------------------------------------------------------
;; 5. AVGRID AND AVCONNECT INPUT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. LOOKUPS
;; Signal -> layer, TYPE -> full block name, fixed lists by model, whole numbers.
;; ----------------------------------------------------------------------------
(defun AD:LayerForSignal (sig)
  (AD:LayerOrCurrent (cdr (assoc (strcase (if sig sig "")) *AD:SIGNAL-LAYERS*))))

;; Full block name for a TYPE ("SOURCE" -> "AV - SOURCE"), or nil when not listed.
(defun AD:BlockFor (kind / w)
  (if (setq w (cdr (assoc (strcase (if kind kind "")) *AD:BLOCKS*)))
    (AD:BlockName w)))

;; Outputs of a speaker group on an amp model: (2 3), or nil.
(defun AD:GroupOuts (model group)
  (cdr (assoc group (cdr (assoc model *AD:GROUPS*)))))

;; Pill text for output num of an amp model, or nil.
(defun AD:OutPill (model num)
  (cdr (assoc num (cdr (assoc model *AD:OUT-PILLS*)))))

;; Model in a block name's last parentheses: "B&W CDA-2HD" for "AV - AMP (B&W CDA-2HD)", or "".
(defun AD:ModelOf (name / p)
  (if (and (setq p (vl-string-position (ascii "(") name nil T))
           (= (substr name (strlen name)) ")"))
    (strcase (substr name (+ p 2) (- (strlen name) p 2)))
    ""))

;; Whole number above 0 from text, or nil.
(defun AD:PosInt (s / n)
  (if (and s (setq n (distof s 2)) (> n 0) (equal n (fix n) 1e-9)) (fix n)))

;; ----------------------------------------------------------------------------
;; 5B. WORKBOOK READER
;; AD:ReadWorkbook picks an xlsx and reads its Audio and Speakers tabs through Excel.
;; Returns (closetName audioRows speakerRows); a row is (rowNum ("HEADER" . "value") ...).
;; Read cells with AD:Col. Headers are on *AD:HEADER-ROW*; data stops at the first blank
;; row. Returns nil on cancel or error. Excel is always closed.
;; ----------------------------------------------------------------------------
;; One cell variant as a trimmed string. Whole numbers lose the ".0".
(defun AD:CellStr (v)
  (setq v (vlax-variant-value v))
  (cond
    ((= (type v) 'STR) (vl-string-trim " \t" v))
    ((and (numberp v) (< (abs v) 2147483647) (equal v (fix v) 1e-9)) (itoa (fix v)))
    ((numberp v) (vl-princ-to-string v))
    (T "")))

;; (closetName row ...) of one tab. closetName is the cell right of CLOSET NAME above the
;; headers, or nil. Missing headers in need are warned.
(defun AD:SheetRows (ws name need / rng v r hdrs rows done closet hit)
  (setq rng (vlax-get-property ws 'UsedRange)
        v   (vlax-variant-value (vlax-get-property rng 'Value2))
        r   (vlax-get rng 'Row))
  ;; A single used cell is not an array: no data
  (if (= (type v) 'SAFEARRAY)
    (foreach cells (mapcar '(lambda (row) (mapcar 'AD:CellStr row)) (vlax-safearray->list v))
      (cond
        (done)
        ((< r *AD:HEADER-ROW*)
         (if (setq hit (cdr (member *AD:CLOSET-LABEL* (mapcar 'strcase cells))))
           (setq closet (car hit))))
        ((= r *AD:HEADER-ROW*) (setq hdrs (mapcar 'strcase cells)))
        ((not (vl-remove "" cells)) (setq done T))
        (T (setq rows (cons (cons r (mapcar 'cons hdrs cells)) rows))))
      (setq r (1+ r))))
  (foreach h need
    (if (not (member h hdrs))
      (princ (strcat "\nWarning: tab " name " has no " h " column."))))
  (vlax-release-object rng)
  (cons closet (reverse rows)))

;; Tab named name in wb, any case, or nil.
(defun AD:FindSheet (wb name / hit)
  (vlax-for ws (vlax-get-property wb 'Worksheets)
    (if (= (strcase (vl-string-trim " " (vlax-get-property ws 'Name))) name)
      (setq hit (vlax-get-property ws 'Name))))
  (if hit (vlax-get-property (vlax-get-property wb 'Worksheets) 'Item hit)))

;; Reads both tabs, or prints which one is missing and returns nil.
(defun AD:ReadTabs (wb / aud spk a s)
  (setq aud (AD:FindSheet wb *AD:AUDIO-TAB*)
        spk (AD:FindSheet wb *AD:SPEAKER-TAB*))
  (cond
    ((not aud) (princ (strcat "\nThis workbook has no " *AD:AUDIO-TAB* " tab.")) nil)
    ((not spk) (princ (strcat "\nThis workbook has no " *AD:SPEAKER-TAB* " tab.")) nil)
    (T
     (setq a (AD:SheetRows aud *AD:AUDIO-TAB* *AD:AUDIO-COLS*)
           s (AD:SheetRows spk *AD:SPEAKER-TAB* *AD:SPEAKER-COLS*))
     (vlax-release-object aud)
     (vlax-release-object spk)
     (list (if (member (car a) '(nil "")) *AD:CLOSET-NAME* (car a)) (cdr a) (cdr s)))))

(defun AD:ReadWorkbook (/ path xl wb res)
  (if (setq path (getfiled "Select audio workbook" "" "xlsx" 0))
    (if (not (setq xl (vlax-create-object "Excel.Application")))
      (princ "\nCould not start Excel.")
      (progn
        ;; Own Excel instance, so quitting it never closes the user's workbooks
        (vlax-put-property xl 'DisplayAlerts :vlax-false)
        (setq wb (vl-catch-all-apply 'vlax-invoke-method
                   (list (vlax-get-property xl 'Workbooks) 'Open path 0 :vlax-true)))
        (if (vl-catch-all-error-p wb)
          (progn
            (setq wb nil)
            (princ (strcat "\nCould not open " path)))
          (progn
            (setq res (vl-catch-all-apply 'AD:ReadTabs (list wb)))
            (if (vl-catch-all-error-p res)
              (progn
                (princ (strcat "\nError reading the workbook: " (vl-catch-all-error-message res)))
                (setq res nil)))))
        ;; Close without saving, quit and release in reverse order
        (if wb
          (progn
            (vl-catch-all-apply 'vlax-invoke-method (list wb 'Close :vlax-false))
            (vlax-release-object wb)))
        (vl-catch-all-apply 'vlax-invoke-method (list xl 'Quit))
        (vlax-release-object xl)
        (gc))))
  res)

;; Trimmed text under header hdr (ALL CAPS) in row, "" when blank or missing.
(defun AD:Col (row hdr) (cond ((cdr (assoc hdr (cdr row)))) ("")))

;; Last line: set only when the whole file has loaded
(setq *AD:LOADED* T)
