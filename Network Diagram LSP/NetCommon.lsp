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