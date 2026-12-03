;;; ======================================================================
;;; YULI.lsp - QSELECT on everything inside a closed polyline boundary
;;; ----------------------------------------------------------------------
;;; Usage:
;;; 1. Draw a rectangle (or any closed polyline) around some objects.
;;; 2. Select the rectangle (gripped), type YULI, press Enter.
;;; (If nothing is gripped, YULI prompts you to pick the boundary.)
;;; 3. QSELECT opens with "Apply to: Current selection" already set to
;;; the objects inside the boundary (the boundary itself excluded).
;;;
;;; Selection mode:
;;; "_WP" = Window Polygon -> only objects FULLY inside the boundary
;;; "_CP" = Crossing Polygon -> objects inside OR touching the boundary
;;; ======================================================================
(vl-load-com)
(setq *YULI-MODE* "_WP") ; change to "_CP" if you want crossing behavior
;; --- Is this entity a closed LW/2D/3D polyline? -------------------------
(defun yuli:closed-poly-p (ent / ed typ)
(setq ed (entget ent)
typ (cdr (assoc 0 ed)))
(and (member typ '("LWPOLYLINE" "POLYLINE"))
(= 1 (logand 1 (cdr (assoc 70 ed))))
(zerop (logand (cdr (assoc 70 ed)) (+ 16 64))) ; not mesh / polyface
)
)
;; --- Vertex list in current UCS -----------------------------------------
(defun yuli:verts (ent / ed pts elev v vd from bulge)
(setq ed (entget ent))
(if (= (cdr (assoc 0 ed)) "LWPOLYLINE")
(progn
(setq elev (cond ((cdr (assoc 38 ed))) (0.0)))
(foreach d ed
(cond
((= (car d) 10)
(setq pts (cons (trans (list (cadr d) (caddr d) elev) ent 1) pts)))
((and (= (car d) 42) (not (equal (cdr d) 0.0 1e-10)))
(setq bulge T))
)
)
 )
;; heavy POLYLINE: 3D polylines store WCS vertices, 2D store OCS
(progn
(setq from (if (= 8 (logand 8 (cdr (assoc 70 ed)))) 0 ent)
v (entnext ent))
(while (and v (= "VERTEX" (cdr (assoc 0 (setq vd (entget v))))))
(if (zerop (logand 16 (cdr (assoc 70 vd)))) ; skip spline frame pts
(setq pts (cons (trans (cdr (assoc 10 vd)) from 1) pts)))
(if (not (equal (cond ((cdr (assoc 42 vd))) (0.0)) 0.0 1e-10))
(setq bulge T))
(setq v (entnext v))
)
)
)
(if bulge
(princ "\nNote: boundary has arc segments - treated as straight chords."))
(setq pts (reverse pts))
;; drop duplicated closing vertex if present
(if (and (> (length pts) 2) (equal (car pts) (last pts) 1e-8))
(setq pts (reverse (cdr (reverse pts)))))
;; ssget polygon wants 2D-ish points; flatten to UCS XY
(mapcar '(lambda (p) (list (car p) (cadr p))) pts)
)
;; --- Get the boundary: gripped first, otherwise prompt ------------------
(defun yuli:get-boundary (/ ss ent i e sel)
(if (setq ss (ssget "_I"))
(progn
(setq i 0)
(while (and (not ent) (< i (sslength ss)))
(setq e (ssname ss i))
(if (yuli:closed-poly-p e) (setq ent e))
(setq i (1+ i))
)
)
)
(sssetfirst nil nil)
(while (not ent)
(setq sel (entsel "\nSelect closed polyline boundary: "))
(cond
((null sel)
(if (= 52 (getvar "ERRNO")) (exit))) ; Enter = quit
((yuli:closed-poly-p (car sel))
 (setq ent (car sel)))
(T (princ "\nThat is not a closed polyline."))
)
)
ent
)
;; --- Announcement dialog (DCL written to a temp file, so no .dcl needed) -
(defun yuli:announce (/ fn f id)
(setq fn (vl-filename-mktemp "yuli" nil ".dcl"))
(if (setq f (open fn "w"))
(progn
(foreach line
'("yuli_announce : dialog {"
" label = \"YULI\";"
" : text {"
" label = \"ANNOUNCE YULI HAHAHAHAAA\";"
" alignment = centered;"
" }"
" spacer;"
" ok_only;"
"}")
(write-line line f))
(close f)
(if (and (> (setq id (load_dialog fn)) 0)
(new_dialog "yuli_announce" id))
(progn
(action_tile "accept" "(done_dialog 1)")
(start_dialog)
(unload_dialog id))
(progn
(if (> id 0) (unload_dialog id))
(princ "\nANNOUNCE YULI HAHAHAHAAA (dialog failed to load)")))
(vl-file-delete fn)
)
)
(princ)
)
;; --- Main command -------------------------------------------------------
(defun c:YULI (/ *error* app doc ent obj pts minp maxp p1 p2 dx dy
zoomed inner)
(setq app (vlax-get-acad-object)
 doc (vla-get-ActiveDocument app))
(defun *error* (msg)
(if zoomed (vl-catch-all-apply 'vla-ZoomPrevious (list app)))
(if (and msg (not (wcmatch (strcase msg) "*CANCEL*,*QUIT*,*EXIT*")))
(princ (strcat "\nYULI error: " msg)))
(princ)
)
(if (zerop (getvar "PICKFIRST"))
(progn
(setvar "PICKFIRST" 1)
(princ "\nPICKFIRST was 0 - set to 1 so QSELECT can use the selection.")))
(setq ent (yuli:get-boundary)
obj (vlax-ename->vla-object ent)
pts (yuli:verts ent))
(if (< (length pts) 3)
(progn (princ "\nBoundary needs at least 3 vertices.") (exit)))
;; Polygon selection only sees what's on screen - zoom to the boundary
(vla-GetBoundingBox obj 'minp 'maxp)
(setq minp (vlax-safearray->list minp)
maxp (vlax-safearray->list maxp)
dx (* 0.1 (- (car maxp) (car minp)))
dy (* 0.1 (- (cadr maxp) (cadr minp)))
p1 (list (- (car minp) dx) (- (cadr minp) dy) 0.0)
p2 (list (+ (car maxp) dx) (+ (cadr maxp) dy) 0.0))
(vla-ZoomWindow app (vlax-3d-point p1) (vlax-3d-point p2))
(setq zoomed T)
(setq inner (ssget *YULI-MODE* pts))
(vla-ZoomPrevious app)
(setq zoomed nil)
(if (and inner (ssmemb ent inner))
(ssdel ent inner))
(if (or (null inner) (zerop (sslength inner)))
(princ "\nNo objects found inside the boundary.")
(progn
 (princ (strcat "\n" (itoa (sslength inner))
" object(s) inside boundary - opening QSELECT..."))
(yuli:announce) ; waits here until OK is clicked
(sssetfirst nil inner)
;; queued so it runs after YULI ends, with the selection still gripped
(vla-SendCommand doc "_.QSELECT ")
)
)
(princ)
)
(princ "\nYULI loaded. Select a closed polyline and type YULI.")
(princ)