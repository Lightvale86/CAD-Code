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
;; ----------------------------------------------------------------------------
;; 3. BLOCK READING
;; Reads the selected SWITCH and DEVICE inserts into lists used for pairing.
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. SWITCH READING
;; Item per SWITCH: (NAME handle ports minY maxY). NAME = EQUIP_NAME_n of its
;; state in caps, trimmed. Ports above the visibility state are dropped.
;; ----------------------------------------------------------------------------
;; Attribute text for tag (ALL CAPS) on obj, trimmed, or nil when missing.
(defun NC:GetAtt (obj tag / val)
  (foreach a (vlax-invoke obj 'GetAttributes)
    (if (= (strcase (vla-get-TagString a)) tag)
      (setq val (vl-string-trim " " (vla-get-TextString a)))))
  val)

;; Port count from the visibility state ("8" "16" "24" "48"); 48 when not found.
(defun NC:StatePorts (obj / n v)
  (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
    (if (and (not n)
             (member (setq v (vl-princ-to-string (vlax-get p 'Value))) '("8" "16" "24" "48")))
      (setq n (atoi v))))
  (if n n 48))

;; Returns the switch item, or nil when the switch has no name.
(defun NC:SwitchItem (ename / obj n name ports res minPt maxPt)
  (setq obj  (vlax-ename->vla-object ename)
        n    (NC:StatePorts obj)
        name (NC:GetAtt obj (strcat "EQUIP_NAME_" (itoa n))))
  ;; Fall back to any filled name attribute
  (foreach s '(8 16 24 48)
    (if (or (not name) (= name ""))
      (setq name (NC:GetAtt obj (strcat "EQUIP_NAME_" (itoa s))))))
  ;; "PORT OUT 12" -> 12; keep only ports the state shows
  (setq ports (vl-remove-if-not
                '(lambda (p) (and (wcmatch (car p) "PORT OUT #*")
                                  (<= (atoi (substr (car p) 10)) n)))
                (NT:BuildBlockCache ename)))
  (setq res (vl-catch-all-apply 'vla-GetBoundingBox (list obj 'minPt 'maxPt)))
  (if (and name (/= name "") (not (vl-catch-all-error-p res)))
    (list (strcase name) (NT:Handle ename) ports
          (cadr (vlax-safearray->list minPt)) (cadr (vlax-safearray->list maxPt)))))

;; ----------------------------------------------------------------------------
;; 3B. DEVICE READING
;; Item per DEVICE: (SWITCH port netPt handle layer label). SWITCH in caps
;; ("" when blank), port 0 when blank or not a number, netPt nil when the
;; block has no P_NETWORK point. Step 3C reports these as skipped.
;; ----------------------------------------------------------------------------
(defun NC:DeviceItem (ename / obj sw port)
  (setq obj  (vlax-ename->vla-object ename)
        sw   (NC:GetAtt obj "NET_SWITCH")
        port (NC:GetAtt obj "NET_PORT"))
  (list (if sw (strcase sw) "")
        ;; One or two digits only, so "12A" or "" become 0
        (if (and port (wcmatch port "#,##")) (atoi port) 0)
        (cdr (assoc "NETWORK" (NT:BuildBlockCache ename)))
        (NT:Handle ename)
        (vla-get-Layer obj)
        (NC:GetAtt obj "EQUIP_NAME")))

(princ)