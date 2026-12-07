;;; ============================================================================
;;; AVSpeaker.lsp
;;; Command: AVSPEAKER
;;; Connects CONNECTION HUB outputs to SPEAKER blocks. Pick a hub, choose one
;;; of its outputs from the dialog, then click speakers and choose which input
;;; on each speaker the output connects to.
;;; Needs AVCoommon.lsp loaded: it reuses that file's block reading, line
;;; drawing and line tagging helpers.
;;; ============================================================================
(vl-load-com)

;; ----------------------------------------------------------------------------
;; 1. CONFIGURATION
;; ----------------------------------------------------------------------------
;; Block names (effective name, ALL CAPS) that count as speakers.
(setq *SP:SPEAKER-NAMES* '("SPEAKER"))

;; Hub ports whose names match this pattern count as outputs
;; (e.g. "SPEAKER OUT1", "ANALOG OUT1"). Names are read from the hub itself.
(setq *SP:OUT-PATTERN* "* OUT#*")

;; ----------------------------------------------------------------------------
;; 2. AVCOMMON CHECK
;; This file uses settings and helpers from AVCommon.lsp. If they are not
;; loaded, tries to load AVCommon.lsp from the support file search path.
;; Returns T when they are ready, otherwise prints a message and returns nil.
;; ----------------------------------------------------------------------------
(defun SP:CommonLoaded ()
  (and AP:BuildBlockCache AP:CreateLWPolyline AP:TagLine AP:DeleteTaggedLines
       AP:ComputeOrthogonalRoute SP:SpeakerLayer *AP:HUB-NAMES* *AP:XDATA-APP*))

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
;; Writes a one-list DCL to a temp file and shows it. Returns the chosen
;; string, or nil if the list is empty or the user cancels. OK or a
;; double-click accepts. Used for both hub outputs and speaker inputs.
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
          (action_tile "lst" "(setq sel $value)")
          (action_tile "accept" "(setq sel (get_tile \"lst\")) (done_dialog 1)")
          (action_tile "cancel" "(done_dialog 0)")
          (setq res (start_dialog))))
      (if (> dcl 0) (unload_dialog dcl))
      (vl-file-delete dclFile)
      (if (and (= res 1) sel (/= sel ""))
        (nth (atoi sel) items)))))