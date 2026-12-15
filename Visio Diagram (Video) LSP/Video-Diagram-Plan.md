# Video Diagram: Excel-to-AutoCAD Plan

Goal: fill one Excel workbook, run one LISP command, pick the workbook, and get every video block placed, named and connected, matching the style of the 1100 Uptown Video sheet. Built on the same ideas as NetGrid / NetCommon / NetConnect. No code yet.

Names below (sheets, columns, blocks, commands) are proposals. The numbered decisions in section 7 can change them.

## 1. What the 1100 Uptown example contains
1. Equipment Closet frame on the left with three groups:
   1. Sources (Cable Box 1-2, Apple TV 1-2), one HDMI Out each. OFE items carry a red "OFE Equipment" header.
   2. Matrix (AV Pro AC-AXION-8): Inputs HDMI #1-8 on the left, Outputs HDBT #1-8 plus HDMI OUT #4 on the right.
   3. AVR (Marantz Cinema 40) below the matrix: HDMI inputs 1-7 and Monitor Out on the left, speaker and sub outs on the right.
2. Rooms stacked on the right, each in a rounded frame with the room name under it: HDBT receiver (AC-EX70-444-RNE, "(Cat 6) A/V" in, "HDMI OUT") then a display (TV or projector, "HDMI In #1").
3. Every block has a model line on top, ports on its sides, and a name line at the bottom (for example "SITTING ROOM BALUN").
4. Lines: HDMI is purple and solid, HDBT over Cat 6 is blue and dotted. Every closet-to-room run carries a pill label at each end naming the far end (matrix side says "SITTING ROOM", room side says "HDBT 1").
5. Legend of signal colors in the title block (HDMI, IR, USB, 12V trigger, POE, analog audio, network, RS-232, contact closure, RF).

## 2. How the Net routines map to video
| Net routine | Video equivalent | Notes |
|---|---|---|
| Devices sheet, one row per device (Switch, Port, device) | One sheet per diagram, one row per hub port: SOURCES / HUB / ROOMS column groups | Hub details on its first row, like Switch Model (section 3). |
| SWITCH / DEVICE blocks | VID SOURCE, VID MATRIX, VID AVR, VID RECEIVER, VID DISPLAY (+ VID TAG, VID ROOM) | See section 4. |
| P_ attributes as port points (NT:BuildBlockCache) | Same. P_IN_n / P_OUT_n attributes hold both the point and the visible port label. | Reused as is. |
| Visibility state from highest port (NG:StateFor) | HUB STATE only: a number is looked up in *VD:STATE-PORTS* (keyed by hub block name); blank = block default | Ports used are ignored. |
| NET_SWITCH / NET_PORT hidden attributes | SRC_n hidden attributes on each input port ("TAG > OUT n") | Lets VIDCONNECT redraw after manual moves without Excel. |
| NETGRID | VIDGRID: read workbook, check rows, place frames and blocks, fill attributes | |
| NETCONNECT | VIDCONNECT: pair ports, route lines with NT routing, add end tags | |
| Type -> layer (NET/POE) | Signal -> layer (HDMI, HDBT, AUDIO, IR, RS232, ...) | |

## 3. Excel workbook (decided 2026-12-15, decision 3)
One .xlsx can hold many diagrams, one sheet per diagram. VIDGRID lists every sheet in the workbook and asks which one to use. The sheet is laid out like the drawing: sources on the left, the hub in the middle, rooms on the right, with one blank column between groups.

### 3A. Sheet layout
1. Row 1: group titles SOURCES, HUB, ROOMS (for people only; the reader ignores row 1).
2. Row 2: headers. Columns are found by header text, so order is free; columns with a blank header (the gaps) are ignored.
3. Data from row 3. Reading stops at the first completely blank row.
4. Formatting (sample workbook): a light fill per group, narrow gap columns, a thicker line under each hub's last row.

| Group | Column | Required | Meaning |
|---|---|---|---|
| SOURCES | SOURCE | no | Source name, drawn as the block's name line and used as its key (CABLE BOX 1) |
| | SOURCE MODEL | no | Model line on top (APPLE TV 4K) |
| | OFE | no | Y = red "OFE Equipment" header |
| HUB | HUB | yes | Hub name and number, on every row, like NetGrid's Switch column (MATRIX 1, MATRIX 2, MEDIA AVR) |
| | PORT | yes | Hub port number. The source goes into input PORT; the room comes off output PORT |
| | HUB MODEL | first row | Name of the block to insert (AC-AXION-8, CINEMA 40), like Switch Model. The model line is drawn in the block |
| | HUB NAME | no | Bottom wording (A/V Matrix). Blank = HUB text |
| | HUB STATE | no | Port count (looked up in *VD:STATE-PORTS* by HUB MODEL, first state with at least that many ports) or a state name typed as-is. Blank = block default |
| ROOMS | ROOM | no | Room name; also the room frame title. A HUB name here means hub to hub (rule 4) |
| | RECEIVER MODEL | no | HDBT receiver model. Blank = display fed straight from the hub |
| | RECEIVER NAME | no | Blank = "<ROOM> A/V BALUN" |
| | DISPLAY MODEL | no | Display model (TV or projector) |
| | DISPLAY NAME | no | Blank = "<ROOM> HDTV" |

