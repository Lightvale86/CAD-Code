Power diagram routine: plan, blocks and decisions
Dec 22, 2026 · @Light
Status: Complete, Dec 23, 2026. All six steps are done and tested in AutoCAD by Light. The Excel Guide and CAD Guide are in the Diagrams (Power) folder.
The power routine is built following Visio Diagram Routine Build Primer, with the video routine (VidCommon, VidGrid, VidConnect) as the worked model. New code goes in Visio Diagrams\Visio Diagram (Power) LSP, beside 1100 Uptown Power 1.pdf and 1100 Uptown Power 2.pdf, which are the reference drawings. The earlier code (PowerCommon, PowerGrid, PowerConnect) and the Dec 16 Power-Diagram-Plan.md are in Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (Power) LSP OLD, for reference only. The cross-routine rules are in Visio Diagram Block and Naming Standards. This file is edited from the power project only.
Anything marked Not decided is still open. Nothing from the Dec 16 plan or from another routine counts as a power decision until it is in the Decision log below.
Plan
The job is Steiner (1100 Uptown, power sheets 1 and 2). Light draws the blocks, tests in AutoCAD and commits.
Step	What	Output	State
1	Extract the power rows from the Steiner workbook	SteinerDHome_Power_Extract.xlsx	Done Dec 23 (rows OK by Light)
2	Compare against the drawings and sort differences	Step 2 review (below)	Done Dec 23 (questions answered by Light)
3	Build the routine's sheet	Power-Diagram-Sample-Devices.xlsx	Done Dec 23 (Light OK)
4	Blocks and attributes	Power-Blocks.xlsx	Done Dec 23 (drawn by Light; tags checked against the list from screenshots)
5	Rules list	This file (rules); Power-Blocks.xlsx (block list)	Done Dec 23 (rules OK by Light)
6	Code: Common, Grid and Connect files	Visio Diagram (Power) LSP	Done Dec 23 (tested in AutoCAD by Light)
The Excel files in the Output column are named like the other routines' files. They are kept out of the repo, in Light's local LISP Visio Diagrams folder, Power subfolder.
The old files use the commands PWRGRID and PWRCONNECT, the same names as the new files, so never load old and new in the same session.
Reference drawings
Read from the text of the two PDFs (Dec 22); every line and outlet checked against the drawings Dec 23.
Sheet	Feeding device	Outlets used
1	Gude SYSTEM 1020-7 (20 AMP EXPERT SURGE PROTECTOR), 110 Power Out	Feeds the UPS
1	INNOVOLT INV-2000-KT (UPS), Out 1-8	1 = Savant PDU
1	SAVANT PDU-RM12A68-00 (Surge Protector #1), Out 1-8	1 = Modem, 2 = Router, 3 = POE Switch 1, 4 = Media Room Sub Amp, 5 = Media Room AVR
2	Gude SYSTEM 1020-7 (20 AMP EXPERT SURGE PROTECTOR), 110 Power Out	Feeds UPS # 2
2	INNOVOLT INV-2000-KT (UPS # 2), Out 1-8	1 = # 2 Savant PDU, 3 = Savant PDU, 8 = Director Lite
2	SAVANT PDU-RM12A68-00 (Surge Protector #1), Out 1-8	1 = Pro Host, 2 = POE Switch 2, 3 = Apple TV 1, 4 = Apple TV 2, 5 = Cable Box 1, 6 = Cable Box 2, 7 = Integration Bridge
2	SAVANT PDU-RM12A68-00 (Surge Protector #2), Out 1-8	1 = SIPA #3, 2 = SIPA #2, 3 = SIPA #1, 4 = POH Power Balun, 5 = Video Matrix, 6 = AVB Motu Switch
• Every load has one input, labeled 110 Power In. Outlets 5-6 and 7-8 on the PDU are marked BANK.
• Each load has a Port n pill at its input, and the outlet has a pill naming the load.
• Both sheets are titled Equipment Closet.
Step 2 review (Dec 23)
SteinerDHome_Power_Extract.xlsx (21 device rows) compared against 1100 Uptown Power 1.pdf and 1100 Uptown Power 2.pdf, sorted as in primer Step 2. Light answered the open questions Dec 23. The extract still holds the workbook's names and models; the values below go in the Step 3 sheet.
Kind	Difference (extract vs PDF)	What to do
Typed differently	Mixed case vs ALL CAPS; B&W vs B & W; Savant Director LITE vs DIRECTORLITE; PDF misspellings (APPPLE MINI MAC, INTERGRATION BRIDGE); clipped text	Ignore; correct spelling is used
Typed differently, matters	Router Luxul ARR-5000 vs LUXUL ABR-5000. The network block already uses LUXUL ABR-5000	PDF: LUXUL ABR-5000 (Light)
Typed differently, matters	UPS Innovolt INV 2000 2B vs INNOVOLT INV-2000-KT	PDF: INNOVOLT INV-2000-KT (Light). If the UPS gets a unique block, its name must match the sheet model exactly
Typed differently, matters	Matrix AV Pro AC AXION-8 vs AVPRO AC-AXION-8. Video uses AV PRO AC-AXION-8, audio uses AV PRO AC-AXION-X MATRIX	AC-AXION-8 (Light), written AV PRO AC-AXION-8 as video
Typed differently, matters	Amps Savant PAV-SIPA-125SM-10 vs PAV-SIPA125SM-10. Audio uses SAVANT SIPA125SM-10	As audio: SAVANT SIPA125SM-10 (Light)
Model vs name split	Apple TV 4K 1, 2 / Media Player vs APPLE TV 4K / APPLE TV 1, 2	Model APPLE TV 4K, names APPLE TV 1, 2, by the primer's Step 2 table
Model vs name split	Pro Host: Savant SVR-5400S / Pro Host vs PRO HOST / APPPLE MINI MAC. The audio and network PDFs also show Pro Host on top and Mac Mini below, so the power PDF is not reversed	Model SAVANT PRO HOST, name MAC MINI, as audio (Light)
Model vs name split	AVB switch: Savant Motu / AVB Switch vs AVB MOTU SWITCH / AVB SWITCH	The workbook has the model: SAVANT MOTU, name AVB SWITCH
Name differs	UPS 1, 2 vs UPS, UPS # 2; POE Switch 1, 2 vs POE NETWORK SWITCH 1, 2; SS Receiver vs MEDIA ROOM AVR; Sub AMP vs MEDIA ROOM SUB AMP; Music Stream 1-3 vs SIPA#1-3 (audio: PRO AUDIO 1-3); PDU Host vs PDU CONTROLLER; Lutron Integration Bridge (Savant Lutron LEAP Bridge) vs INTERGRATION BRIDGE (LCB-LEINT-00); Xfinity / Modem vs ISP MODEM / MODEM	PDF names, without the # signs (Light), spelling fixed. So UPS on Power 1, UPS 2 on Power 2, and SIPA 1-3
Name differs, repeated on the PDF	PDU8 1, 2, 3 vs SURGE PROTECTOR #1 (sheet 1), SURGE PROTECTOR #1 and #2 (sheet 2)	As the PDFs, without the #: SURGE PROTECTOR 1 on Power 1, SURGE PROTECTOR 1 and 2 on Power 2. The two PDFs are separate diagrams, so the name can repeat (Light)
Pill vs line	Sheet 2, UPS # 2: the Out 1 pill reads # 2 SAVANT PDU-RM12A68-00 but its line goes to SURGE PROTECTOR #1; the Out 3 pill reads SAVANT PDU-RM12A68-00 and its line goes to SURGE PROTECTOR #2	The lines are right: Out 1 = SURGE PROTECTOR 1, Out 3 = SURGE PROTECTOR 2. Outputs come from the sheet, as in the other diagrams (Light)
Owner furnished	Cable boxes 1, 2 (sheet 2, PDU outlets 5, 6): not in the workbook. The PDF model reads CABLE BOX	Add from the drawing in Step 3, model CABLE BOX as the PDF and network, not OFE (Light)
Not on sheet	Two Gude SYSTEM 1020-7 (20 AMP EXPERT SURGE PROTECTOR), one per PDF sheet, same name on both	Two separate units (Light). Add from the drawing in Step 3, both named 20 AMP EXPERT SURGE PROTECTOR. Each one starts a new diagram
Not on sheet	POH POWER BALUN (sheet 2, PDU outlet 4). Its PDF model, AVPRO AC-AXION-8, is the matrix's	Correct as drawn: it carries the matrix's model because the matrix gets its power over it (Light). Add in Step 3 with model AV PRO AC-AXION-8. The PDF also feeds VIDEO MATRIX from outlet 5, so both are kept
Wiring from the drawing	Every power run. The extract's Power Uplink and Power Port still hold the network values, and the PDUs have none	Replace with the outlets under Reference drawings in Step 3
Matches	Savant PDU-RM12A68-00, Luxul SW-505-24P-R, B&W CDA-2HD and Marantz Cinema 40 models. Every sheet 1 load is in AV Rack 1 (the modem says only Equipment Closet), and every sheet 2 load that has a row is in AV Rack 2	None
Site info only	Category, VLAN, IP, rack in Zone Description	Ignore
For Steps 3-5 (seen on the PDFs)
1. Lines are solid olive green with an arrowhead at both ends.
2. Pills: the Gude to UPS runs have none. UPS to PDU runs have one at the UPS outlet only. Runs to a load have one at each end: the outlet end names the load, the load end reads PORT n (the outlet number), including Director Lite straight from UPS # 2 Out 8 (PORT 8).
3. Placement: Gude, UPS, then PDUs down the left; loads to the right in two staggered columns in outlet order, odd outlets near and even outlets far. Director Lite sits at the bottom. On sheet 2 the Gude sits outside the closet frame, above it; on sheet 1 it is inside.
4. Outlet pill names are not always the load's name (ABR 5000 ROUTER, MARANTZ AVR, HIS CABLE BOX # 2, MOTU SWITCH).
Power sheet
One tab (Power), one row per device: 26 rows, 8 for Power 1 and 18 for Power 2 (Light, Dec 23). Each SURGE row starts a new diagram. Row 1 holds the titles (IP TABLE, POWER TABLE), row 2 the headers, and data starts on row 3. The first blank row ends the data. Columns are found by header text, so their order is free, and Category, VLAN and IP are ignored. Required columns: TYPE, DEVICE MODEL, DEVICE NAME, POWER UPLINK, POWER PORT. The code warns when one is missing. DEVICE MODEL only has to be filled in on HUB rows.
Column	Meaning
TYPE	Device role, typed by hand: SURGE (wall surge protector, starts a new diagram), HUB (UPS, PDU), LOAD (everything else)
DEVICE MODEL	Top line on generic blocks. For a hub with its own block, the value its block name ends in: <WORD> (<DEVICE MODEL>)
DEVICE NAME	Bottom line, and the unique key other rows uplink to
POWER UPLINK	DEVICE NAME of the device this one is powered from, in the same diagram. Blank on a SURGE row
POWER PORT	Outlet number on that device
• Names are matched ignoring case, and every attribute value is written in upper case. A name or model can't contain | or ;. A unique block's DEVICE MODEL can't contain / (change it to - by hand), but names may.
• DEVICE NAME must be unique within its diagram but can repeat in the other one. Uplinks are matched within one diagram only.
Row checks (Light, Dec 23). Grid skips these rows and lists them at the end:
1. Unknown TYPE, or a row above the first SURGE.
2. DEVICE NAME missing, or repeated in the same diagram.
3. A character that isn't allowed in the name or model.
4. The row's block is not in the drawing.
5. POWER UPLINK not found in the same diagram, or its row was skipped.
6. POWER PORT blank, not an outlet on the feeding block, or already used.
7. A HUB with no uplink. In power the SURGE is the start of the diagram, so a HUB is never the main hub.
8. The row's block has no input 1 (P_<SIGNAL>_IN_1), HUB and LOAD rows only.
A LOAD with a blank or ? uplink is skipped without being listed, as in the standard.
Block list
Decided Dec 23 (Light). One block per variation, with no visibility states. Every name starts with P - . Full attribute list in Power-Blocks.xlsx.
Block	Kind	Inputs	Outputs
P - SURGE	Generic, wall surge protector (TYPE SURGE)	None	P_POWER_OUT_1 (label 110 POWER OUT)
P - UPS (INNOVOLT INV-2000-KT)	Unique (TYPE HUB)	P_POWER_IN_1 (label 110 POWER IN)	P_POWER_OUT_1-8 (label OUT n)
P - PDU (SAVANT PDU-RM12A68-00)	Unique (TYPE HUB); BANK brackets on outlets 5-6 and 7-8 are plain geometry and text	P_POWER_IN_1 (label 110 POWER IN)	P_POWER_OUT_1-8 (label OUT n)
P - LOAD	Generic, every powered device (TYPE LOAD)	P_POWER_IN_1 (label 110 POWER IN)	None
P - TAG	Pill, 1'-0" x 3"	LABEL attribute; insertion point on the line	
P - ARROW	Arrow, no attributes	None	None
Block sizes (Light, Dec 23), for scaling the PDFs' spacing: P - SURGE and P - LOAD 3'-6" x 1'-3" (changed from 2'-6" x 1'-7", Light, Dec 23), P - UPS and P - PDU 3'-6" x 3'-10" with outlets 4" apart, P - TAG 1'-0" x 3" with its base point at the center, P - ARROW 1-1/2" long x 3" wide.
From the standard: every equipment block has DEVICE_TAG (hidden), DEVICE_NAME (bottom line) and a hidden SRC_n per input. DEVICE_MODEL (top line) is on generic blocks only; unique blocks show the model as plain text.
DEVICE_TAG starts with the diagram number, counted by SURGE rows from the top of the sheet: 1-SURGE PROTECTOR 1 and 2-SURGE PROTECTOR 1. SRC_n uses the same numbered name (1-UPS|1|POWER). DEVICE_NAME and the pills never show the number (Light, Dec 23).
Ports, signals, layers and pills
From the standard: the signal comes from the output's port tag (P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n), and every tag is numbered, single-port blocks too. There is no link-type table. The one signal word is POWER, and every power run goes on the USB layer (Light, Dec 23).
Signal	Layer
POWER	USB
A missing layer falls back to the current layer, and layers are never created.
Pills: the outlet pill reads the DEVICE NAME of the device it feeds, with no pill text column. As the PDFs, by run (Light, Dec 23):
Run	Pill at the outlet	Pill at the input
SURGE > HUB (UPS)	None	None
HUB > HUB (UPS to PDU)	DEVICE NAME of the hub it feeds	None
HUB > LOAD	DEVICE NAME of the load	PORT n (the outlet number)
Arrows: a P - ARROW at both ends of every line, as the PDFs (Light, Dec 23).
Placement (Light, Dec 23):
1. One EQUIPMENT CLOSET frame per diagram, with the SURGE inside it on both. This differs from the Power 2 PDF, where it sits above the frame.
2. SURGE, UPS, then PDUs run down the left.
3. Each PDU's loads sit to its right in outlet order, in two staggered columns: odd outlets near, even outlets far.
4. A load fed straight from the UPS (Director Lite) goes at the bottom.
5. Power 2 is drawn to the right of Power 1.
Line routing (Light, Dec 23, read from the PDFs):
1. PDU to loads: out, vertical, in, turning between the outlet pills and the near loads. A level outlet and load get a straight line.
2. Turn order: lines going up turn farther right as the outlet number goes up. Lines going down turn farther left. This keeps them from crossing.
3. Far loads: the line runs straight through the gap between two near loads and never touches a block.
4. SURGE to UPS: out right, down, back left between the two blocks, down, then into the UPS from the left.
5. UPS to PDUs: the same shape, running back left below the UPS. A line to a lower PDU goes down the left side, outside the lines to the PDUs above it.
6. UPS to a load (Director Lite): the same shape on the outermost left path, then straight right below the last PDU into the load.
7. PDU turns start past the UPS's turns, as the PDFs, because a PDU's top loads can sit higher than the UPS's lines (found while writing the code, Dec 23).
Gaps (Light, Dec 23), block edge to block edge, all settings: line distances at the top of PwrCommon, the rest at the top of PwrGrid.
1. SURGE to UPS 1'-0", SURGE centered over the UPS. Hub to hub at least 1'-6", more when several lines run under the hub (2'-6" on Power 2); a PDU moves down with its loads when they need the room. PDUs stack in UPS outlet order.
2. PDU to near loads 7'-3", near to far loads 7". Each load is 1'-1 1/2" lower than the one before (2'-3" when it stays in the same column), which leaves 1'-0" between blocks in a column. The middle load is level with its outlet. One PDU's loads to the next PDU's 1'-6".
3. A load fed by the UPS (Director Lite): 2'-0" below the lowest block, 4'-6" right of the PDUs. A UPS that feeds no PDU has its loads beside it, like a PDU.
4. First turn 2'-0" from an outlet, 3" between turns (SURGE 2'-6"). A PDU's turns start an extra 1'-0" past the UPS's, so the UPS lines and load lines are 1'-3" apart. First line below the UPS 6" down, 6" apart. First line down the left 6" out, 3" apart.
5. Pills centered 1'-0" from the port, arrow tips 1/2" from the port.
6. Frame 1'-0" from blocks and lines, 4-1/2" title inside along the bottom. Power 1 frame to Power 2 frame 4'-0", tops level.
Files and fixed lists
The files are PwrCommon.lsp, PwrGrid.lsp and PwrConnect.lsp; the commands are PWRGRID and PWRCONNECT (Light, Dec 23). Each routine has three files and its own Common.
File	Holds
Common	Settings (prefix P, type to block, signal to layer, line distances, required columns), workbook reader, port list, routing helpers
Grid	Reads the sheet, checks rows, places blocks in frames, fills attributes and SRC_n, then runs Connect
Connect	Reads SRC_n, routes lines on the signal layer, adds arrows and pills. Also runs alone
Decision log
Date	Topic	Decision
Dec 22	Plan file	This file is laid out like the video plan file. The Dec 16 power plan is reference only
Dec 23	Extract	The extract keeps the 21 workbook rows for equipment drawn on the two PDFs, with the title, Client Information and IP TABLE header. Dropped: 34 other device rows, 198 rows with no device, the VLAN table and the User, Password and MAC Address columns (rows OK by Light)
Dec 23	Two diagrams (Light)	Power 1 and Power 2 are two separate systems and two separate diagrams: Power 1 is the internet and WiFi power, Power 2 the devices. Each wall surge protector (Gude) row on the sheet starts a new diagram, so the Gudes are not numbered. Both diagrams go on one tab, with no blank row between them. The start-row rule is in the general standard (added Dec 23, Light OK)
Dec 23	Outputs (Light)	Every run follows POWER UPLINK and POWER PORT on the sheet, as in the other diagrams, not the PDF's pill text
Dec 23	Models (Light)	LUXUL ABR-5000, INNOVOLT INV-2000-KT, AV PRO AC-AXION-8 (matrix and POH POWER BALUN), SAVANT SIPA125SM-10, CABLE BOX, SAVANT PRO HOST (name MAC MINI)
Dec 23	Device names (Light)	The PDF's names, without the # signs
Dec 23	Sheet layout (Light)	One row per device. Columns: CATEGORY, VLAN, IP, TYPE, DEVICE MODEL, DEVICE NAME, POWER UPLINK, POWER PORT. No ZONE DESCRIPTION
Dec 23	TYPE words (Light)	SURGE for the Gudes, HUB for the UPSs and PDUs, LOAD for everything else
Dec 23	Outlet pills (Light)	Use the DEVICE NAME, with no extra column
Dec 23	Block set (Light)	P - SURGE, P - UPS (INNOVOLT INV-2000-KT), P - PDU (SAVANT PDU-RM12A68-00), P - LOAD, P - TAG and P - ARROW. SURGE and LOAD are generic, UPS and PDU unique
Dec 23	Signal and layer (Light)	Signal word POWER (P_POWER_IN_n, P_POWER_OUT_n), mapped to layer USB in the Common file's signal to layer list
Dec 23	Arrows (Light)	On both ends of the lines
Dec 23	Pills (Light)	As the PDFs: none from SURGE to UPS, outlet end only from UPS to PDU, both ends on any run to a load
Dec 23	Placement (Light)	Feeding devices down the left, loads in two staggered columns by outlet, UPS-fed loads at the bottom, the SURGE inside the frame on both diagrams, Power 2 to the right of Power 1
Dec 23	Repeated names (Light)	The hidden DEVICE_TAG starts with the diagram number (1-SURGE PROTECTOR 1). Not shown in names or pills. Added to the general standard (Dec 23, Light OK)
Dec 23	Row checks (Light)	Required columns, and which rows are skipped and listed: see Power sheet
Dec 23	Line routing (Light)	The six rules under Line routing
Dec 23	File and command names (Light)	PwrCommon, PwrGrid, PwrConnect; commands PWRGRID and PWRCONNECT, the same as the old files, so never load old and new in the same session
Dec 23	Gaps and change list (Light)	The gaps under Line routing, and Change 1, Steps 1-12 for the three files
Dec 23	P - SURGE and P - LOAD size (Light)	Both 3'-6" wide x 1'-3" high, was 2'-6" x 1'-7". The gap settings stay the same; the code measures the blocks
Dec 23	Spacing after the first AutoCAD test (Light)	PDUs closer to the UPS, the 1st column 1'-0" closer to the frame with the load lines left in place, and 1'-0" between loads in a column (PwrCommon and PwrGrid, Change 2). The gaps under Line routing hold the new values
Dec 23	Turn spacing setting put back	*PW:TURN-STEP* (3" between turns) was left out of PwrCommon by mistake in Change 2 and put back in PwrCommon Change 3, Step 1
Dec 23	Pill draw order (Light)	Pills stay on the line and always display in front of it, in every diagram routine. Added to the general standard (Dec 23, Light OK). Committed as "Change, Pill above line" with no number; it counts as PwrConnect Change 4, so the next is 5
Open items
[x] Step 1: kept and dropped rows checked by Light Dec 23
[x] Step 2: the seven questions, answered by Light Dec 23 (see the review and Decision log)
[x] Step 3: one tab for both diagrams (Light, Dec 23)
[x] Step 3: one row per device (Light, Dec 23)
[x] Step 3: Power-Diagram-Sample-Devices.xlsx checked by Light Dec 23
[x] Step 4: signal word POWER (Light, Dec 23). Added to the standard's list of signal words (Dec 23, Light OK)
[x] Step 4: block kinds and words (Light, Dec 23)
[x] Step 4: Power-Blocks.xlsx checked by Light Dec 23
[x] Step 4: P - SURGE, P - PDU, P - LOAD and P - TAG drawn, tags checked against the list from screenshots (Dec 23). P - ARROW created, points right with its base point at the tip (Light)
[x] Step 4: P - UPS (INNOVOLT INV-2000-KT) drawn, tags checked against the list (Dec 23)
[x] Step 5: layer USB (Light, Dec 23)
[x] Step 5: arrows at both ends (Light, Dec 23)
[x] Step 5: placement (Light, Dec 23)
[x] Step 5: names that repeat between the two diagrams: diagram number in DEVICE_TAG (Light, Dec 23)
[x] Step 5: pills, required columns and row checks (Light, Dec 23)
[x] Step 6: file and command names (Light, Dec 23)
[x] Step 6: line routing rules (Light, Dec 23)
[x] Step 6: block sizes (Light, Dec 23)
[x] Step 6: gaps and change list (Light, Dec 23)
[x] Step 6: PWRGRID and PWRCONNECT tested in AutoCAD by Light, all passed (Dec 23)
