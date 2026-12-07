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