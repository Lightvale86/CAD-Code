;;; ============================================================================
;;; AVSpeaker.lsp
;;; Command: AVSPEAKER
;;; Connects CONNECTION HUB outputs to SPEAKER blocks. Pick a hub, choose one
;;; of its outputs from the dialog, then click speakers and choose which input
;;; on each speaker the output connects to.
;;; Needs AVConnect.lsp loaded: it reuses that file's block reading, line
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

;; Layer for hub-to-speaker lines. Falls back to the current layer if missing.
(setq *SP:LAYER* "IR - Speaker")

;; ----------------------------------------------------------------------------
;; 2. SPEAKER LAYER LOOKUP
;; Returns *SP:LAYER* if it is in the drawing, otherwise the current layer.
;; ----------------------------------------------------------------------------
(defun SP:SpeakerLayer ()
  (if (tblsearch "LAYER" *SP:LAYER*)
    *SP:LAYER*
    (getvar "CLAYER")))