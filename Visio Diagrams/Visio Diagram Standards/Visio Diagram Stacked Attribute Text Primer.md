Stacked attribute text primer
Dec 21, 2026 · @Light
How to make long attribute text stack onto a second line inside its block instead of running past the edge. The worked model is NET - WIFI DEVICE and Section 4A of NetGrid.lsp (tested Dec 21).

1. Set up the block
1.  Open the block in the Block Editor and select the attribute (DEVICE_MODEL, for example).
2.  In Properties, set Multiple lines to Yes.
3.  Set Justify to Middle center and put the attribute at the center of its space, so one line and two lines both sit centered.
4.  Keep the default text short (MODEL). A long default makes the block measure wider than it is.
5.  Text width: leave it at 0 to use the block's width, or set a smaller one for a narrower space (BATTMAN > Edit > Text Options > Multiline Text Width).
6.  Save the block. Nothing else in the drawing needs to change.

2. What to leave as single line
1.  DEVICE_TAG and SRC_n. Connect reads these, and a line break would break the match. Port labels too, unless Light chooses to stack them.
2.  DEVICE_NAME, unless that routine's Connect turns \P back into a space when it reads the name. The line break is stored in the text as \P, so it would show up in the pills.

3. Add the code to the Grid file
1.  Add the setting to Section 1, using the routine's own prefix (VG, NG, ...) here and in the functions:
(setq *NG:WRAP-PAD* 1.0)       ; Clear space each side of a multiple-line attribute inside its block
2.  Replace the routine's SetAtts with these three functions:

```
;; Width of txt in attribute a's text style and height.
(defun NG:TextWidth (a txt / sty box)
  (setq sty (vla-get-StyleName a)
        box (textbox (list (cons 1 txt)
                           (cons 7 sty)
                           (cons 40 (vla-get-Height a))
                           (cons 41 (cdr (assoc 41 (tblsearch "STYLE" sty)))))))
  (- (caadr box) (caar box)))

;; Fills multiple-line attribute a, starting a new line (\P) at a space when a line would pass its
;; own width, or w when its own is 0 or wider than w.
(defun NG:SetWrapped (a txt w / own i word line new out)
  (setq own (vla-get-MTextBoundaryWidth a)
        w   (if (< 0.0 own w) own w)
        out "")
  (while (/= txt "")
    (setq i    (vl-string-search " " txt)
          word (if i (substr txt 1 i) txt)
          txt  (if i (substr txt (+ i 2)) "")
          new  (if line (strcat line " " word) word))
    (if (and line (> (NG:TextWidth a new) w))
      (setq out  (strcat out line "\\P")
            line word)
      (setq line new)))
  (vla-put-TextString a (strcat out (if line line ""))))

;; pairs: (("TAG" . "value") ...). Tags not in the block are ignored. w = widest wrapped line.
(defun NG:SetAtts (obj pairs w / hit)
  (if (= (vla-get-HasAttributes obj) :vlax-true)
    (foreach a (vlax-invoke obj 'GetAttributes)
      (if (setq hit (assoc (strcase (vla-get-TagString a)) pairs))
        (if (= (vla-get-MTextAttribute a) :vlax-true)
          (NG:SetWrapped a (cdr hit) w)
          (vla-put-TextString a (cdr hit)))))))
```

3.  Measure the block right after it is inserted, before its attributes are filled, and pass SetAtts the width: the box's width minus 2 x WRAP-PAD.
4.  Do not use vla-put-MTextAttributeContent with vla-UpdateMTextAttribute. On NET - WIFI DEVICE it put the default text back.

4. How it behaves
1.  Text breaks at spaces only. One long word never breaks, so it can still run past the edge.
2.  Text that fits stays on one line. Single-line attributes fill as before.
3.  It uses as many lines as it needs. If the text gets too tall, lower the text height in the block or shorten the value on the sheet.

5. Check in CAD
1.  Erase the last run, APPLOAD the Grid file and run the Grid command.
2.  A long value stacks, a short one stays on one line, and both sit centered.
