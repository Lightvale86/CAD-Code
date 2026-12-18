;; VidCommon.lsp: video settings and shared functions used by VidGrid and VidConnect.
;; Sections are grouped by the commands that call them.

(vl-load-com)
(setq *VD:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the video commands, grouped by who reads them.
;; ----------------------------------------------------------------------------
;; VidGrid and VidConnect
(setq *VD:PREFIX* "VID") ; Every block name is "<PREFIX> - <WORD>" (VD:BlockName)
;; Device type -> block word (ALL CAPS). Hubs are found by DEVICE MODEL (VD:HubBlock).
(setq *VD:BLOCKS*
  '(
    ("SOURCE"  . "SOURCE")
    ("BALUN"   . "BALUN")
    ("DISPLAY" . "DISPLAY")
   )
)
(setq *VD:PILL-WORD* "TAG")    ; Pill block word (VID - TAG) at each end of a run
(setq *VD:INFO-APP* "VIDGRID") ; Xdata app on placed blocks: (type location), read by VidConnect
;; Signal word (from the output's port tag) -> template layer. Missing layers use the current layer.
(setq *VD:SIGNAL-LAYERS*
  '(
    ("HDMI"       . "HDMI")
    ("HDBT"       . "Network") ; HDBT runs over Cat 6
    ("CAT6"       . "Network")
    ("ANALOG"     . "Analog Audio")
    ("IR"         . "IR - Speaker")
    ("RS232"      . "RS 232 Straight")
    ("RS232 NULL" . "RS 232 Null")
   )
)

;; VidGrid only
(setq *VD:HEADER-ROW* 2) ; Row 1 holds table titles; headers on row 2, data from row 3
(setq *VD:NEED-COLS* '("TYPE" "DEVICE NAME" "VIDEO UPLINK" "VIDEO PORT")) ; warned when missing
(setq *VD:BALUN-MODEL* "AV PRO AC-EX70-444-RNE") ; Balun model when RECEIVER MODEL is blank
(setq *VD:OFE-TEXT* "OFE EQUIPMENT")             ; Model line when DEVICE MODEL is OFE
(setq *VD:HEADEND-NAME* "EQUIPMENT CLOSET")      ; Location of every source and hub

;; VidConnect only
(setq *VD:XDATA-APP* "VIDCONNECT") ; Xdata app that tags VIDCONNECT lines and pills

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL VIDEO COMMANDS
;; Layer fallback, block names and handles. Called by VidGrid, VidConnect
;; and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun VD:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals.
(defun VD:EffName (ename)
  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))

;; T when the block's effective name is in names (an ALL CAPS list), else nil.
(defun VD:IsBlockNamed (ename names)
  (if (member (VD:EffName ename) names) T))

;; Handle string of an ename.
(defun VD:Handle (ename)
  (cdr (assoc 5 (entget ename))))

;; Ename for a saved handle, or nil when the handle is nil or the entity is deleted.
(defun VD:LiveEnt (handle / e)
  (if (and handle (setq e (handent handle)) (entget e)) e))

;; Full block name for a word: "SOURCE" -> "VID - SOURCE".
(defun VD:BlockName (word)
  (strcat (strcase *VD:PREFIX*) " - " (strcase word)))

;; Block in the drawing named "VID - <WORD> (<MODEL>)" for model, or nil.
;; Plain string compares, since # . * ? are wildcards in wcmatch.
(defun VD:HubBlock (model / pre end blk name hit)
  (if (and model (/= (setq model (strcase (vl-string-trim " \t" model))) ""))
    (progn
      (setq pre (strcat (strcase *VD:PREFIX*) " - ")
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
;; Saves *error*, installs VD:CmdError and starts an undo mark.
(defun VD:StartCmd (cmdName)
  (setq olderr   *error*
        *VD:CMD* cmdName
        *error*  VD:CmdError)
  (vla-StartUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
  (setq markStarted T))

;; Ends the open undo mark, restores *error*, and prints the error unless cancelled.
(defun VD:CmdError (msg)
  (if markStarted
    (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object))))
  (setq markStarted nil
        *error*     olderr)
  (if (not (member msg '("Function cancelled" "quit / exit abort")))
    (princ (strcat "\n" *VD:CMD* " Error: " msg)))
  (princ))

;; Ends the undo mark and restores *error*. Does nothing if VD:StartCmd never ran.
(defun VD:EndCmd ()
  (if markStarted
    (progn
      (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
      (setq markStarted nil
            *error*     olderr))))

;; ----------------------------------------------------------------------------
;; 3. SHARED BY VIDGRID AND VIDCONNECT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. PORT READING
;; VD:ParseTag splits a port tag P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n.
;; VD:BuildBlockCache returns an inserted block's ports as (side num signal pt tag), pt in WCS.
;; ----------------------------------------------------------------------------
;; ("OUT" 9 "HDMI") for "P_HDMI_OUT_9", or nil when tag is not a numbered port.
;; Underscores in the signal become spaces (P_RS232_NULL_OUT_1 -> "RS232 NULL").
(defun VD:ParseTag (tag / p num rest side)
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

;; Ports of one INSERT: ("OUT" 9 "HDMI" pt "P_HDMI_OUT_9") per port tag, in attribute order.
(defun VD:BuildBlockCache (ename / obj att tag port ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (if (setq port (VD:ParseTag tag))
        (setq ad (entget (vlax-vla-object->ename att))
              ;; Left/baseline uses the insertion point; other justifications use the alignment point
              pt (cdr (assoc (if (and (member (cdr (assoc 72 ad)) '(nil 0))
                                      (member (cdr (assoc 74 ad)) '(nil 0))) 10 11) ad))
              ports (cons (append port (list (trans pt (cdr (assoc 210 ad)) 0) tag))
                          ports)))))
  (reverse ports))
