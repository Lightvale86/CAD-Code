Diagram block and naming standard
Dec 18, 2026 · @Light

Purpose
Every diagram routine (video, audio, power, control, network) uses the same block kinds, block names, attribute tags and port tags, so one set of habits covers all of them. This standard comes out of the audio routine build and follows the video Redux routine, which stays the model. Where audio added something, it is marked as new, and the last section lists what video would change to match.

Repository layout
All diagram folders sit under Visio Diagrams in the repo:
• Visio Diagram Standards: this file, Diagram Routine Build Primer (the step-by-step for building a routine) and one plan file per routine (Video, Audio, ...). Every project reads these.
• Visio Diagram (<Type>) LSP (AV, Control, Network, Power, Video): where each routine's new code goes. Empty since Dec 18 except the example PDF for that diagram.
• Visio Diagram OLD Code: every earlier version of the diagram routines (originals, Redux files and old plan files), one folder per routine named Visio Diagram (<Type>) LSP OLD. Read only, for reference when a project needs the earlier iterations.
• Excel files (extracts, sample sheets, Blocks-and-Rules workbooks) stay out of the repo. They live in Light's local LISP Visio Diagrams folder, one subfolder per diagram, which is a separate folder from the repo's Visio Diagrams. Open them only when Light names one.

Block kinds
There are three kinds of block: generic blocks reused for many devices, unique blocks made for one equipment model, and the pill at the end of a run. No block uses visibility states. A variation gets its own block instead.

Kind	Used for	One block per	Examples
Generic	Devices that all look alike on the diagram: sources, baluns, displays, speakers	Variation	SOURCE, BALUN, DISPLAY, SPEAKERS (LR)
Unique	Hubs and amplifiers whose ports differ by model	Equipment model	MATRIX (AV PRO AC-AXION-8), AMP (B&W CDA-2HD)
Pill	The label at the end of a run	Routine	VID TAG for video; audio has its own

• Sources stay generic even when the source has a model. Cable boxes and Apple TVs use SOURCE in both video and audio.
• A source with ports unlike every other source gets its own block. The audio Pro Host (headphone outlet, analog) is the first case.
• Where pills go is set by each routine, because it is unique to each diagram.
• A speaker variation is a layout: LR (pair), LR2 (two pairs), DT (single stereo), LCR (left, center, right), SUB (single sub).

Block naming
Block names follow the pattern <WORD> (<VALUE>), all in capitals. The word says what the block is, and the value in parentheses is what the code matches.

Block	Pattern	Word	Value in parentheses	Example
Unique (hub, amp)	<EQUIPMENT WORD> (<DEVICE MODEL>)	Chosen per equipment type	DEVICE MODEL from the sheet, exactly	MATRIX (AV PRO AC-AXION-8)
Speaker	SPEAKERS (<LAYOUT>)	SPEAKERS	LAYOUT from the sheet	SPEAKERS (LCR)
Generic, no variations	Plain word	SOURCE, BALUN, DISPLAY	None	SOURCE

