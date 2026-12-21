Audio diagram routine: plan, blocks and decisions
Dec 18, 2026 · @Light
The audio routine follows the six-step diagram primer, with the video Redux routine as the model. Steps 1 to 3 and 3A are approved, and step 4 (blocks) is next. The cross-routine rules are in Diagram block and naming standard. This file is edited from the audio project only; the video project keeps its own file.
Plan
Each step is confirmed with Light before it starts, and no code is written until step 6 is approved. The job is Steiner (1100 Uptown, audio sheet).
Step	What	Output	State
1	Extract the audio rows from the Steiner workbook	SteinerDHome_Audio_Extract.xlsx	Approved
2	Compare against the drawing and sort differences	Audio_Step2_Differences.xlsx	Approved
3	Build the routine’s sheet (Audio tab)	Audio-Diagram-Sample-Devices.xlsx	Approved
3A	Speaker wiring table (Speakers tab)	Same workbook	Approved
4	Blocks and attributes	Audio-Blocks-Step4-Request.xlsx (Light fills block names)	Waiting on Light
5	Rules list, tab-separated plus .xlsx	Audio-Blocks-and-Rules.xlsx	Not started
6	Code: AVCommonRedux, AVGridRedux, AVSpeakerRedux, AVConnectRedux	Repo, Visio Diagram (AV) LSP	Not started
The Excel workbooks live outside the repo folder, and Light gives access to them as needed. Light tests in AutoCAD and commits. A master “Audio Diagram.lsp” that runs every AV routine comes last.
Audio tab (equipment and sources)
Row 1 holds the titles (IP TABLE, AUDIO TABLE), row 2 the headers, and data starts on row 3. The first blank row ends the data. Columns are found by header text, so their order is free, and Category, VLAN and IP are ignored.
Column	Meaning
TYPE	SOURCE, HUB or SURROUND. SURROUND is a hub whose output lines get blank pills
DEVICE MODEL	Top line on generic blocks. On hubs it picks the block by its (MODEL) ending, and the block shows the model as plain text. OFE = owner furnished (reads OFE EQUIPMENT)
DEVICE NAME	Bottom line, and the unique key other rows uplink to (PRO AUDIO 1)
ZONE DESCRIPTION	Site info for closet gear
AUDIO UPLINK	DEVICE NAME at the other end. For a SOURCE, the hub it feeds. Otherwise, the device feeding it. Blank on a hub = top-level hub
AUDIO OUTPUT	Output port number on the sending end. Blank on a source = 1
AUDIO INPUT	Input port number on the receiving end
• There is one row per run. A device fed twice gets a second row with the same DEVICE NAME, and its TYPE, MODEL and ZONE come from the first row.
• Rows: Cable Box 1 and 2 (OFE), Apple TV #1 and #2, the Pro Host (SAVANT SVR-5400S / MAC MINI), the AXION-8 matrix, three SIPAs (PRO AUDIO 1 to 3), the Marantz Cinema 40 (MEDIA RM SURROUND SOUND) and the B&W CDA-2HD (MEDIA ROOM SUB AMP).
• Wiring: sources go into matrix HDMI 1 to 4. Matrix Toslink 1 and 2 feed PRO AUDIO 1 optical inputs 3 and 4, and Toslink 3 and 4 feed PRO AUDIO 2. The Pro Host feeds PRO AUDIO 1 analog input 1. PRO AUDIO 3 analog out 5 feeds the Marantz Analog A/V CD (input 8), and Marantz outputs 13 and 14 both feed CDA input 1.
Speakers tab (step 3A)
Speakers have their own tab and their own file, AVSpeakerRedux.lsp, which shares AVCommonRedux. Speakers never appear in the Steiner workbook, so this tab is filled from the drawing.
Column	Meaning
AMP	DEVICE NAME of the amp on the Audio tab. The cell is colored per amp, for reading only
GROUP	Surround group name (HEIGHT 1, FRONTS SPEAKERS, LEFT SUBWOOFER). Blank for normal rooms
ROOM NAME	Speaker label (FOYER)
ROOM #	Typed by hand. Rows sharing a ROOM # share one frame
LAYOUT	LR, LR2, DT, LCR or SUB. Picks the block SPEAKERS (LAYOUT)
SPEAKER MODEL	Model line on the speaker block
OUTPUTS	Amp output number
NOTES	For reading only. Ignored by the code, like Category
• Non-surround speakers: one row per amp output. A second output for the same speaker is the next row with only OUTPUTS filled, and it inherits everything from the row above. For example, the Living Room takes PRO AUDIO 1 outputs 2 and 3, and both lines land on the speaker’s single input, as on the drawing.
• Surround speakers: one row per GROUP with OUTPUTS blank. The code looks the group up in a fixed list (next sections). The subs are one row each, on CDA outputs 1 and 2.
• Steiner: 19 rows covering rooms 1 to 11 on the three SIPAs, and the Media Room (#12) with five Marantz groups and two subs.
Block list (draft, step 4)
All old AV blocks are retired, and every block is rebuilt in the video format with no visibility states. Port numbers are approved. Final block names come from Light in step 4. Names shown as WORD (MODEL) use a placeholder word.
Block	Kind	Inputs	Outputs
SOURCE	Generic	None	P_HDMI_OUT_1 HDMI OUT
Pro Host (sheet model SAVANT SVR-5400S)	Unique, model is plain text SAVANT PRO HOST	None	P_ANALOG_OUT_1 HEADPHONE OUTLET
MATRIX (AV PRO AC-AXION-8)	Unique	P_HDMI_IN_1-8 HDMI #1-#8	P_OPTICAL_OUT_1-8 TOSLINK #1-#8
SIPA (SAVANT PAV-SIPA-125SM-10)	Unique	P_ANALOG_IN_1-2 Analog Stereo In 1-2; P_OPTICAL_IN_3-4 Digital (Optical) In 1-2	P_SPEAKER_OUT_1-4 Speaker Level Out 1-4; P_ANALOG_OUT_5 Analog Stereo Out 1; P_OPTICAL_OUT_6 Digital (Optical) Out 1
MARANTZ CINEMA 40	Unique, SURROUND	P_HDMI_IN_1-7 HDMI Input #1-#7; P_ANALOG_IN_8 Analog A/V CD	P_HDMI_OUT_1 HDMI Monitor Out; P_SPEAKER_OUT_2-12 H1 R, H1 L, H2 R, H2 L, SBR, SBL, SR, SL, R, L, C; P_ANALOG_OUT_13-14 Line Out Sub, Sub 2
B&W CDA-2HD	Unique, SURROUND	P_ANALOG_IN_1 Analog Audio In (takes both sub outs)	P_SPEAKER_OUT_1-2 SPKR Out L, R; P_ANALOG_OUT_3 Analog Audio Out
SPEAKERS (LR / LR2 / DT / LCR / SUB)	Generic, one block per layout	P_SPEAKER_IN_1 (one input for the whole block)	None
Pill	Generic	LABEL attribute; insertion point on the line	
Every block has DEVICE_TAG (hidden, required, filled by Grid), DEVICE_NAME (bottom line) and a hidden SRC_n per input. DEVICE_MODEL (top line) is on the generic blocks only (SOURCE, SPEAKERS). Unique blocks have no DEVICE_MODEL, and the model is plain text on the block. Speakers add ROOM_NUM.
Signals, layers and pills
The audio routine uses only three layers. The signal word in each port tag picks the layer, so the sheet has no SIGNAL column.
Signal word	Layer
HDMI	HDMI
OPTICAL	HDMI
ANALOG	Analog Audio
SPEAKER	IR - Speaker
Pills:
• A run from a SOURCE block gets a pill at each end.
• Each output line on a SURROUND block (Marantz, CDA-2HD) gets a blank pill on the block’s right side only. Light names these in CAD.
• SIPA speaker runs and hub-to-hub runs get no pills.
Placement: the equipment closet frame is on the left, and the speaker room frames are on the right, one frame per ROOM #.
Fixed lists and files
All fixed lists sit in the settings section of AVCommonRedux.lsp:
List	Entries
Surround speaker groups	HEIGHT 1 = Marantz 2+3, HEIGHT 2 = 4+5, SURROUND BACK SPEAKERS = 6+7, SURROUND SPEAKERS = 8+9, FRONTS SPEAKERS = 10+11+12
Feed groups (several feeds into one input)	Marantz 13+14 into CDA input 1
Model exceptions	SAVANT SVR-5400S = Pro Host block; SAVANT PAV-SIPA-125SM-10 = SIPA block. These may go away once blocks are named WORD (MODEL)
Signal to layer	See the table above
Several feeds into one input are stored in SRC_n, separated by ;.
File	Holds
AVCommonRedux.lsp	Settings, the workbook reader, block lookup by (MODEL) ending, pills, shared helpers
AVGridRedux.lsp	Reads the Audio tab, checks rows, places closet blocks, fills attributes
AVSpeakerRedux.lsp	Reads the Speakers tab, places speaker blocks in room frames, writes their SRC_1
AVConnectRedux.lsp	Reads SRC_n, routes lines on the signal layer, adds pills; reruns replace old lines
Audio Diagram.lsp	Later: one command that runs them all in order
There is one Common for the whole routine, with no AVSpeakerCommon. The Redux files load each other by their Redux names. Since Dec 18 the original AVCommon, AVGrid, AVConnect and AVSpeaker files are in Visio Diagram OLD Code\Visio Diagram (AV) LSP OLD, kept read only for reference. Visio Diagram (AV) LSP holds only the example PDF (1100 Uptown Audio.pdf), and the new Redux code goes there.
Decision log
All decisions are from 18 Dec 2026, by Light.
Topic	Decision
Scope	Marantz, CDA-2HD, three SIPAs, AXION-8, Pro Host, Apple TVs, cable boxes (OFE, from the drawing), speakers (from the drawing)
Old blocks	All AV blocks are out of date and rebuilt in the video format
Variations	One independent block per variation, with no visibility states
Sources	Cable boxes and Apple TVs use the generic SOURCE block. The Pro Host gets its own block
Pro Host	Sheet model SAVANT SVR-5400S, model is plain text SAVANT PRO HOST on the block, name MAC MINI
SIPA	Sheet model matches Steiner (SAVANT PAV-SIPA-125SM-10), and the model is plain text on the block
Sheet layout	One row per run, with AUDIO OUTPUT and AUDIO INPUT port numbers. No BLOCK or SIGNAL column
Port numbers	Draft numbering approved
Multiple feeds	Allowed into one input, matching the drawing (both lines meet one port)
Hard-coding	Fixed lists in Common settings, not if-statements
Layers	HDMI, Analog Audio and IR - Speaker only. Optical runs on HDMI. No Network or IR runs
Media Room	The Marantz and B&W speakers form one surround room
Room numbers	ROOM # is typed by hand on the Speakers tab
Block names	<EQUIPMENT WORD> (<DEVICE MODEL>) for hubs and SPEAKERS (LAYOUT) for speakers. Light supplies the list
Speaker file	Separate AVSpeakerRedux.lsp sharing one AVCommonRedux
Open items
[ ] Light fills in the block names in Audio-Blocks-Step4-Request.xlsx (13 blocks)
[ ] Rename the Pro Host and SIPA blocks to the WORD (MODEL) pattern, or keep the model exceptions
[ ] Speaker room box: part of each speaker block, or drawn by the code like the video frames
[ ] Audio pill block name
[ ] Speaker DEVICE_TAG and DEVICE_NAME: DEVICE_TAG must be unique. Proposed: ROOM # + ROOM NAME + GROUP (12 MEDIA ROOM HEIGHT 1), with DEVICE_NAME = ROOM NAME or GROUP
[ ] Living Room double feed: the standard allows several feeds into one input only where a fixed list in Common permits it. Proposed: an extra output row on the Speakers tab counts as permission, and the feed-group list stays Marantz 13+14 only
[ ] Diagram Block and Naming Standards.md still lists Marantz 2+3 to 10+11+12 as feed groups. Since step 3A those are speaker groups and only 13+14 is a feed group. Fix the example there?
[ ] Pill text: what a pill on a SOURCE run reads. Video names the far end. Same for audio?
[ ] Speaker room frames: stack in ROOM # order, top to bottom?
[ ] Marantz block shared with video: the video plan has AVR (MARANTZ CINEMA 40) with P_AUDIO_OUT tags. Use one Marantz block for both, built with the audio port tags?
