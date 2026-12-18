# Control Diagram: Excel-to-AutoCAD Plan

How to use this planner:
1. Copy this file into the new diagram set's folder and rename it `<Set>-Diagram-Plan.md`.
2. Replace every `<...>` blank. Lines marked "Example (video)" show how the Video diagram filled that blank; delete them once yours is filled.
3. Work the decisions in section 8 in order, one thread each. Mark each one DECIDED with the outcome and date, and update the sections it touches.
4. No code until the plan is settled, except where section 9 says otherwise.

Goal: fill one Excel workbook, run one LISP command, pick the diagram, and get every control device block placed, named and connected, matching the style of the 1100 Uptown Control sheet.
Built on: VidCommon / VidGrid / VidConnect (code only; the Video PDF is not a style reference).
Example (video): built on NetGrid / NetCommon / NetConnect, matching the 1100 Uptown Video sheet.

Names below (sheets, columns, blocks, commands) are proposals until their decision is made.

## 1. What the example drawing contains
1. Frames / locations: one EQUIPMENT CLOSET frame; all devices stacked in one column inside it.
2. Equipment and ports: each device is drawn as its rear panel, with every port labelled (HDMI, speaker outs, etc.), but only control ports get lines. Control ports sit on the LEFT edge whether they send or receive (Cinema 40 12V Trigger Out, SIPA IR 1-3, cable box IR). Non-control ports sit where the panel puts them, mostly outputs on the right.
   1. Marantz CINEMA 40 "Media Rm Surround Sound": 12V Trigger Out (control); HDMI 1-7, Analog A/V CD, HDMI Monitor Out, speaker and sub outs (labels only).
   2. B&W CDA-2HD "Media Room Sub Amp": 12V Trigger In (control); Analog Audio In, Spkr Out L/R, Analog Audio Out (labels only).
   3. Savant SIPA125SM-10 "SIPA # 1": IR group header with IR 1, 2, 3 (control); Analog Audio In, Spkr Out L/R, Analog Audio Out (labels only).
   4. OFE Equipment "CABLE BOX 1 / 2": IR in (control); HDMI Out (label only).
3. Block text: model line on top (OFE devices show red "OFE Equipment" instead), name line on the bottom, port labels at the edges, a group header ("IR") over numbered ports.
4. Lines: one color per signal (12V brown, IR red), orthogonal, routed out the left side and back; an arrowhead at BOTH ends where the line meets a port; no end labels. (Decision 6 drops the arrows and adds pills.)
5. Legend / title block: RF Link, IR/Spkrs, HDMI, USB, 12V Trigger, POE, Analog Audio, Network, Contact Closure / Relay, RS 232 Straight, RS 232 Null; dotted = signal over Cat-5.
Example (video): closet frame with sources, matrix and AVR; rooms stacked on the right with receiver then display; HDMI purple solid, HDBT blue dotted; a pill label at each end of every run naming the far end.

## 2. How the existing routines map to this set
| Existing routine | This set's equivalent | Notes |
|---|---|---|
| VidGrid diagram sheet (SOURCES / HUB / ROOMS) | CONTROLLER / DEVICE sheet, one row per control run (section 3) | |
| VID blocks and model-named hubs | One CTL + model block per device, plus CTL OFE DEVICE (section 4) | |
| P_ attributes as port points (BuildBlockCache) | P_<SIGNAL>_OUT_n / P_<SIGNAL>_IN_n, all on the left edge | Copied with edits (6A) |
| HUB STATE column + *VD:STATE-PORTS* | No STATE column; only CTL OFE DEVICE gets a state, from its run's signal | |
| Hidden SRC_n attributes (VidGrid / VidConnect) | Hidden SRC_<SIGNAL>_n on each P_<SIGNAL>_IN_n, value "FROM|P_<SIGNAL>_OUT_n" (decision 7) | Lets CONNECT redraw after manual moves without Excel |
| VIDGRID | CTLGRID (CtlGrid.lsp) | Calls the connect step on the blocks it placed |
| VIDCONNECT | CTLCONNECT (CtlConnect.lsp) | Separate command for reruns |
| *VD:SIGNAL-LAYERS* + *VD:LINK-SIGNALS* | Port-tag signal -> layer (shared template layers, section 5) | |

