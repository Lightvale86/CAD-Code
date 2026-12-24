Video diagram routine: plan, blocks and decisions
Dec 18, 2026 · @Light
Status: Complete, Dec 24, 2026. All six steps are done and tested in AutoCAD by Light. The Excel Guide and CAD Guide are in the Diagrams (Video) folder.
The video routine is the model for every diagram routine. The current code is VidCommon.lsp, VidGrid.lsp and VidConnect.lsp in Visio Diagrams\Visio Diagram (Video) LSP, written Dec 18-21 and tested in AutoCAD on the NEW 1217 sample. This file replaces the Dec 15 Video-Diagram-Plan.md. All earlier code (the originals and the Redux files) and the old plan are in Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (Video) LSP OLD, for reference only. The cross-routine rules are in Visio Diagram Block and Naming Standards. This file is edited from the video project only; the audio project keeps its own file.
Plan
The job is Steiner (1100 Uptown, video sheet). Light draws the blocks, tests in AutoCAD and commits.
Step	What	Output	State
1	Extract the video rows from the Steiner workbook	SteinerDHome_Video_Extract.xlsx	Done
2	Compare against the drawing and sort differences	Old vs sample review (Dec 17)	Done
3	Build the routine's sheet (one row per device)	Video-Diagram-Sample-Devices (NEW 1217).xlsx	Done
4	Blocks and attributes	Video-Blocks.xlsx	Done (drawn Dec 18)
5	Rules list	This file (rules); Video-Blocks.xlsx (block list)	Done
6	Code: VidCommon, VidGrid, VidConnect	Visio Diagram (Video) LSP (earlier Redux code in Visio Diagram OLD Code)	Done; tested on the NEW 1217 sample Dec 21
The Excel files in the Output column are not in the repo. They are in Light's local LISP Visio Diagrams folder, in Diagrams (Video)\Excel.
The original and Redux files in the OLD folder use the same command names (VIDGRID, VIDCONNECT), so never load them in the same session as the new files.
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
• Names are matched ignoring case, and every attribute value is written in upper case. A name or model can't contain | or ;. A hub's DEVICE MODEL can't contain / (it is part of the block name; change it to - by hand), but names may (A/V MATRIX 1).
Block list
One block per variation, with no visibility states and no STATE column. Every name starts with VID - . Blocks drawn Dec 18; full attribute list in Video-Blocks.xlsx.
Block	Kind	Inputs	Outputs
VID - SOURCE	Generic	None	P_HDMI_OUT_1
VID - BALUN	Generic	P_CAT6_IN_1	P_HDMI_OUT_1
VID - DISPLAY	Generic	P_HDMI_IN_1	None
VID - MATRIX (AV PRO AC-AXION-8)	Unique	P_HDMI_IN_1-8	P_HDBT_OUT_1-8, P_HDMI_OUT_9 (label HDMI #4)
VID - AVR (MARANTZ CINEMA 40)	Unique	P_HDMI_IN_1-7, P_ANALOG_IN_8	P_HDMI_OUT_1 (monitor), P_SPEAKER_OUT_2-12, P_ANALOG_OUT_13-14 (line out subs). 12V trigger is plain text
VID - TAG	Pill	LABEL attribute; insertion point on the line	
VID - ARROW	Arrow, no attributes	None	None
Every block has DEVICE_TAG (hidden), DEVICE_NAME (bottom line) and a hidden SRC_n per input. DEVICE_MODEL (top line) is on generic blocks only; unique blocks show the model as plain text (ruling, Dec 18).
Ports, signals, layers and pills
Decided Dec 18: the signal comes from the port tag (P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n), and every tag is numbered, single-port blocks too (P_HDMI_OUT_1). There is no link-type table; the signals each link gets on the current blocks are:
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
Pills: every run gets a VID - TAG at both ends, 12" along the line (*VC:PILL-DIST*), except the pill left of a balun, 13" from its input (*VC:BALUN-DIST*) to clear the room frame. Each pill names the far end: a far hub = its port label, a far source = its name, a far device in another room = that room, otherwise the far block's DEVICE_NAME. Long labels stack onto more lines inside the pill at full text height (VC:StackLabel). Arrows: a VID - ARROW at both ends of every line, on the line's layer; the line and the arrow tip stop 1/2" short of the port's justification point (*VC:PORT-GAP*). Reruns delete and redraw the old lines, pills and arrows.
Placement: the EQUIPMENT CLOSET frame is at 0,0 with sources in one column (sheet order), the main hub to the right, and fed hubs under their feeder. Room frames stack in one column on the right, in the order each ZONE DESCRIPTION first appears; inside, balun then display. Frames are drawn by the code as a closed polyline plus a title (the VID ROOM block is not used).
Files and fixed lists
File	Holds
VidCommon.lsp	Settings (prefix, type to block, signal to layer, pill word, balun default, OFE text, closet name, routing distances), the workbook reader, port reading, routing helpers
VidGrid.lsp	Reads the sheet, checks rows, places blocks in frames, fills attributes and SRC_n, then runs VidConnect on the placed blocks
VidConnect.lsp	Reads SRC_n, routes lines on the signal layer, adds pills and arrows. Also runs alone as VIDCONNECT
One Common for the routine, no shared Common with other routines. Connect works from the drawing alone: any block with a DEVICE_TAG is equipment, others are ignored.
The files in Visio Diagram (Video) LSP use the plain names VidCommon.lsp, VidGrid.lsp and VidConnect.lsp (no Redux); each started at Change 1.
Decision log
Date	Topic	Decision
Dec 15	Layers	From the template, shared by all routines, fallback to the current layer
Dec 15	Placement	1100 Uptown look: closet frame left, room frames right
Dec 15	Pills	VID TAG at both ends of every run, names the far end, no arrows (arrows added Dec 22)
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
Dec 18	Prefix	Every video block name starts with VID - (VID - SOURCE, VID - MATRIX (AV PRO AC-AXION-8)). Code matches the full "VID - " with a plain string compare. Added to the standard
Dec 18	Pill name	VID TAG becomes VID - PILL
Dec 18	Marantz ports	Outputs 2-12 are P_SPEAKER_OUT_n, line out subs 13-14 are P_ANALOG_OUT_n, 12V trigger is plain text
Dec 18	Speaker layer	Video draws no speaker runs, so SPEAKER has no layer in the video list
Dec 18	Marantz feeds	Nothing feeds from VID - AVR (MARANTZ CINEMA 40) on the video diagram; it only takes inputs. Its outputs are drawn on the block but never used. No code check for it
Dec 18	Rules list	Rules live in this file only; Video-Blocks.xlsx is the block list. Video-Blocks-and-Rules.xlsx is retired. Primer Step 5 changed to match
Dec 18	Pill name	Light renamed the pill block VID - TAG (replaces VID - PILL)
Dec 18	Routing	VidCommon Change 1 leaves out the block-aware routing (old section 4). Video routing will be kept to a minimum and its rules set with Light first. Note added to Primer Step 6
Dec 18	Block box	GetBoundingBox replaces VD:VisibleBox's explode, since there are few or no dynamic blocks. Added to the standard
Dec 18	Ports	VidCommon reads ports with VD:ParseTag (tag gives (side num signal)) and VD:BuildBlockCache returns (side num signal pt tag) per port
Dec 18	Routing rule	Copy the 1100 Uptown routing. Every line is out, vertical, in. Runs are grouped by the shared hub. The vertical X = the group's leftmost input X - stub - step x k. Down runs count k from the highest start, up runs from the lowest start, each from 0. A target left of its output (hub to hub) goes out, down, left, down, right on a lane halfway between the blocks (replaced Dec 21, see Back run). Level ports get a straight line. No block avoidance (VidCommon section 4)
Dec 21	Slash	AutoCAD block names cannot hold /, so only a hub's DEVICE MODEL (part of its block name) is refused with / (VidGrid skips the row). Names (DEVICE NAME, RECEIVER NAME, ZONE DESCRIPTION) may hold / in Excel and CAD, e.g. A/V MATRIX 1
Dec 21	Spacing	VidGrid gaps are block to block: sources 6", sources to hub 5', hubs 2', closet blocks to room blocks 11', rooms 3' (replaced Dec 21, see Frames), balun to display 1'-6" (3'-10" since VidGrid Change 3). Frame titles sit inside the frame along the bottom. Room frames have their own padding (*VG:ROOM-PAD*) apart from the closet (*VG:FRAME-PAD*) (VidGrid Change 2)
Dec 21	Connect signal	VidConnect takes the signal and layer from the output's tag. When SRC_n's SIGNAL differs, the line is still drawn and the run is listed at the end
Dec 21	Hand-inserted blocks	None: blocks only come from VIDGRID, and a change means a rerun. VidConnect reads hub/source type only from VIDGRID's xdata, with no fallback from the block name
Dec 21	Room gap	Balun to display gap is 46" (3'-10") so both pills fit on the run (*VG:ROOM-DEV-GAP*, VidGrid Change 3)
Dec 21	Pill size	VID - TAG is 12" x 3", LABEL 3/4" Center justified in the middle of the pill. Pill stacking at a hub follows the hub block's port pitch, not code
Dec 21	Pill text	VidConnect fits each LABEL to *VC:PILL-TEXT-W* (11"): width factor first, down to *VC:PILL-MIN-WF* (0.7), then a lower height lifted to stay centered (VC:FitLabel, VidConnect Change 2). Replaced by Pill stacking, Dec 21
Dec 21	Back run	A hub-to-hub run into a lower hub takes a lane 6" above that hub's top (*VD:BACK-LANE*) and turns down 18" left of its input (*VD:BACK-STUB*), fixed distances, no lane search (VidCommon Change 2)
Dec 21	Frames	Room frames: 6" pad, 3" title 3" under the blocks, frames 1'-0" apart (*VG:ROOM-GAP-Y* 27, block to block). Closet keeps a 12" pad and 4-1/2" title (VidGrid Change 4)
Dec 21	Pill stacking	Pill text stacks onto more lines instead of shrinking. LABEL in VID - TAG is Multiple lines, middle center, and VC:StackLabel starts a new line at a space when a line would pass *VC:PILL-TEXT-W* (11"). VC:FitLabel and *VC:PILL-MIN-WF* are removed (VidConnect Change 3). The general standard now stacks pill text too (Dec 22)
Dec 22	Arrows	Every line gets a VID - ARROW block at both ends, as the PDF and network, with a 1/2" gap at each port. Pills stay 12" from the port. Light draws the block (VidConnect Change 4, tested in CAD by Light Dec 22). Replaces no arrows (Dec 15). How-to: Visio Diagram Line Arrow Primer
Dec 23	Balun pill	The pill left of VID - BALUN sits 13" from the balun's input port (*VC:BALUN-DIST*), 1" more than the rest, so it does not overlap the room frame. All other pills stay at 12" (VidConnect Change 5, tested in CAD by Light Dec 23)
Dec 23	Pill draw order	Pills stay on the line and always display in front of it, as in the general standard (VC:PillsToFront). Committed as "Change, Pill above line" with no number; it counts as VidConnect Change 6, so the next is 7. Tested in CAD by Light (confirmed Dec 24)
Open items
[x] Code (VidGrid Change 1, via VD:HubBlock): Grid finds hub blocks (named VID - <WORD> (<DEVICE MODEL>), e.g. VID - MATRIX (AV PRO AC-AXION-8)) by the VID -  start and by the (MODEL) ending, with a plain string compare
[x] Code (VidCommon/VidGrid/VidConnect Change 1): ports read as P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n, signal from the output's tag, no *VD:LINK-SIGNALS*
[x] Code (VidCommon Change 1): *VD:SIGNAL-LAYERS* uses ANALOG, no AUDIO
[x] Code (VidCommon Change 1): *VD:PREFIX* "VID"; block names built by VD:BlockName (VID - SOURCE etc.)
[x] New VidCommon has no visibility-state comments
[x] Code (VidGrid Change 1): Grid must not let a second row for the same source use its next output; a video source has one output (decided Dec 18)
[x] Code: VD:SortItems not carried into the new VidCommon; unused VD:IsBlockNamed removed Dec 21
[x] Optional setting to wrap room frames into more columns (Dec 15): not needed for this version (Light, Dec 24)
[x] Lane ordering: left out on purpose (Light, Dec 24). The network routine has its own finished code
