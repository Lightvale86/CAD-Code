Diagram block and naming standard
Dec 18, 2026 · @Light

Purpose
Every diagram routine (video, audio, power, control, network) uses the same block kinds, block names, attribute tags and port tags, so one set of habits covers all of them. This standard comes out of the audio routine build and the video routine (VidCommon, VidGrid, VidConnect), which is the model. Where audio added something, it is marked as new.

Match the example PDF
Every routine's finished diagram matches its example PDF as closely as possible, with the same formatting and block placement. The example PDF is in the routine's Visio Diagram (<Type>) LSP folder. Differences Light decides on are recorded in the routine's plan file (decided Dec 21, from network).

Repository layout
All diagram folders sit under Visio Diagrams in the repo:
• Visio Diagram Standards: this file, Visio Diagram Routine Build Primer (the step-by-step for building a routine), Visio Diagram Stacked Attribute Text Primer, Visio Diagram Line Arrow Primer and one plan file per routine (Video, Audio, ...). Every project reads these.
• Visio Diagram (<Type>) LSP (AV, Control, Network, Power, Video): where each routine's new code goes, beside the example PDF for that diagram. Video holds VidCommon, VidGrid and VidConnect (Dec 21). AV holds AVCommon, AVGrid and AVConnect (Dec 22). Network holds NetCommon, NetGrid and NetConnect (Dec 22). Control holds CtlCommon, CtlGrid and CtlConnect (Dec 23). Power holds PwrCommon, PwrGrid and PwrConnect (Dec 23).
• Visio Diagram OLD Code: every earlier version of the diagram routines (originals, Redux files and old plan files), one folder per routine named Visio Diagram (<Type>) LSP OLD. Read only, for reference when a project needs the earlier iterations.
• Excel files (extracts, sample sheets, <Sys>-Blocks.xlsx block lists) stay out of the repo. They live in Light's local LISP Visio Diagrams folder, one subfolder per diagram, which is a separate folder from the repo's Visio Diagrams. Open them only when Light names one.

Block kinds
There are two main kinds of block: generic blocks reused for many devices and unique blocks made for one equipment model. A routine may also have a pill at the end of a run and an arrow block (both optional). No block uses visibility states. A variation gets its own block instead. There are few or no dynamic blocks, so the code measures a block with GetBoundingBox and never explodes it (decided Dec 18).

Kind	Used for	One block per	Examples
Generic	Devices that all look alike on the diagram: sources, baluns, displays, speakers	Variation	VID - SOURCE, VID - BALUN, VID - DISPLAY, AV - SPEAKERS (LR)
Unique	Hubs and amplifiers whose ports differ by model (a hub with the same ports on every model is generic, see below)	Equipment model	VID - MATRIX (AV PRO AC-AXION-8), AV - AMP (B&W CDA-2HD)
Pill (optional)	The label at the end of a run	Routine	VID - TAG, AV - TAG
Arrow (optional)	The arrowhead at the end of a line	Routine	NET - ARROW, VID - ARROW, AV - ARROW

• Sources stay generic even when the source has a model. Cable boxes and Apple TVs use the routine's SOURCE block (VID - SOURCE, AV - SOURCE). Each routine has its own blocks; no block is shared between routines (decided Dec 18).
• A hub whose ports are the same for every model is one generic block with its own word in the sheet's TYPE column (not HUB), e.g. TYPE MODEM = NET - MODEM for every provider. It keeps DEVICE_MODEL, which prints the sheet's model. A hub whose ports change by model stays a unique block with TYPE HUB (decided Dec 21, from network).
• A source with ports unlike every other source gets its own block. The audio Pro Host (headphone outlet, analog) is the first case.
• Pills are optional (decided Dec 23, from control). Whether a routine uses them, and where they go, is set by each routine, because it is unique to each diagram. Control has none.
• Every routine's TAG block (the pill) is the same size: 1'-0" wide x 3" high (decided Dec 22, from audio).
• Pills stay on the line and always display in front of it. The TAG block has a mask behind its text, and Connect brings every pill to the front of the draw order after it draws the lines (decided Dec 23, from power).
• Arrows are optional. A routine that uses them has its own <PREFIX> - ARROW block with no attributes: a filled arrow pointing right, insertion point at the tip, everything on layer 0 with color ByLayer, linetype Continuous. Connect inserts it at the line's end, on the line's layer. The routine sets which lines get arrows (decided Dec 22, from network). How to add them: Visio Diagram Line Arrow Primer.md, in this folder.
• A speaker variation is a layout: LR (pair), LR2 (two pairs), DT (single stereo), LCR (left, center, right), SUB L (left sub), SUB R (right sub).

Block naming
Every block name starts with its routine's prefix, then space, hyphen, space: <PREFIX> - <WORD> or <PREFIX> - <WORD> (<VALUE>), all in capitals (decided Dec 18). The word says what the block is, and the value in parentheses is what the code matches.

Routine	Prefix	Example
Video	VID	VID - SOURCE
Audio	AV	AV - SPEAKERS (LCR)
Network	NET	NET - SWITCH (<MODEL>)
Power	P	P - <WORD>
Control	CTRL	CTRL - <WORD>

