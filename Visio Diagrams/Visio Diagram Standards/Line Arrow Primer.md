Line arrow primer
Dec 22, 2026 · @Light
How to add filled arrows to both ends of the lines a Connect file draws. The arrow is a block Light draws, not something the code draws. The worked model is NET - ARROW and Section 5B of NetConnect.lsp (Change 2, tested Dec 22). The code below is written for Video (VidConnect.lsp) and has not been tested in CAD yet.

1. Draw the block
1.  Name it <PREFIX> - ARROW (VID - ARROW). Each routine has its own arrow block, as with the pills. NET - ARROW can be copied and renamed.
2.  Draw it pointing right, with the base point at the tip (0,0).
3.  Network size: 3" long and 3" wide. Back corners at -3,1.5 and -3,-1.5.
4.  Back edge: a straight line, or for the PDF's curved back an arc through -3,1.5, then -2.5,0, then -3,-1.5.
5.  Fill it with a SOLID hatch.
6.  Everything on layer 0, color ByLayer, linetype Continuous, so it takes the color of its line's layer.
7.  No attributes.
8.  Measure the distance between two neighboring ports on the hub block. If it is under about 3.25", make the arrow 0.25" narrower than that distance so arrows don't touch.

2. How it works
1.  Connect inserts one arrow at each end of a line, turned to follow the line and on the line's layer.
2.  The line and the arrow tip stop 1/2" short of the port attribute's justification point (PORT-GAP).
3.  Arrows get the same xdata tags as the line, plus "ARROW", so a rerun deletes and redraws them. The Common file's DeleteTagged already covers blocks, so Common doesn't change.
4.  If the arrow block isn't in the drawing, the lines are still drawn and the report says so.
5.  A run with pills but no line gets no arrows.

3. Room between the port and the pill
The pill must start at least PORT-GAP plus the arrow's length from the port (0.5 + 3 = 3.5").
1.  Network measures to the near end of the pill, so *NC:PILL-GAP* went from 3.0 to 3.5.
2.  Video measures to the pill's insertion point (*VC:PILL-DIST*, 12"). VID - TAG is 12" wide, so if its insertion point is at its center, the pill starts 6" from the port and the arrow fits with no change. Check the insertion point first.

4. Add the code to VidConnect.lsp
Only VidConnect.lsp changes. The parts run from the bottom of the file up. Line numbers are from VidConnect Change 3, Step 3; check them against the latest commit first.

Part A: VC:Run, replace lines 258 and 260-261 (report)
Line 258:
```
    (princ (strcat "\nRemoved " (itoa removed) " old line(s), pill(s) and arrow(s).")))
```
Lines 260-261:
```
  (if (and (> (car drawn) 0) (not (tblsearch "BLOCK" pill)))
    (princ (strcat "\nNo " pill " block in this drawing, so no pills were added.")))
  (if (and (> (car drawn) 0) (not (tblsearch "BLOCK" arrow)))
    (princ (strcat "\nNo " arrow " block in this drawing, so no arrows were added.")))
```

Part B: VC:Run, replace lines 244-245 (arrows are not equipment)
```
      ;; Pills and arrows from an earlier run are not equipment
      ((member (VD:EffName e) (list pill arrow)))
```

Part C: VC:Run, replace lines 233-236 (adds the local arrow)
```
(defun VC:Run (ss / olderr markStarted space pill arrow i e x hs items untagged removed res drawn)
  (VD:StartCmd "VIDCONNECT")
  (setq space    (vla-get-ModelSpace (vla-get-ActiveDocument (vlax-get-acad-object)))
        pill     (VD:BlockName *VD:PILL-WORD*)
        arrow    (VD:BlockName *VC:ARROW-WORD*)
```

Part D: comments only
Line 222:
```
                     '(lambda (vals) ; vals = (from to), plus "PILL" or "ARROW"
```
Line 216:
```
;; Deletes VIDCONNECT lines, pills and arrows into a selected block, or with either end gone.
```

Part E: VC:DrawPairs, replace lines 202-207 (stops the line short of both ports, then adds the arrows)
```
        ;; Both ends are ports
        (setq pts   (reverse (VC:OffPort (reverse (VC:OffPort pts))))
              pline (VD:CreateLWPolyline space pts (cadr pr))
              tags  (list (car (car pr)) (cadr (car pr)))
              len   (vlax-curve-getDistAtParam pline (vlax-curve-getEndParam pline))
              ;; PILL-DIST is from the port. Short lines put each pill a third of the way in
              d     (min (- *VC:PILL-DIST* *VC:PORT-GAP*) (/ len 3.0)))
        (VD:PutXdata (vlax-vla-object->ename pline) *VD:XDATA-APP* tags)
        (VC:Arrow space (cadr pts) (car pts) (cadr pr) tags)
        (VC:Arrow space (cadr (reverse pts)) (last pts) (cadr pr) tags)
```

Part F: replace line 192 (comment)
```
;; near each end and an arrow at both ends. Returns (count failedLabels).
```

Part G: insert after line 187 (before the 5B header)
```
;; ----------------------------------------------------------------------------
;; 5A-1. ARROWS
;; A VID - ARROW at each end of a line, on the line's layer, tagged like the line plus
;; "ARROW" so a rerun deletes it. Skipped when the drawing has no VID - ARROW block.
;; ----------------------------------------------------------------------------
;; Arrow with its tip on pt, pointing away from prev (the line's next point in). The block is
;; drawn pointing right with its insertion point at the tip.
(defun VC:Arrow (space prev pt layer tags / name obj)
  (setq name (VD:BlockName *VC:ARROW-WORD*))
  (if (tblsearch "BLOCK" name)
    (progn
      (setq obj (vla-InsertBlock space (vlax-3d-point (car pt) (cadr pt) 0.0) name
                                 1.0 1.0 1.0 (angle prev pt)))
      (vla-put-Layer obj layer)
      (VD:PutXdata (vlax-vla-object->ename obj) *VD:XDATA-APP* (append tags '("ARROW"))))))

;; pts with the first point moved *VC:PORT-GAP* along the line, clear of its port.
(defun VC:OffPort (pts)
  (cons (polar (car pts) (angle (car pts) (cadr pts)) *VC:PORT-GAP*) (cdr pts)))

```

Part H: insert after line 10 (settings)
```
(setq *VC:ARROW-WORD* "ARROW") ; Arrow block word (VID - ARROW) at both ends of every line
(setq *VC:PORT-GAP* 0.5)   ; Port (attribute justification point) to the end of its line and arrow tip
```

5. Other routines
1.  Swap VC: and VD: for the routine's own prefixes.
2.  Only pull back line ends that sit on a port. In Network, the WiFi lines and the TO ISP WAN text end keep their full length, because they don't end on an attribute.
3.  Record in the routine's plan file which lines get arrows. Video's plan file says "No arrows" in its Pills rule and in the Dec 15 entry, so both need updating.

6. Check in CAD
1.  Load the Common file, then the Connect file, and run the Connect command on the whole diagram.
2.  Arrow tips are 1/2" from the port's justification point at both ends, and point at the port.
3.  Arrows match their line's color, clear their pills and don't touch each other at the hub.
4.  Check the hub to hub line (matrix to AVR) and the short balun to display lines.
5.  Run it again. Arrows are replaced, not doubled.
6.  If the draw order looks wrong after running Connect by itself, run the Grid command instead (seen in Network, Dec 22).
