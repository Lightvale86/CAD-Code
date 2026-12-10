;;; ============================================================================
;;; AVSpeaker.lsp
;;; Command: AVSPEAKER
;;; Connects hub outputs to SPEAKER blocks.
;;; Connect: window the hub and speakers, then connect outputs to speaker inputs in one dialog.
;;; Redraw: rebuilds saved connections on selected speakers after moves.
;;; Needs AVCommon.lsp loaded: it reuses that file's settings, block reading,
;;; routing and line drawing helpers.
;;; ============================================================================
(vl-load-com)

;; ----------------------------------------------------------------------------
;; 1. CONFIGURATION
;; ----------------------------------------------------------------------------
;; Block names (effective name, ALL CAPS) that count as speakers.
(setq *SP:SPEAKER-NAMES* '("SPEAKERS"))

;; Hub ports whose names match this pattern count as outputs
;; (e.g. "SPEAKER OUT 1", "ANALOG OUT 1"). Names are read from the hub itself.
(setq *SP:OUT-PATTERN* "* OUT #*")

;; Extra stub length (inches) added per hub output, so each output's line
;; gets its own lane. Output 1 = 12", output 2 = 18", and so on. 0 = old stacked lines.
(setq *SP:LANE-STEP* 6.0)

;; Speaker visibility state -> input ports shown in that state.
;; The first item is the state name, the rest are that state's inputs.
(setq *SP:STATE-INPUTS*
  '(
    ("SPEAKER IN"        "SPEAKER IN")
    ("SUB IN"            "SPEAKER IN" "SUB IN")
    ("LEFT/RIGHT IN"     "LEFT SPEAKER IN" "RIGHT SPEAKER IN")
    ("LEFT/RIGHT/SUB IN" "LEFT SPEAKER IN" "RIGHT SPEAKER IN" "SUB IN")
   )
)

;; Attribute tags for dialog labels. *SP:SORT-TAG* = second sort (nil = off).
(setq *SP:ROOM-TAG* "ROOM_NUM")
(setq *SP:SORT-TAG* nil)
(setq *SP:HUB-TAG*  "EQUIP_TYPE")

;; ----------------------------------------------------------------------------
;; 2. AVCOMMON CHECK
;; This file uses settings and helpers from AVCommon.lsp. If they are not
;; loaded, tries to load AVCommon.lsp from the support file search path.
;; Returns T when they are ready, otherwise prints a message and returns nil.
;; ----------------------------------------------------------------------------
(defun SP:CommonLoaded ()
  (and AP:BuildBlockCache AP:CreateLWPolyline AP:TagLine AP:DeleteTaggedLines
       AP:ComputeOrthogonalRoute AP:ComputeClearRoute AP:BlockBoxes
       SP:SpeakerLayer *AP:HUB-NAMES* *AP:XDATA-APP* *AP:CLEARANCE*))