The prefix is one setting in each routine's Common file, and the code builds every block name from it.

Block	Pattern	Word	Value in parentheses	Example
Unique (hub, amp)	<PREFIX> - <EQUIPMENT WORD> (<DEVICE MODEL>)	Chosen per equipment type	DEVICE MODEL from the sheet, exactly	VID - MATRIX (AV PRO AC-AXION-8)
Speaker	<PREFIX> - SPEAKERS (<LAYOUT>)	SPEAKERS	LAYOUT from the sheet	AV - SPEAKERS (LCR)
Generic, no variations	<PREFIX> - <WORD>	SOURCE, BALUN, DISPLAY	None	VID - SOURCE

How the code finds a block:
1.  Unique blocks: it searches the drawing for the block whose name starts with <PREFIX> -  (prefix, space, hyphen, space) and ends in ( + DEVICE MODEL + ), using plain string compares (not wcmatch, where # . * ? are wildcards). The word between is free, so no lookup list is needed. Matching the full "<PREFIX> - " keeps AV - from matching VID - AVR (...) and P - from matching PILL.
2.  Speakers: it builds the name from the prefix and LAYOUT.
3.  Generic blocks: a fixed TYPE-to-word list in the routine’s Common file, with the prefix added in front.

Rules for names:
• Sheet names are matched ignoring case, and every attribute value is written in upper case.
• Never use | or ; in a device name, model or block name. Both are separators inside SRC_n.
• AutoCAD block names cannot hold /, so / is refused only where a value becomes part of a block name: the DEVICE MODEL of a unique block (hub, amp). Such a model is written with - instead, changed by hand before any run, so the code never swaps it; Grid skips a row whose unique-block model holds /. Names (DEVICE NAME, ZONE DESCRIPTION and the like) may hold / in the sheet and in CAD, e.g. A/V MATRIX 1 (decided Dec 21).
• Generic blocks (VID - SOURCE, VID - BALUN, VID - DISPLAY) are prefix plus a plain word and never take a value in parentheses. Speakers are the only generic block with one, <PREFIX> - SPEAKERS (<LAYOUT>).
• Within one routine, two blocks must never end in the same (DEVICE MODEL). Different routines may (VID - AVR (MARANTZ CINEMA 40) and AV - AVR (MARANTZ CINEMA 40)), because the prefix tells them apart.
• The full block list per routine is kept in the routine’s <Sys>-Blocks.xlsx; its rules are in the routine’s plan file.

Room bank (optional)
A routine's sheet may hold a ROOM BANK table to the right of the device table, laid out like the room frames on the drawing: one column per column of rooms (LEFT, RIGHT), read left to right, row by row, with each room named once. A blank cell leaves that spot empty. Every device follows its room by ZONE DESCRIPTION, so no order number is typed per device. It is an option, not a requirement: use it where the default order doesn't match the example PDF. Without one, the routine uses its own default order. Video doesn't need it (decided Dec 21, from network).

More than one diagram per sheet (optional)
A sheet can hold more than one diagram; a set TYPE of row starts each new one. Every row below it belongs to that diagram until the next row of that TYPE. The routine's plan file names the TYPE. A DEVICE NAME must be unique within its diagram but can repeat in another, so uplinks are matched within one diagram only. There is no blank row between diagrams, because the first blank row ends the data (decided Dec 23, from power).
When a sheet holds more than one diagram, DEVICE_TAG and the name in SRC_n start with the diagram number, counted from the top of the sheet (1-UPS, and SRC_1 = 1-UPS|1|POWER). The number is never shown in names or pills (decided Dec 23, from power).

Line order and room rows
• A hub's lines reach the rooms in port order, top to bottom, so they don't cross. This decides whether a line passes above or below a room or a group of closet devices (decided Dec 22, from network).
• The rooms fed by the next hub start level with the top of that hub, so its lines have room to run in port order (decided Dec 22, from network).

Undecided uplinks
A non-hub sheet row whose UPLINK is blank or ? is skipped (a hub with a blank uplink is still the main hub) by Grid and not listed as an error, because some wiring (such as Lutron processors on a network) is decided late in the job (decided Dec 21, from network). Not final: there may be devices that must be drawn even with a blank uplink, so revisit this rule when one turns up.

Attributes and port tags
Every block carries the same core attributes. The code fills only the attributes a block actually has.

Attribute	Visible	Filled from	Notes
DEVICE_TAG	No	The device’s unique name	Required on every block, unique blocks included. No default; Grid fills it. Connect pairs on it and skips any block without it
DEVICE_MODEL	Yes	DEVICE MODEL	Top line, generic blocks only. Unique blocks have no DEVICE_MODEL; the model is plain text on the block
DEVICE_NAME	Yes	DEVICE NAME, or a generated name	Bottom line
P_<SIGNAL>_IN_n	Yes	Block default = the port label	Left edge, left-justified
P_<SIGNAL>_OUT_n	Yes	Block default = the port label	Right edge, right-justified
SRC_n	No	Grid	One per input n. See the next section
ROOM	Yes	ROOM #	Speakers only (new in audio)
LABEL	Yes	Connect	Pill block only. Insertion point sits on the line

Port rules:
1.  Each port number is used once per side, across all signals. The SIPA has P_ANALOG_IN_1 and 2, then P_OPTICAL_IN_3 and 4.
2.  The signal word in the output’s tag (the feeding port) sets the run’s signal and layer, so the sheet needs no SIGNAL column. The input’s word only names the jack and need not match; the code only checks that the input exists (HDBT_OUT into a balun’s P_CAT6_IN_1 is an HDBT run). The words so far are HDMI, HDBT, CAT6, OPTICAL, ANALOG, SPEAKER, IR, RS232, RS232 NULL, POWER (added Dec 23, from power) and 12V (added Dec 23, from control).
3.  Every port tag is numbered, single-port blocks too (P_HDMI_OUT_1, never P_HDMI_OUT). The signal always comes from the output’s tag, never from a table of link types (decided Dec 18).
4.  Tags use letters, numbers and underscores only. Label values may hold # but not %%.
5.  Port labels come from the block’s attribute defaults. The sheet gives port numbers only.
6.  Each routine's Common reads a block's ports into one list, an entry per port of (side num signal pt tag), parsed from the tag (side IN or OUT, the port number, the signal word, the alignment point and the full tag). Grid and Connect use only this list, never the tags directly (decided Dec 21, from video VD:ParseTag and VD:BuildBlockCache).
7.  An output feeds one input. A second line from the same output is not drawn and is listed in the report (decided Dec 23, from audio).

Stacked text
No block stacks text unless Light asks for it. Only the pill block stacks by default (decided Dec 22, from audio). Where text stacks, the attribute is set to Multiple lines, middle center, and the code adds the line breaks at spaces (Grid for equipment blocks, Connect for pills). DEVICE_TAG and SRC_n are never multiple line. Port labels are single line unless Light chooses to stack them (decided Dec 22, from audio). DEVICE_NAME stays single line too, unless the routine's Connect turns the line break (\P) back into a space, because the break would show in the pills (decided Dec 22, from network). Block setup and code are in Visio Diagram Stacked Attribute Text Primer (decided Dec 21, from network).

SRC_n and multiple feeds
SRC_n records what feeds input n, so Connect can draw every line from the drawing alone, without Excel. Grid writes one hidden SRC_n per input as FROM|PORT|SIGNAL:
SRC_1 = CABLE BOX #1|1|HDMI
This reads as “input 1 is fed from CABLE BOX #1, output 1, HDMI”.

Audio adds several feeds into one input (new). The feeds are separated by ;, and Connect draws one line per output. They merge into one line before the port, with one arrow there:
SRC_1 = MEDIA RM SURROUND SOUND|13|ANALOG;MEDIA RM SURROUND SOUND|14|ANALOG
An input with one feed looks exactly as it does in video, so the change is backward compatible. Multiple feeds are allowed only from one block, into a speaker or into an input listed in Common (B&W CDA-2HD input 1). Anything else is skipped and listed at the end (decided Dec 22, from audio).

Fixed lists in Common settings
Anything hard-coded lives as a short list in the settings section at the top of the routine’s own <Sys>Common.lsp, never as if-statements in Grid or Connect. Each routine has one Common file shared by all of its files, with no second Common.

List	Holds	Audio example
Block prefix	The routine's prefix	AV
Type to block	Generic block word per TYPE	SOURCE = SOURCE (block AV - SOURCE)
Signal to layer	Template layer per signal word	OPTICAL = HDMI, SPEAKER = IR - Speaker
Merge inputs	Inputs that take several feeds, by model. Speaker inputs always do	B&W CDA-2HD input 1 (Marantz 13+14)
Speaker groups	Surround group name to outputs, by amp model	MARANTZ CINEMA 40: HEIGHT 1 = 2+3, HEIGHT 2 = 4+5, SURROUND BACK SPEAKERS = 6+7, SURROUND SPEAKERS = 8+9, FRONTS SPEAKERS = 10+11+12
Output pills	Pill text at an output, by model. Outputs not listed get none	MARANTZ CINEMA 40: 2 = HEIGHT 1 RIGHT
Model exceptions	Sheet model to block, where the name pattern can’t cover it	Only if still needed once blocks are named <WORD> (<MODEL>)

A missing layer falls back to the current layer, and layers are never created.

Video
The video blocks (VID - SOURCE, VID - BALUN, VID - DISPLAY, VID - MATRIX (AV PRO AC-AXION-8), VID - AVR (MARANTZ CINEMA 40), VID - TAG, VID - ARROW) and the video code (VidCommon, VidGrid, VidConnect, Dec 21) follow this standard. The earlier Redux differences (no prefix, P_IN_n tags, link-signal table, AUDIO, DEVICE_MODEL on hubs) are all resolved.
Video keeps one feed per input in SRC_n: no video block takes several feeds into one input (decided Dec 18).

Audio
The audio blocks (listed in the audio plan file) and the audio code (AVCommon, AVGrid, AVConnect, tested Dec 22) follow this standard. Audio's own exceptions are in its plan file.
