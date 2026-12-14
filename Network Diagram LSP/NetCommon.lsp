;; Holds network common functions and constants used by NetGrid and NetConnect.
;; Sections are grouped by the commands that call them.

(vl-load-com)
(setq *NT:COMMON-LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the network commands, grouped by who reads them.
;; ----------------------------------------------------------------------------
;; NetGrid and NetConnect
(setq *NT:SWITCH-NAME* "SWITCH") ; Switch block effective name (ALL CAPS)
(setq *NT:DEVICE-NAME* "DEVICE") ; Device block effective name (ALL CAPS)
;; Sheet Type -> layer. Types not listed, or layers missing from the drawing, use the current layer.
(setq *NT:TYPE-LAYERS*
  '(
    ("NET" . "NETWORK")
    ("POE" . "POE")
   )
)

;; NetGrid only
(setq *NT:SHEET-NAME* "Devices") ; Worksheet read by the device list reader
;; Row 1 headers for columns A-G, in order. A mismatch only prints a warning.
(setq *NT:HEADERS* '("SWITCH" "PORT" "LABEL" "MODEL" "ROOM" "TYPE" "SWITCH MODEL"))

;; NetConnect only
(setq *NT:STUB-LEN* 12.0) ; Horizontal departure distance before 90-degree bend
(setq *NT:LANE-STEP* 6.0) ; Extra stub length per line so each line gets its own vertical lane
(setq *NT:CLEARANCE* 6.0) ; Gap (inches) kept between a rerouted line and any block it goes around
(setq *NT:LANE-CLR* 3.0) ; Gap (inches) kept between a line and the top or bottom of a block it runs above or below
(setq *NT:XDATA-APP* "NETCONNECT") ; Xdata application name used to tag NETCONNECT lines

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL NETWORK COMMANDS
;; Layer fallback, block names, handles and sorting. Called by NetGrid,
;; NetConnect and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun NT:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals (works on dynamic blocks).
(defun NT:EffName (ename)
  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))

;; T when the block's effective name is in names (an ALL CAPS list), else nil.
(defun NT:IsBlockNamed (ename names)
  (if (member (NT:EffName ename) names) T))

;; Handle string of an ename.
(defun NT:Handle (ename)
  (cdr (assoc 5 (entget ename))))

;; Ename for a saved handle, or nil when the handle is nil or the entity is deleted.
(defun NT:LiveEnt (handle / e)
  (if (and handle (setq e (handent handle)) (entget e)) e))