(defun SP:CheckCommon (/ path)
  (if (and (not (SP:CommonLoaded))
           (setq path (findfile "AVCommon.lsp")))
    (load path nil))
  (if (SP:CommonLoaded)
    T
    (progn
      (princ "\nAVSPEAKER needs AVCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

;; ----------------------------------------------------------------------------
;; 3. LIST PICKER DIALOG
;; Writes a one-list DCL to a temp file and shows it. Returns the selected item or nil.
;; ----------------------------------------------------------------------------
(defun SP:PickFromList (title items / dclFile f dcl res sel)
  (if items
    (progn
      (setq dclFile (vl-filename-mktemp "avspk" nil ".dcl")
            f       (open dclFile "w"))
      (write-line (strcat "sp_pick : dialog { label = \"" title "\";") f)
      (write-line "  : list_box { key = \"lst\"; width = 40; height = 12; allow_accept = true; }" f)
      (write-line "  ok_cancel;" f)
      (write-line "}" f)
      (close f)
      (setq dcl (load_dialog dclFile))
      (if (and (> dcl 0) (new_dialog "sp_pick" dcl))
        (progn
          (start_list "lst")
          (mapcar 'add_list items)
          (end_list)
          (setq sel "0")
          (set_tile "lst" sel)
          (action_tile "accept" "(setq sel (get_tile \"lst\")) (done_dialog 1)")
          (action_tile "cancel" "(done_dialog 0)")
          (setq res (start_dialog))))
      (if (> dcl 0) (unload_dialog dcl))
      (vl-file-delete dclFile)
      (if (and (= res 1) sel (/= sel ""))
        (nth (atoi sel) items)))))

;; ----------------------------------------------------------------------------
;; 3A. DIALOG LABELS AND SORTING
;; Speaker rows are (ename inputName), sorted by room number, then *SP:SORT-TAG*.
;; ----------------------------------------------------------------------------
;; Returns the attribute value for tag on a block, or "" if missing.
(defun SP:GetAttrib (ename tag / val)
  (if tag
    (foreach a (vlax-invoke (vlax-ename->vla-object ename) 'GetAttributes)
      (if (= (strcase (vla-get-TagString a)) (strcase tag))
        (setq val (vla-get-TextString a)))))
  (if val val ""))

;; Sort key: (room number, second attribute, room text). "Room 12" -> 12.
(defun SP:SpeakerKey (ename / room)
  (setq room (strcase (SP:GetAttrib ename *SP:ROOM-TAG*)))
  (list (atoi (vl-string-left-trim "ABCDEFGHIJKLMNOPQRSTUVWXYZ _-#" room))
        (strcase (SP:GetAttrib ename *SP:SORT-TAG*))
        room))

(defun SP:KeyLess (a b)
  (cond ((/= (car a) (car b))   (< (car a) (car b)))
        ((/= (cadr a) (cadr b)) (< (cadr a) (cadr b)))
        (T                      (< (caddr a) (caddr b)))))

;; One row per visible input on each speaker, speakers in sorted order.
(defun SP:BuildRows (spks / pairs rows)
  (setq pairs (vl-sort (mapcar '(lambda (s) (cons (SP:SpeakerKey s) s)) spks)
                       '(lambda (a b) (SP:KeyLess (car a) (car b)))))
  (foreach p pairs
    (foreach in (SP:SpeakerInputs (cdr p))
      (setq rows (cons (list (cdr p) (car in)) rows))))
  (reverse rows))

;; Returns the row's saved (hubHandle output input), or nil.
(defun SP:RowAssign (row)
  (vl-some '(lambda (x) (if (= (caddr x) (cadr row)) x))
           (SP:GetAssignments (car row))))

;; Row text, e.g. "Room 1 : LEFT SPEAKER IN   [SPEAKER OUT 1]".
;; Adds " - SHARED" when the same hub output is saved on another row.
(defun SP:RowLabel (row rows / room a b n)
  (setq room (SP:GetAttrib (car row) *SP:ROOM-TAG*)
        a    (SP:RowAssign row)
        n    0)
  (if a
    (foreach r rows
      (if (and (setq b (SP:RowAssign r)) (= (car b) (car a)) (= (cadr b) (cadr a)))
        (setq n (1+ n)))))
  (strcat (if (= room "") "(no room)" room) " : " (cadr row)
          (if a (strcat "   [" (cadr a) (if (> n 1) " - SHARED" "") "]") "")))

;; Asks which hub to use, listed by *SP:HUB-TAG* (block name if blank). Returns its ename or nil.
(defun SP:PickHub (hubs / n labels pick)
  (setq n      0
        labels (mapcar '(lambda (h / lbl)
                          (setq lbl (SP:GetAttrib h *SP:HUB-TAG*))
                          (strcat (itoa (setq n (1+ n))) ". "
                                  (if (= lbl "")
                                    (strcase (vla-get-EffectiveName (vlax-ename->vla-object h)))
                                    lbl)))
                       hubs)
        pick   (SP:PickFromList "Connection hub" labels))
  (if pick (nth (vl-position pick labels) hubs)))

;; ----------------------------------------------------------------------------
;; 3B. CONNECT DIALOG: hub outputs on the left, speaker input rows (single select)
;; on the right. Connect draws lines and reopens the dialog; Done ends. Returns count.
;; ----------------------------------------------------------------------------
(defun SP:ConnectDialog (space hub outs spks / rows hubH dclFile f dcl res
                         outSel rowSel outPort row inPort made)
  (setq rows (SP:BuildRows spks)
        hubH (cdr (assoc 5 (entget hub)))
        outSel "0" made 0 res 2)
  (if (null rows)
    (princ "\nNo inputs found on the selected speakers' visibility states.")
    (progn
      (setq dclFile (vl-filename-mktemp "avspk" nil ".dcl")
            f       (open dclFile "w"))
      (foreach ln (list
          "sp_conn : dialog { label = \"Connect speakers\";"
          "  : row {"
          "    : list_box { key = \"outs\"; label = \"Hub output\"; width = 24; height = 16; }"
          "    : list_box { key = \"rows\"; label = \"Speaker inputs\"; width = 50; height = 16; }"
          "  }"
          "  : row { alignment = centered; fixed_width = true;"
          "    : button { key = \"conn\"; label = \"Connect\"; is_default = true; width = 12; }"
          "    : button { key = \"done\"; label = \"Done\"; is_cancel = true; width = 12; }"
          "  }"
          "}")
        (write-line ln f))
      (close f)
      (setq dcl (load_dialog dclFile))
      (while (= res 2)
        (if (and (> dcl 0) (new_dialog "sp_conn" dcl))
          (progn
            (start_list "outs") (mapcar 'add_list (mapcar 'car outs)) (end_list)
            (start_list "rows") (mapcar 'add_list (mapcar '(lambda (r) (SP:RowLabel r rows)) rows)) (end_list)
            (set_tile "outs" outSel)
            (setq rowSel "")
            (action_tile "conn" "(setq outSel (get_tile \"outs\") rowSel (get_tile \"rows\")) (done_dialog 2)")
            (action_tile "done" "(done_dialog 0)")
            (setq res (start_dialog))
            (cond
              ((/= res 2))
              ((= rowSel "") (princ "\nNo speaker inputs selected."))
              (T
               (setq outPort (nth (atoi outSel) outs))
               (foreach idx (read (strcat "(" rowSel ")"))
                 (setq row    (nth idx rows)
                       inPort (assoc (cadr row) (SP:SpeakerInputs (car row))))
                 (if inPort (SP:ReleaseOutput spks hubH (car outPort) (car row) (car inPort)))
                 (if (and inPort (SP:DrawConnection space hub outPort (car row) inPort))
                   (progn
                     (SP:AddAssignment (car row) hubH (car outPort) (car inPort))
                     (setq made (1+ made)))
                   (princ (strcat "\nCould not route a line to " (SP:RowLabel row rows) ".")))))))
          (setq res 0)))
      (if (> dcl 0) (unload_dialog dcl))
      (vl-file-delete dclFile)))
  made)

;; ----------------------------------------------------------------------------
;; 4A. HUB OUTPUTS
;; Returns the hub's output ports as (NAME . WCS point), sorted by type, then number.
;; Outputs are any ports matching *SP:OUT-PATTERN*, read from the hub itself.
;; ----------------------------------------------------------------------------
;; Sort key: "SPEAKER OUT 10" -> ("SPEAKER" 10).
(defun SP:OutKey (name / pos)
  (if (setq pos (vl-string-search " OUT " name))
    (list (substr name 1 pos) (atoi (substr name (+ pos 6))))
    (list name 0)))

(defun SP:HubOutputs (ename)
  (vl-sort (vl-remove-if-not '(lambda (p) (wcmatch (car p) *SP:OUT-PATTERN*))
                             (AP:BuildBlockCache ename))
           '(lambda (a b / ka kb)
              (setq ka (SP:OutKey (car a)) kb (SP:OutKey (car b)))
              (if (= (car ka) (car kb))
                (< (cadr ka) (cadr kb))
                (< (car ka) (car kb))))))

;; ----------------------------------------------------------------------------
;; 4B. SPEAKER INPUTS
;; Returns the speaker's visible inputs as (NAME . WCS point), in the order
;; listed in *SP:STATE-INPUTS*. The visibility state is found by matching the
;; speaker's dynamic property values against that table, so the visibility
;; parameter's own name doesn't matter. Returns nil if no state matches.
;; ----------------------------------------------------------------------------
(defun SP:SpeakerInputs (ename / obj val state names ports)
  (setq obj (vlax-ename->vla-object ename))
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (setq val (vlax-get p 'Value))
    (if (and (not state)
             (= (type val) 'STR)
             (assoc (strcase val) *SP:STATE-INPUTS*))
      (setq state (strcase val))))
  (if state
    (progn
      (setq names (cdr (assoc state *SP:STATE-INPUTS*))
            ports (AP:BuildBlockCache ename))
      (vl-remove nil (mapcar '(lambda (n) (assoc n ports)) names)))))

;; ----------------------------------------------------------------------------
;; 5. SPEAKER ASSIGNMENT STORAGE
;; Each speaker remembers which hub outputs feed it, as xdata under
;; *SP:XDATA-APP*. Each assignment is three 1000 strings:
;;   hub handle, hub output name, speaker input name
;; e.g. "2A4F" "SPEAKER OUT 1" "LEFT SPEAKER IN"
;; ----------------------------------------------------------------------------
(setq *SP:XDATA-APP* "AVSPEAKER") ; Xdata application name for speaker assignments

;; Returns the speaker's assignments as a list of (hubHandle output input).
(defun SP:GetAssignments (ename / xd vals res)
  (setq xd   (cdr (assoc *SP:XDATA-APP*
                         (cdr (assoc -3 (entget ename (list *SP:XDATA-APP*))))))
        vals (mapcar 'cdr (vl-remove-if-not '(lambda (g) (= (car g) 1000)) xd)))
  (while (>= (length vals) 3)
    (setq res  (cons (list (car vals) (cadr vals) (caddr vals)) res)
          vals (cdddr vals)))
  (reverse res))

;; 5A. Replaces the speaker's stored assignments with lst.
;; An empty lst clears them.
(defun SP:SetAssignments (ename lst / d)
  (regapp *SP:XDATA-APP*) ; returns nil if already registered, which is fine
  (setq d (entget ename))
  (entmod
    (append d
            (list (list -3 (cons *SP:XDATA-APP*
                                 (apply 'append
                                        (mapcar '(lambda (a) (mapcar '(lambda (s) (cons 1000 s)) a))
                                                lst))))))))

;; 5B. Stores one assignment on the speaker. Any older assignment to the same
;; speaker input is replaced, so each input has at most one hub output.
(defun SP:AddAssignment (ename hubHandle outName inName / lst)
  (setq lst (vl-remove-if '(lambda (a) (= (caddr a) inName))
                          (SP:GetAssignments ename)))
  (SP:SetAssignments ename (append lst (list (list hubHandle outName inName)))))

;; 5C. Frees a hub output before it is connected. Any other input on the
;; windowed speakers saved on the same hub output loses it, and its line is deleted.
(defun SP:ReleaseOutput (spks hubHandle outName keepSpk keepIn / all keep)
  (foreach s spks
    (setq all  (SP:GetAssignments s)
          keep (vl-remove-if
                 '(lambda (a) (and (= (car a) hubHandle) (= (cadr a) outName)
                                   (not (and (equal s keepSpk) (= (caddr a) keepIn)))))
                 all))
    (if (/= (length keep) (length all))
      (progn
        (foreach a all
          (if (not (member a keep))
            (SP:DeleteInputLine (cdr (assoc 5 (entget s))) (caddr a))))
        (SP:SetAssignments s keep)))))

;; ----------------------------------------------------------------------------
;; 6. HUB-TO-SPEAKER LINES
;; Speaker lines are tagged under *SP:XDATA-APP*, not *AP:XDATA-APP*, so an
;; AVCONNECT run that includes the hub never deletes them. Same tag layout:
;;   1000 = rule name (e.g. "SPEAKER OUT 1>LEFT SPEAKER IN")
;;   1000 = hub handle
;;   1000 = speaker handle
;; ----------------------------------------------------------------------------
;; Deletes the line already feeding one input on a speaker.
;; Lines on locked layers are skipped.
(defun SP:DeleteInputLine (spkHandle inName / tagged i ename xd vals rule pos)
  (if (setq tagged (ssget "_X" (list '(0 . "LWPOLYLINE")
                                     (list -3 (list *SP:XDATA-APP*)))))
    (progn
      (setq i 0)
      (repeat (sslength tagged)
        (setq ename (ssname tagged i)
              xd    (cdr (assoc *SP:XDATA-APP*
                                (cdr (assoc -3 (entget ename (list *SP:XDATA-APP*))))))
              vals  (mapcar 'cdr (vl-remove-if-not '(lambda (g) (= (car g) 1000)) xd))
              rule  (car vals))
        (if (and rule
                 (= (caddr vals) spkHandle)
                 (setq pos (vl-string-position (ascii ">") rule))
                 (= (substr rule (+ pos 2)) inName))
          (vl-catch-all-apply 'vla-Delete (list (vlax-ename->vla-object ename))))
        (setq i (1+ i))))))

;; 6A. Draws one line from a hub output to a speaker input on the speaker
;; layer and tags it. Any line already on that speaker input is replaced.
;; outPort and inPort are (NAME . WCS point). Returns the polyline or nil.
(defun SP:DrawConnection (space hubEname outPort spkEname inPort
                          / hubH spkH routePts pline lane stub)
  (setq hubH (cdr (assoc 5 (entget hubEname)))
        spkH (cdr (assoc 5 (entget spkEname))))
  (SP:DeleteInputLine spkH (car inPort))
  ;; 6C. Lane spacing: each hub output gets its own stub length so the
  ;; vertical legs sit side by side instead of stacking on one X.
  (setq lane (vl-position (car outPort) (mapcar 'car (SP:HubOutputs hubEname)))
    stub (+ *AP:STUB-LEN* (* (if lane lane 0) *SP:LANE-STEP*)))
    (if (setq routePts (AP:ComputeClearRoute (cdr outPort) (cdr inPort) stub
                                           (AP:BlockBoxes (append *SP:SPEAKER-NAMES* *AP:HUB-NAMES*))))
    (progn
      (setq pline (AP:CreateLWPolyline space routePts (SP:SpeakerLayer)))
      (regapp *SP:XDATA-APP*)
      (entmod
        (append (entget (vlax-vla-object->ename pline))
                (list (list -3 (list *SP:XDATA-APP*
                                     (cons 1000 (strcat (car outPort) ">" (car inPort)))
                                     (cons 1000 hubH)
                                     (cons 1000 spkH))))))
      pline)))

;; 6B. Redraws every stored assignment on one speaker, e.g. after blocks move.
;; An assignment is dropped, and its old line deleted, when its hub is gone or
;; its hub output or speaker input no longer exists (such as after a
;; visibility state change). Returns the number of lines drawn.
(defun SP:RedrawSpeaker (space spkEname / spkH ins hubE outPort inPort keep count)
  (setq spkH  (cdr (assoc 5 (entget spkEname)))
        ins   (SP:SpeakerInputs spkEname)
        count 0)
  (foreach a (SP:GetAssignments spkEname)
    (if (and (setq hubE (handent (car a)))
             (entget hubE)
             (setq outPort (assoc (cadr a) (SP:HubOutputs hubE)))
             (setq inPort  (assoc (caddr a) ins)))
      (progn
        (if (SP:DrawConnection space hubE outPort spkEname inPort)
          (setq count (1+ count)))
        (setq keep (cons a keep)))
      (SP:DeleteInputLine spkH (caddr a))))
  (SP:SetAssignments spkEname (reverse keep))
  count)

;; ----------------------------------------------------------------------------
;; 7. MASTER COMMAND
;; Connect: select the hub and speakers in one window. If more than one hub is selected, a list asks which to use (labeled by EQUIP_TYPE).
;; The connect dialog then lists the hub's outputs and every selected speaker input. Pick an output, select inputs, press Connect; Done ends the command.
;; Redraw: select speakers to redraw their saved connections after moves.
;; ----------------------------------------------------------------------------
(defun C:AVSPEAKER ( / olderr doc space markStarted mode hub hubs spks outs
                       ss i ename obj name made redrawn)
  (setq olderr *error*
        doc    (vla-get-ActiveDocument (vlax-get-acad-object))
        space  (vla-get-ModelSpace doc))

  (setq *error*
         (lambda (msg)
           (if markStarted (vla-EndUndoMark doc))
           (setq *error* olderr)
           (if (not (member msg '("Function cancelled" "quit / exit abort")))
             (princ (strcat "\nAVSPEAKER Error: " msg)))
           (princ)))

  (if (SP:CheckCommon)
    (progn
      (initget "Connect Redraw")
      (setq mode (cond ((getkword "\nAVSPEAKER [Connect/Redraw] <Connect>: ")) ("Connect")))
      (vla-StartUndoMark doc)
      (setq markStarted T)

      (if (= mode "Redraw")
;; Redraw saved connections on the selected speakers
        (progn
          (setq redrawn 0)
          (princ "\nSelect speakers to redraw: ")
          (if (setq ss (ssget '((0 . "INSERT"))))
            (progn
              (setq i 0)
              (repeat (sslength ss)
                (setq ename (ssname ss i)
                      obj   (vlax-ename->vla-object ename))
                (if (member (strcase (vla-get-EffectiveName obj)) *SP:SPEAKER-NAMES*)
                  (setq redrawn (+ redrawn (SP:RedrawSpeaker space ename))))
                (setq i (1+ i)))))
          (princ (strcat "\nRedrew " (itoa redrawn) " speaker connection(s).")))

;; Connect hub outputs to speakers chosen in the dialog
        (progn
          (setq made 0)
          (princ "\nSelect the hub and speakers to connect: ")
          (if (setq ss (ssget '((0 . "INSERT"))))
            (progn
              (setq i 0)
              (repeat (sslength ss)
                (setq ename (ssname ss i)
                      name  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))
                (cond
                  ((member name *AP:HUB-NAMES*)     (setq hubs (cons ename hubs)))
                  ((member name *SP:SPEAKER-NAMES*) (setq spks (cons ename spks))))
                (setq i (1+ i)))
              (setq hub (cond ((null hubs) nil)
                              ((null (cdr hubs)) (car hubs))
                              (T (SP:PickHub hubs))))
              (cond
                ((null hubs) (princ "\nNo connection hub in the selection."))
                ((null spks) (princ "\nNo speakers in the selection."))
                ((null hub)  (princ "\nNo hub chosen."))
                ((null (setq outs (SP:HubOutputs hub)))
                 (princ "\nThat hub has no outputs."))
                (T (setq made (SP:ConnectDialog space hub outs spks))))))
          (princ (strcat "\nConnected " (itoa made) " speaker input(s)."))))

      (vla-EndUndoMark doc)
      (setq markStarted nil)))

  (setq *error* olderr)
  (princ))