Power diagram routine: plan, blocks and decisions
Dec 22, 2026 · @Light
The power routine is built following Diagram Routine Build Primer, with the video routine (VidCommon, VidGrid, VidConnect) as the worked model. New code goes in Visio Diagrams\Visio Diagram (Power) LSP, beside 1100 Uptown Power 1.pdf and 1100 Uptown Power 2.pdf, which are the reference drawings. The earlier code (PowerCommon, PowerGrid, PowerConnect) and the Dec 16 Power-Diagram-Plan.md are in Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (Power) LSP OLD, for reference only. The cross-routine rules are in Diagram Block and Naming Standards. This file is edited from the power project only.
Anything marked Not decided is still open. Nothing from the Dec 16 plan or from another routine counts as a power decision until it is in the Decision log below.
Plan
The job is Steiner (1100 Uptown, power sheets 1 and 2). Light draws the blocks, tests in AutoCAD and commits.
Step	What	Output	State
1	Extract the power rows from the Steiner workbook	SteinerDHome_Power_Extract.xlsx	Done Dec 23; Light to check the kept and dropped rows
2	Compare against the drawings and sort differences	Step 2 review (below)	Done Dec 23; questions open
3	Build the routine's sheet	Power-Diagram-Sample-Devices.xlsx	Not started
4	Blocks and attributes	Power-Blocks.xlsx	Not started
5	Rules list	This file (rules); Power-Blocks.xlsx (block list)	Not started
6	Code: Common, Grid and Connect files	Visio Diagram (Power) LSP	Not started
The Excel files in the Output column are planned names, following the other routines. They are kept out of the repo, in Light's local LISP Visio Diagrams folder, Power subfolder.
The old files use the commands PWRGRID and PWRCONNECT. If the new files use the same names, never load old and new in the same session.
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
SteinerDHome_Power_Extract.xlsx (21 device rows) compared against 1100 Uptown Power 1.pdf and 1100 Uptown Power 2.pdf, sorted as in primer Step 2. Question numbers refer to the Step 2 questions under Open items.
Kind	Difference (extract vs PDF)	What to do
Typed differently	Mixed case vs ALL CAPS; B&W vs B & W; Savant Director LITE vs DIRECTORLITE; PDF misspellings (APPPLE MINI MAC, INTERGRATION BRIDGE); clipped text	Ignore; correct spelling is used
Typed differently, matters	Router Luxul ARR-5000 vs LUXUL ABR-5000. The network block already uses LUXUL ABR-5000	Suggest ABR-5000; Light to confirm (question 6)
Typed differently, matters	UPS Innovolt INV 2000 2B vs INNOVOLT INV-2000-KT	Light to pick (question 6). If the UPS gets a unique block, its name must match the sheet model exactly
Typed differently, matters	Matrix AV Pro AC AXION-8 vs AVPRO AC-AXION-8. Video uses AV PRO AC-AXION-8, audio uses AV PRO AC-AXION-X MATRIX	Light to pick (question 6)
Typed differently, matters	Amps Savant PAV-SIPA-125SM-10 vs PAV-SIPA125SM-10. Audio uses SAVANT SIPA125SM-10	Light to pick (question 6)
Model vs name split	Apple TV 4K 1, 2 / Media Player vs APPLE TV 4K / APPLE TV 1, 2	Model APPLE TV 4K, names APPLE TV 1, 2, by the primer's Step 2 table
Model vs name split	Pro Host: Savant SVR-5400S / Pro Host vs PRO HOST / APPPLE MINI MAC. The audio and network PDFs also show Pro Host on top and Mac Mini below, so the power PDF is not reversed	Light to pick (question 5)
Model vs name split	AVB switch: Savant Motu / AVB Switch vs AVB MOTU SWITCH / AVB SWITCH	The workbook has the model: SAVANT MOTU, name AVB SWITCH
Name differs	UPS 1, 2 vs UPS, UPS # 2; POE Switch 1, 2 vs POE NETWORK SWITCH 1, 2; SS Receiver vs MEDIA ROOM AVR; Sub AMP vs MEDIA ROOM SUB AMP; Music Stream 1-3 vs SIPA#1-3 (audio: PRO AUDIO 1-3); PDU Host vs PDU CONTROLLER; Lutron Integration Bridge (Savant Lutron LEAP Bridge) vs INTERGRATION BRIDGE (LCB-LEINT-00); Xfinity / Modem vs ISP MODEM / MODEM	Light to pick (question 7)
Name differs, repeated on the PDF	PDU8 1, 2, 3 vs SURGE PROTECTOR #1 (sheet 1), SURGE PROTECTOR #1 and #2 (sheet 2)	Three separate PDUs in the workbook. Light to confirm which is which and the names (question 1)
Pill vs line	Sheet 2, UPS # 2: the Out 1 pill reads # 2 SAVANT PDU-RM12A68-00 but its line goes to SURGE PROTECTOR #1; the Out 3 pill reads SAVANT PDU-RM12A68-00 and its line goes to SURGE PROTECTOR #2	Light to confirm the lines are right (question 3)
Owner furnished	Cable boxes 1, 2 (sheet 2, PDU outlets 5, 6): not in the workbook. The PDF model reads CABLE BOX	Add from the drawing in Step 3. Model OFE by the primer; network uses CABLE BOX (question 6)
Not on sheet	Two Gude SYSTEM 1020-7 (20 AMP EXPERT SURGE PROTECTOR), one per PDF sheet, same name on both	Add from the drawing in Step 3, once Light confirms there are two and how to name them (question 2)
Not on sheet	POH POWER BALUN (sheet 2, PDU outlet 4). Its PDF model, AVPRO AC-AXION-8, is the matrix's	Add in Step 3, once Light gives the model (question 4)
Wiring from the drawing	Every power run. The extract's Power Uplink and Power Port still hold the network values, and the PDUs have none	Replace with the outlets under Reference drawings in Step 3
Matches	Savant PDU-RM12A68-00, Luxul SW-505-24P-R, B&W CDA-2HD and Marantz Cinema 40 models. Every sheet 1 load is in AV Rack 1 (the modem says only Equipment Closet), and every sheet 2 load that has a row is in AV Rack 2	None
Site info only	Category, VLAN, IP, rack in Zone Description	Ignore
For Steps 3-5 (seen on the PDFs)
1. Lines are solid olive green with an arrowhead at both ends.
2. Pills: the Gude to UPS runs have none. UPS to PDU runs have one at the UPS outlet only. Runs to a load have one at each end: the outlet end names the load, the load end reads PORT n (the outlet number), including Director Lite straight from UPS # 2 Out 8 (PORT 8).
3. Placement: Gude, UPS, then PDUs down the left; loads to the right in two staggered columns in outlet order, odd outlets near and even outlets far. Director Lite sits at the bottom. On sheet 2 the Gude sits outside the closet frame, above it; on sheet 1 it is inside.
4. Outlet pill names are not always the load's name (ABR 5000 ROUTER, MARANTZ AVR, HIS CABLE BOX # 2, MOTU SWITCH).
Power sheet
Not decided (Step 3). From the primer: row 1 holds the titles (IP TABLE, POWER TABLE), row 2 the headers, and data starts on row 3. The first blank row ends the data. Columns are found by header text, so their order is free, and Category, VLAN and IP are ignored.
Column	Meaning
TYPE	Device role, typed by hand. The power words are not decided
DEVICE MODEL	Top line on generic blocks. For a hub with its own block, the value its block name ends in: <WORD> (<DEVICE MODEL>)
DEVICE NAME	Bottom line, and the unique key other rows uplink to
ZONE DESCRIPTION	Room of a room device. Not decided if power needs it
POWER UPLINK	DEVICE NAME of the device this one is powered from
POWER PORT	Outlet number on that device
• Names are matched ignoring case, and every attribute value is written in upper case. A name or model can't contain | or ;. A unique block's DEVICE MODEL can't contain / (change it to - by hand), but names may.
Block list
Not decided (Step 4). One block per variation, with no visibility states. Every name starts with P - . Full attribute list goes in Power-Blocks.xlsx.
Block	Kind	Inputs	Outputs
P - TAG	Pill, 1'-0" x 3"	LABEL attribute; insertion point on the line	
Not decided	Wall surge protector (Gude SYSTEM 1020-7)		
Not decided	UPS (INNOVOLT INV-2000-KT)		
Not decided	PDU (SAVANT PDU-RM12A68-00)		
Not decided	Loads		
Not decided	Arrow (optional), P - ARROW if used	None	None
From the standard: every equipment block has DEVICE_TAG (hidden), DEVICE_NAME (bottom line) and a hidden SRC_n per input. DEVICE_MODEL (top line) is on generic blocks only; unique blocks show the model as plain text.
Ports, signals, layers and pills
From the standard: the signal comes from the output's port tag (P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n), and every tag is numbered, single-port blocks too. There is no link-type table. The power signal word is not decided.
Signal	Layer
Not decided	Not decided
A missing layer falls back to the current layer, and layers are never created.
Pills: not decided (Step 5).
Arrows: not decided (Step 5).
Placement: not decided (Step 5).
Line routing: not decided. Light sets the rules before any routing code is written (Step 6).
Files and fixed lists
File names are not decided. Each routine has three files and its own Common.
File	Holds
Common	Settings (prefix P, type to block, signal to layer, defaults, required columns), workbook reader, port list, routing helpers
Grid	Reads the sheet, checks rows, places blocks in frames, fills attributes and SRC_n, then runs Connect
Connect	Reads SRC_n, routes lines on the signal layer, adds pills. Also runs alone
Decision log
Date	Topic	Decision
Dec 22	Plan file	This file is laid out like the video plan file. The Dec 16 power plan is reference only
Dec 23	Extract	The extract keeps the 21 workbook rows for equipment drawn on the two PDFs, with the title, Client Information and IP TABLE header. Dropped: 34 other device rows, 198 rows with no device, the VLAN table and the User, Password and MAC Address columns (plan run at Light's request; Light to check the rows)
Open items
[ ] Step 1: Light to check the kept and dropped rows. The Lutron QSX Processor is the only dropped device in the Equipment Closet
[ ] Step 2, question 1: confirm the PDUs: sheet 1 SURGE PROTECTOR #1 = PDU8 1 (Rack 1), sheet 2 #1 = PDU8 2 (Rack 2 Top), sheet 2 #2 = PDU8 3 (Rack 2 Bottom). Suggested names: SURGE PROTECTOR 1, 2, 3
[ ] Step 2, question 2: are there two Gude units? Suggested names: 20 AMP EXPERT SURGE PROTECTOR 1, 2
[ ] Step 2, question 3: UPS # 2 Out 1 and Out 3: follow the lines, not the pills?
[ ] Step 2, question 4: model of the POH Power Balun
[ ] Step 2, question 5: Pro Host. Suggested: model SAVANT PRO HOST, name MAC MINI, as audio
[ ] Step 2, question 6: models for the router, UPS, matrix, SIPA amps and cable boxes
[ ] Step 2, question 7: device names from the PDF or the workbook. Suggested: PDF names, spelling fixed, without the # signs, as audio
[ ] Step 3: two power sheets (one per UPS) in one workbook sheet, or one workbook sheet each
[ ] Step 3: one row per device, or one row per run
[ ] Step 4: signal word for power. The Dec 16 plan used POWER, which is not in the standard's list of signal words
[ ] Step 4: whether the surge protector, UPS and PDU are unique or generic blocks, and their equipment words
[ ] Step 5: layer name. The Dec 16 plan used Power
[ ] Step 5: arrows. The Dec 16 plan had none, with pills at both ends; the standard now makes them optional
[ ] Step 5: placement. The Dec 16 plan had one closet frame, the feeding devices down the left and the loads in two staggered columns
[ ] Step 6: file and command names
[ ] Step 6: line routing rules
