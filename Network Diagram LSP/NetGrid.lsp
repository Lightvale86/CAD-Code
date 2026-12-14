;;; ============================================================================
;;; NetGrid.lsp
;;; Command: NETGRID
;;; Reads the Devices sheet, stacks SWITCH blocks from 0,0,0 and places a
;;; DEVICE block for each row. Needs NetCommon.lsp.
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Sizes and gaps in inches. Columns are measured from block edges.
;; ----------------------------------------------------------------------------
(setq *NG:SW-W* 42.0)        ; SWITCH block width
(setq *NG:SW-GAP* 48.0)      ; Gap between stacked switches
(setq *NG:DEV-W* 30.0)       ; DEVICE block width
(setq *NG:DEV-H* 19.0)       ; DEVICE block height
(setq *NG:COL-GAP* 120.0)    ; Clear gap: switches to column 1, column 1 to column 2
(setq *NG:DEV-STEP* 36.0)    ; Y step inside one sub-column; 2nd sub-column sits half a step lower
(setq *NG:SUB-GAP* 48.0)     ; X distance between the two sub-columns of column 1
(setq *NG:GROUP-GAP-X* 60.0) ; Clear gap between the two room groups in a row
(setq *NG:GROUP-GAP-Y* 48.0) ; Clear gap between rows of room groups

;; ----------------------------------------------------------------------------
;; 2. NETCOMMON CHECK
;; Loads NetCommon.lsp from the support path if needed. T when ready, else nil.
;; ----------------------------------------------------------------------------
(defun NG:CheckCommon (/ path)
  (if (and (not *NT:COMMON-LOADED*)
           (setq path (findfile "NetCommon.lsp")))
    (load path nil))
  (if *NT:COMMON-LOADED*
    T
    (progn
      (princ "\nNETGRID needs NetCommon.lsp. Load it with APPLOAD and try again.")
      nil)))