;; Sorts a list of items by the value at position idx, using pred ('< or '>).
;; Uses vl-sort-i so items with equal values are never dropped.
(defun NT:SortItems (items idx pred / keys)
  (setq keys (mapcar '(lambda (x) (nth idx x)) items))
  (mapcar '(lambda (n) (nth n items)) (vl-sort-i keys pred)))

;; ----------------------------------------------------------------------------
;; 2A. COMMAND START AND END
;; Shared error handler and undo mark. The calling command must declare
;; olderr and markStarted as locals; these helpers set and read them.
;; ----------------------------------------------------------------------------
;; Saves *error*, installs NT:CmdError and starts an undo mark.
(defun NT:StartCmd (cmdName)
  (setq olderr   *error*
        *NT:CMD* cmdName
        *error*  NT:CmdError)
  (vla-StartUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
  (setq markStarted T))

;; Ends the open undo mark, restores *error*, and prints the error unless cancelled.
(defun NT:CmdError (msg)
  (if markStarted
    (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object))))
  (setq markStarted nil
        *error*     olderr)
  (if (not (member msg '("Function cancelled" "quit / exit abort")))
    (princ (strcat "\n" *NT:CMD* " Error: " msg)))
  (princ))

;; Ends the undo mark and restores *error*. Does nothing if NT:StartCmd never ran.
(defun NT:EndCmd ()
  (if markStarted
    (progn
      (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
      (setq markStarted nil
            *error*     olderr))))

;; ----------------------------------------------------------------------------
;; 3. SHARED BY NETGRID AND NETCONNECT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. PORT EXTRACTION
;; Reads one block's P_ attributes as ports at their WCS positions.
;; Returns that block's (NAME . WCS point) list. A SWITCH returns all 48 ports
;; in every visibility state; callers drop ports above the state.
;; ----------------------------------------------------------------------------
(defun NT:BuildBlockCache (ename / obj att tag ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  ;; P_ tags are ports (P_PORT_OUT_1 -> "PORT OUT 1")
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (if (wcmatch tag "P_*")
        (setq ad (entget (vlax-vla-object->ename att))
              ;; Left/baseline uses the insertion point; other justifications use the alignment point
              pt (cdr (assoc (if (and (member (cdr (assoc 72 ad)) '(nil 0))
                                      (member (cdr (assoc 74 ad)) '(nil 0))) 10 11) ad))
              ports (cons (cons (vl-string-translate "_" " " (substr tag 3))
                                (trans pt (cdr (assoc 210 ad)) 0))
                          ports)))))
  (reverse ports))

;; ----------------------------------------------------------------------------
;; 3B. ACTIVE-X POLYLINE GENERATOR
;; ----------------------------------------------------------------------------
(defun NT:CreateLWPolyline (space pts layerName / flatPts sa pline)
  (if pts
    (progn
      ;; Flatten 3D WCS points into 2D X/Y safearray required by AddLightWeightPolyline
      (setq flatPts (apply 'append (mapcar '(lambda (p) (list (car p) (cadr p))) pts)))
      (setq sa (vlax-make-safearray vlax-vbDouble (cons 0 (1- (length flatPts)))))
      (vlax-safearray-fill sa flatPts)
      (setq pline (vla-AddLightWeightPolyline space sa))
      (vla-put-Layer pline layerName)
      (vla-put-Color pline acByLayer)
      pline)))

;; ----------------------------------------------------------------------------
;; 3C. ORTHOGONAL ROUTE
;; Calculates horizontal exit stub and 90-degree orthogonal turn coordinates.
;; NT:ComputeClearRoute (4G) uses it as the fallback route.
;; ----------------------------------------------------------------------------
(defun NT:ComputeOrthogonalRoute (pt1 pt2 stubLen / stubPt cornerPt)
  (cond
    ;; Same point: nothing to draw
    ((equal pt1 pt2 1e-6) nil)
    ;; Level points: straight two-point line
    ((equal (cadr pt1) (cadr pt2) 1e-6)
     (list pt1 pt2))
    ;; Different heights: horizontal stub, then 90-degree turn
    (T
     (setq stubPt (list (if (> (car pt2) (car pt1))
                          (+ (car pt1) stubLen)
                          (- (car pt1) stubLen))
                        (cadr pt1)
                        (caddr pt1)))
     (setq cornerPt (list (car stubPt) (cadr pt2) (caddr stubPt)))
     (list pt1 stubPt cornerPt pt2))))

;; ----------------------------------------------------------------------------
;; 3D. XDATA HELPERS
;; Write, read and delete-by-tag for any xdata app name. Strings only (1000).
;; Locals start with xd so they never hide a variable the caller's testFn uses.
;; ----------------------------------------------------------------------------
;; Replaces app's xdata on ename with strings. An empty list clears it.
(defun NT:PutXdata (ename app strings)
  (regapp app) ; returns nil if already registered, which is fine
  (entmod
    (append (entget ename)
            (list (list -3 (cons app (mapcar '(lambda (s) (cons 1000 s)) strings)))))))

;; Returns app's 1000 strings on ename in order, or nil when untagged.
(defun NT:GetXdataStrings (ename app)
  (mapcar 'cdr
          (vl-remove-if-not '(lambda (g) (= (car g) 1000))
                            (cdr (assoc app (cdr (assoc -3 (entget ename (list app)))))))))

;; Deletes every polyline tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun NT:DeleteTagged (xdApp xdTest / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE") (list -3 (list xdApp)))))
    (progn
      (setq xdI 0)
      (repeat (sslength xdSS)
        (setq xdE (ssname xdSS xdI))
        (if (and (apply xdTest (list (NT:GetXdataStrings xdE xdApp)))
                 (not (vl-catch-all-error-p
                        (vl-catch-all-apply 'vla-Delete
                          (list (vlax-ename->vla-object xdE))))))
          (setq xdN (1+ xdN)))
        (setq xdI (1+ xdI)))))
  xdN)