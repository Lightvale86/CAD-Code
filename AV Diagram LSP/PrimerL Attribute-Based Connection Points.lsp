Primer: Attribute-Based Connection Points
Dec 9, 2026 · @Light
What changes
Connection points can come from attributes as well as point parameters. Only AP:BuildBlockCache in AVCommon.lsp changes.
1.  Today: AP:BuildBlockCache (AVCommon lines 42-92) reads dynamic properties named <PORT> X / <PORT> Y, transforms them to WCS, and returns (("CAT6 OUT" . pt) ...).
2.  After: it also reads attributes whose tag marks them as ports and adds ("CAT6 OUT" . pt) entries to the same list.
3.  Unchanged: AVConnect pairing, hub pairing, AP:ComputeClearRoute, AP:CreateLWPolyline, AP:TagLine, AP:DeleteTaggedLines, *AP:TYPE-LAYERS*. They only consume the list.
4.  Existing AV blocks keep working, because point parameters are still read.
Block prep in the Block Editor
Each port is one attribute: the tag names the port, the position is the connection point, the value is the label shown.
1.  Tag convention: prefix P_ and use _ for spaces. P_CAT6_OUT becomes "CAT6 OUT"; P_PORT_5 becomes "PORT 5". The prefix keeps NAME, MODEL, IN and OUT from being read as ports.
2.  Justification: set it so the alignment point sits exactly where the line should land, e.g. Middle Right on a port at the block's right edge.
3.  Lock position = Yes, so a grip-move on one insert can't shift a connection point.
4.  Not Constant. Constant attributes are not returned by GetAttributes.
5.  Ports with no visible label (AV blocks): set Invisible = Yes. The position is still readable.
6.  Visibility states: add each port attribute to the states where that port exists. Include port attributes in any Move/Stretch action selection set that should carry them.
7.  Network switch: P_PORT_1 ... P_PORT_48, plus NAME and MODEL. The routine writes the device label into each port's value.
Code change in AVCommon.lsp
One change of about 4 steps, ordered bottom-up so line numbers above stay valid. Line numbers are from the current AVCommon.lsp.
1.  Step 1, line 92 (return): append the attribute ports to blockParams before (reverse blockParams). If a port name exists as both a point and an attribute, keep the attribute.
2.  Step 2, lines 74-79 (IN/OUT loop): in the same GetAttributes loop, collect every tag matching P_*. Turn the tag into a port name (drop P_, _ to space) and get its point from the Step 4 helper. Run the collected list through the same allowed filter so AV blocks still respect the IN/OUT table.
3.  Step 3, lines 42-44 (defun header): add the new local variables, and update the 2. header comment to say ports come from points or P_ attributes.
4.  Step 4, after line 35 (new section 1A): helper AP:AttPortPoint. For a Left-aligned attribute it returns InsertionPoint, otherwise TextAlignmentPoint. ActiveX returns these in WCS, so no scale, rotation or mirror math is needed.
AVConnect.lsp: no change. AVSpeaker.lsp: check whether it calls AP:BuildBlockCache or reads points its own way before relying on attributes there.
Gotchas
1.  Hidden ports still report a position. Attributes outside the current visibility state are still returned by GetAttributes. AV blocks are covered by the IN/OUT filter; the network routine must only use ports up to the switch's port count.
2.  Unlocked attributes move with grips. Lock position = Yes on every port attribute.
3.  Blank values are fine. A port attribute with an empty value still has a position.
4.  Bounding boxes. AP:BlockBoxes uses GetBoundingBox, which includes attribute text. Long labels past the block edge widen the box routes avoid.
5.  Tag typos fail silently. P_CAT6OUT becomes "CAT6OUT" and matches nothing, so no line is drawn.
Testing checklist
[ ] Run AVCONNECT on an existing AV drawing with untouched blocks; lines match the previous result.
[ ] Add one P_CAT6_OUT attribute to a test copy of ROOM CONNECTIONS, delete its CAT6 OUT point, and rerun; the line lands on the attribute.
[ ] Rotate, scale and mirror that test block; the line still lands on the port.
[ ] Switch its IN/OUT row; the attribute port is skipped when the table excludes it.
[ ] Rerun; old tagged lines are deleted and redrawn, with no duplicates.