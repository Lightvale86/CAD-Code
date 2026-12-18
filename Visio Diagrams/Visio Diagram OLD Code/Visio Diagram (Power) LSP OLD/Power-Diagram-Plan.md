# Power Diagram: Excel-to-AutoCAD Plan

Goal: fill one Excel workbook, run one LISP command, pick the diagram, and get every power block placed, named and connected, matching the style of the 1100 Uptown Power sheets 1-2.
Built on: VidCommon / VidGrid / VidConnect (code only; the Video PDF is not a style reference).

All decisions in section 8 are made. Change 1 of PowerCommon, PowerGrid and PowerConnect is written from this plan (section 10).

## 1. What the example drawing contains
1. Frames / locations: one EQUIPMENT CLOSET frame per sheet; no room frames.
2. Chain: Gude SYSTEM 1020-7 wall surge protector (one "110 Power Out") > Innovolt INV-2000-KT UPS (Out 1-8) > Savant PDU-RM12A68-00 PDUs (Out 1-8) > loads.
   1. UPS and PDU have one "110 Power In" on the left and "Out 1".."Out 8" on the right (spacing inconsistent in the drawing).
   2. PDU outlets 5-6 and 7-8 are drawn with BANK brackets, fixed by the model, not per job.
   3. A UPS outlet can feed a load directly (UPS #2 Out 8 > DirectorLite PDU controller).
3. Block text: model line on top, "110 Power In" on the left, name line on the bottom (MARANTZ CINEMA 40 / MEDIA ROOM AVR). Every load has exactly one input.
4. Lines: one solid olive-green power line per run; an arrowhead pointing into the port at both ends; a pill at each end (outlet end names the load, load end says "Port n"). Hub-to-hub runs have an outlet-end pill only and surge-to-UPS runs have none. (Decision 6 drops the arrows and puts pills on every run.)
5. Layout: spine down the left (surge, UPS, PDUs); each PDU's loads to its right in two staggered columns, odd outlets near, even outlets far and offset down; loads fed straight from the UPS sit below the last PDU.
6. Legend / title block: the legend does not list Power.

## 2. How the existing routines map to this set
| Existing routine | This set's equivalent | Notes |
|---|---|---|
| VidGrid diagram sheet (SOURCES / HUB / ROOMS) | FEED / HUB / LOADS sheet, one row per hub outlet (section 3) | |
| VID SOURCE / model-named hubs / VID DISPLAY | PWR SOURCE, one block per UPS/PDU model, PWR LOAD (section 4) | No receiver or room blocks |
| P_ attributes as port points (BuildBlockCache) | P_IN_1 / P_OUT_n, as in Video | Copied as is |
| HUB STATE column + *VD:STATE-PORTS* | HUB STATE column kept, no states needed so far | SetVis copied, used only if a state is typed |
| Hidden SRC_n attributes | One hidden SRC_1 per fed block, "FROM_TAG\|outlet\|POWER" (decision 7) | Lets CONNECT redraw after manual moves without Excel |
| VIDGRID | PWRGRID (PowerGrid.lsp) | Calls the connect step on the blocks it placed |
| VIDCONNECT | PWRCONNECT (PowerConnect.lsp) | Separate command for reruns |
| *VD:SIGNAL-LAYERS* + *VD:LINK-SIGNALS* | One signal, POWER = layer Power (section 5) | |

## 3. Excel workbook
DECIDED 2026-12-16 (decision 3, Light). One .xlsx can hold many diagrams, one sheet per diagram; PWRGRID lists the sheets and asks which to use. The sheet reads like the drawing: feed on the left, hub in the middle, loads on the right.

### 3A. Sheet layout
1. Row 1: group titles FEED, HUB, LOADS (for people only; the reader ignores it). Row 2: headers, found by text so column order is free; blank-header gap columns are ignored. Data from row 3; reading stops at the first completely blank row.
2. One blank gap column between groups, a light fill per group, a thicker line under each hub's last row.

| Group | Column | Required | Meaning |
|---|---|---|---|
| FEED | FEED | first row | Wall surge protector name line (20 AMP EXPERT SURGE PROTECTOR) |
| FEED | FEED MODEL | first row | Model line (Gude SYSTEM 1020-7) |
| HUB | HUB | every row | UPS or PDU name, used as its key (UPS, SURGE PROTECTOR #1) |
| HUB | PORT | yes | Outlet number on the hub (Out 1-8, P_OUT_n) |
| HUB | HUB MODEL | first row | Block to insert (INNOVOLT INV-2000-KT, SAVANT PDU-RM12A68-00) |
| HUB | HUB NAME | no | Bottom line. Blank = HUB text |
| HUB | HUB STATE | no | Port count or state name, as in Video. Blank = block default |
| LOADS | LOAD | no | Load name line. A HUB name here means hub to hub |
| LOADS | LOAD MODEL | no | Model line |
| LOADS | LOAD LABEL | no | Short text for the pill at the hub outlet (MEDIA SUB AMP, # 2 SAVANT PDU). Blank = LOAD |

### 3B. Example rows (1100 Uptown Power, sheet 1)
| FEED | FEED MODEL | | HUB | PORT | HUB MODEL | | LOAD | LOAD MODEL |
|---|---|---|---|---|---|---|---|---|
| 20 AMP EXPERT SURGE PROTECTOR | Gude SYSTEM 1020-7 | | UPS | 1 | INNOVOLT INV-2000-KT | | SURGE PROTECTOR #1 | |
| | | | SURGE PROTECTOR #1 | 1 | SAVANT PDU-RM12A68-00 | | MODEM | ISP Modem |
| | | | SURGE PROTECTOR #1 | 2 | | | ROUTER | Luxul ABR-5000 |
| | | | SURGE PROTECTOR #1 | 3 | | | POE NETWORK SWITCH 1 | Luxul SW-505-24P-R |
| | | | SURGE PROTECTOR #1 | 4 | | | MEDIA ROOM SUB AMP | B & W CDA-2HD |
| | | | SURGE PROTECTOR #1 | 5 | | | MEDIA ROOM AVR | MARANTZ CINEMA 40 |

### 3C. Rules
1. One row = one hub outlet (PORT). The load (if any) is fed from that outlet into its single 110 Power In (P_IN_1).
2. FEED / FEED MODEL describe the surge protector feeding the hub's input 1; only needed on that hub's first row, first non-empty value wins. Hubs fed by another hub leave FEED blank.
3. Hub details (MODEL, NAME, STATE) only on the hub's first row; first non-empty value wins.
4. Hub to hub: LOAD = another HUB name means that hub's input 1 is fed from this outlet (UPS Out 1 > SURGE PROTECTOR #1). A UPS outlet may also feed a load directly.
5. One signal, POWER; no SIGNAL column (decision 4).
6. Ports and labels (decision 2): PORT is the outlet number 1-8, the n in P_OUT_n. Loads always use P_IN_1. Labels are block attribute defaults ("Out n", "110 Power In", "110 Power Out"); no label columns.
7. Placement: decision 5. One Equipment Closet frame; no room or location column. One UPS chain per sheet.
8. Checks (skipped rows listed at the end, like NG:CheckRows): HUB blank; PORT blank, not a whole number, above the hub's outlet count or used twice on one hub; HUB MODEL with no block; hub with no HUB MODEL; PORT with no P_OUT_n on the block; hub fed twice (FEED and a hub-to-hub row); a name used as both FEED and HUB or LOAD; a name containing "|".
9. Pills: the outlet-end pill shows LOAD LABEL (blank = the fed block's name); the fed-end pill shows the feeding port ("Port n").

## 4. Block set
DECIDED 2026-12-16 (decision 1). Common to all equipment blocks: EQUIP_MODEL (top line), EQUIP_NAME (bottom line), EQUIP_TAG (hidden key), and one P_IN_n / P_OUT_n attribute per port whose text is the port label and whose alignment point sits on the block edge (inputs left, outputs right). Every fed block (hubs and loads, not the surge) gets one hidden SRC_1.

| Block | Ports | Visibility states | Extra |
|---|---|---|---|
| PWR SOURCE | P_OUT_1 ("110 Power Out") | none | Wall surge protector, e.g. Gude SYSTEM 1020-7 |
| PWR LOAD | P_IN_1 ("110 Power In") + SRC_1 | none | Every powered device; model top, name bottom |
| INNOVOLT INV-2000-KT | P_IN_1, P_OUT_1..8 + SRC_1 | none | UPS hub block |
| SAVANT PDU-RM12A68-00 | P_IN_1, P_OUT_1..8 + SRC_1 | none | PDU hub block; BANK brackets on Out 5-6 and 7-8 drawn as fixed geometry |
| PWR TAG | none | none | LABEL; the pill at each end of every run (decision 6) |

1. One hub block per UPS/PDU model, named for that model (the HUB MODEL text); a new model means drawing a new block.
2. No room, receiver or arrowhead blocks. The Equipment Closet frame is a polyline drawn by PWRGRID.
3. No dual-input loads in the example; every load has one input.

## 5. Layers
DECIDED 2026-12-16 (decision 4). Layers, colors and linetypes come from the drawing template and are shared by every diagram set (no set prefix). Lines are ByLayer. A missing layer draws on the current layer (LayerOrCurrent). Layers 0 and Defpoints are never used.
1. One signal, POWER = layer Power, for every run (surge to UPS, UPS to PDU, UPS or PDU to load).
2. The SIGNAL field in SRC_1 is always POWER.

## 6. Routines
1. PowerCommon.lsp (prefix PW:): settings (block names, signal -> layer table, spacing), workbook reader, and copies of the VidCommon helpers.
2. PowerGrid.lsp (prefix PG:), command PWRGRID:
   1. List sheets, ask which diagram, read it in one Excel session.
   2. Build devices and links from the rows (3C), check them, list skipped rows at the end.
   3. Place the spine, the load columns and one closet frame (decision 5).
   4. Fill attributes, write SRC_1 on each fed block and xdata (type, pill label) on every placed block.
   5. When done, call the connect step (PC:Run) on the blocks it just placed.
3. PowerConnect.lsp (prefix PC:), command PWRCONNECT: read SRC_1 from selected blocks, pair to the FROM block's outlet by EQUIP_TAG, route with the clear-route code on the Power layer, add a PWR TAG pill at both ends, tag lines and pills with xdata so a rerun replaces them.

### 6A. Helpers reused from VidCommon / VidGrid / VidConnect
Prefixes: PW: (PowerCommon), PG: (PowerGrid), PC: (PowerConnect). Vid files stay untouched; helper fixes are copied by hand (decision 8).
1. As is from VidCommon: LayerOrCurrent, EffName, IsBlockNamed, Handle, LiveEnt, SortItems, StartCmd / CmdError / EndCmd, BuildBlockCache, CreateLWPolyline, ComputeOrthogonalRoute, PutXdata / GetXdataStrings / DeleteTagged, section 4 routing (BlockBoxes through ComputeClearRoute), PosInt, LayerForSignal, and the 5B workbook reader (CellStr through Col).
2. From VidGrid: CheckCommon, Bad / Or / Get / Put, AddDev / UsePort / Link, BlockName, BlockTags, DevProblem, CheckDevs, LinkProblem, Insert, SetAtts, SetVis, FillEquip, Union, PlaceTL, Frame, HubFed, HubTree, HubOrder.
3. From VidConnect: CheckCommon, GetAtt, Split, EquipItem, PairPorts, Pill, DrawPairs, DeleteOldLines, Run.
4. Rewritten: the settings tables (blocks, one Power layer, link signals, spacing), PG:Build (FEED / HUB / LOADS rows), PG:LinksFrom and PG:PlaceAll (spine plus staggered load columns, one closet frame), PC:PillText (pills on every run).
5. Not carried over: room frames, receiver/display chain, arrowhead helper.

## 7. Build order
1. Make decisions 1-8. Done 2026-12-16.
2. Write Change 1 of PowerCommon, PowerGrid and PowerConnect. Done 2026-12-16.
3. Draw PWR SOURCE, PWR LOAD, PWR TAG and the UPS and PDU hub blocks in AutoCAD.
4. Build a sample workbook from the example drawing.
5. Test PWRGRID and PWRCONNECT, tune the spacing settings, fix bugs one change at a time.

## 8. Decisions (one thread each, in this order)
1. Block set and port model. DECIDED 2026-12-16: one block per UPS/PDU model plus PWR SOURCE and PWR LOAD; Vid-style P_IN_n / P_OUT_n edge attributes with EQUIP_MODEL / NAME / TAG; no visibility states needed; PDU BANK brackets are fixed geometry.
2. Port numbering and labels in Excel. DECIDED 2026-12-16: PORT is the feeding outlet number 1-8 (P_OUT_n); loads always P_IN_1; labels are block defaults, no label columns; bad or repeated PORT = skipped row.
3. Workbook sheets and columns. DECIDED 2026-12-16 (Light): one sheet per diagram; FEED (FEED, FEED MODEL) | HUB (HUB, PORT, HUB MODEL, HUB NAME, HUB STATE) | LOADS (LOAD, LOAD MODEL, LOAD LABEL); one row per hub outlet; feed and hub details on the hub's first row; hub to hub by LOAD = HUB name.
4. Signal types, layers and line styles. DECIDED 2026-12-16: one signal POWER on template layer Power; no SIGNAL column; ByLayer; missing layer = current layer.
5. Placement layout. DECIDED 2026-12-16 (Light): match the example. One closet frame sized to fit; spine at the left (surge, UPS, then each PDU in UPS outlet order); each PDU's loads to its right, odd outlets near, even outlets far and half a row lower, first load level with the PDU top; next PDU below the taller of the PDU or its loads plus a gap; UPS-fed loads below the last PDU in the near column; spacing in the Common settings.
6. Connection drawing style. DECIDED 2026-12-16 (Light: "Pills but no arrows", "Pills on both ends"): one line per run on the Power layer, routed with the clear-route code; no arrows; a PWR TAG pill at both ends of every run. Outlet end = LOAD LABEL, else the fed block's name. Fed end = "Port n"; Gude to UPS names the Gude instead. "Port" can be switched to "Out" in one word (*PC:PORT-WORD*).
7. Where connection data lives and how the commands are split. DECIDED 2026-12-16 (Light): one hidden SRC_1 = "FROM_TAG|outlet|POWER" on every fed block; PWRGRID writes it plus xdata (type SOURCE / HUB / LOAD, pill label) and calls the connect step on what it placed; PWRCONNECT stays separate for reruns and replaces its old lines through xdata.
8. Code files and helper reuse. DECIDED 2026-12-16 (Light: "Own Power files, copied from Vid"): PowerCommon.lsp (PW:), PowerGrid.lsp (PG:, PWRGRID) and PowerConnect.lsp (PC:, PWRCONNECT) in the existing folder, with copies of the Vid helpers in 6A; Vid files untouched.

## 9. Permissions for this plan
1. Claude may write code straight into the Power .lsp files without approval for each step (Light, 2026-12-16).
2. Light commits and pushes every change; Claude never commits or pushes. The next change in each file is Change 2.
3. All other project rules (change numbering, step and summary format, review of changed lines) still apply.

## 10. Status and known limits
Change 1 written 2026-12-16: PowerCommon 579 lines, PowerGrid 402, PowerConnect 225. No blocks exist yet. Known limits:
1. *PW:ROW-STEP* (36), *PW:NEAR-X* (120), *PW:FAR-X* (240) and *PW:HUB-GAP* (48) are guesses; tune once the blocks exist.
2. A Gude placed by hand gets a "Port 1" pill instead of its name.
3. A partial selection on a PWRCONNECT rerun leaves old lines to unselected blocks in place.
4. The `dropped` variable in C:PWRGRID is unused.