### 3B. Example (1100 Uptown)
| SOURCE | SOURCE MODEL | OFE | | HUB | PORT | HUB MODEL | HUB NAME | HUB STATE | | ROOM | RECEIVER MODEL | RECEIVER NAME | DISPLAY MODEL | DISPLAY NAME |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| CABLE BOX 1 | | Y | | MATRIX 1 | 1 | AC-AXION-8 | A/V Matrix | | | SITTING ROOM | AV Pro AC-EX70-444-RNE | SITTING ROOM BALUN | SAMSUNG QN75LS03HWFXZA | SITTING ROOM |
| CABLE BOX 2 | | Y | | MATRIX 1 | 2 | | | | | GUEST BEDROOM | AV Pro AC-EX70-444-RNE | | SAMSUNG QN55QN80HAFXZA | |
| APPLE TV 1 | APPLE TV 4K | | | MATRIX 1 | 3 | | | | | DAN'S OFFICE | AV Pro AC-EX70-444-RNE | | SAMSUNG QN55S90HAEXZA | |
| | | | | MATRIX 1 | 9 | | | | | MEDIA AVR | | | | |
| | | | | MEDIA AVR | 1 | CINEMA 40 | Media Rm Surround Sound | | | | | | | |

### 3C. Rules
1. One row = one hub port number. The source (if any) feeds hub input PORT; the room (if any) is fed from hub output PORT. Input n and output n share a row only for layout; they are not linked signals.
2. Either side may be blank (unused input or output). A row with both sides blank just defines the hub.
3. Hub details (MODEL, NAME, STATE) only need to be on the hub's first row; first non-empty value wins, like Switch Model in NetGrid. Two of the same model are MATRIX 1 and MATRIX 2 with the same HUB MODEL.
9. Hub kind is not typed: the routine finds a hub's ports from its block's P_IN_n / P_OUT_n attributes. The first hub in the sheet is the main hub; a hub fed by another hub (rule 4) is placed under it.
4. Hub to hub: ROOM = another HUB name means the run goes from this hub's output PORT to that hub's input 1 in the closet; no room is made (matrix out 9 to MEDIA AVR above). Input 1 is always the landing port (Light: no case seen otherwise).
5. Signals come from block types: source to hub HDMI, hub to receiver HDBT (Cat 6), receiver to display HDMI, hub to display or hub HDMI. Override columns, if any, are decision 4.
6. Port labels come from the block's attribute defaults for its visibility state; every port in the state is shown, used or not.
7. Placement: sources and hubs in the Equipment Closet frame; rooms stacked on the right in the order they first appear in the sheet (decision 5 for details).
8. Checks: HUB MODEL with no block of that name, hub with no HUB MODEL, duplicate HUB + PORT on the same side, PORT with no matching P_IN_n / P_OUT_n on the hub block, hub-to-hub row with receiver or display columns filled, missing block definition. Skipped rows are listed at the end, like NG:CheckRows.

## 4. Block set to create (decided 2026-12-15, decision 1)
Common to all equipment blocks: attributes EQUIP_MODEL (top line), EQUIP_NAME (bottom line), EQUIP_TAG (hidden, the sheet TAG), and one P_ attribute per port whose text is the port label and whose alignment point sits on the block edge (inputs left-justified on the left edge, outputs right-justified on the right edge). Each input also gets a hidden SRC_n attribute.

| Block | Ports | Visibility states | Extra |
|---|---|---|---|
| VID SOURCE | P_OUT_1..2 | one state | EQUIP_OFE attribute (red "OFE Equipment"); a source on a 2nd row uses P_OUT_2 |
| Hub blocks (one per equipment model, block name = HUB MODEL, e.g. AC-AXION-8, CINEMA 40) | P_IN_n, P_OUT_n as the unit has them | optional | Model line drawn in the block; EQUIP_NAME for the bottom wording; "Inputs" / "Outputs" headers on matrices. Replaces generic VID MATRIX / VID AVR (decision 3 revision) |
| VID RECEIVER | P_IN_1, P_OUT_1 | one state | |
| VID DISPLAY | P_IN_1..n | one state | |
| VID TAG | one P_END point | one state | LABEL attribute; the pill at each end of every run (decision 6) |
| VID ROOM | none | none | ROOM_NAME attribute; stretch width/height (or a polyline drawn by the routine) |

## 5. Routines (proposed)
1. VidCommon.lsp: settings (block names, signal -> layer table, sizes), workbook reader, and copies of the NetCommon helpers below with a VD: prefix.
2. VidGrid.lsp, command VIDGRID:
   1. List every sheet, ask which diagram to use, read that sheet (headers on row 2, data from row 3) in one Excel session.
   2. Check rows (section 3C rule 8) and list skipped rows at the end, like NG:CheckRows.
   3. Place the Equipment Closet frame: sources column (sheet order), first hub to its right, hubs fed by a hub under it (decision 5).
   4. Place room frames stacked on the right in first-appearance order; inside each, receiver then display (decision 5).
   5. Fill attributes, set visibility states, write SRC_n on inputs.