How the code finds a block:
1.  Unique blocks: it searches the drawing for the block whose name ends in ( + DEVICE MODEL + ), using a plain string compare (not wcmatch, where # . * ? are wildcards). The word in front is free, so no lookup list is needed.
2.  Speakers: it builds the name from LAYOUT.
3.  Generic blocks: a fixed TYPE-to-block list in the routine’s Common file.

Rules for names:
• Sheet names are matched ignoring case, and every attribute value is written in upper case.
• Never use | or ; in a device name, model or block name. Both are separators inside SRC_n.
• Never use / in the sheet or in CAD. A model with / is written with - instead, changed by hand before any run, so the code never swaps it.
• Generic blocks (SOURCE, BALUN, DISPLAY) are plain words and never take a value in parentheses. Speakers are the only generic block with one, SPEAKERS (<LAYOUT>).
• Two blocks must never end in the same (DEVICE MODEL).
• The full block list per routine is kept in the routine’s Blocks-and-Rules workbook.

Attributes and port tags
Every block carries the same core attributes. The code fills only the attributes a block actually has.

Attribute	Visible	Filled from	Notes
DEVICE_TAG	No	The device’s unique name	Required on every block, unique blocks included. No default; Grid fills it. Connect pairs on it and skips any block without it
DEVICE_MODEL	Yes	DEVICE MODEL	Top line, generic blocks only. Unique blocks have no DEVICE_MODEL; the model is plain text on the block
DEVICE_NAME	Yes	DEVICE NAME, or a generated name	Bottom line
P_<SIGNAL>_IN_n	Yes	Block default = the port label	Left edge, left-justified
P_<SIGNAL>_OUT_n	Yes	Block default = the port label	Right edge, right-justified
SRC_n	No	Grid	One per input n. See the next section
ROOM_NUM	Yes	ROOM #	Speakers only (new in audio)
LABEL	Yes	Connect	Pill block only. Insertion point sits on the line

Port rules:
1.  Each port number is used once per side, across all signals. The SIPA has P_ANALOG_IN_1 and 2, then P_OPTICAL_IN_3 and 4.
2.  The signal word in the output’s tag (the feeding port) sets the run’s signal and layer, so the sheet needs no SIGNAL column. The input’s word only names the jack and need not match; the code only checks that the input exists (HDBT_OUT into a balun’s P_CAT6_IN_1 is an HDBT run). The words so far are HDMI, HDBT, CAT6, OPTICAL, ANALOG, SPEAKER, IR, RS232 and RS232 NULL.
3.  Every port tag is numbered, single-port blocks too (P_HDMI_OUT_1, never P_HDMI_OUT). The signal always comes from the output’s tag, never from a table of link types (decided Dec 18).
4.  Tags use letters, numbers and underscores only. Label values may hold # but not %%.
5.  Port labels come from the block’s attribute defaults. The sheet gives port numbers only.

SRC_n and multiple feeds
SRC_n records what feeds input n, so Connect can draw every line from the drawing alone, without Excel. Grid writes one hidden SRC_n per input as FROM|PORT|SIGNAL:
SRC_1 = CABLE BOX #1|1|HDMI
This reads as “input 1 is fed from CABLE BOX #1, output 1, HDMI”.

Audio adds several feeds into one input (new). The feeds are separated by ;, and Connect draws one line per feed, all ending at the same port:
SRC_1 = MEDIA RM SURROUND SOUND|13|ANALOG;MEDIA RM SURROUND SOUND|14|ANALOG
An input with one feed looks exactly as it does in video, so the change is backward compatible. Multiple feeds are allowed only where a fixed list in Common permits them, such as the Marantz output groups. Anything else is skipped and listed at the end.

Fixed lists in Common settings
Anything hard-coded lives as a short list in the settings section at the top of the routine’s own <Sys>CommonRedux.lsp, never as if-statements in Grid or Connect. Each routine has one Common file shared by all of its files, with no second Common.

List	Holds	Audio example
Type to block	Generic block per TYPE	SOURCE = SOURCE
Signal to layer	Template layer per signal word	OPTICAL = HDMI, SPEAKER = IR - Speaker
Feed groups	Outputs allowed to share one input	Marantz 2+3, 4+5, 6+7, 8+9, 10+11+12, 13+14
Speaker groups	Surround group name to outputs	HEIGHT 1 = 2+3, FRONTS SPEAKERS = 10+11+12
Model exceptions	Sheet model to block, where the name pattern can’t cover it	Only if still needed once blocks are named <WORD> (<MODEL>)

A missing layer falls back to the current layer, and layers are never created.

What changes for Video
The video blocks are named (MATRIX (AV PRO AC-AXION-8), AVR (MARANTZ CINEMA 40)), and the new video code (VidCommon, VidGrid, VidConnect) will be written to this standard. The earlier Redux code differs in these places:

Area	Video Redux code	To match
Hub block names	Block name = DEVICE MODEL exactly (AV PRO AC-AXION-8)	<WORD> (<DEVICE MODEL>), found by the (MODEL) ending with a plain string compare
Port tags	P_IN_n / P_OUT_n, signal from a fixed link-signal table	Numbered P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n on every block, signal from the output's tag, no link-signal table
DEVICE_MODEL	On every block, hubs included	Generic blocks only; unique blocks show the model as plain text
Signal word	AUDIO	ANALOG, to match the Analog Audio layer

Video keeps one feed per input in SRC_n: no video block takes several feeds into one input (decided Dec 18).
SOURCE, BALUN, DISPLAY, VID TAG, DEVICE_TAG, DEVICE_NAME, SRC_n and the one-Common-per-routine layout already match.
Generic blocks never take a value in parentheses (decided Dec 18).