## 3. Excel workbook
DECIDED 2026-12-16 (decision 3, Light). Reads like the drawing, one row per control run, no abstract FROM / TO table.

### 3A. Sheet layout
1. One .xlsx can hold many diagrams, one sheet per diagram; GRID lists the sheets and asks which to use.
2. Row 1: group titles (for people only; the reader ignores it). Row 2: headers, found by text so column order is free; blank-header gap columns are ignored. Data from row 3; reading stops at the first completely blank row.
3. Two column groups left to right, controller then device, one blank gap column between them, a light fill per group, a thicker line under each controller's last row.

| Group | Column | Required | Meaning |
|---|---|---|---|
| CONTROLLER | CONTROLLER | yes | Key of the device that sends control (SIPA, AVR, Savant host). Written to EQUIP_TAG |
| CONTROLLER | CONTROLLER MODEL | first row | Picks block CTL + model; top line |
| CONTROLLER | CONTROLLER NAME | no, first row | Bottom line; blank = CONTROLLER |
| CONTROLLER | PORT | yes if DEVICE filled | Controller port as printed on the block ("IR 1", "12V Trigger Out") |
| DEVICE | DEVICE | no | Key of the controlled device. Written to EQUIP_TAG |
| DEVICE | DEVICE MODEL | no, first row | Picks block CTL + model; blank = CTL OFE DEVICE |
| DEVICE | DEVICE NAME | no, first row | Bottom line; blank = DEVICE |
| DEVICE | DEVICE PORT | yes for model blocks | Device port as printed ("12V Trigger IN"); blank on CTL OFE DEVICE = its one port |
| DEVICE | OFE | no | Y = red "OFE Equipment" top line (EQUIP_OFE) |