3. VidConnect.lsp, command VIDCONNECT: read SRC_n from selected blocks, pair to outputs by EQUIP_TAG, route with the NT clear-route code, put the line on the signal layer, add a VID TAG pill at both ends of every run (no arrows), tag lines with xdata so a rerun replaces them.
4. No wrapper command (decision 7). When VIDGRID finishes placing, it calls the VidConnect.lsp connect step on the blocks it just placed, so one command places and connects. VIDCONNECT stays a separate command for manual reruns after blocks are moved or SRC_n is edited.

### 5A. NetCommon helpers reused
1. As is: LayerOrCurrent, EffName, IsBlockNamed, Handle, LiveEnt, SortItems (unused, can be deleted), StartCmd/CmdError/EndCmd, BuildBlockCache, CreateLWPolyline, ComputeOrthogonalRoute, PutXdata/GetXdataStrings/DeleteTagged, all of section 4 (BlockBoxes through ComputeClearRoute), CellStr.
2. From NetGrid: Insert, SetAtts, SetVis. From NetConnect: GetAtt, LaneOrder, DrawPairs lane logic.
3. New: sheet picker and header-name reader for the diagram sheet (generalizes NT:ReadDeviceList), hub table (first row wins), signal-chain ordering, room frame sizing, end tags.

## 6. Build order
1. Make decisions 1-4, then draw the blocks in AutoCAD.
2. Build a sample workbook from the 1100 Uptown sheet.
3. VidCommon reader, then VIDGRID placement, then VIDCONNECT, one change at a time.

## 7. Decisions (one thread each, in this order)
1. Block set and port model. DECIDED: block family (section 4); each port is one P_IN_n/P_OUT_n attribute whose text is the label and whose alignment point is on the block edge. VID TAG settled by decision 6. Revised by decision 3: hubs are one block per equipment model, named in HUB MODEL, instead of VID MATRIX / VID AVR.
2. Port numbering and labels in Excel. DECIDED: ports are hub port numbers (one PORT per row: input for the source, output for the room). Labels are the block attribute defaults for its visibility state; no label columns. (Revised by decision 3.)
3. Workbook sheets and columns. DECIDED: one sheet per diagram laid out like the drawing (SOURCES / HUB / ROOMS groups, blank column between), one row per hub port; HUB = name/number, HUB MODEL = hub block name, on its first row like NetGrid's Switch / Switch Model (section 3).
4. Signal types, layers and line styles. DECIDED: layers, colors and linetypes come from the template; a missing layer draws on the current layer (VD:LayerOrCurrent). Every routine shares the same layers, no VID- prefix. SIGNAL -> layer: HDMI = HDMI, HDBT = Network, NETWORK = Network, POE = POE, AUDIO = Analog Audio, IR = IR - Speaker, RS232 = RS 232 Straight, RS232 NULL = RS 232 Null, USB = USB, 12V = 12V Trigger, RELAY = Contact Closure - Relay. Layers 0 and Defpoints are never used. RF has no layer yet. Whether this table moves to one shared file is part of decision 8.
5. Placement layout. DECIDED: the 1100 Uptown look. Equipment Closet frame on the left: SOURCE rows in one column (sheet order), the first hub to their right, each hub fed by another hub placed under the hub that feeds it. Room frames stacked on the right, one column, in the order each ROOM first appears in the sheet. Inside a room: receiver then display, left to right; no RECEIVER MODEL = display only. Wrapping rooms into more columns can be added later as one setting.
6. Connection drawing style (lines, end tags, arrows). DECIDED: every run, inside or between locations, is a line on its signal layer plus a VID TAG pill at both ends, as close to the 1100 Uptown sheet as possible. Each pill's LABEL names the far end (hub side shows the room, room side shows the hub port, e.g. HDBT 1). No arrows. Pill placement may be adjusted later.
7. Where connection data lives and how the commands are split. DECIDED: connection data lives in hidden SRC_n attributes ("FROM|port|SIGNAL") that VIDGRID writes and VIDCONNECT reads back, like NET_SWITCH / NET_PORT. Two files, VidGrid.lsp and VidConnect.lsp; VIDGRID calls the connect step on its placed blocks when done; VIDCONNECT can still be run by hand. No VIDDIAG (NetDiag.lsp was only a diagnostic).
8. Code files and NetCommon reuse. DECIDED: keep VidCommon.lsp as built, with VD: copies of the NetCommon helpers and the signal -> layer table; Net, AV and Power files stay untouched and helper fixes are copied by hand. A shared common file can come later. Not carried over: NT:LayerForType, NT:PortNum, NT:ReadRow/ReadRows/ReadDeviceList (replaced by VD:LayerForSignal, VD:PosInt, VD:SheetRows/ReadWorkbook/Col). VD:SortItems is copied but unused and can be deleted.
