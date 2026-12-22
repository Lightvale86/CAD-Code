;; NetCommon.lsp: network settings and shared functions used by NetGrid and NetConnect.
;; Sections are grouped by the commands that call them.

(vl-load-com)
(setq *ND:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the network commands, grouped by who reads them.
;; ----------------------------------------------------------------------------
;; NetGrid and NetConnect
(setq *ND:PREFIX* "NET") ; Every block name is "<PREFIX> - <WORD>" (ND:BlockName)
;; Device type -> block word (ALL CAPS). Hubs are found by DEVICE MODEL (ND:HubBlock).
(setq *ND:BLOCKS*
  '(
    ("MODEM"       . "MODEM")
    ("DEVICE"      . "DEVICE")
    ("WIFI DEVICE" . "WIFI DEVICE") ; a DEVICE row whose uplink is WIFI
    ("WIFI"        . "WIFI")        ; bubble beside each WiFi device
   )
)
(setq *ND:PILL-WORD* "TAG")    ; Pill block word (NET - TAG) at each end of a run
(setq *ND:INFO-APP* "NETGRID") ; Xdata app on placed blocks (type location) and frames (FRAME title), read by NetConnect
;; Signal word (SRC_n's third part) -> template layer. Missing layers use the current layer.
(setq *ND:SIGNAL-LAYERS*
  '(
    ("PORT" . "Network") ; switch and router outputs
    ("LAN"  . "Network") ; modem output
    ("POE"  . "POE")     ; rows marked POE on the sheet, in place of the output tag's word
   )
)
;; Hub models drawn as the AVB switch: bottom right of the closet, devices outside the
;; frame, and pills with no line on the uplink.
(setq *ND:AVB-MODELS* '("SAVANT MOTU"))
(setq *ND:ISP-TEXT* "TO ISP WAN") ; Text above the modem; NetGrid places it, NetConnect runs a line to it

;; NetGrid only
(setq *ND:HEADER-ROW* 2) ; Row 1 holds table titles; headers on row 2, data from row 3
(setq *ND:NEED-COLS* '("TYPE" "DEVICE NAME" "NETWORK UPLINK" "NETWORK PORT")) ; warned when missing
(setq *ND:BANK-TITLE* "ROOM BANK")         ; Title over the room table; its column headers sit one row below
(setq *ND:CLOSET-NAME* "EQUIPMENT CLOSET") ; Closet frame title; zones starting with it go in the closet
(setq *ND:WIFI-UPLINK* "WIFI")             ; NETWORK UPLINK of a wireless device
(setq *ND:POE-MARK* "POE")                 ; POE column value, and the signal stored in SRC_n
(setq *ND:SKIP-MODELS* '("LUTRON"))        ; Models starting with these are never drawn or listed

;; NetConnect only
(setq *ND:XDATA-APP* "NETCONNECT") ; Xdata app that tags NETCONNECT lines and pills
;; Hub model -> pill text used in place of its DEVICE NAME
(setq *ND:PILL-NAMES* '(("SAVANT MOTU" . "MOTU SWITCH")))
;; Routing, in inches (Section 4)
(setq *ND:VERT-STEP* 5.0)   ; Widest step between a switch's verticals
(setq *ND:VERT-CLEAR* 12.0) ; Switch pills to the nearest vertical (router lines run here)
(setq *ND:AVB-CLEAR* 5.0)   ; Closet frame to the nearest vertical from an AVB switch
(setq *ND:LANE-STEP* 6.0)   ; Widest step between lines sharing a gap
(setq *ND:LINE-CLEAR* 1.0)  ; Closest a line passes a block or another room's frame
(setq *ND:MIN-GAP* 1.0)     ; Narrowest gap a line may use
(setq *ND:HUB-STEP* 3.0)    ; Step between the router's lines
(setq *ND:HUB-DROP* 7.0)    ; Bottom of a switch down to a router line passing under it
(setq *ND:LOOP-X* 6.0)      ; Modem and router to the loop on their left

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL NETWORK COMMANDS
;; Layer fallback, block names and handles. Called by NetGrid, NetConnect
;; and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun ND:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals.
(defun ND:EffName (ename)
  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))

;; Handle string of an ename.
(defun ND:Handle (ename)
  (cdr (assoc 5 (entget ename))))

;; Ename for a saved handle, or nil when the handle is nil or the entity is deleted.
(defun ND:LiveEnt (handle / e)
  (if (and handle (setq e (handent handle)) (entget e)) e))

;; Full block name for a word: "DEVICE" -> "NET - DEVICE".
(defun ND:BlockName (word)
  (strcat (strcase *ND:PREFIX*) " - " (strcase word)))

;; Block in the drawing named "NET - <WORD> (<MODEL>)" for model, or nil.
;; Plain string compares, since # . * ? are wildcards in wcmatch.
(defun ND:HubBlock (model / pre end blk name hit)
  (if (and model (/= (setq model (strcase (vl-string-trim " \t" model))) ""))
    (progn
      (setq pre (strcat (strcase *ND:PREFIX*) " - ")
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
;; Saves *error*, installs ND:CmdError and starts an undo mark.
(defun ND:StartCmd (cmdName)
  (setq olderr   *error*
        *ND:CMD* cmdName
        *error*  ND:CmdError)
  (vla-StartUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
  (setq markStarted T))

;; Ends the open undo mark, restores *error*, and prints the error unless cancelled.
(defun ND:CmdError (msg)
  (if markStarted
    (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object))))
  (setq markStarted nil
        *error*     olderr)
  (if (not (member msg '("Function cancelled" "quit / exit abort")))
    (princ (strcat "\n" *ND:CMD* " Error: " msg)))
  (princ))

;; Ends the undo mark and restores *error*. Does nothing if ND:StartCmd never ran.
(defun ND:EndCmd ()
  (if markStarted
    (progn
      (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
      (setq markStarted nil
            *error*     olderr))))

;; ----------------------------------------------------------------------------
;; 3. SHARED BY NETGRID AND NETCONNECT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. PORT READING
;; ND:ParseTag splits a port tag P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n.
;; ND:BuildBlockCache returns an inserted block's ports as (side num signal pt tag), pt in WCS.
;; ----------------------------------------------------------------------------
;; ("OUT" 9 "PORT") for "P_PORT_OUT_9", or nil when tag is not a numbered port.
;; Underscores in the signal become spaces.
(defun ND:ParseTag (tag / p num rest side)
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

;; Ports of one INSERT: ("OUT" 9 "PORT" pt "P_PORT_OUT_9") per port tag, in attribute order.
(defun ND:BuildBlockCache (ename / obj att tag port ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (if (setq port (ND:ParseTag tag))
        (setq ad (entget (vlax-vla-object->ename att))
              ;; Left/baseline uses the insertion point; other justifications use the alignment point
              pt (cdr (assoc (if (and (member (cdr (assoc 72 ad)) '(nil 0))
                                      (member (cdr (assoc 74 ad)) '(nil 0))) 10 11) ad))
              ports (cons (append port (list (trans pt (cdr (assoc 210 ad)) 0) tag))
                          ports)))))
  (reverse ports))

;; ----------------------------------------------------------------------------
;; 3B. POLYLINE
;; Draws a lightweight polyline through WCS points on layerName, color ByLayer.
;; ----------------------------------------------------------------------------
(defun ND:CreateLWPolyline (space pts layerName / flatPts sa pline)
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
(defun ND:PutXdata (ename app strings)
  (regapp app) ; returns nil if already registered, which is fine
  (entmod
    (append (entget ename)
            (list (list -3 (cons app (mapcar '(lambda (s) (cons 1000 s)) strings)))))))

;; Returns app's 1000 strings on ename in order, or nil when untagged.
(defun ND:GetXdataStrings (ename app)
  (mapcar 'cdr
          (vl-remove-if-not '(lambda (g) (= (car g) 1000))
                            (cdr (assoc app (cdr (assoc -3 (entget ename (list app)))))))))

;; Deletes every polyline or block tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun ND:DeleteTagged (xdApp xdTest / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE,INSERT") (list -3 (list xdApp)))))
    (progn
      (setq xdI 0)
      (repeat (sslength xdSS)
        (setq xdE (ssname xdSS xdI))
        (if (and (apply xdTest (list (ND:GetXdataStrings xdE xdApp)))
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
(defun ND:BlockBox (ename / mn mx)
  (if (not (vl-catch-all-error-p
             (vl-catch-all-apply 'vla-GetBoundingBox
               (list (vlax-ename->vla-object ename) 'mn 'mx))))
    (progn
      (setq mn (vlax-safearray->list mn)
            mx (vlax-safearray->list mx))
      (list (list (car mn) (cadr mn)) (list (car mx) (cadr mx))))))

;; ----------------------------------------------------------------------------
;; 3E. PLACED ITEMS
;; Boxes of everything NETGRID tagged in model space: "INSERT" for devices,
;; "LWPOLYLINE" for the closet and room frames.
;; ----------------------------------------------------------------------------
(defun ND:TaggedBoxes (etype / ss i box out)
  (if (setq ss (ssget "_X" (list (cons 0 etype) '(410 . "Model") (list -3 (list *ND:INFO-APP*)))))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (if (setq box (ND:BlockBox (ssname ss i)))
          (setq out (cons box out)))
        (setq i (1+ i)))))
  out)

;; Smallest box holding a and b (either may be nil).
(defun ND:JoinBox (a b)
  (cond
    ((not a) b)
    ((not b) a)
    (T (list (mapcar 'min (car a) (car b)) (mapcar 'max (cadr a) (cadr b))))))

;; Value under key in an item (NAME (key . value) ...), or nil.
(defun ND:Get (item key) (cdr (assoc key (cdr item))))

;; item with key set to val.
(defun ND:Put (item key val) (cons (car item) (cons (cons key val) (cdr item))))

;; ----------------------------------------------------------------------------
;; 4. ROUTING
;; A run is (n (key . value) ...), built by NetConnect: FROM (hub handle), OP and IP (output
;; and input points), FB and TB (hub and device boxes), AVB (T from an AVB switch).
;; ND:RouteRuns returns (n pt pt ...) per run. The functions in this section read its
;; frames, blocks (boxes to stay clear of) and pz (length a pill needs beside a port).
;; ----------------------------------------------------------------------------
(defun ND:RouteRuns (runs frames blocks pz / kind box loops hubs devs)
  (foreach r runs
    (setq kind (ND:RunKind r))
    (cond
      ((= kind "LOOP") (setq loops (cons r loops)))
      ((= kind "HUB")  (setq hubs (cons r hubs)))
      (T               (setq devs (cons r devs)))))
  ;; An AVB switch and its devices count as one box, so no other line runs between them
  (foreach grp (ND:ByHub (vl-remove-if-not '(lambda (r) (ND:Get r "AVB")) devs))
    (setq box (ND:Get (car grp) "FB"))
    (foreach r grp (setq box (ND:JoinBox box (ND:Get r "TB"))))
    (setq blocks (cons box blocks)))
  (append (mapcar 'ND:LoopRoute loops)
          (apply 'append (mapcar 'ND:HubRoutes (ND:ByHub (ND:TopDown hubs))))
          (ND:DeviceRoutes (ND:TopDown devs))))

;; LOOP: both ports on the left (modem to router). HUB: both on the right (switch port 1).
(defun ND:RunKind (run / o i)
  (setq o (ND:OnRight (ND:Get run "OP") (ND:Get run "FB"))
        i (ND:OnRight (ND:Get run "IP") (ND:Get run "TB")))
  (cond ((and o i) "HUB")
        ((or o i) "DEVICE")
        (T "LOOP")))

;; ----------------------------------------------------------------------------
;; 4A. ROUTING HELPERS
;; ----------------------------------------------------------------------------
;; T when pt is on the right half of box.
(defun ND:OnRight (pt box) (> (car pt) (/ (+ (caar box) (caadr box)) 2.0)))

;; Frame holding box's center, or nil.
(defun ND:FrameOf (box / x y)
  (setq x (/ (+ (caar box) (caadr box)) 2.0)
        y (/ (+ (cadar box) (cadadr box)) 2.0))
  (vl-some '(lambda (f) (if (and (< (caar f) x (caadr f)) (< (cadar f) y (cadadr f))) f)) frames))

;; T when a and b are the same box.
(defun ND:SameBox (a b) (and a b (equal a b 1e-3)))

;; Runs by hub from the top down, then by port from the top down.
(defun ND:TopDown (runs)
  (vl-sort runs
           '(lambda (a b / ta tb)
              (setq ta (cadadr (ND:Get a "FB"))
                    tb (cadadr (ND:Get b "FB")))
              (if (equal ta tb 1e-3)
                (> (cadr (ND:Get a "OP")) (cadr (ND:Get b "OP")))
                (> ta tb)))))

;; Runs split into one list per hub, order kept.
(defun ND:ByHub (runs / h g out)
  (foreach r runs
    (setq h   (ND:Get r "FROM")
          g   (assoc h out)
          out (if g
                (subst (append g (list r)) g out)
                (append out (list (list h r))))))
  (mapcar 'cdr out))

;; Vertical order that keeps lines from crossing. spans are (n y1 y2), turning from y1 to y2.
;; Going up, the top line is farthest left; going down, the top line is farthest right. Ups and
;; downs share slots unless they would overlap. Returns (slotCount (n . slot) ...), slot 0 on the left.
(defun ND:Slots (spans / ups downs total i out)
  (setq spans (vl-sort spans '(lambda (a b) (> (cadr a) (cadr b))))
        ups   (vl-remove-if-not '(lambda (s) (> (- (caddr s) (cadr s)) 1e-3)) spans)
        downs (vl-remove-if-not '(lambda (s) (> (- (cadr s) (caddr s)) 1e-3)) spans)
        total (if (vl-some '(lambda (u)
                              (vl-some '(lambda (d) (and (< (cadr u) (cadr d)) (> (caddr u) (caddr d)))) downs))
                           ups)
                (+ (length ups) (length downs))
                (max (length ups) (length downs)))
        i     0)
  (foreach u ups
    (setq out (cons (cons (car u) i) out)
          i   (1+ i)))
  (setq i (1- total))
  (foreach d downs
    (setq out (cons (cons (car d) i) out)
          i   (1- i)))
  (cons total out))

;; pts without repeated neighbors.
(defun ND:CleanPts (pts / out)
  (foreach p pts
    (setq p (list (car p) (cadr p)))
    (if (not (and out (equal p (car out) 1e-3))) (setq out (cons p out))))
  (reverse out))

;; ----------------------------------------------------------------------------
;; 4B. HUB TO HUB
;; ----------------------------------------------------------------------------
;; Modem to router: out left, down, in from the left.
(defun ND:LoopRoute (run / o i x)
  (setq o (ND:Get run "OP")
        i (ND:Get run "IP")
        x (- (min (caar (ND:Get run "FB")) (caar (ND:Get run "TB"))) *ND:LOOP-X*))
  (cons (car run) (ND:CleanPts (list o (list x (cadr o)) (list x (cadr i)) i))))

;; Blocks in tb's column between the bottom of fb and the top of tb, top one first.
(defun ND:Between (fb tb)
  (vl-sort (vl-remove-if-not '(lambda (b) (and (< (caar b) (caadr tb))
                                               (> (caadr b) (caar tb))
                                               (< (cadadr b) (+ (cadar fb) 1e-3))
                                               (> (cadar b) (- (cadadr tb) 1e-3))))
                             blocks)
           '(lambda (a b) (> (cadadr a) (cadadr b)))))

;; One hub's runs into other hubs' port 1, top port first. With nothing between: out right, down,
;; in from the right. Otherwise back left above the first block between, down the left side,
;; back right above the target, then down and in.
(defun ND:HubRoutes (runs / n i j low right bet fb tb o p fr x y xl yl xf m out)
  (setq n     (length runs)
        i     0
        j     0
        low   (length (vl-remove-if-not '(lambda (r) (ND:Between (ND:Get r "FB") (ND:Get r "TB"))) runs))
        right (apply 'max (append (mapcar '(lambda (r) (caadr (ND:Get r "FB"))) runs)
                                  (mapcar '(lambda (r) (caadr (ND:Get r "TB"))) runs))))
  (foreach r runs
    (setq fb  (ND:Get r "FB")
          tb  (ND:Get r "TB")
          o   (ND:Get r "OP")
          p   (ND:Get r "IP")
          bet (ND:Between fb tb)
          ;; Top port on the outside
          x   (+ right pz (* (- n 1 i) *ND:HUB-STEP*))
          i   (1+ i))
    (if (not bet)
      (setq out (cons (cons (car r) (ND:CleanPts (list o (list x (cadr o)) (list x (cadr p)) p))) out))
      (progn
        ;; Later ports turn higher and run farther left
        (setq j  (1+ j)
              m  (/ (float j) (1+ low))
              fr (ND:FrameOf fb)
              xl (apply 'min (mapcar 'caar (cons fb (cons tb bet))))
              xf (if fr (caar fr) (- xl 20.0))
              xl (- xl (* m (- xl xf)))
              y  (cadadr (car bet))
              y  (+ y (* m (- (cadar fb) y)))
              yl (cadar (last bet))
              yl (- yl (min *ND:HUB-DROP* (/ (- yl (cadadr tb)) 2.0)))
              out (cons (cons (car r)
                              (ND:CleanPts (list o (list x (cadr o)) (list x y) (list xl y) (list xl yl)
                                                 (list (+ right pz) yl) (list (+ right pz) (cadr p)) p)))
                        out)))))
  out)

;; ----------------------------------------------------------------------------
;; 4C. SWITCH TO DEVICE
;; Out right to X1, up or down to LANE, right to X2, up or down to the device, then in. A line
;; with a clear path has its lane level with the device and needs no X2.
;; ----------------------------------------------------------------------------
(defun ND:DeviceRoutes (runs)
  (mapcar 'ND:DevicePts (ND:SetX2 (ND:SetX1 (ND:SpreadLanes (ND:SetLanes runs))))))

(defun ND:DevicePts (run / o p x1 x2 y)
  (setq o  (ND:Get run "OP")
        p  (ND:Get run "IP")
        y  (ND:Get run "LANE")
        x1 (ND:Get run "X1")
        x2 (ND:Get run "X2"))
  (cons (car run)
        (ND:CleanPts
          (append (list o)
                  (if x1 (list (list x1 (cadr o)) (list x1 y)))
                  (if x2 (list (list x2 y) (list x2 (cadr p))))
                  (list p)))))

;; ----------------------------------------------------------------------------
;; 4D. LANES
;; LANE is the height a line crosses the closet and rooms at. Lanes follow port order from
;; the top down, which decides whether a line passes above or below its room.
;; ----------------------------------------------------------------------------
;; Heights blocked between run's hub and x: (low high) per block, and per other room when rooms is T.
(defun ND:Walls (run x rooms / fb tb hub skip)
  (setq fb   (ND:Get run "FB")
        tb   (ND:Get run "TB")
        hub  (caadr fb)
        skip (list fb tb (ND:FrameOf fb) (ND:FrameOf tb)))
  (mapcar '(lambda (b) (list (- (cadar b) *ND:LINE-CLEAR*) (+ (cadadr b) *ND:LINE-CLEAR*)))
          (vl-remove-if '(lambda (b)
                           (or (>= (caar b) x)
                               (<= (caadr b) hub)
                               (vl-some '(lambda (s) (ND:SameBox s b)) skip)))
                        (if rooms (append frames blocks) blocks))))

;; Open bands (low high) left between walls.
(defun ND:Bands (walls / y out)
  (setq y -1e9)
  (foreach w (vl-sort walls '(lambda (a b) (< (car a) (car b))))
    (if (> (car w) y) (setq out (cons (list y (car w)) out)))
    (setq y (max y (cadr w))))
  (cons (list y 1e9) out))

;; Part of a band between lo and hi that is nearest to y, or nil when none is wide enough.
(defun ND:PickBand (bands lo hi y / b1 b2 d best bestd)
  (foreach b bands
    (setq b1 (max lo (car b))
          b2 (min hi (cadr b)))
    (if (> (- b2 b1) *ND:MIN-GAP*)
      (progn
        (setq d (max 0.0 (- b1 y) (- y b2)))
        (if (or (not best) (< d bestd))
          (setq best  (list b1 b2)
                bestd d)))))
  best)

;; Band for a run whose straight path is blocked, kept between the lanes above (hi) and below (lo).
;; It passes through a room only when no gap keeps the port order; it never touches a block.
(defun ND:BandFor (run lo hi / x y around)
  (setq x      (cadr (ND:TurnGap run))
        y      (cadr (ND:Get run "IP"))
        around (ND:Bands (ND:Walls run x T)))
  ;; if, not and: and returns T instead of the band
  (cond
    ((if (< lo hi) (ND:PickBand around lo hi y)))
    ((if (< lo hi) (ND:PickBand (ND:Bands (ND:Walls run x nil)) lo hi y)))
    (T (ND:PickBand around -1e9 1e9 y))))

;; Adds LANE to runs with a clear path (always for an AVB switch) and BAND to the rest.
(defun ND:SetLanes (runs / r y hi lo band out)
  (setq runs (mapcar '(lambda (r)
                        (setq y (cadr (ND:Get r "IP")))
                        (if (or (ND:Get r "AVB")
                                (not (vl-some '(lambda (w) (< (car w) y (cadr w)))
                                              (ND:Walls r (car (ND:Get r "IP")) T))))
                          (ND:Put r "LANE" y)
                          r))
                     runs)
        hi   1e9)
  (while runs
    (setq r    (car runs)
          runs (cdr runs))
    (if (ND:Get r "LANE")
      (setq hi (ND:Get r "LANE"))
      (setq lo   (vl-some '(lambda (q) (ND:Get q "LANE")) runs)
            band (ND:BandFor r (if lo lo -1e9) hi)
            hi   (cadr band)
            r    (ND:Put r "BAND" band)))
    (setq out (cons r out)))
  (reverse out))

;; Spreads the runs sharing a band evenly across it, top port on top. A band wider than
;; needed is filled from the side nearest the devices.
(defun ND:SpreadLanes (runs / band hit groups g rs lo hi n span mid top i lanes)
  (foreach r runs
    (if (setq band (ND:Get r "BAND"))
      (progn
        ;; A group is (low high run ...), last run first
        (setq hit (vl-some '(lambda (q)
                              (if (> (- (min (cadr q) (cadr band)) (max (car q) (car band)))
                                     (* *ND:MIN-GAP* (length q)))
                                q))
                           groups))
        (setq groups
          (if hit
            (subst (append (list (max (car hit) (car band)) (min (cadr hit) (cadr band)) r) (cddr hit))
                   hit groups)
            (append groups (list (list (car band) (cadr band) r))))))))
  (foreach g groups
    (setq lo   (car g)
          hi   (cadr g)
          rs   (reverse (cddr g))
          n    (length rs)
          span (min (- hi lo) (* (1+ n) *ND:LANE-STEP*))
          mid  (/ (apply '+ (mapcar '(lambda (r) (cadr (ND:Get r "IP"))) rs)) n)
          top  (max (+ lo span) (min hi (+ mid (/ span 2.0))))
          i    0)
    (foreach r rs
      (setq i     (1+ i)
            lanes (cons (cons (car r) (- top (* i (/ span (1+ n))))) lanes))))
  (mapcar '(lambda (r) (if (ND:Get r "LANE") r (ND:Put r "LANE" (cdr (assoc (car r) lanes))))) runs))

;; ----------------------------------------------------------------------------
;; 4E. VERTICALS
;; X1 is stepped between a switch's pills and its closet devices, or from just outside the closet
;; for an AVB switch. X2 is spread across the gap left of the device's room.
;; ----------------------------------------------------------------------------
;; (left right) limits for X1 of a hub's runs.
(defun ND:X1Range (runs / r box fr lo hi)
  (setq r   (car runs)
        box (ND:Get r "FB")
        fr  (ND:FrameOf box))
  (if (ND:Get r "AVB")
    (setq lo (if fr (+ (caadr fr) *ND:AVB-CLEAR*) (+ (caadr box) pz))
          hi (max (+ lo 2.0) (- (apply 'min (mapcar '(lambda (q) (car (ND:Get q "IP"))) runs)) pz)))
    (progn
      ;; Nearest block to the right in the same frame
      (foreach b blocks
        (if (and (> (caar b) (caadr box)) (ND:SameBox fr (ND:FrameOf b)))
          (setq hi (if hi (min hi (caar b)) (caar b)))))
      (setq hi (cond (hi (- hi pz))
                     (fr (- (caadr fr) *ND:VERT-STEP*))
                     (T (+ (caadr box) pz 60.0)))
            lo (min (+ (caadr box) pz *ND:VERT-CLEAR*) (- hi *ND:VERT-STEP*)))))
  (list lo hi))

(defun ND:SetX1 (runs / slots n rng step ys y1 y2 hits used shift s out)
  (foreach grp (ND:ByHub runs)
    (setq slots (ND:Slots (mapcar '(lambda (r) (list (car r) (cadr (ND:Get r "OP")) (ND:Get r "LANE"))) grp))
          n     (car slots)
          rng   (ND:X1Range grp)
          step  (min *ND:VERT-STEP* (/ (- (cadr rng) (car rng)) (float (max 1 (1- n)))))
          ys    (append (mapcar '(lambda (r) (cadr (ND:Get r "OP"))) grp)
                        (mapcar '(lambda (r) (ND:Get r "LANE")) grp))
          y1    (apply 'min ys)
          y2    (apply 'max ys)
          ;; A hub whose verticals overlap another hub's is shifted between them
          hits  (length (vl-remove-if-not '(lambda (u) (and (< (car u) y2) (> (cadr u) y1))) used))
          shift (/ (* step hits) (1+ hits))
          used  (cons (list y1 y2) used))
    (foreach r grp
      (setq s   (cdr (assoc (car r) (cdr slots)))
            out (cons (cond ((not s) r)
                            ((ND:Get r "AVB") (ND:Put r "X1" (+ (car rng) (* s step))))
                            (T (ND:Put r "X1" (- (cadr rng) (* (- n 1 s) step) shift))))
                      out))))
  (reverse out))

;; (left right) of the gap where run turns toward its device: left of the device's room, or
;; just left of its pill when it shares the hub's frame.
(defun ND:TurnGap (run / fr xl xr)
  (setq fr (ND:FrameOf (ND:Get run "TB"))
        xr (- (car (ND:Get run "IP")) pz))
  (if (and fr (not (ND:SameBox fr (ND:FrameOf (ND:Get run "FB")))))
    (progn
      (setq xr (min xr (caar fr)))
      (foreach f frames
        (if (< (caadr f) (+ (caar fr) 1e-3))
          (setq xl (if xl (max xl (caadr f)) (caadr f)))))))
  (if (or (not xl) (>= xl xr)) (setq xl (- xr 10.0)))
  (list xl xr))

(defun ND:SetX2 (runs / gap hit groups slots step xs)
  (foreach r runs
    (if (not (equal (ND:Get r "LANE") (cadr (ND:Get r "IP")) 1e-3))
      (setq gap    (ND:TurnGap r)
            hit    (vl-some '(lambda (g) (if (equal (car g) gap 1e-3) g)) groups)
            groups (if hit
                     (subst (append hit (list r)) hit groups)
                     (append groups (list (list gap r)))))))
  (foreach g groups
    (setq gap   (car g)
          slots (ND:Slots (mapcar '(lambda (r) (list (car r) (ND:Get r "LANE") (cadr (ND:Get r "IP")))) (cdr g)))
          step  (/ (- (cadr gap) (car gap)) (1+ (car slots))))
    (foreach s (cdr slots)
      (setq xs (cons (cons (car s) (+ (car gap) (* step (1+ (cdr s))))) xs))))
  (mapcar '(lambda (r / x) (if (setq x (cdr (assoc (car r) xs))) (ND:Put r "X2" x) r)) runs))

;; ----------------------------------------------------------------------------
;; 5. NETGRID AND NETCONNECT INPUT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 5A. LOOKUPS
;; Signal -> layer, TYPE -> full block name, whole numbers.
;; ----------------------------------------------------------------------------
(defun ND:LayerForSignal (sig)
  (ND:LayerOrCurrent (cdr (assoc (strcase (if sig sig "")) *ND:SIGNAL-LAYERS*))))

;; Full block name for a TYPE ("DEVICE" -> "NET - DEVICE"), or nil when not listed.
(defun ND:BlockFor (kind / w)
  (if (setq w (cdr (assoc (strcase (if kind kind "")) *ND:BLOCKS*)))
    (ND:BlockName w)))

;; Whole number above 0 from text, or nil.
(defun ND:PosInt (s / n)
  (if (and s (setq n (distof s 2)) (> n 0) (equal n (fix n) 1e-9)) (fix n)))

;; ----------------------------------------------------------------------------
;; 5B. WORKBOOK READER
;; ND:ReadWorkbook picks an xlsx, lists its sheets, asks which diagram sheet to
;; use and reads it through Excel (one COM call). Returns (sheetName bank row ...); a
;; row is (rowNum ("HEADER" . "value") ...), bank is from ND:RoomBank (nil without one).
;; Read cells with ND:Col. Returns nil on cancel or error. Excel is always closed.
;; ----------------------------------------------------------------------------
;; s with curly apostrophes made straight, so DAN'S BATH matches however it was typed.
;; Codes are Unicode (LISPSYS 1), then the older ANSI ones.
(defun ND:Straight (s / codes)
  (setq codes (vl-string->list s))
  (foreach c '(8216 8217 145 146) (setq codes (subst 39 c codes)))
  (vl-list->string codes))

;; One cell variant as a trimmed string. Whole numbers lose the ".0".
(defun ND:CellStr (v)
  (setq v (vlax-variant-value v))
  (cond
    ((= (type v) 'STR) (vl-string-trim " \t" (ND:Straight v)))
    ((and (numberp v) (< (abs v) 2147483647) (equal v (fix v) 1e-9)) (itoa (fix v)))
    ((numberp v) (vl-princ-to-string v))
    (T "")))

;; Used cells of ws as (rowNum "cell" ...) per row, or nil when empty.
(defun ND:SheetCells (ws / rng v r out)
  (setq rng (vlax-get-property ws 'UsedRange)
        v   (vlax-variant-value (vlax-get-property rng 'Value2))
        r   (vlax-get rng 'Row))
  ;; A single used cell is not an array: no data
  (if (= (type v) 'SAFEARRAY)
    (foreach row (vlax-safearray->list v)
      (setq out (cons (cons r (mapcar 'ND:CellStr row)) out)
            r   (1+ r))))
  (vlax-release-object rng)
  (reverse out))

;; n items of lst from position i (0 = first), fewer at the end of lst.
(defun ND:Slice (lst i n / out)
  (repeat i (setq lst (cdr lst)))
  (repeat n
    (if lst
      (setq out (cons (car lst) out)
            lst (cdr lst))))
  (reverse out))

;; (rowNum . column) of the room bank title, or nil. Column 0 is the first used column.
(defun ND:BankSpot (cells / c hit)
  (foreach r cells
    (if (and (not hit)
             (setq c (vl-position *ND:BANK-TITLE* (mapcar 'strcase (cdr r)))))
      (setq hit (cons (car r) c))))
  hit)

;; Room bank as (("ROOM" "ROOM") ...), one list per row, "" for an empty spot, in capitals.
;; One column per header under the title; the first row with every cell blank ends it.
(defun ND:RoomBank (cells spot / n names bank done)
  (if spot
    (foreach r cells
      (cond
        ((or done (<= (car r) (car spot))))
        ;; Column headers (LEFT, RIGHT): count them up to the first blank
        ((not n)
         (setq n (cond ((vl-position "" (ND:Slice (cdr r) (cdr spot) (length r))))
                       ((- (length (cdr r)) (cdr spot))))))
        ((not (vl-remove "" (setq names (ND:Slice (cdr r) (cdr spot) n)))) (setq done T))
        (T (setq bank (cons (mapcar 'strcase names) bank))))))
  (reverse bank))

;; Device rows by header (in capitals), from the columns left of the room bank only. Rows above
;; the headers are ignored, the first row with those columns blank ends the data, and missing
;; headers in need are warned.
(defun ND:SheetRows (cells spot name need / r row hdrs rows done)
  (foreach line cells
    (setq r   (car line)
          row (if spot (ND:Slice (cdr line) 0 (cdr spot)) (cdr line)))
    (cond
      (done)
      ((< r *ND:HEADER-ROW*))
      ((= r *ND:HEADER-ROW*) (setq hdrs (mapcar 'strcase row)))
      ((not (vl-remove "" row)) (setq done T))
      (T (setq rows (cons (cons r (mapcar 'cons hdrs row)) rows)))))
  (foreach h need
    (if (not (member h hdrs))
      (princ (strcat "\nWarning: sheet " name " has no " h " column."))))
  (reverse rows))

;; Sheet names of wb in tab order.
(defun ND:SheetNames (wb / names)
  (vlax-for ws (vlax-get-property wb 'Worksheets)
    (setq names (cons (vlax-get-property ws 'Name) names)))
  (reverse names))

;; Lists the sheets and returns the picked name; one sheet is used without asking. nil on cancel.
(defun ND:PickSheet (names / i n)
  (if (cdr names)
    (progn
      (setq i 0)
      (foreach s names (princ (strcat "\n  " (itoa (setq i (1+ i))) ". " s)))
      ;; Enter returns nil (cancel); initget 6 refuses zero and negatives
      (while (progn
               (initget 6)
               (and (setq n (getint (strcat "\nDiagram sheet number (1-" (itoa i) "): ")))
                    (> n i)))
        (princ "\nNo sheet with that number."))
      (if n (nth (1- n) names)))
    (car names)))

;; Picked sheet as (name bank row ...), or nil on cancel.
(defun ND:ReadPicked (wb / name ws cells spot)
  (if (setq name (ND:PickSheet (ND:SheetNames wb)))
    (progn
      (setq ws    (vlax-get-property (vlax-get-property wb 'Worksheets) 'Item name)
            cells (ND:SheetCells ws)
            spot  (ND:BankSpot cells))
      (vlax-release-object ws)
      (cons name (cons (ND:RoomBank cells spot)
                       (ND:SheetRows cells spot name *ND:NEED-COLS*))))))

(defun ND:ReadWorkbook (/ path xl wb res)
  (if (setq path (getfiled "Select network workbook" "" "xlsx" 0))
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
            (setq res (vl-catch-all-apply 'ND:ReadPicked (list wb)))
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
(defun ND:Col (row hdr) (cond ((cdr (assoc hdr (cdr row)))) ("")))

;; Last line: set only when the whole file has loaded
(setq *ND:LOADED* T)
