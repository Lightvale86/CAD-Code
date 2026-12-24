Diagram routine build primer
Dec 18, 2026 · @Light
How to build each new diagram routine (power, control, audio, network) in six steps, using the Steiner Systems Configuration workbook as the example. The video routine (VidCommon, VidGrid, VidConnect in Visio Diagram (Video) LSP, tested Dec 21) is the worked model. Block, attribute and port rules are in Visio Diagram Block and Naming Standards; where the two differ, the standard wins. Each routine's own plan and decisions live in its <Type> Diagram Routine, plan, blocks and decisions file.
Ground rules for every step: Claude confirms its understanding before doing anything, writes no code until asked, and writes new code into the routine's own LSP folder for Light to review and commit.
Threads: when a project first starts, make one thread for each step below, titled Step n: (Thread name), e.g. Step 5: Write Network diagram rules list (decided Dec 21).
Excel files (extracts, sample sheets, <Sys>-Blocks.xlsx block lists) are kept out of the repo, in Light's local LISP Visio Diagrams folder, one subfolder per routine. Claude opens them only when Light names one.

1. Extract the system's rows
Pull every row and column that belongs to the system out of the Steiner sheet onto its own workbook, so it can be compared side by side.
1.  Keep the original columns (except as in item 6), widths, row heights, fills, borders and merged cells.
2.  Keep the title row, the Client Information block and the table header.
3.  Keep only the rows for this system (for video: the Consumer Audio Video rows for displays, projector, media players, AVR and matrix).
4.  Drop everything else: other categories, empty spare IP rows, the VLAN table, and items that never appear on this diagram (video dropped the doorbells, sub amp and TV lift).
5.  Rename the title to the system (Network Tables became Video Tables) and list what was dropped.
6.  Drop the User, Password and MAC Address columns, and rename Uplink to <System> Uplink and Port to <System> Port (audio: Audio Uplink, Audio Port). The values under them are still the network ones until Step 3 replaces them (decided Dec 22, from audio).
Video result: SteinerDHome_Video_Extract.xlsx.

2. Compare and sort the differences
Compare the extract against the drawing (or an existing sample) and list every difference, then sort each one.
Kind	Video examples	What to do
Text cut off or typed differently	Model letters, ALL CAPS vs mixed case	Ignore, the code writes upper case
Model vs name split	Apple TV 4K / APPLE TV 1	DEVICE MODEL and DEVICE NAME columns
Standard item never listed	The AV Pro AC-EX70-444-RNE balun	A setting default, blank = standard
Owner furnished equipment	Cable boxes	DEVICE MODEL = OFE
Wiring decided on site	Matrix port routing	Add from the drawing (UPLINK, PORT)
Site info only	IP, VLAN, MAC, rack location, user/password	Keep or ignore, never read by the code
Ask Light about anything that does not fit a row above before moving on.

3. Build the routine's sheet
Turn the extract into the sheet the routine reads: one row per device, laid out to mimic the Steiner sheet.
1.  Row 1 = table titles (IP TABLE over the first columns, <SYSTEM> TABLE over the rest). Row 2 = headers. Data from row 3; the first blank row ends it.
2.  Copy Category, VLAN and IP across as they are. The code ignores them.
3.  Add the diagram columns. The code finds them by header text, so their order is free.
4.  Fill anything the Steiner sheet does not record (ports, OFE items) from the drawing.
5.  Names are matched ignoring case. Never use | or ; in a name or model. / is allowed in names, but not in a hub's or amp's DEVICE MODEL, which becomes part of its block name (write - for /, by hand).
Column	Required	Meaning
TYPE	Yes	Device role, typed by hand (video: SOURCE, HUB, DISPLAY)
DEVICE MODEL	Hubs	Top line on generic blocks. For a hub, the value its block name ends in: <WORD> (<DEVICE MODEL>). OFE = owner furnished
DEVICE NAME	Yes	Bottom line. For a hub it is the unique key others uplink to (A/V MATRIX 1)
ZONE DESCRIPTION	Room devices	Room frame title, and part of generated names
<SYSTEM> UPLINK	All but the main hub	DEVICE NAME of the hub this device connects to
<SYSTEM> PORT	With an uplink	Hub port number: an input for sources, an output for everything fed by the hub
Override columns	No	Blank = a default (video: RECEIVER MODEL, RECEIVER NAME for the balun)
More than one feed (optional): if a device can have more than one feed, use one row per run: repeat the DEVICE NAME, fill the device's details on its first row only, and replace PORT with OUTPUT (sending end) and INPUT (receiving end). Otherwise keep one row per device with one PORT (decided Dec 22, from audio).
No STATE column: every variation has its own block.
Video result: Video-Diagram-Sample-Devices.xlsx (the NEW 1217 sample).

