Video diagram routine: plan, blocks and decisions
Dec 18, 2026 · @Light
The video routine is the model for every diagram routine. The Redux files (VidCommonRedux, VidGridRedux, VidConnectRedux) are the latest code and this file replaces the Dec 15 Video-Diagram-Plan.md. Since Dec 18 all earlier code and the old plan are in Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (Video) LSP OLD, and Visio Diagrams\Visio Diagram (Video) LSP holds only the example PDF; new code goes there. The cross-routine rules are in Diagram Block and Naming Standards. This file is edited from the video project only; the audio project keeps its own file.
Plan
The job is Steiner (1100 Uptown, video sheet). Light draws the blocks, tests in AutoCAD and commits.
Step	What	Output	State
1	Extract the video rows from the Steiner workbook	SteinerDHome_Video_Extract.xlsx	Done
2	Compare against the drawing and sort differences	Old vs sample review (Dec 17)	Done
3	Build the routine's sheet (one row per device)	Video-Diagram-Sample-Devices.xlsx	Done
4	Blocks and attributes	Video Block Creation thread	In progress (Light drawing blocks)
5	Rules list	Video-Blocks-and-Rules.xlsx	Done, needs the standard's changes
6	Code: VidCommonRedux, VidGridRedux, VidConnectRedux	Redux written (now in Visio Diagram OLD Code\Visio Diagram (Video) LSP OLD). New code goes in Visio Diagram (Video) LSP	Redux not tested in AutoCAD
The Excel files in the Output column are not in the repo. They are in Light's local LISP Visio Diagrams folder, Video subfolder.
The original VidCommon, VidGrid and VidConnect sit beside the Redux files in the OLD folder. The Redux files use the same command names (VIDGRID, VIDCONNECT), so only one set is loaded at a time.
Video sheet
Row 1 holds the titles (IP TABLE, VIDEO TABLE), row 2 the headers, and data starts on row 3. The first blank row ends the data. Columns are found by header text, so their order is free, and Category, VLAN and IP are ignored. Required columns: TYPE, DEVICE NAME, VIDEO UPLINK, VIDEO PORT.
Column	Meaning
TYPE	SOURCE, HUB or DISPLAY, typed by hand
DEVICE MODEL	Top line on generic blocks. For a hub, the value its block name ends in: <WORD> (<DEVICE MODEL>). OFE = owner furnished (reads OFE EQUIPMENT)
DEVICE NAME	Bottom line, and the unique key other rows uplink to (A/V MATRIX 1)
ZONE DESCRIPTION	Room of a display; its room frame title. Required for DISPLAY
VIDEO UPLINK	DEVICE NAME of the hub at the other end. Blank on a hub = main hub
VIDEO PORT	SOURCE: hub input number. DISPLAY: hub output number. HUB with an uplink: the feeding hub's output number
RECEIVER MODEL	Balun model for a display. Blank = AV PRO AC-EX70-444-RNE
RECEIVER NAME	Balun name. Blank = <ZONE> AV BALUN, numbered 1, 2 when a zone has more than one
• One row per device, not per run. Every display gets a balun, which is never on the sheet: hub output > BALUN > DISPLAY.
• A hub fed by another hub always lands on its own input 1.
• Display name on the drawing = ZONE DESCRIPTION + DEVICE NAME (SITTING ROOM HDTV), and must be unique.
• Names are matched ignoring case, and every attribute value is written in upper case. A name or model can't contain |, ; or /. Any / is changed to - by hand.
Block list
One block per variation, with no visibility states and no STATE column. Light is drawing the blocks.
Block	Kind	Inputs	Outputs
SOURCE	Generic	None	One HDMI OUT
BALUN	Generic	One CAT6 IN (P_CAT6_IN_1)	One HDMI OUT
DISPLAY	Generic	One HDMI IN #1	None
MATRIX (AV PRO AC-AXION-8)	Unique	As the unit has them	As the unit has them
AVR (MARANTZ CINEMA 40)	Unique	As the unit has them	As the unit has them (output signal words still open)
VID TAG	Pill	LABEL attribute; insertion point on the line	
Every block has DEVICE_TAG (hidden), DEVICE_NAME (bottom line) and a hidden SRC_n per input. DEVICE_MODEL (top line) is on generic blocks only; unique blocks show the model as plain text (ruling, Dec 18).
Ports, signals, layers and pills
Decided Dec 18: the signal comes from the port tag (P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n), and every tag is numbered, single-port blocks too (P_HDMI_OUT_1). The code today still uses P_IN_n / P_OUT_n and the link-type table below, which goes away with that change.
Link	Signal
SOURCE > HUB	HDMI
HUB > BALUN	HDBT
BALUN > DISPLAY	HDMI
HUB > HUB	HDMI
Signal	Layer
HDMI	HDMI
HDBT	Network
CAT6	Network
ANALOG	Analog Audio
IR	IR - Speaker
RS232	RS 232 Straight
RS232 NULL	RS 232 Null
A missing layer falls back to the current layer, and layers are never created.
Pills: every run gets a VID TAG at both ends, 12 units along the line. Each pill names the far end: a far hub = its port label, a far source = its name, a far device in another room = that room, otherwise the far block's DEVICE_NAME. No arrows. Reruns delete and redraw the old lines and pills.
Placement: the EQUIPMENT CLOSET frame is at 0,0 with sources in one column (sheet order), the main hub to the right, and fed hubs under their feeder. Room frames stack in one column on the right, in the order each ZONE DESCRIPTION first appears; inside, balun then display. Frames are drawn by the code as a closed polyline plus a title (the VID ROOM block is not used).
Files and fixed lists
File	Holds
VidCommon.lsp	Settings (type to block, signal to layer, link signals, balun default, OFE text, closet name, routing distances), the workbook reader, port reading, routing helpers
VidGrid.lsp	Reads the sheet, checks rows, places blocks in frames, fills attributes and SRC_n, then runs VidConnect on the placed blocks
VidConnect.lsp	Reads SRC_n, routes lines on the signal layer, adds pills. Also runs alone as VIDCONNECT
One Common for the routine, no shared Common with other routines. Connect works from the drawing alone: any block with a DEVICE_TAG is equipment, others are ignored.
The new files in Visio Diagram (Video) LSP use the plain names VidCommon.lsp, VidGrid.lsp and VidConnect.lsp (no Redux), each starting at Change 1. They are not written yet.
Decision log
Date	Topic	Decision
Dec 15	Layers	From the template, shared by all routines, fallback to the current layer
Dec 15	Placement	1100 Uptown look: closet frame left, room frames right
Dec 15	Pills	VID TAG at both ends of every run, names the far end, no arrows
Dec 15	Connection data	Hidden SRC_n = FROM|PORT|SIGNAL. VIDGRID calls Connect; VIDCONNECT also runs by hand. No VIDDIAG
Dec 15	Common	Each routine has its own Common file
Dec 17	Sheet	One row per device (TYPE, DEVICE MODEL, DEVICE NAME, ZONE DESCRIPTION, VIDEO UPLINK, VIDEO PORT, RECEIVER MODEL, RECEIVER NAME)
Dec 17	Attributes	DEVICE_TAG, DEVICE_MODEL, DEVICE_NAME replace the EQUIP_ tags. OFE in DEVICE MODEL reads OFE EQUIPMENT
Dec 17	States	No visibility states, no STATE column. VID RECEIVER renamed BALUN, VID SOURCE renamed SOURCE
Dec 17	Hubs	Hub names like A/V MATRIX 1; UPLINK matched ignoring case; all values upper case
Dec 17	Ports	Port numbers unique per side across signals (AXION: HDBT_OUT_1-8, HDMI_OUT_9)
Dec 17	Signal	Keep the fixed link-signal table. Single-port blocks use unnumbered tags (P_HDMI_OUT = port 1). Replaced Dec 18
Dec 18	Generic names	Generic blocks stay plain words (SOURCE, BALUN, DISPLAY), never with parentheses
Dec 18	Slash	Any / in a model becomes -, by hand in both the sheet and the block name
Dec 18	DEVICE_MODEL	Unique blocks drop it; the model is plain text on the block. DEVICE_TAG stays on every block
Dec 18	Signal word	ANALOG, not AUDIO, to match the Analog Audio layer
Dec 18	Signal	Signal from the port tag, as in the standard. Every tag numbered, single-port blocks too (P_HDMI_OUT_1)
Dec 18	Signal end	The output's tag sets the signal; the input's word only names the jack. BALUN input is P_CAT6_IN_1 (hub HDBT_OUT into it = HDBT run)
Dec 18	Pills	Where pills go is unique to each diagram, so video keeps a pill at both ends
Dec 18	File names	New code uses plain names VidCommon, VidGrid, VidConnect (no Redux), in Visio Diagram (Video) LSP
Dec 18	Hub name	AXION-8 block is MATRIX (AV PRO AC-AXION-8)
Dec 18	AVR name	Marantz block is AVR (MARANTZ CINEMA 40)
Dec 18	Source outputs	A video source has exactly one output. Input and output rules are set per diagram
Dec 18	Multiple feeds	No video block takes several feeds into one input, so video SRC_n stays one feed per input
Open items
[ ] Code: Grid finds hub blocks (named <WORD> (<DEVICE MODEL>), e.g. MATRIX (AV PRO AC-AXION-8)) by the (MODEL) ending, with a plain string compare
[ ] Code: read P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n, take the signal from the tag, and drop *VD:LINK-SIGNALS* (VD:BuildBlockCache, VG:LinkProblem, VC:PairPorts, VC:PillText)
[ ] Code: rename AUDIO to ANALOG in *VD:SIGNAL-LAYERS* (VidCommonRedux) and in Video-Blocks-and-Rules.xlsx rule 17
[ ] Marantz Cinema 40 block AVR (MARANTZ CINEMA 40) (name decided Dec 18): SRC under P_ANALOG_IN_8 must be SRC_8 (drawn as SRC_9); P_AUDIO_OUT_2-14 become P_ANALOG_OUT_n or P_SPEAKER_OUT_n; 12V TRIGGER OUT is plain text unless it becomes a port (P_12V_OUT_15)
[ ] VidCommonRedux section 3A comment still mentions visibility states
[ ] Video-Blocks-and-Rules.xlsx still lists hub DEVICE_MODEL and block name = DEVICE MODEL
[ ] Code: Grid must not let a second row for the same source use its next output; a video source has one output (decided Dec 18)
[ ] Code: delete VD:SortItems from VidCommonRedux (unused; Light OK'd removing it)
[ ] Later: optional setting to wrap room frames into more columns (Dec 15)
[ ] Later: lane ordering left out on purpose; Light plans to rebuild NetGrid/NetConnect using the video code as the base
