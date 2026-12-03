;;; ============================================================================
;;; ArcPoint.lsp (Modern ActiveX Rewrite)
;;; Command: ARCP-ALL
;;; Automatically routes 90-degree orthogonal lightweight polylines with 
;;; horizontal exit stubs between dynamic block point parameters based on rules.
;;; ============================================================================

(vl-load-com)

;; ----------------------------------------------------------------------------
;; 1. UNIFIED CONFIGURATION
;; Format: ("Source Parameter" . ("Target Parameter" "Target Layer"))
;; ----------------------------------------------------------------------------
(setq *AP:RULES*
  '(
    ("HDMI Out"     . ("HDMI In 1" "HDMI"))
    ("HDMI Out"     . ("HDMI In 2" "HDMI"))
    ("OPTICAL OUT"  . ("OPTICAL IN" "OPTICAL"))
    ("CAT6 SRC"     . ("CAT6 DST"   "NETWORK"))
    ("ANALOG OUT"   . ("ANALOG IN"  "ANALOG AUDIO"))
   )
)

(setq *AP:STUB-LEN* 12.0) ; Horizontal departure distance before 90-degree bend

;; ----------------------------------------------------------------------------
;; 2. ACTIVE-X LAYER UTILITY
;; Ensures target layer exists in the drawing database without command prompts.
;; ----------------------------------------------------------------------------
(defun AP:EnsureLayer (doc layerName / layers)
  (setq layers (vla-get-Layers doc))
  (if (vl-catch-all-error-p
        (vl-catch-all-apply 'vla-Item (list layers layerName)))
    (vla-Add layers layerName))
  layerName)

;; ----------------------------------------------------------------------------
;; 3. SINGLE-PASS PROPERTY EXTRACTION & CACHING
;; Scans each selected dynamic block once, transforming local X/Y parameter
;; coordinates into WCS points (accounting for scale, mirroring, and rotation).
;; ----------------------------------------------------------------------------
(defun AP:BuildBlockCache (ss / i ename obj d ip n a sx sy props rawProps 
                              pName pVal baseName coordAxis entry existing 
                              wcsPt blockParams cache)
  (setq i 0)
  (repeat (sslength ss)
    (setq ename (ssname ss i)
          obj   (vlax-ename->vla-object ename))
    
    (if (= :vlax-true (vla-get-IsDynamicBlock obj))
      (progn
        (setq d  (entget ename)
              ip (cdr (assoc 10 d))
              n  (cdr (assoc 210 d))
              a  (cdr (assoc 50 d))
              sx (cdr (assoc 41 d))
              sy (cdr (assoc 42 d))
              rawProps nil)
        
        ;; Gather all X/Y dynamic property values into a temporary alist
        (foreach p (vlax-invoke obj 'GetDynamicBlockProperties)
          (setq pName (strcase (vla-get-PropertyName p))
                pVal  (vlax-get p 'Value))
          (cond
            ((wcmatch pName "* X")
             (setq baseName (substr pName 1 (- (strlen pName) 2)))
             (setq existing (assoc baseName rawProps))
             (if existing
               (setq rawProps (subst (cons baseName (list pVal (caddr existing))) existing rawProps))
               (setq rawProps (cons (cons baseName (list pVal nil)) rawProps))))
            ((wcmatch pName "* Y")
             (setq baseName (substr pName 1 (- (strlen pName) 2)))
             (setq existing (assoc baseName rawProps))
             (if existing
               (setq rawProps (subst (cons baseName (list (cadr existing) pVal)) existing rawProps))
               (setq rawProps (cons (cons baseName (list nil pVal)) rawProps))))))
        
        ;; Convert complete X/Y pairs into transformed WCS coordinates
        (setq blockParams nil)
        (foreach item rawProps
          (if (and (cadr item) (caddr item))
            (progn
              (setq px (* (cadr item) sx)
                    py (* (caddr item) sy)
                    wcsPt (trans (list (+ (car ip) (- (* px (cos a)) (* py (sin a))))
                                       (+ (cadr ip) (+ (* px (sin a)) (* py (cos a))))
                                       (caddr ip))
                                 n 0))
              (setq blockParams (cons (cons (car item) wcsPt) blockParams)))))
        
        (if blockParams
          (setq cache (cons (reverse blockParams) cache)))))
    (setq i (1+ i)))
  (reverse cache))

;; Retrieves ordered WCS points for a specific parameter from the memory cache
(defun AP:GetPointsFromCache (cache paramName / targetKey match pts)
  (setq targetKey (strcase paramName))
  (foreach blk cache
    (if (setq match (assoc targetKey blk))
      (setq pts (cons (cdr match) pts))))
  (reverse pts))

;; ----------------------------------------------------------------------------
;; 4. GEOMETRY ROUTING ENGINE
;; Calculates horizontal exit stub and 90-degree orthogonal turn coordinates.
;; ----------------------------------------------------------------------------
(defun AP:ComputeOrthogonalRoute (pt1 pt2 stubLen / stubPt cornerPt)
  (if (not (equal pt1 pt2 1e-6))
    (progn
      ;; 1. Horizontal departure along X-axis
      (setq stubPt (list (if (> (car pt2) (car pt1))
                           (+ (car pt1) stubLen)
                           (- (car pt1) stubLen))
                         (cadr pt1)
                         (caddr pt1)))
      ;; 2. 90-degree turn aligned with target Y-axis
      (setq cornerPt (list (car stubPt) (cadr pt2) (caddr stubPt)))
      (list pt1 stubPt cornerPt pt2))))

;; ----------------------------------------------------------------------------
;; 5. ACTIVE-X POLYLINE GENERATOR
;; Creates a native Lightweight Polyline directly in Model/Paper Space.
;; ----------------------------------------------------------------------------
(defun AP:CreateLWPolyline (space pts layerName / flatPts sa pline)
  (if pts
    (progn
      ;; Flatten 3D WCS points into 2D X/Y safearray required by AddLightWeightPolyline
      (setq flatPts (apply 'append (mapcar '(lambda (p) (list (car p) (cadr p))) pts)))
      (setq sa (vlax-make-safearray vlax-vbDouble (cons 0 (1- (length flatPts)))))
      (vlax-safearray-fill sa flatPts)
      
      (setq pline (vla-AddLightWeightPolyline space sa))
      (vla-put-Layer pline layerName)
      pline)))

;; ----------------------------------------------------------------------------
;; 6. MASTER COMMAND
;; ----------------------------------------------------------------------------
(defun C:ARCP-ALL ( / *error* doc space ss cache rule srcParam dstParam 
                      targetLayer srcPts dstPts i routePts count)
  (setq doc   (vla-get-ActiveDocument (vlax-get-acad-object))
        space (vla-get-ModelSpace doc))

  (defun *error* (msg)
    (vla-EndUndoMark doc)
    (if (not (wcmatch (strcase msg) "*BREAK*,*CANCEL*,*EXIT*"))
      (princ (strcat "\nARCP-ALL Error: " msg)))
    (princ))

  ;; Prompt for selection (supports pre-selection)
  (if (setq ss (ssget "_I" '((0 . "INSERT"))))
    (princ "\nUsing pre-selected blocks.")
    (progn
      (princ "\nSelect dynamic blocks in routing order: ")
      (setq ss (ssget '((0 . "INSERT"))))))
  (sssetfirst nil nil)

  (if ss
    (progn
      (vla-StartUndoMark doc)
      
      ;; Build single-pass property cache
      (setq cache (AP:BuildBlockCache ss))
      
      ;; Process each routing rule
      (foreach rule *AP:RULES*
        (setq srcParam    (car rule)
              dstParam    (cadr rule)
              targetLayer (caddr rule)
              srcPts      (AP:GetPointsFromCache cache srcParam)
              dstPts      (AP:GetPointsFromCache cache dstParam))
        
        (if (and srcPts dstPts)
          (progn
            (AP:EnsureLayer doc targetLayer)
            (setq i 0
                  count 0)
            
            ;; Index-match pairing (1st source -> 1st target, 2nd -> 2nd, etc.)
            (while (and (< i (length srcPts)) (< i (length dstPts)))
              (setq routePts (AP:ComputeOrthogonalRoute 
                               (nth i srcPts) 
                               (nth i dstPts) 
                               *AP:STUB-LEN*))
              (if routePts
                (progn
                  (AP:CreateLWPolyline space routePts targetLayer)
                  (setq count (1+ count))))
              (setq i (1+ i)))
            
            (if (> count 0)
              (princ (strcat "\nRouted " (itoa count) " connection(s): " 
                             srcParam " -> " dstParam " [Layer: " targetLayer "]"))))
          (princ (strcat "\nSkipped rule (" srcParam " -> " dstParam "): missing matching ports."))))
      
      (vla-EndUndoMark doc))
    (princ "\nNo blocks selected."))
  (princ))

(princ "\nArcPoint (ActiveX Edition) loaded - type ARCP-ALL to execute.")
(princ)