;;; ============================================================================
;;; NetConnect.lsp
;;; Command: NETCONNECT
;;; Draws a line from each selected DEVICE's NETWORK point to the PORT OUT n
;;; named by its hidden NET_SWITCH / NET_PORT attributes on a selected SWITCH.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Shared settings (block names, stub, lane step, xdata app) are in NetCommon.lsp.
;; ----------------------------------------------------------------------------
(setq *NC:FAR-DIST* 24.0) ; A device more than this (inches) past the switch's top or bottom uses the far lane band

;; ----------------------------------------------------------------------------
;; 2. NETCOMMON CHECK
;; Loads NetCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun NC:CheckCommon (/ path)
  (if (and (not *NT:COMMON-LOADED*)
           (setq path (findfile "NetCommon.lsp")))
    (load path nil))
  (if *NT:COMMON-LOADED*
    T
    (progn
      (princ "\nNETCONNECT needs NetCommon.lsp. Load it with APPLOAD and try again.")
      nil)))

(princ)