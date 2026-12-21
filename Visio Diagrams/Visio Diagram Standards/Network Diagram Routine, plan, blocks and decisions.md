Network diagram routine: plan, blocks and decisions
Dec 21, 2026 · @Light
The network routine is built mostly from scratch, following Diagram Routine Build Primer with the video routine (VidCommon, VidGrid, VidConnect) as the worked model. New code goes in Visio Diagrams\Visio Diagram (Network) LSP, beside 1100 Uptown Network.pdf, which is the reference drawing. The earlier .lsp files in Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (Network) LSP OLD are not used (decided Dec 21). The cross-routine rules are in Diagram Block and Naming Standards. This file is edited from the network project only.
Plan
The job is Steiner (1100 Uptown, network sheet). Light draws the blocks, tests in AutoCAD and commits.
Step	What	Output	State
1	Extract the network rows from the Steiner workbook	SteinerDHome_Network_Extract.xlsx	Done (Dec 21, first pass; Light to adjust)
2	Compare against the drawing and sort differences	Step 2 review (below)	Done Dec 21; questions open
3	Build the routine's sheet (one row per device)	Network-Diagram-Sample-Devices.xlsx	Draft Dec 21; Light to adjust
4	Blocks and attributes	Network-Blocks.xlsx	Done (Dec 21; Light checked the final tags)
5	Rules list	This file (rules); Network-Blocks.xlsx (block list)	Not started
6	Code: NetCommon, NetGrid, NetConnect	Visio Diagram (Network) LSP	Not started
The Excel files in the Output column are not in the repo. They are in Light's local LISP Visio Diagrams folder, Network subfolder.
The old files in the OLD folder use the same command names (NETGRID, NETCONNECT), so never load them in the same session as the new files.
Reference drawing
1100 Uptown Network.pdf shows: ISP modem (PWE-4803RU) to router (Luxul ABR 5000), router ports 1-2 to POE Switch #1 and #2 (Luxul SW-505-24P-R, 26 ports each, port list with device names beside each switch), and equipment and room frames on the right (Marantz Cinema 40, B&W CDA-2HD, Innovolt UPS, AV Pro AC-AXION-8, Savant Pro Host, cable boxes, Director Lite, Mac Mini, Access Networks A350 WAPs, Samsung HDTVs, Savant touchpanels and remotes, Ring doorbells). Each device shows its switch port number and "Network"; WIFI devices have no port.
Step 2 review (Dec 21)
SteinerDHome_Network_Extract.xlsx compared against 1100 Uptown Network.pdf, sorted as in primer Step 2.
Kind	Difference	What to do
Typed differently	Router ARR-5000 (sheet) vs ABR 5000 (PDF); UPS INV 2000 2B vs INV-2000-KT; Sitting Room TV QN75LS03FAFXZA vs QN75LS03FWFXZA; touchpanel ITP-E5500V2W-60 vs ITP-E5000V2W-00	Ignore; sheet wins. Light to confirm the touchpanel model
Typed differently, matters	Matrix "AV Pro AC AXION-8" (no hyphen) vs AC-AXION-8	A unique block's name must match the sheet model exactly; fix the sheet or name the block to match
Model vs name split	Apple TV 4K 1/2 + Media Player (sheet) vs APPLE TV 4K / APPLE TV 1, 2 (PDF)	DEVICE MODEL and DEVICE NAME columns
Model vs name split	Pro Host: SVR-5400S / Pro Host vs SAVANT PRO HOST / MAC MINI. The Mac Mini is the Pro Host's name, not a missing device	DEVICE MODEL and DEVICE NAME columns
Name differs	PDU Host vs PDU CONTROLLER; Lutron Integration Bridge (Savant Lutron LEAP Bridge) vs POWER BRIDGE (SAVANT LCB-LEINT-00); SS Receiver vs MEDIA RM SS RECEIVER; Sub AMP vs MEDIA SUBWOOFER AMP; Video Matrix vs A/V MATRIX SWITCHER; Xfinity Modem vs ISP MODEM PWE-4803RU	Light picks the names for the sample sheet
Generated names	Room devices read zone + word: GUEST BED HDTV, KITCHEN WAP, KITCHEN TOUCHPANEL, MEDIA ROOM PROJECTOR, DAN'S BATH WAP	A naming default, as video's display name
Not on sheet	Cable boxes 1, 2 on POE Switch 2 ports 4, 5	Light adds them (decided Dec 21)
Wiring from the drawing	WAP 5 (Dan's Bath) has no uplink; PDF: POE Switch 1 port 13	Add to the sheet
Wiring from the drawing	Doorbells have a blank uplink but are drawn with WIFI	Exception to the blank-uplink rule; write WiFi in the sheet
Wiring differs	SIPAs: sheet AVB Switch ports 1, 2, 3 (SIPA 1, 2, 3); PDF Motu ports 2, 3, 4 (SIPA 3, 2, 1). Motu port 1 shows a PORT 6 pill with no line from POE Switch 2	Light to confirm which is right
PDF error	POE Switch 1 labels ports 9/10 as Patti's Closet/Office WAP; the room pills say 10/9, which matches the sheet	Ignore; sheet wins
Modem link	Sheet: modem uplink Router, port WAN 1. PDF: modem LAN to router WAN, modem WAN to "TO ISP WAN"	Decide in Step 3 how the modem and ISP are written
Not on PDF	PDU8 1-3 (no uplink), TV lift (?), Lutron processors (?)	Skipped by the blank/? uplink rule
Site info only	VLAN, IP, MAC, user, password, notes; rack (AV Rack 1, 2, Top, Bottom) in Zone	Ignore; any zone starting Equipment Closet goes in the closet frame (to confirm)
For Steps 4-5 (seen on the PDF)
1. Two run types: POE (orange) to WAPs and touchpanels, Network (blue) to everything else. Every switch port is the same jack, so the output's tag can't tell POE from Network; this needs a decision (possible exception to the standard).
2. Pills: switch end names the far device in a short form (MEDIA AVR, KITCHEN TP); device end reads PORT n (the switch port). Arrowhead at the device end.
3. Placement: closet frame left with modem, router, two switches in a column, closet devices in two staggered columns to their right, AVB switch at the bottom with the SIPAs outside the closet to its right. Room frames in two columns on the right. WiFi-only zones (Elevator Lobby, Service Hall, Dining Room) are small frames across the top. WiFi devices sit at the top of their room frame.
4. Switch blocks show 24-26 ports (PORT 1-26 on #1, 1-24 on #2) though both are SW-505-24P-R.
Network sheet
Draft Dec 21 (Network-Diagram-Sample-Devices.xlsx, first pass; Light to adjust). Row 1 holds the titles (IP TABLE, NETWORK TABLE), row 2 the headers, and data starts on row 3. The first blank row ends the data. Columns are found by header text, so their order is free, and Category, VLAN and IP are ignored. Required columns: TYPE, DEVICE NAME, NETWORK UPLINK, NETWORK PORT.
Column	Meaning
TYPE	MODEM (always NET - MODEM, acts as the main hub), HUB (router, switches, AVB switch) or DEVICE, typed by hand
DEVICE MODEL	Top line on generic blocks. For a hub, the value its block name ends in: <WORD> (<DEVICE MODEL>). OFE = owner furnished
DEVICE NAME	Bottom line, and the unique key other rows uplink to (POE SWITCH 1)
ZONE DESCRIPTION	Room frame title. A zone starting EQUIPMENT CLOSET goes in the closet frame (to confirm)
NETWORK UPLINK	DEVICE NAME of the hub this device plugs into. WIFI = wireless, placed in its zone with no run. Blank or ? on a DEVICE = skipped. Blank on the MODEM = main hub (also on a HUB, if a job has no modem row)
NETWORK PORT	Port number on the uplink hub. A hub fed by another hub lands on its own port 1 (as video)
POE	POE = power over ethernet run, blank = plain Network run (decided Dec 21)
• Sample values follow the PDF where Light ruled it right: AVB SWITCH #1 on POE Switch 2 port 6, SIPA 1-3 on Motu ports 4, 3, 2, WAP 5 on POE Switch 1 port 13, doorbells WIFI, cable boxes added (OFE, POE Switch 2 ports 4, 5), Apple TVs split into model APPLE TV 4K and names APPLE TV 1, 2.
• Open: the modem to router link (modem LAN to router WAN) is written as ROUTER uplink MODEM port 1 for now.
Block list
One block per variation, with no visibility states and no STATE column. Every name starts with NET - . Full attribute list in Network-Blocks.xlsx.
Block	Kind	Inputs	Outputs
NET - SWITCH (LUXUL SW-505-8P-R), (LUXUL SW-505-16P-R), (LUXUL SW-505-24P-R), (LUXUL SW-505-48P-R)	Unique, one per switch model	P_PORT_IN_1 (label PORT 1)	P_PORT_OUT_2 to 8, 16, 24 or 48 (label PORT n)
NET - ROUTER (LUXUL ABR-5000)	Unique	P_WAN_IN_1	P_PORT_OUT_1-5
NET - MODEM	Generic, any provider; DEVICE_MODEL prints the sheet's model (XFINITY, AT&T, SPECTRUM)	P_WAN_IN_1	P_LAN_OUT_1
NET - DEVICE	Generic, wired devices	P_NETWORK_IN_1	None
NET - WIFI DEVICE	Generic, WiFi devices	None	None
NET - WIFI	WIFI bubble, no attributes	None	None
NET - TAG	Pill	LABEL attribute	
NET - SWITCH (SAVANT MOTU)	Unique (drawn Dec 21, tags checked)	P_PORT_IN_1	P_PORT_OUT_2-5
Tags above are the final set; Light checked the blocks Dec 21.
Every block has DEVICE_TAG (hidden), DEVICE_NAME (bottom line) and a hidden SRC_n per input. DEVICE_MODEL (top line) is on generic blocks only. Exceptions: NET - WIFI DEVICE has DEVICE_TAG and DEVICE_MODEL only; NET - WIFI has no attributes; NET - TAG has LABEL only.
Ports, signals, layers and pills
The signal comes from the output's port tag (P_<SIGNAL>_OUT_n), every tag numbered, as in the standard. The signal words are PORT (switches, router) and LAN (modem), both treated as Network. The POE layer, pill text and pill placement are to be decided.
Signal	Layer
PORT	Network
LAN	Network
POE runs (POE column)	To be decided
A missing layer falls back to the current layer, and layers are never created.
Placement: to be decided. Line routing: Claude asks Light for the routing rules before writing any routing code (primer Step 6.7).
Files and fixed lists
File	Holds
NetCommon.lsp	Settings (prefix NET, type to block, signal to layer, pill word, defaults, required columns), workbook reader, port reading, routing helpers
NetGrid.lsp	Reads the sheet, checks rows, places blocks in frames, fills attributes and SRC_n, then runs NetConnect
NetConnect.lsp	Reads SRC_n, routes lines on the signal layer, adds pills. Also runs alone as NETCONNECT
The files use the plain names NetCommon.lsp, NetGrid.lsp and NetConnect.lsp (no Redux); each starts at Change 1.
Decision log
Date	Topic	Decision
Dec 21	Plan file	This file created from the video plan file's layout
Dec 21	Old code	The old network .lsp files (NetCommon, NetGrid, NetConnect and Redux) are ignored. 1100 Uptown Network.pdf is the reference drawing
Dec 21	Approach	The routine is mostly built from scratch; some network blocks are already drawn
Dec 21	Extract	First pass keeps the title, Client Information, IP TABLE header and every device row with a model (55 rows, all categories). Dropped: VLAN & Subnet table, empty spare IP rows. Light will adjust
Dec 21	Lutron	Lutron lighting processors are always on the sheet but their switch is often decided late. A row with a blank or ? uplink is ignored. They are not on the PDF yet
Dec 21	WiFi	Devices with WiFi as the uplink are placed as the sheet lists them (zone), with no network run, as on the PDF
Dec 21	Missing rows	Cable boxes and the Mac Mini must appear on the diagram. Light adds them to the sheet before running the routine
Dec 21	AVB	The AVB Switch (Savant Motu) and the three SIPAs fed from it are on the diagram (bottom of the PDF)
Dec 21	Standard	Blank or ? uplink rule added to Diagram Block and Naming Standards (Undecided uplinks), with Light's note that some blank-uplink devices may still need drawing
Dec 21	Doorbells	Ring doorbells get WiFi as their uplink on the sheet (blank uplink was a sheet gap)
Dec 21	AVB wiring	Follow the PDF: AVB SWITCH #1 (Savant Motu) takes POE Switch 2 port 6 on its port 1; SIPA 3, 2, 1 on Motu ports 2, 3, 4 (set up that way in the field). Small sheet vs PDF differences are human error
Dec 21	WAP 5	Dan's Bath WAP is on POE Switch 1 port 13; the sheet missed it
Dec 21	Matrix	The matrix block name has hyphens (AV PRO AC-AXION-8); the sheet model is corrected to match
Dec 21	Touchpanel	Use the sheet model ITP-E5500V2W-60
Dec 21	POE	POE is marked per row on the sheet (POE column). The code checks it to draw a POE run or a plain Network run. Exception to the standard's output-tag signal rule, network only for now
Dec 21	Names	Light works through device names as the routine is built
Dec 21	POE value	The POE column holds POE for a power over ethernet run; a blank cell is a plain Network run (replaces YES)
Dec 21	Switch blocks	One unique block per real switch model, named NET - SWITCH (<DEVICE MODEL>), as video hubs. Not one block per port count
Dec 21	Switch names	The four Luxul switch blocks are named by model, with the number before P matching the port count (8, 16, 24, 48). Blocks show that many ports; the 26 ports on the PDF's POE Switch 1 are not drawn
Dec 21	WiFi blocks	WiFi devices use their own block, NET - WIFI DEVICE, with a separate NET - WIFI bubble
Dec 21	Order of work	Blocks first. Questions about where things go wait until Light starts deciding on the code
Dec 21	Signal words	PORT and LAN tags stay on the blocks; the code treats both as Network
Dec 21	WiFi device text	NET - WIFI DEVICE shows DEVICE_MODEL (as on the PDF) instead of DEVICE_NAME
Dec 21	Future proofing	Steiner is the base job, but blocks are also made for later jobs where possible, e.g. the 48-port switch. Light confirmed the four Luxul switch model names
Dec 21	Modem block	One generic block, NET - MODEM, for every provider, since modem ports don't differ by model. The sheet's TYPE is MODEM and DEVICE MODEL holds the provider. Replaces NET - MODEM (ISP)
Dec 21	Standard	Generic hub rule (same ports on every model = one generic block with its own TYPE) added to Diagram Block and Naming Standards, from the modem block
Open items
[x] List the network blocks already drawn (names, ports, attributes) in the block list and Network-Blocks.xlsx (Dec 21)
[ ] Decide the edge for port 1 on the switches and for the modem's WAN and LAN (with placement)
[ ] Steps 1-3: extract, compare and build the network sheet
[ ] Decide the layer for POE runs (signal words decided Dec 21: PORT and LAN = Network)
[ ] Decide pill text and placement for network runs
[ ] Ask Light for the network routing rules before any routing code