4. Blocks and attributes
Follow Visio Diagram Block and Naming Standards. In short:
1.  Unique blocks (hubs, amps) are one per equipment model, named <PREFIX> - <WORD> (<DEVICE MODEL>), e.g. VID - MATRIX (AV PRO AC-AXION-8). The code finds them by the (MODEL) ending. They have no DEVICE_MODEL attribute; the model is plain text on the block.
2.  Generic blocks are the prefix plus a plain word, with no parentheses (video: VID - SOURCE, VID - BALUN, VID - DISPLAY), one per variation. Speakers are the exception: AV - SPEAKERS (<LAYOUT>).
3.  No visibility states.
Attribute	Visible	Filled from
DEVICE_TAG	No	The device's unique name; the key the Connect command pairs on. On every block
DEVICE_MODEL	Yes	DEVICE MODEL (top line), generic blocks only
DEVICE_NAME	Yes	DEVICE NAME or the generated name (bottom line)
P_<SIGNAL>_IN_n	Yes	Block default = the port label shown (HDMI IN #1)
P_<SIGNAL>_OUT_n	Yes	Block default = the port label shown
SRC_n	No	Written by the Grid command, one per input: FROM|PORT|SIGNAL
Port rules:
1.  Inputs: alignment point on the left edge, left-justified. Outputs: right edge, right-justified.
2.  Each number is used once per side across all signals (AXION-8: HDBT_OUT_1 to 8, HDMI_OUT_9). The label value can still read HDMI OUT #4.
3.  Every tag is numbered, single-port blocks too (P_HDMI_OUT_1, never P_HDMI_OUT).
4.  The output's signal word sets the run's signal and layer. The input's word only names the jack (a hub HDBT_OUT into a balun's P_CAT6_IN_1 is an HDBT run).
5.  Tag names use letters, numbers and underscores only. Values may hold # but not %%.
6.  Every attribute value is written in upper case.
The pill block (VID - TAG for video) has one LABEL attribute; its insertion point sits on the line. Where pills go is set per routine.

5. Rules list
Write the rules in the routine's plan file (<Type> Diagram Routine, plan, blocks and decisions). Keep the block list, one row per attribute with a blank row between blocks, in <Sys>-Blocks.xlsx (video: Video-Blocks.xlsx). No rules text in Excel (decided Dec 18). The rules cover:
1.  How the sheet is read (rows, headers, ignored columns, required columns).
2.  What each TYPE does and where its link goes (source to hub input, hub output to device, hub to hub on input 1).
3.  Naming defaults and numbering (video: display = zone + device name; balun = <ZONE> AV BALUN, numbered when a zone has two).
4.  Signals: taken from the output's port tag, never from a link-type table.
5.  Layer table: only the layers this system needs, from the shared template names. A missing layer uses the current layer; layers are never created.
6.  Placement: equipment closet frame on the left, room frames stacked on the right in first-appearance order.
7.  Pill text and placement for this routine (video: a pill at both ends, each naming the far end).
8.  Row checks that skip a row and list it at the end.

6. Code
Each routine is three files in its own Visio Diagram (<Type>) LSP folder, with its own Common file (no shared Common). Every hard-coded list lives in the settings section at the top of the Common file.
File	Holds
<Sys>Common.lsp	Settings (prefix, type to block, signal to layer, defaults, required columns), workbook reader, port list, routing helpers
<Sys>Grid.lsp	Reads the sheet, checks rows, places blocks in frames, fills attributes, then runs Connect
<Sys>Connect.lsp	Reads SRC_n, routes lines on the signal layer, adds pills; reruns replace old lines
1.  Claude sends the full change list (Change #, steps ordered bottom of file up) and waits for Light's OK.
2.  New files use plain names (VidGrid.lsp, no Redux), written into Visio Diagram (<Type>) LSP. Earlier code stays untouched in Visio Diagram OLD Code.
3.  Each file sets its own loaded flag (video: *VD:LOADED*, *VC:LOADED*) and loads the others by name when the flag is nil. Old files use the same command names, so never load old and new files in one session.
4.  Change numbering: the last Change # in that file's commits + 1; a file with none starts at Change 1.
5.  Light tests in AutoCAD and commits. Claude never commits or pushes.
6.  After all steps, Claude reviews only the changed lines and reports what it finds.
7.  Line routing: ask Light what the routing rules are for this diagram before writing any routing code, instead of assuming. Claude may use the existing routing code as a base, but must not reuse it automatically in the <Type> Diagram .lsp files (decided Dec 18).
