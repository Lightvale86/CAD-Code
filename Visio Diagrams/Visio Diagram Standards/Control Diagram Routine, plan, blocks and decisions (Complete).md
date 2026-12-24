Control diagram routine: plan, blocks and decisions
Dec 23, 2026 · @Light
The control routine is built following Visio Diagram Routine Build Primer, with the video routine (VidCommon, VidGrid, VidConnect) as the worked model. New code goes in Visio Diagrams\Visio Diagram (Control) LSP, beside 1100 Uptown Control.pdf, which is the reference drawing. The earlier code (CtlCommon, CtlGrid, CtlConnect) and the Dec 16 Control-Diagram-Plan.md are in Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (Control) LSP OLD, for reference only. The cross-routine rules are in Visio Diagram Block and Naming Standards. This file is edited from the control project only.
Anything marked Not decided is still open. Nothing from the Dec 16 plan or from another routine counts as a control decision until it is in the Decision log below.
Plan
The job is Steiner (1100 Uptown, control sheet). Light draws the blocks, tests in AutoCAD and commits.
Step	What	Output	State
1	Extract the control rows from the Steiner workbook	SteinerDHome_Control_Extract.xlsx	Done Dec 23 (Light OK)
2	Compare against the drawing and sort differences	SteinerDHome_Control_Comparison.xlsx	Done Dec 23 (Light OK)
3	Build the routine's sheet (one row per device)	Control-Diagram-Sample-Devices.xlsx	Done Dec 23 (Light OK)
4	Blocks and attributes	Block list (below)	Done Dec 23 (drawn by Light; tags checked from screenshots)
5	Rules list	This file (rules); Control-Blocks.xlsx (block list)	Done Dec 23 (rules OK by Light)
6	Code: Common, Grid and Connect files	Visio Diagram (Control) LSP	Done Dec 23 (Change 1, tested in AutoCAD by Light)
The Excel files in the Output column are not in the repo. They are in Light's local LISP Visio Diagrams folder, Diagrams (Control) subfolder.
The old files use the commands CTLGRID and CTLCONNECT. The new files use the same names, so never load old and new in the same session.
Reference drawing
1100 Uptown Control.pdf shows five devices in one EQUIPMENT CLOSET frame, and three control runs.
From	Output	To	Input	Legend line
MEDIA RM SURROUND SOUND	12V Trigger Out	MEDIA ROOM SUB AMP	12V Trigger In	12V Trigger
SIPA 1	IR 1	CABLE BOX 1	IR	IR/Spkrs
SIPA 1	IR 2	CABLE BOX 2	IR	IR/Spkrs
• SIPA IR 3 is shown with no line.
• HDMI, speaker and analog audio ports are labels only, with no lines.
• All control ports are on the left edge, outputs included.
• SIPA 2 and SIPA 3 are not on the drawing, so they are left off the sheet.
Control sheet
One tab (Control), one row per device, five rows. Row 1 holds the titles (IP TABLE, CONTROL TABLE), row 2 the headers, and data starts on row 3. The first blank row ends the data. Columns are found by header text, so their order is free, and Category, VLAN and IP are ignored. There is no ZONE DESCRIPTION column, because everything is in the equipment closet.
Column	Meaning
TYPE	HUB (a device with its own block) or DEVICE (generic block), typed by hand
DEVICE MODEL	Top line on generic blocks. For a hub, the value its block name ends in: <WORD> (<DEVICE MODEL>). OFE = owner furnished
DEVICE NAME	Bottom line, and the unique key other rows uplink to
CONTROL UPLINK	DEVICE NAME of the device that controls this one. Blank on a hub that nothing controls
CONTROL PORT	Output number on the controlling device
Rows on the sheet:
TYPE	DEVICE MODEL	DEVICE NAME	CONTROL UPLINK	CONTROL PORT
HUB	MARANTZ CINEMA 40	MEDIA RM SURROUND SOUND	(blank)	(blank)
HUB	B&W CDA-2HD	MEDIA ROOM SUB AMP	MEDIA RM SURROUND SOUND	1
HUB	SAVANT SIPA125SM-10	SIPA 1	(blank)	(blank)
DEVICE	OFE	CABLE BOX 1	SIPA 1	1
DEVICE	OFE	CABLE BOX 2	SIPA 1	2
• From the standard: names are matched ignoring case, and every attribute value is written in upper case. A name or model can't contain | or ;. A hub's DEVICE MODEL can't contain / (change it to - by hand), but names may.
• Required columns: TYPE and DEVICE NAME on every row, DEVICE MODEL on a HUB, and CONTROL PORT when CONTROL UPLINK is filled.
• OFE: a DEVICE MODEL of OFE prints OFE EQUIPMENT.
• Links: the device in CONTROL UPLINK feeds this row's block, from its output number CONTROL PORT into input 1.
• Blank uplink: a HUB is still drawn, and a sheet can have more than one. A DEVICE row with a blank or ? uplink is skipped and not listed.
• Rows skipped and listed at the end: unknown TYPE, missing required value, duplicate DEVICE NAME, block not in the drawing, uplink name not found, port not on the block, an output already used by an earlier row, | or ; in a name or model, / in a hub's DEVICE MODEL, a device uplinked to itself, a CONTROL PORT that isn't a whole number above 0, or no SRC_1 on a block that is fed.
Block list
One block per variation, with no visibility states. Every name starts with CTRL - . Blocks drawn by Light Dec 23. Full attribute list in Control-Blocks.xlsx.
Block	Kind	Inputs	Outputs
CTRL - AVR (MARANTZ CINEMA 40)	Unique (TYPE HUB)	None	P_12V_OUT_1 (label 12V TRIGGER OUT)
CTRL - AMP (B&W CDA-2HD)	Unique (TYPE HUB)	P_12V_IN_1 (label 12V TRIGGER IN)	None
CTRL - AMP (SAVANT SIPA125SM-10)	Unique (TYPE HUB)	None	P_IR_OUT_1-3 (labels 1, 2, 3)
CTRL - DEVICE	Generic (TYPE DEVICE), both cable boxes	P_IR_IN_1 (label IR)	P_HDMI_OUT_1 (label HDMI OUT, not a control port)
CTRL - TAG	Pill (not used)	LABEL attribute (Multiple lines); insertion point on the line	
CTRL - ARROW	Arrow, no attributes	None	None
Every equipment block has DEVICE_TAG (hidden) and DEVICE_NAME (bottom line). DEVICE_MODEL (top line) is on CTRL - DEVICE only; unique blocks show the model as plain text. SRC_1 (hidden) is on the two blocks with an input, CTRL - DEVICE and CTRL - AMP (B&W CDA-2HD). The AVR and SIPA have no inputs, so they have no SRC_n.
Control exception to the standard: control ports sit on the left edge, outputs included, to match the PDF. The standard puts outputs on the right.
Ports, signals, layers and pills
From the standard: the signal comes from the output's port tag (P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n), and every tag is numbered, single-port blocks too. There is no link-type table.
Link	Signal
AVR > AMP (B&W CDA-2HD)	12V
AMP (SAVANT SIPA125SM-10) > DEVICE	IR
Signal	Layer
12V	12V Trigger
IR	IR - Speaker
A missing layer falls back to the current layer, and layers are never created.
Pills: none, on any line. CTRL - TAG is drawn but not used.
Arrows: CTRL - ARROW at both ends of every line, on the line's layer, as the PDF (see Visio Diagram Line Arrow Primer).
Placement: every control device goes in one EQUIPMENT CLOSET frame, always. There are no room frames. Devices stack in one column in sheet order, top to bottom, except that DEVICE rows fed by the same hub go in reverse port order (CABLE BOX 2 above CABLE BOX 1), so the lines nest without crossing. Control exception to the standard's port order rule. Spacing follows the PDF.
Line routing (Light, Dec 23), as the PDF:
1. Every line leaves the left side of its block, runs along one vertical, then turns back right into the other device's left side. All corners are square.
2. Each line has its own vertical, so none overlap or cross. Lines that don't reach the same height may share one.
3. For one hub, output 1 is farthest left and each next output sits inside it.
4. 12V lines sit farther left than IR lines.
Starting distances, scaled from the PDF by taking CTRL - DEVICE as 2'-6" wide (Light OK Dec 23): first vertical 1'-4" from the blocks, 9" between verticals, 12V 4'-9" from the blocks (top of CtlCommon). Gaps: 2'-10" between connected hubs, 1'-6" above any other hub, 1'-4" hub to device, 5" between devices, 1'-0" frame padding (top of CtlGrid). Blocks are centered in the column, as the PDF.
Files and fixed lists
Three files in Visio Diagram (Control) LSP, with their own Common and no shared Common. Each new file starts at Change 1.
File	Holds
CtlCommon.lsp	Settings (prefix CTRL, type to block, signal to layer, closet name), the workbook reader, port reading, routing helpers
CtlGrid.lsp (CTLGRID)	Reads the sheet, checks rows, places blocks, fills attributes and SRC_n, then runs Connect
CtlConnect.lsp (CTLCONNECT)	Reads SRC_n, routes lines on the signal layer and adds arrows (no pills); reruns replace old lines
Decision log
Date	Topic	Decision
Dec 23	Sheet	One row per device (TYPE, DEVICE MODEL, DEVICE NAME, CONTROL UPLINK, CONTROL PORT). No ZONE DESCRIPTION column
Dec 23	Types	HUB for the CINEMA 40, CDA-2HD and SIPA 1; DEVICE for the cable boxes
Dec 23	Names	The PDF's names without the # signs: MEDIA RM SURROUND SOUND, MEDIA ROOM SUB AMP, SIPA 1, CABLE BOX 1, CABLE BOX 2
Dec 23	SIPA model	SAVANT SIPA125SM-10, as audio and power
Dec 23	Cable boxes	Not in the Steiner workbook. Added from the drawing with model OFE
Dec 23	Blocks	Five blocks drawn by Light: CTRL - AVR (MARANTZ CINEMA 40), CTRL - AMP (B&W CDA-2HD), CTRL - AMP (SAVANT SIPA125SM-10), CTRL - DEVICE, CTRL - TAG
Dec 23	SRC_n	Only on blocks with an input. Removed from the AVR and SIPA by Light
Dec 23	Port side	All control ports sit on the left edge, outputs included, as the PDF. Control exception to the standard
Dec 23	Signal word	12V for the 12V trigger. Added to the general standard
Dec 23	Layers (Light)	IR on IR - Speaker, 12V on 12V Trigger
Dec 23	Pills (Light)	No pills on the control diagram. Pills are now optional in the general standard
Dec 23	Placement (Light)	All control devices always go in the EQUIPMENT CLOSET frame. This is the norm for control, so there are no room frames
Dec 23	Arrows (Light)	One at both ends of every line
Dec 23	Order (Light)	One column in sheet order; devices fed by the same hub in reverse port order. Control exception to the standard
Dec 23	OFE (Light)	Prints OFE EQUIPMENT
Dec 23	Row rules (Light)	Required columns, blank uplinks and skipped rows as listed under Control sheet
Dec 23	Arrow block (Light)	CTRL - ARROW is drawn
Dec 23	Line routing (Light)	The four rules under Line routing, as the PDF
Dec 23	Names (Light)	CtlCommon.lsp, CtlGrid.lsp and CtlConnect.lsp; commands CTLGRID and CTLCONNECT
Dec 23	Code and spacing (Light)	Change 1 approved as written: the gaps, 12V farthest left, and one device per output (a second row on the same output is skipped and listed)
Dec 23	Test (Light)	CTLGRID and CTLCONNECT run in AutoCAD and work (Change 1)
Open items
[x] Step 6: line routing rules, file and command names, and the code (Dec 23)
[x] Step 6: code, gaps and the one device per output rule OK by Light (Dec 23)