No SIGNAL column (the signal comes from the port tag, decision 1) and no STATE column (CTL OFE DEVICE takes its state from the controller port's signal).

### 3B. Example rows (1100 Uptown Control)
| CONTROLLER | CONTROLLER MODEL | CONTROLLER NAME | PORT | | DEVICE | DEVICE MODEL | DEVICE NAME | DEVICE PORT | OFE |
|---|---|---|---|---|---|---|---|---|---|
| AVR | CINEMA 40 | Media Rm Surround Sound | 12V Trigger Out | | SUB AMP | CDA-2HD | MEDIA ROOM SUB AMP | 12V Trigger IN | |
| SIPA 1 | SIPA125SM-10 | SIPA # 1 | IR 1 | | CABLE BOX 1 | | CABLE BOX 1 | | Y |
| SIPA 1 | | | IR 2 | | CABLE BOX 2 | | CABLE BOX 2 | | Y |

### 3C. Rules
1. One row = one control run, from the controller's PORT to the device's DEVICE PORT.
2. Blank sides: a row with DEVICE blank places the controller with no run. A row with CONTROLLER blank places the device with no run. Every device named on the sheet gets a block.
3. Shared details (model, name, OFE) only on a device's first row; first non-empty value wins, like Switch Model in NetGrid.
4. Special cases: a device can be a controller on one row and a controlled device on another (the CINEMA 40 sends 12V; a SIPA could be controlled over RS232). Same key = same block.
5. Signals: from the port tags (decision 1). The controller port and device port must carry the same signal word, else the row is skipped.
6. Ports and labels (decision 2): a PORT column holds the port name exactly as printed on the block ("IR 1", "12V Trigger Out", "IR"), matched case-insensitively against the P_ attribute default text; for a numbered group under a header, type header + number ("IR 1" = P_IR_OUT_1). Labels come from the block's attribute defaults; no label columns. A port name not found on the block is a skipped row.
7. Blocks: controllers and any modelled device get their own CTL + model block. Gear with no model block (cable boxes) uses the one CTL OFE DEVICE block; only its attribute values change (CABLE BOX 1, CABLE BOX 2).
8. Placement (decision 5): one closet column, blocks in first-appearance order, controller side before device side on each row.
9. Checks (skipped rows listed at the end, like NG:CheckRows): no CTL block for a model, port not on block, controller port used twice, device port used twice, signal words differ, unknown signal word.

## 4. Block set
Common to all equipment blocks: EQUIP_MODEL (top line), EQUIP_NAME (bottom line), EQUIP_TAG (hidden key), and one P_IN_n / P_OUT_n attribute per port whose text is the port label and whose alignment point sits on the block edge (inputs left-justified on the left edge, outputs right-justified on the right edge). Each input gets a hidden SRC_n attribute.

DECIDED 2026-12-16 (decision 1). Control port model:
1. Only control ports are P_ attributes. Their tag names the signal and the end: P_<SIGNAL>_OUT_n on the controlling end, P_<SIGNAL>_IN_n on the controlled end (P_IR_OUT_1, P_12V_OUT_1, P_12V_IN_1, P_RS232_OUT_1, P_RELAY_OUT_1). The signal (and so the layer) comes from the tag, so Excel needs no SIGNAL column.
2. Control ports sit on the left edge, left-justified, alignment point on the edge, whether IN or OUT. VD:PortSide already picks the side from position, so this needs no new rule.
3. All other panel labels (HDMI, speaker outs, etc.) are plain text drawn in the block, not attributes, so BuildBlockCache never sees them.
4. Each P_..._IN_n gets a hidden SRC_<SIGNAL>_n attribute (format settled in decision 7).
5. Block names carry a CTL prefix so they never clash with the Video set's model-named hubs (Video already has a CINEMA 40 block).

| Block | Control ports | Visibility states | Extra |
|---|---|---|---|
| CTL CINEMA 40 | P_12V_OUT_1 | none | Model line and all panel labels drawn in the block |
| CTL CDA-2HD | P_12V_IN_1 | none | as above |
| CTL SIPA125SM-10 | P_IR_OUT_1..3 | none (optional later) | "IR" group header drawn above the numbered ports |
| CTL OFE DEVICE | P_IR_IN_1 (states can add P_RS232_IN_1, P_12V_IN_1, P_RELAY_IN_1) | IR / RS232 / 12V / RELAY | EQUIP_OFE (red "OFE Equipment"); for gear with no model block, like cable boxes |
| CTL TAG | none | none | LABEL; pill at each end of a run naming the far end (decision 6), same layout as VID TAG |
| CTL ROOM | none | none | ROOM_NAME; the EQUIPMENT CLOSET frame |

One CTL block per equipment model, named CTL + model; new models get a new block. Arrowheads are drawn by CONNECT (decision 6), not in the blocks.

1. Visibility states: chosen only from a STATE column, through a table in the Common file keyed by block name, (blockName (ports . "state") ...) smallest first. A number picks the first entry with at least that many ports; other text is used as typed; blank = block default. Blocks without a STATE column never get a state set.
2. Control blocks with no STATE column (all model blocks above) never get a state set; CTL OFE DEVICE takes its state from the control type.

## 5. Layers
DECIDED 2026-12-16 (decision 4). Layers, colors and linetypes come from the drawing template and are shared by every diagram set (no set prefix). Lines are ByLayer. A missing layer draws on the current layer (LayerOrCurrent). Layers 0 and Defpoints are never used.
1. The signal word in a port tag (P_<SIGNAL>_OUT_n / P_<SIGNAL>_IN_n) picks the layer: IR = IR - Speaker, 12V = 12V Trigger, RS232 = RS 232 Straight, RS232NULL = RS 232 Null, RELAY = Contact Closure - Relay, NETWORK = Network, POE = POE, USB = USB, AUDIO = Analog Audio, HDMI = HDMI.
2. RS232NULL has no space because attribute tags cannot hold spaces (Video's key was "RS232 NULL").
3. An unknown signal word is reported and drawn on the current layer. RF has no layer yet.
4. The 1100 Uptown Control sheet uses only 12V (brown) and IR (red); the rest of the table is kept for later jobs.

## 6. Routines
1. CtlCommon.lsp: this set's own Common file. Settings (block names, signal -> layer table, OFE state table, sizes), workbook reader, and copies of the VidCommon helpers with a CL: prefix. Other sets' files stay untouched; helper fixes are copied by hand.
2. CtlGrid.lsp (prefix CG:), command CTLGRID:
   1. List sheets, ask which diagram, read it in one Excel session.
   2. Check rows (3C rule 8); list skipped rows at the end.
   3. Place frames and blocks (decision 5).
   4. Fill attributes, set visibility states, write SRC_<SIGNAL>_n on each fed P_<SIGNAL>_IN_n.
   5. When done, call the connect step on the blocks it just placed, so one command places and connects.
3. CtlConnect.lsp (prefix CC:), command CTLCONNECT: read SRC_<SIGNAL>_n ("FROM|P_<SIGNAL>_OUT_n") from selected blocks, pair to the FROM block's port by EQUIP_TAG and port tag, route with the clear-route code, put each line on its signal layer, add end labels, tag lines with xdata so a rerun replaces them. Stays a separate command for manual reruns after moves or SRC_n edits.

### 6A. Helpers reused from VidCommon / VidGrid / VidConnect
Prefixes: CL: (CtlCommon), CG: (CtlGrid), CC: (CtlConnect). None are used by another set (in use: NT, VD, VG, VC, AP, SP, AC, PW, PC). Copied from the Video files, not NetCommon, because they are the newest and already carry the fixes.
1. As is from VidCommon:
   1. Section 2 and 2A: LayerOrCurrent, EffName, IsBlockNamed, Handle, LiveEnt, StartCmd, CmdError, EndCmd.
   2. Section 3: CreateLWPolyline, ComputeOrthogonalRoute, PutXdata, GetXdataStrings, DeleteTagged.
   3. Section 4: BlockBoxes through ComputeClearRoute (PortSide picks the left edge from the port position, so it fits section 4 rule 2).
   4. Section 5: PosInt, CellStr, SheetRows, SheetNames, PickSheet, ReadPicked, ReadWorkbook, Col.
2. Copied with edits:
   1. VD:BuildBlockCache: read P_<SIGNAL>_OUT_n / P_<SIGNAL>_IN_n tags, keeping the signal word and the port text.
   2. VD:LayerForSignal: key is the tag's signal word; unknown word is reported.
   3. From VidGrid: CheckCommon, Bad, Or, Get, Put, AddDev, UsePort, Link, BlockName, BlockTags, DevProblem, CheckDevs, LinkProblem, Insert, SetAtts, SetVis, FillEquip, Union, PlaceTL, Frame. PickState is changed so only CTL OFE DEVICE gets a state, picked from its run's signal word.
   4. From VidConnect: CheckCommon, GetAtt, Split, EquipItem, PairPorts, PillText, Pill, DrawPairs, DeleteOldLines, Run. Pill uses a CTL TAG block (same layout as VID TAG).
3. New:
   1. Row builder for the CONTROLLER / DEVICE sheet (replaces VG:Build), with the 3C rule 9 checks.
   2. Port-name match: Excel PORT text against the P_ attribute default text, case-insensitive (decision 2).
   3. Closet column placement: one centered column, first-appearance order, fixed gap, left lane margin (replaces VG:PlaceAll).
   4. Nested lane order on the left edge, widest run on the outer lane (decision 6).
4. Not carried over: VD:SortItems (unused), VD:BlockFor and *VD:BLOCKS* (block name is CTL + model), *VD:LINK-SIGNALS* (signal comes from the tag), *VD:STATE-PORTS* (replaced by the OFE state table), *VD:ROOM-NAME*, VG:Build, VG:HubFed, VG:HubTree, VG:HubOrder, VG:PlaceAll.

## 7. Build order
1. Make decisions 1-4, then draw the blocks in AutoCAD.
2. Build a sample workbook from the example drawing.
3. Common reader, then GRID placement, then CONNECT, one change at a time.

## 8. Decisions (one thread each, in this order)
1. Block set and port model. DECIDED 2026-12-16: one CTL block per model drawn as its rear panel; only control ports are P_ attributes, named P_<SIGNAL>_OUT_n / P_<SIGNAL>_IN_n, all on the left edge; signal comes from the port tag; a generic CTL OFE DEVICE with states per control type.
2. Port numbering and labels in Excel. DECIDED 2026-12-16: ports are named in Excel as printed on the block ("IR 1", "12V Trigger Out"), matched to the P_ attribute text; header + number for grouped ports; labels from block defaults, no label columns; unknown port name = skipped row (3C rule 6).
3. Workbook sheets and columns. DECIDED 2026-12-16 (Light): one sheet per diagram; CONTROLLER (CONTROLLER, CONTROLLER MODEL, CONTROLLER NAME, PORT) | DEVICE (DEVICE, DEVICE MODEL, DEVICE NAME, DEVICE PORT, OFE) groups; one row per control run; details on a device's first row; no SIGNAL or STATE column; blank DEVICE MODEL = CTL OFE DEVICE.
4. Signal types, layers and line styles. DECIDED 2026-12-16: shared template layers, ByLayer lines, missing layer = current layer; the port tag's signal word picks the layer from the section 5 table (RS232NULL without a space); unknown word reported and drawn on the current layer; RF has no layer.
5. Placement layout. DECIDED 2026-12-16 (Light): one EQUIPMENT CLOSET frame fitted to the blocks plus a pad, title centered under it; Control jobs are closet only, no room frames. One column, every block centered on the same vertical line, in first-appearance order (controller side before device side on each row, so a controller sits above what it controls), one fixed vertical gap. A left margin inside the frame holds one lane per run plus the stub and pill. Order differing from the PDF (Cable Box 1 above 2) is fine; Light moves blocks by hand if a job needs it. Column wrapping can be added later as one setting.
6. Connection drawing style (lines, end labels, arrows). DECIDED 2026-12-16 (Light): every run is one orthogonal line on its signal layer plus a tag pill at both ends naming the far end (controller side names the device, device side names the controller port, e.g. IR 1). No arrows, even though the 1100 Uptown sheet shows them. Runs leave and return on the left edge through vertical lanes, nested so they never cross (widest run on the outer lane, even spacing). Pill block name and placement settle with decisions 1 and 8; placement may be adjusted later.
7. Where connection data lives and how the commands are split. DECIDED 2026-12-16 (Light): each receiving port P_<SIGNAL>_IN_n has one hidden SRC_<SIGNAL>_n attribute holding "FROM|P_<SIGNAL>_OUT_n" (e.g. SRC_IR_1 = "SIPA 1|P_IR_OUT_2"); the sender is always FROM, even for two-way signals (RS232, network); the port is named by its tag so it works on any edge; the signal comes from the tag. One sender per receiving port. Excel is the source when CTLGRID runs, the drawing after. Three files, CtlCommon.lsp, CtlGrid.lsp, CtlConnect.lsp; CTLGRID writes SRC and calls the connect step on what it placed; CTLCONNECT stays separate for reruns and replaces its old lines through xdata; no wrapper command.
8. Code files and helper reuse. DECIDED 2026-12-16 (Light): own CtlCommon.lsp (CL:), CtlGrid.lsp (CG:, CTLGRID) and CtlConnect.lsp (CC:, CTLCONNECT), with copies of the Vid helpers listed in 6A; Net, AV, Power and Video files stay untouched and helper fixes are copied by hand; a shared common file can come later. Pill block: CTL TAG (Light confirmed 2026-12-16).

## 9. Permissions for this plan
1. Once the plan is settled, Claude may create a new folder for this diagram set in the repository, create its .lsp files (Common, Grid, Connect) and fill in the code without asking first.
2. Each new file starts at Change 1. Light still commits and pushes every change; Claude never commits or pushes.
3. All other project rules (step format, one step at a time for later changes, review of changed lines) still apply.
