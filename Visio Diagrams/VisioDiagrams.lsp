;; VisioDiagrams.lsp: loads a diagram routine the first time one of its commands is typed.
;; Commands: AVGRID, AVCONNECT, CTLGRID, CTLCONNECT, NETGRID, NETCONNECT, PWRGRID,
;; PWRCONNECT, VIDGRID, VIDCONNECT. Load this file again to pick up edits to a routine.

;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; ----------------------------------------------------------------------------
;; Folder that holds the Visio Diagram (<Type>) LSP folders, ending in \\
(setq *DL:ROOT* "C:\\Users\\tnewton\\Desktop Local\\CAD Code\\CAD-Code\\Visio Diagrams\\")

;; ----------------------------------------------------------------------------
;; 2. FILE LOADER
;; Loads files (names without .lsp) in order from the kind of routine's folder. T when all loaded.
;; ----------------------------------------------------------------------------
(defun DL:Load (kind files / path ok)
  (setq ok T)
  (while (and ok files)
    (setq path (strcat *DL:ROOT* "Visio Diagram (" kind ") LSP\\" (car files) ".lsp"))
    (cond
      ((not (findfile path))
       (setq ok nil)
       (princ (strcat "\nFile not found: " path)))
      ((equal (load path "DL:FAILED") "DL:FAILED")
       (setq ok nil)
       (princ (strcat "\nCould not load: " path))))
    (setq files (cdr files)))
  ok)

;; ----------------------------------------------------------------------------
;; 3. COMMANDS
;; Each one is replaced by the routine's own command when its files load, then runs it.
;; ----------------------------------------------------------------------------
;; 3A. AV
(defun C:AVGRID ()
  (if (DL:Load "AV" '("AVCommon" "AVConnect" "AVGrid")) (C:AVGRID))
  (princ))
(defun C:AVCONNECT ()
  (if (DL:Load "AV" '("AVCommon" "AVConnect")) (C:AVCONNECT))
  (princ))

;; 3B. CONTROL
(defun C:CTLGRID ()
  (if (DL:Load "Control" '("CtlCommon" "CtlConnect" "CtlGrid")) (C:CTLGRID))
  (princ))
(defun C:CTLCONNECT ()
  (if (DL:Load "Control" '("CtlCommon" "CtlConnect")) (C:CTLCONNECT))
  (princ))

;; 3C. NETWORK
(defun C:NETGRID ()
  (if (DL:Load "Network" '("NetCommon" "NetConnect" "NetGrid")) (C:NETGRID))
  (princ))
(defun C:NETCONNECT ()
  (if (DL:Load "Network" '("NetCommon" "NetConnect")) (C:NETCONNECT))
  (princ))

;; 3D. POWER
(defun C:PWRGRID ()
  (if (DL:Load "Power" '("PwrCommon" "PwrConnect" "PwrGrid")) (C:PWRGRID))
  (princ))
(defun C:PWRCONNECT ()
  (if (DL:Load "Power" '("PwrCommon" "PwrConnect")) (C:PWRCONNECT))
  (princ))

;; 3E. VIDEO
(defun C:VIDGRID ()
  (if (DL:Load "Video" '("VidCommon" "VidConnect" "VidGrid")) (C:VIDGRID))
  (princ))
(defun C:VIDCONNECT ()
  (if (DL:Load "Video" '("VidCommon" "VidConnect")) (C:VIDCONNECT))
  (princ))

(princ)
