Audio diagram routine: plan, blocks and decisions
Dec 22, 2026 · @Light
Status: Complete, Dec 23, 2026. All six steps are done and tested in AutoCAD by Light. The Excel Guide and CAD Guide are in the Diagrams (AV) folder.
The audio routine starts over from scratch (decided Dec 22), following Visio Diagram Routine Build Primer with the video routine (VidCommon, VidGrid, VidConnect) as the worked model. New code goes in Visio Diagrams\Visio Diagram (AV) LSP, beside 1100 Uptown Audio.pdf, which is the reference drawing. This file replaces the Dec 18 audio plan; nothing from that plan carries over. The earlier .lsp files are in Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (AV) LSP OLD, for reference only. The cross-routine rules are in Visio Diagram Block and Naming Standards. This file is edited from the audio project only.
Plan
Light draws the blocks, tests in AutoCAD and commits. No code is written until Light asks.
Step	What	Output	State
1	Extract the audio rows from the Steiner workbook	SteinerDHome_AV_Extract.xlsx	Done
2	Compare against the drawing and sort differences	Step 2 review (below)	Done Dec 22
3	Build the routine's sheet	AV-Diagram-Sample-Devices.xlsx	Done Dec 22 (Light OK)
4	Blocks and attributes	AV-Blocks.xlsx	Done Dec 22 (drawn by Light; tags checked against the list from screenshots)
5	Rules list	This file (rules); AV-Blocks.xlsx (block list)	Done Dec 22 (rules OK by Light)
6	Code: AVCommon, AVGrid, AVConnect	Visio Diagram (AV) LSP	Done Dec 22 (tested in AutoCAD by Light, no glaring issues). Current changes: AVCommon Change 1, AVGrid Change 2, AVConnect Change 2
The Excel files in the Output column are not in the repo. They are in Light's local LISP Visio Diagrams folder, in this diagram's subfolder.
The old files in the OLD folder include AVCommon, AVGrid and AVConnect, so never load them in the same session as the new files.
Step 2 review (Dec 22)
SteinerDHome_AV_Extract.xlsx (Light's copy, 11 rows) compared against 1100 Uptown Audio.pdf, sorted as in primer Step 2. The Difference column shows the extract as it was before Light's answers; the extract now holds the values decided below.
Kind	Difference	What to do
Typed differently	Mixed case vs ALL CAPS; B&W vs B & W; PDF misspellings (APLLE TV, SONACE, SUUROND) and clipped text	Ignore; correct spelling is used
Typed differently, matters	Matrix: AV Pro AC AXION-8 (sheet) vs AV PRO AC-AXION-X MATRIX (PDF). Video uses AV PRO AC-AXION-8	A unique block's name must match the sheet model exactly. Use AV PRO AC-AXION-X MATRIX (Light): the sheet was wrong, and the AXION-8 is a different piece of equipment
Typed differently, matters	Amps: Savant PAV-SIPA-125SM-10 (sheet) vs SAVANT SIPA125SM-10 (PDF)	Same rule. Use the PDF's SAVANT SIPA125SM-10 (Light)
Model vs name split	Apple TV 4K 1, 2 + Media Player (sheet) vs APPLE TV / APPLE TV #1, #2 (PDF)	Model APPLE TV 4K, names APPLE TV 1, 2, as network (Light)
Name differs	Music Stream 1-3 vs PRO AUDIO 1-3; SS Receiver vs MEDIA RM SURROUND SOUND; Sub AMP vs MEDIA ROOM SUB AMP; Video Matrix vs A/V MATRIX; Cable Box 1, 2 vs CABLE BOX #1, #2	PDF names, without the # signs (Light)
Owner furnished	Cable boxes: DEVICE MODEL is already OFE in the extract; the PDF reads OFE EQUIPMENT	Matches
Matches	Savant Pro Host / Mac Mini	None
Not on sheet	All speakers: 11 single-room blocks (rooms 1-11) and 7 Media Room blocks (room 12), listed below	Add from the drawing in Step 3
Wiring from the drawing	Every audio run. The extract's Uplink and Port are the network ones	Replace with the wiring below in Step 3
Missing on the PDF	Pro Audio 3 has no input drawn, but feeds rooms 8-11 and the Marantz	Leave it with no input (Light). Likely an error by whoever made the PDF, but not added because the right connection isn't known
Site info only	VLAN, IP, User, Password, MAC, rack in Zone (the PDF frame reads 2ND FLOOR EQUIPMENT CLOSET)	Ignore
Wiring read from the PDF (port names as printed)
From	Output	To	Input
Cable Box 1, 2	HDMI OUT	A/V Matrix	HDMI #1, #2
Apple TV 1, 2	HDMI OUT	A/V Matrix	HDMI #3, #4
Mac Mini (Pro Host)	HEADPHONE OUTLET	Pro Audio 1	ANALOG STEREO IN 1
A/V Matrix	TOSLINK #1, #2	Pro Audio 1	DIGITAL (OPTICAL) IN 1, 2
A/V Matrix	TOSLINK #3, #4	Pro Audio 2	DIGITAL (OPTICAL) IN 1, 2
Pro Audio 3	ANALOG STEREO OUT 1	Marantz	ANALOG A/V CD
Marantz	LINE OUT SUB, LINE OUT SUB 2	B&W CDA-2HD	ANALOG AUDIO IN (both into one input)
Speakers read from the PDF
Room #	Room or group	Model	Drawn as	Fed from
1	Foyer	SONANCE IS10	L R	Pro Audio 1, speaker out 1
2	Living Room	SONANCE IS10	L R, two pairs	Pro Audio 1, speaker out 2 and 3
3	Dining Room	SONANCE VP52R UTL	L R	Pro Audio 1, speaker out 4
4	Sitting Room	SONANCE VP52R UTL	L R	Pro Audio 2, speaker out 1
5	Dan's Office	SONANCE VP52R UTL	L R	Pro Audio 2, speaker out 2
6	Gallery	SONANCE VP52R UTL	L R	Pro Audio 2, speaker out 3
7	Powder Room	SONANCE VX62R SST TL	DT	Pro Audio 2, speaker out 4
8	Primary Bedroom	SONANCE VP52R UTL	L R	Pro Audio 3, speaker out 1
9	Patti's Office	SONANCE VP52R UTL	L R	Pro Audio 3, speaker out 2
10	Patti's Bath	SONANCE VP52R UTL	L R	Pro Audio 3, speaker out 3
11	Dan's Bath	SONANCE VX62R SST TL	DT	Pro Audio 3, speaker out 4
12	Height 1	B & W CCM 7.5 S2	L R	Marantz HEIGHT 1 R, L
12	Height 2	B & W CCM 7.5 S2	L R	Marantz HEIGHT 2 R, L
12	Surround Back Speakers	B & W CCM 7.5 S2	L R	Marantz SBR, SBL
12	Surround Speakers	B & W CCM 7.5 S2	L R	Marantz SR, SL
12	Fronts Speakers	B & W CWM 7.5 S2	L C R	Marantz R, L, C
12	Left Subwoofer	B & W ISW-4	SUB (L)	B&W CDA-2HD, SPKR OUT L
12	Right Subwoofer	B & W ISW-4	SUB (R)	B&W CDA-2HD, SPKR OUT R
For Steps 3-5 (seen on the PDF)
1. Step 3: one Uplink and one Port per row can't hold every run. Pro Audio 1 takes 3 feeds, Pro Audio 2 takes 2, and the Living Room, five Media Room groups and the sub amp take 2 or 3 outputs each. Light pointed to AV-Diagram-Sample-Devices.xlsx for how to handle this: one row per run with the same DEVICE NAME, the device's details on its first row only, and separate AUDIO OUTPUT (sending end) and AUDIO INPUT (receiving end) columns in place of one Port. Its Speakers tab gives each amp output a row, and a second output for the same speaker is the next row with only OUTPUTS filled; the surround groups are one row each, with their outputs in a fixed list.
2. Step 4: the Savant amps print number 1 on several ports (speaker, analog and optical out 1). The standard needs each number once per side, so tag numbers will differ from the printed labels.
3. Step 5: Toslink runs are drawn in the HDMI color, speaker runs in the IR/Spkrs color, analog runs in the Analog Audio color.
4. Step 5: pills at both ends of source runs (HDMI and Pro Host), at the output end only from the Marantz and the sub amp, and none on Toslink, Pro Audio speaker runs or Pro Audio 3 to Marantz. Arrows at both ends of the runs, except where runs merge into one line.
Audio sheet
AV-Diagram-Sample-Devices.xlsx (Dec 22), written over the Dec 18 sample. Row 1 holds titles, row 2 the headers, and data starts on row 3; the first blank row ends it. Columns are found by header text, so their order is free. Category, VLAN, IP and NOTES are ignored. A Read me tab repeats these rules.
Audio tab: one row per run. A device fed by several runs repeats its DEVICE NAME, with TYPE and DEVICE MODEL on its first row only.
Column	Meaning
TYPE	SOURCE (cable boxes, Apple TVs), PRO HOST (Mac Mini, its own block), HUB (matrix, Pro Audio amps) or SURROUND (Marantz, B&W sub amp)
DEVICE MODEL	Top line on generic blocks; OFE = owner furnished. For HUB and SURROUND, the value the block name ends in
DEVICE NAME	Bottom line, and the unique key other rows uplink to
AUDIO UPLINK	DEVICE NAME of the other end: the hub a SOURCE or PRO HOST feeds, or the device feeding a HUB or SURROUND. Blank on a hub = nothing feeds it (A/V MATRIX, PRO AUDIO 3)
AUDIO OUTPUT	Output number on the sending end. Blank on a SOURCE or PRO HOST = 1
AUDIO INPUT	Input number on the receiving end
Closet name: row 1 of the Audio tab holds the label CLOSET NAME beside AUDIO TABLE, and the closet frame's title in the next cell to its right (2ND FLOOR EQUIPMENT CLOSET). The code finds it by the label. Blank = EQUIPMENT CLOSET.
Speakers tab: one row per amp output. A second output for the same speaker is the next row with only OUTPUTS filled (Living Room). Each Media Room surround group is one row with OUTPUTS blank; its outputs come from the fixed list below.
Column	Meaning
AMP	DEVICE NAME of the amp on the Audio tab
GROUP	Media Room speaker group (HEIGHT 1, LEFT SUBWOOFER). Blank for single-room speakers
ROOM NAME, ROOM #	Room of the speaker. Rows with the same ROOM # are one room
LAYOUT	LR (pair), LR2 (two pairs), DT (single stereo), LCR (left, center, right), SUB L (left sub), SUB R (right sub)
SPEAKER MODEL	Model shown on the speaker
OUTPUTS	Amp output number. Blank on a surround group
Surround group outputs: HEIGHT 1 = 2+3, HEIGHT 2 = 4+5, SURROUND BACK SPEAKERS = 6+7, SURROUND SPEAKERS = 8+9, FRONTS SPEAKERS = 10+11+12.
Port numbers the sheet uses (Light OK Dec 22). The Step 4 blocks must use the same numbers.
Model	Inputs	Outputs
AV PRO AC-AXION-X	1-8 HDMI	1-8 Toslink (optical)
SAVANT SIPA125SM-10	1-2 analog stereo, 3-4 digital optical	1-4 speaker, 5 analog stereo, 6 digital optical
MARANTZ CINEMA 40	1-7 HDMI, 8 analog A/V CD	1 HDMI monitor, 2-3 Height 1 R, L, 4-5 Height 2 R, L, 6-7 SBR, SBL, 8-9 SR, SL, 10-12 front R, L, C, 13-14 line out sub, sub 2
B&W CDA-2HD	1 analog audio (takes both line out subs)	1-2 speaker L, R, 3 analog audio
SOURCE, PRO HOST	None	1
Block list
Made Dec 22 from the PDF and the port table above; Light settled the names. Every name starts with AV - , one block per variation, with no visibility states. Light matches the blocks already made to this list. Full attribute list in AV-Blocks.xlsx.
Block	Kind	Inputs	Outputs
AV - SOURCE	Generic	None	P_HDMI_OUT_1
AV - SOURCE (PRO HOST)	Generic	None	P_ANALOG_OUT_1 (label HEADPHONE OUTLET)
AV - MATRIX (AV PRO AC-AXION-X)	Unique	P_HDMI_IN_1-8	P_OPTICAL_OUT_1-8 (labels TOSLINK #1-#8)
AV - AMP (SAVANT SIPA125SM-10)	Unique	P_ANALOG_IN_1-2, P_OPTICAL_IN_3-4	P_SPEAKER_OUT_1-4, P_ANALOG_OUT_5, P_OPTICAL_OUT_6
AV - AVR (MARANTZ CINEMA 40)	Unique	P_HDMI_IN_1-7, P_ANALOG_IN_8	P_HDMI_OUT_1 (monitor), P_SPEAKER_OUT_2-12, P_ANALOG_OUT_13-14 (line out subs). 12V trigger is plain text
AV - AMP (B&W CDA-2HD)	Unique	P_ANALOG_IN_1	P_SPEAKER_OUT_1-2, P_ANALOG_OUT_3
AV - SPEAKERS (LR), (LR2), (DT), (LCR), (SUB L), (SUB R)	Speaker, one block each	P_SPEAKER_IN_1 (hidden, no label on the PDF)	None
AV - TAG	Pill	LABEL attribute	
AV - ARROW	Arrow, no attributes	None	None
Every block except AV - TAG and AV - ARROW has DEVICE_TAG (hidden), DEVICE_NAME (bottom line) and a hidden SRC_n per input. DEVICE_MODEL (top line) is on SOURCE, SOURCE (PRO HOST) and the speakers only; unique blocks show the model as plain text. Speakers also have ROOM. Port labels keep the PDF's numbers, so a label can differ from its tag (P_ANALOG_OUT_5 reads ANALOG STEREO OUT 1).
Ports, signals, layers and pills
Decided Dec 22 (Light). The signal comes from the output's port tag, as in the standard. There is no link-type table; the signals each link gets on the current blocks are:
Link	Signal
SOURCE > matrix	HDMI
PRO HOST > Savant amp	ANALOG
Matrix > Savant amp	OPTICAL
Savant amp > Marantz	ANALOG
Marantz > B&W sub amp	ANALOG
Any amp > speakers	SPEAKER
Signal	Layer
HDMI	HDMI
OPTICAL	HDMI
ANALOG	Analog Audio
SPEAKER	IR - Speaker
A missing layer falls back to the current layer, and layers are never created.
Links: SOURCE and PRO HOST feed the hub in AUDIO UPLINK. HUB and SURROUND are fed by their AUDIO UPLINK, and are still drawn when it is blank. Speakers are fed by their AMP.
Names: a speaker's DEVICE_NAME is its GROUP, or its ROOM NAME when GROUP is blank. ROOM reads ROOM #1. A speaker's hidden DEVICE_TAG is ROOM NAME + GROUP, so it is unique.
Merged runs: runs into the same speaker always merge into one line. On the Marantz this is hardcoded in a fixed list: HEIGHT 1 R/L (2+3), HEIGHT 2 R/L (4+5), SBR/SBL (6+7), SR/SL (8+9) and R/L/C (10+11+12). The Living Room (Savant outputs 2 and 3) merges from its two sheet rows. The two Marantz line out subs (13+14) merge into B&W input 1, as on the PDF. No other input takes more than one feed.
Pills on source runs (SOURCE and PRO HOST): one at each end. The source end reads SOURCE #1, #2 and so on, in sheet order. The hub end reads the source's DEVICE NAME, except PRO HOST, which reads its DEVICE MODEL (SAVANT PRO HOST), as on the PDF.
Pills on Marantz and B&W outputs: at the output end only, with text from this fixed list.
Output	Pill text
Marantz 2, 3	HEIGHT 1 RIGHT, HEIGHT 1 LEFT
Marantz 4, 5	HEIGHT 2 RIGHT, HEIGHT 2 LEFT
Marantz 6, 7	SURROUND BACK RIGHT, SURROUND BACK LEFT
Marantz 8, 9	SURROUND RIGHT, SURROUND LEFT
Marantz 10, 11, 12	FRONT RIGHT, FRONT LEFT, CENTER
Marantz 13, 14	LEFT SUBWOOFER, RIGHT SUBWOOFER
B&W 1, 2	LEFT SUBWOOFER, RIGHT SUBWOOFER
No pills: Toslink runs, Savant speaker runs, and Pro Audio 3 to the Marantz.
Pill draw order: pills stay on the line and always display in front of it. AVConnect brings every pill to the front after it draws the lines, and the mask in AV - TAG hides the line behind it.
Arrows: AV - ARROW at both ends of every run. Merged runs have one arrow at each output and share one at the speaker or B&W input.
Closet placement, left to right: sources in sheet order, the matrix, then the Savant amps in one column with the Marantz and B&W below them. The frame title comes from CLOSET NAME on the sheet.
Room placement: two columns to the right of the closet, odd ROOM # on the left and even on the right, in number order. No ROOM BANK. A room without groups is the speaker block alone, with no extra frame. A room with groups (Media Room) gets a frame titled with ROOM NAME, below the other rooms, with its groups stacked in sheet order and SUB L and SUB R side by side at the bottom.
Media Room frame: fully outside the closet frame, with a small gap between them (on the PDF they overlap). The gap between the two frames is 2'-0".
Row checks, skipped and listed at the end: a missing block; a blank DEVICE NAME or ROOM NAME; an unknown TYPE, LAYOUT, uplink or amp; an unknown GROUP when OUTPUTS is blank; a HUB or SURROUND with no DEVICE MODEL; a port or ROOM # that isn't a number; a port the block doesn't have; a device that feeds itself; an input used twice (except merged runs); an output used twice; a duplicate name; a second speaker row with the same room and group; | or ; in a name or model; / in a HUB or SURROUND model.
Skipped without being listed: a SOURCE, PRO HOST or speaker whose uplink or amp is blank or ?.
Line routing (Light OK'd Dec 22, read from the PDF)
1. Every line runs out, vertical, in. Lines leave in port order so they don't cross, and they never touch a block.
2. Sources to matrix and matrix to Savant amps turn in the gap between the two blocks.
3. Odd rooms (left column) turn once, between the amps and the rooms.
4. Even rooms (right column) run in the gap below their own row, then turn up between the two columns.
5. Pro Audio 3 to the Marantz goes out right, down, back left between the two blocks, down, then right into the input. The Marantz to the B&W does the same.
6. Merged runs meet at a shared vertical and continue as one line. The two sub lines meet just before the B&W input.
7. The right sub's line runs under the left sub, then turns up into the right sub.
8. Pro Host to Pro Audio 1 loops around the sources and over the top, as the PDF, but stays inside the closet frame.
Files and fixed lists
Block sizes (Light, Dec 22), for scaling the PDF's spacing: AV - SOURCE is 2'-6" x 1'-7", AV - TAG is 1'-0" x 3".
File	Holds
AVCommon.lsp	Settings and fixed lists, workbook reader, port reading, routing helpers
AVGrid.lsp	Reads both tabs, checks rows, places blocks and frames, fills attributes, then runs Connect
AVConnect.lsp	Reads SRC_n, routes lines on the signal layer, adds pills and arrows. Also runs alone as AVCONNECT
Starting gaps (settings at the top of AVGrid), block to block: sources to matrix 5'-0", matrix to amps 3'-6", amps to the left rooms 8'-0", left to right rooms 2'-0", room rows 1'-0".
Fixed lists are in AVCommon settings: type to block, signal to layer, speaker layouts, surround groups, inputs that take several feeds (B&W input 1) and output pill text. The last three are keyed by DEVICE MODEL, so a new surround amp needs its own entry.
Placement in the code: a room row starts no higher than the amp that feeds it. The Marantz moves down to clear the last room row, so the Media Room sits level with it. The closet frame reaches down past the last speaker, so lines cross only its right side.
Hub with a bad uplink: a HUB or SURROUND whose AUDIO UPLINK or port is wrong is still placed; only that line is skipped and listed.
Decision log
Date	Topic	Decision
Dec 22	Start over	The audio routine is rebuilt from scratch. The Dec 18 plan is outdated and none of it is copied over. Some blocks are already made and may be used
Dec 22	Step 1 rows (Light)	The audio rows come from Category Consumer Audio Video, plus Steiner rows 71 (Pro Host) and 81-83 (the three SIPA-125SM-10 amps). Claude may add others that belong
Dec 22	Step 1 rows kept and dropped (confirmed by Light)	Kept nine rows: Steiner 62-65, 68, 71, 81-83. Dropped the Consumer Audio Video rows not on 1100 Uptown Audio.pdf: displays and projector (52-59), doorbells (66-67) and TV lift (69), plus empty rows. The AVB Switch (26) is also left out because it is not on the drawing
Dec 22	Step 1 columns	User, Password and MAC Address are dropped. Uplink is renamed Audio Uplink and Port is renamed Audio Port. The values under them are still the Steiner network uplinks and ports, to be replaced with the audio ones in Step 3
Dec 22	Device names	The PDF's names, without the # signs: PRO AUDIO 1-3, MEDIA RM SURROUND SOUND, MEDIA ROOM SUB AMP, A/V MATRIX, CABLE BOX 1, 2, APPLE TV 1, 2 (model APPLE TV 4K)
Dec 22	Matrix model	AV PRO AC-AXION-X MATRIX, not AXION-8. The Steiner sheet has it wrong; they are two different pieces of equipment
Dec 22	Amp model	SAVANT SIPA125SM-10, as the PDF
Dec 22	Pro Audio 3	Left with no input, as the PDF. Likely a mistake on the PDF, but nothing is added that could be wrong
Dec 22	Sheet (Light)	Two tabs, Audio (one row per run) and Speakers (one row per amp output, one per surround group). Written over AV-Diagram-Sample-Devices.xlsx
Dec 22	TYPE words (Light)	SOURCE, PRO HOST, HUB, SURROUND. PRO HOST is its own word because the Mac Mini's headphone output needs its own block. SURROUND marks the hubs with pills at their output ends only
Dec 22	Speaker layouts (Light)	LR, LR2, DT, LCR, SUB
Dec 22	Port numbers (Light)	As in the port table under Audio sheet
Dec 22	Blocks (Light)	Some are made, but Light will likely redo all of them
Dec 22	Primer (Light)	The one row per run layout, with OUTPUT and INPUT columns, is added to primer Step 3 as an option for devices with more than one feed
Dec 22	Extract updated	SteinerDHome_AV_Extract.xlsx now has the names and models above and the Step 1 column changes. Audio Uplink and Audio Port still hold the network values until Step 3
Dec 22	Block list (Light)	A new list is generated, and Light matches the existing blocks to it
Dec 22	Pro Host block (Light)	Named AV - SOURCE (PRO HOST), not AV - PRO HOST. The sheet's TYPE stays PRO HOST, and the type to block list points it to this block. An exception to the standard, where only speakers and unique blocks have parentheses. AV only; the standard stays as it is (Light)
Dec 22	Matrix name (Light)	AV - MATRIX (AV PRO AC-AXION-X), without a second MATRIX. Replaces the model AV PRO AC-AXION-X MATRIX in the rows above; the sheet's DEVICE MODEL is AV PRO AC-AXION-X so the two match
Dec 22	Speaker input (Light)	Every speaker block has one hidden input, P_SPEAKER_IN_1, that takes all of its feeds
Dec 22	Subs (Light)	A left and a right sub block instead of one SUB: AV - SPEAKERS (SUB L) and (SUB R). LAYOUT on the sheet is SUB L or SUB R
Dec 22	Name justify (Light)	DEVICE_NAME on the matrix, AVR and SIPA amp blocks is Top center, single line. Their names are not stacked, so Middle center isn't needed
Dec 22	Stacked text (Light)	No AV block stacks text unless Light asks for it. Only AV - TAG stacks by default: LABEL is Multiple lines, Middle center. Every other attribute is single line (except the port labels below). Added to Visio Diagram Block and Naming Standards
Dec 22	ROOM tag (Light)	The speaker blocks' room number tag is ROOM, not ROOM_NUM. Changed in Visio Diagram Block and Naming Standards too
Dec 22	Stacked port labels (Light)	The port labels on the SIPA (10), B&W (4) and Pro Host (1) are Multiple lines on purpose, to match the PDF. They are fixed text that never changes. The standard now leaves stacking port labels to Light's discretion
Dec 22	Blocks drawn (Light)	All 14 blocks are drawn, AV - ARROW included, with ports justified correctly (Light's list had inputs Middle Left and outputs Middle Right). The Justify column is removed from AV-Blocks.xlsx. B&W speaker outs read SPEAKER OUT LEFT and SPEAKER OUT RIGHT
Dec 22	Rules (Light)	The rules under Ports, signals, layers and pills are approved
Dec 22	Merged runs (Light)	Marantz Height 1 R/L, Height 2 R/L, SBR/SBL, SR/SL and R/L/C always merge into one line, hardcoded in the fixed list
Dec 22	Media Room frame (Light)	Moved outside the closet frame, but not by a large distance. Differs from the PDF, where they overlap
Dec 22	Closet name (Light)	Typed on the sheet, not in AVCommon, because the closet location varies by job. Row 1 of the Audio tab, beside AUDIO TABLE, not its own column
Dec 22	Room order (Light)	Odd ROOM # in the left column, even in the right
Dec 22	Repeated speaker (Light)	A second row with the same room and group is skipped and listed
Dec 22	Line routing (Light)	The eight rules under Line routing are approved. The Pro Host loop stays inside the closet frame, where the PDF runs partly outside it
Dec 22	Media Room gap (Light)	2'-0" between the closet and Media Room frames
Dec 22	File names (Light)	AVCommon.lsp, AVGrid.lsp and AVConnect.lsp. Same names as the old files, so never load both sets in one session
Dec 22	Tag size (Light)	AV - TAG is 1'-0" x 3". Every routine's TAG block is the same size
Dec 23	TYPE words (Light)	SURROUND only sets placement, below the Pro Audio amps. Pills come from the output pill list, by DEVICE MODEL
Dec 23	Zone column (Light)	ZONE DESCRIPTION is removed from the Audio tab. The code never read it
Dec 23	Output used twice (Light)	A second line from an output that is already used is not drawn, and is listed in the AVGRID report. AVGrid Change 2, tested Dec 23. Added to Visio Diagram Block and Naming Standards
Dec 23	Pill draw order (Light)	Pills always display in front of the lines, in every diagram routine (in the general standard). Committed as "Change, Pill above line" with no number; it counts as AVConnect Change 2, so the next is 3
Open items
[x] Step 5: CLOSET NAME added to row 1 of AV-Diagram-Sample-Devices.xlsx (Dec 22)
[x] Step 6: Light confirms the gap between the closet and Media Room frames
[x] Step 4: Light matches or redraws the blocks to the block list
[x] Step 6: test that lines land on the multiple-line port labels (SIPA, B&W, Pro Host) at the right point
[x] Step 4: Light confirms the speaker input is one hidden port that takes every feed (Living Room 2, surround pairs 2, fronts 3)
[x] General standard (Light, Dec 22): stacking port labels is at Light's discretion, and SUB L and SUB R replace SUB. Both added
[x] Step 6: Light tests AVGRID and AVCONNECT in AutoCAD (Dec 22)
[x] The audio examples in Visio Diagram Block and Naming Standards are checked and updated to match this build (Dec 22)
[x] Step 2: Light picks the device names (sheet or PDF)
[x] Step 2: Light confirms whether Pro Audio 3 has no input on purpose
[x] Step 4: matrix block name. Light: AV - MATRIX (AV PRO AC-AXION-X)
[x] Video and network use the AXION-8 for this same job. Light confirmed they are right as they are (Dec 22)
