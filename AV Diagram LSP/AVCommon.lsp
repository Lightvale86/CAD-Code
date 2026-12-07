;; Holds AV common functions and constants used by the AVConnect/AVSpeaker LISP routines.

(vl-load-com)
(setq *AP:STUB-LEN* 12.0) ; Horizontal departure distance before 90-degree bend
(setq *AP:XDATA-APP* "AVCONNECT") ; Xdata application name used to tag AVCONNECT lines

;; Block names (effective name, ALL CAPS) that count as multi-input hubs.
;; Hubs are kept out of rows; each row's last block connects to the nearest one.
(setq *AP:HUB-NAMES* '("CONNECTION HUB"))

;; Signal type -> layer. The type is the start of the port name
;; ("CAT6 OUT" -> "CAT6"). Types not listed here, or layers missing from
;; the drawing, use the current layer.
(setq *AP:TYPE-LAYERS*
  '(
    ("HDMI"    . "HDMI")
    ("OPTICAL" . "HDMI")
    ("CAT6"    . "NETWORK")
    ("ANALOG"  . "ANALOG AUDIO")
   )
)

;; ----------------------------------------------------------------------------
;; 1. SIGNAL TYPE LAYER LOOKUP
;; Returns the layer for a signal type from *AP:TYPE-LAYERS*. Falls back to
;; the current layer if the type is not listed or the layer is not in the drawing.
;; ----------------------------------------------------------------------------
(defun AP:LayerForType (sigType / layerName)
  (setq layerName (cdr (assoc (strcase sigType) *AP:TYPE-LAYERS*)))
  (if (and layerName (tblsearch "LAYER" layerName))
    layerName
    (getvar "CLAYER")))

;; ----------------------------------------------------------------------------
;; 2. SINGLE-PASS PROPERTY EXTRACTION & CACHING
;; Scans one dynamic block, transforming local X/Y parameter
;; coordinates into WCS points (accounting for scale, mirroring, and rotation).
;; Returns that block's (NAME . WCS point) list.
;; ----------------------------------------------------------------------------
(defun AP:BuildBlockCache (ename / obj d ip n a sx sy rawProps 
                              pName pVal baseName existing 
                              wcsPt blockParams allowed px py)
  (setq obj      (vlax-ename->vla-object ename)
        d        (entget ename)
        ip       (cdr (assoc 10 d))
        n        (cdr (assoc 210 d))
        a        (cdr (assoc 50 d))
        sx       (cdr (assoc 41 d))
        sy       (cdr (assoc 42 d)))
  
  ;; Gather all X/Y dynamic property values into a temporary alist.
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
  
  ;; Keep only the ports named by the block's IN and OUT attributes
  ;; (set by the block property table for the current row).
  ;; Blocks without IN/OUT attributes keep all of their ports.
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (if (member (strcase (vla-get-TagString att)) '("IN" "OUT"))
        (setq allowed (cons (strcase (vla-get-TextString att)) allowed)))))
  (if allowed
    (setq rawProps (vl-remove-if-not '(lambda (r) (member (car r) allowed)) rawProps)))

  ;; Convert complete X/Y pairs into transformed WCS coordinates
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
  (reverse blockParams))

;; ----------------------------------------------------------------------------
;; 3. GEOMETRY ROUTING ENGINE
;; Calculates horizontal exit stub and 90-degree orthogonal turn coordinates.
;; ----------------------------------------------------------------------------
(defun AP:ComputeOrthogonalRoute (pt1 pt2 stubLen / stubPt cornerPt)
  (cond
;; Same point: nothing to draw
    ((equal pt1 pt2 1e-6) nil)

;; Level points: straight two-point line
    ((equal (cadr pt1) (cadr pt2) 1e-6)
     (list pt1 pt2))

;; Different heights: horizontal stub, then 90-degree turn
    (T
     (setq stubPt (list (if (> (car pt2) (car pt1))
                          (+ (car pt1) stubLen)
                          (- (car pt1) stubLen))
                        (cadr pt1)
                        (caddr pt1)))
     (setq cornerPt (list (car stubPt) (cadr pt2) (caddr stubPt)))
     (list pt1 stubPt cornerPt pt2))))

;; ----------------------------------------------------------------------------
;; 4. ACTIVE-X POLYLINE GENERATOR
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
      (vla-put-Color pline acByLayer)
      pline)))

;; ----------------------------------------------------------------------------
;; 4A. LINE TAGGING
;; Attaches xdata to a polyline so later runs can recognize it.
;; Tag layout under *AP:XDATA-APP*:
;;   1000 = rule name (e.g. "CAT6 OUT>CAT6 IN")
;;   1000 = source block handle
;;   1000 = target block handle
;; ----------------------------------------------------------------------------
(defun AP:TagLine (pline srcHandle dstHandle ruleName / ename d)
  (if (and pline srcHandle dstHandle)
    (progn
      (regapp *AP:XDATA-APP*) ; returns nil if already registered, which is fine
      (setq ename (handent (vla-get-Handle pline))
            d     (entget ename))
      (entmod
        (append d
                (list (list -3 (list *AP:XDATA-APP*
                                     (cons 1000 ruleName)
                                     (cons 1000 srcHandle)
                                     (cons 1000 dstHandle)))))))))

;; ----------------------------------------------------------------------------
;; 4B. OLD LINE CLEANUP
;; Deletes every polyline tagged by AVCONNECT whose source or target block
;; handle is in the handles list. Untagged lines are never selected.
;; Lines on locked layers are skipped. Returns the number deleted.
;; ----------------------------------------------------------------------------
(defun AP:DeleteTaggedLines (handles / tagged i ename xd vals src dst removed)
  (setq removed 0)
  (if (and handles
           (setq tagged (ssget "_X" (list '(0 . "LWPOLYLINE")
                                          (list -3 (list *AP:XDATA-APP*))))))
    (progn
      (setq i 0)
      (repeat (sslength tagged)
        (setq ename (ssname tagged i)
              xd    (cdr (assoc *AP:XDATA-APP*
                                (cdr (assoc -3 (entget ename (list *AP:XDATA-APP*))))))
              vals  (mapcar 'cdr (vl-remove-if-not '(lambda (g) (= (car g) 1000)) xd))
              src   (cadr vals)   ; vals = (rule source target)
              dst   (caddr vals))
        (if (and (or (member src handles) (member dst handles))
                 (not (vl-catch-all-error-p
                        (vl-catch-all-apply 'vla-Delete
                          (list (vlax-ename->vla-object ename))))))
          (setq removed (1+ removed)))
        (setq i (1+ i)))))
  removed)

;; Layer for hub-to-speaker lines. Falls back to the current layer if missing.
(setq *SP:LAYER* "IR - Speaker")

;; ----------------------------------------------------------------------------
;; 5. SPEAKER LAYER LOOKUP
;; Returns *SP:LAYER* if it is in the drawing, otherwise the current layer.
;; ----------------------------------------------------------------------------
(defun SP:SpeakerLayer ()
  (if (tblsearch "LAYER" *SP:LAYER*)
    *SP:LAYER*
    (getvar "CLAYER")))