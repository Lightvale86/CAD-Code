Network diagram routine: plan, blocks and decisions
Dec 21, 2026 · @Light
Status: Complete, Dec 23, 2026. All 6 steps are done and tested in AutoCAD by Light. The Excel Guide and CAD Guide are in the Diagrams (Network) folder.
The network routine is built mostly from scratch, following Visio Diagram Routine Build Primer with the video routine (VidCommon, VidGrid, VidConnect) as the worked model. New code goes in Visio Diagrams\Visio Diagram (Network) LSP, beside 1100 Uptown Network.pdf, which is the reference drawing. The earlier .lsp files in Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (Network) LSP OLD are not used (decided Dec 21). The cross-routine rules are in Visio Diagram Block and Naming Standards. This file is edited from the network project only.
Plan
The job is Steiner (1100 Uptown, network sheet). Light draws the blocks, tests in AutoCAD and commits.
Step	What	Output	State
1	Extract the network rows from the Steiner workbook	SteinerDHome_Network_Extract.xlsx	Done Dec 21
2	Compare against the drawing and sort differences	Step 2 review (below)	Done Dec 21
3	Build the routine's sheet (one row per device)	Network-Diagram-Sample-Devices.xlsx	Done Dec 21; sheet checked by Light
4	Blocks and attributes	Network-Blocks.xlsx	Done (Dec 21; Light checked the final tags)
5	Rules list	This file (rules); Network-Blocks.xlsx (block list)	Done Dec 21
6	Code: NetCommon, NetGrid, NetConnect	Visio Diagram (Network) LSP	Done Dec 22: tested in CAD by Light (NetCommon Change 2, NetGrid Change 3, NetConnect Change 1). Arrows added and tested in CAD by Light Dec 22 (NetConnect Change 2). Undecided hub listing tested in CAD by Light Dec 23 (NetGrid Change 4)
The Excel files in the Output column are not in the repo. They are in Light's local LISP Visio Diagrams folder, Diagrams (Network) subfolder.
The old files in the OLD folder use the same command names (NETGRID, NETCONNECT), so never load them in the same session as the new files.
Reference drawing
1100 Uptown Network.pdf shows: ISP modem (PWE-4803RU) to router (Luxul ABR 5000), router ports 1-2 to POE Switch #1 and #2 (Luxul SW-505-24P-R, 26 ports each, port list with device names beside each switch), and equipment and room frames on the right (Marantz Cinema 40, B&W CDA-2HD, Innovolt UPS, AV Pro AC-AXION-8, Savant Pro Host, cable boxes, Director Lite, Mac Mini, Access Networks A350 WAPs, Samsung HDTVs, Savant touchpanels and remotes, Ring doorbells). Each device shows its switch port number and "Network"; WIFI devices have no port.
Step 2 review (Dec 21)
SteinerDHome_Network_Extract.xlsx compared against 1100 Uptown Network.pdf, sorted as in primer Step 2.
Kind	Difference	What to do
Typed differently	Router ARR-5000 (sheet) vs ABR 5000 (PDF); UPS INV 2000 2B vs INV-2000-KT; Sitting Room TV QN75LS03FAFXZA vs QN75LS03FWFXZA; touchpanel ITP-E5500V2W-60 vs ITP-E5000V2W-00	Ignore; sheet wins. Touchpanel settled Dec 21: ITP-E5500V2W-60
Typed differently, matters	Matrix "AV Pro AC AXION-8" (no hyphen) vs AC-AXION-8	A unique block's name must match the sheet model exactly; fix the sheet or name the block to match
Model vs name split	Apple TV 4K 1/2 + Media Player (sheet) vs APPLE TV 4K / APPLE TV 1, 2 (PDF)	DEVICE MODEL and DEVICE NAME columns
Model vs name split	Pro Host: SVR-5400S / Pro Host vs SAVANT PRO HOST / MAC MINI. The Mac Mini is the Pro Host's name, not a missing device	DEVICE MODEL and DEVICE NAME columns
Name differs	PDU Host vs PDU CONTROLLER; Lutron Integration Bridge (Savant Lutron LEAP Bridge) vs POWER BRIDGE (SAVANT LCB-LEINT-00); SS Receiver vs MEDIA RM SS RECEIVER; Sub AMP vs MEDIA SUBWOOFER AMP; Video Matrix vs A/V MATRIX SWITCHER; Xfinity Modem vs ISP MODEM PWE-4803RU	Light picks the names for the sample sheet
Generated names	Room devices read zone + word: GUEST BED HDTV, KITCHEN WAP, KITCHEN TOUCHPANEL, MEDIA ROOM PROJECTOR, DAN'S BATH WAP	A naming default, as video's display name
Not on sheet	Cable boxes 1, 2 on POE Switch 2 ports 4, 5	Light adds them (decided Dec 21)
Wiring from the drawing	WAP 5 (Dan's Bath) has no uplink; PDF: POE Switch 1 port 13	Add to the sheet
Wiring from the drawing	Doorbells have a blank uplink but are drawn with WIFI	Exception to the blank-uplink rule; write WiFi in the sheet
Wiring differs	SIPAs: sheet AVB Switch ports 1, 2, 3 (SIPA 1, 2, 3); PDF Motu ports 2, 3, 4 (SIPA 3, 2, 1). Motu port 1 shows a PORT 6 pill with no line from POE Switch 2	Settled Dec 21: follow the PDF (AVB wiring in the decision log)
PDF error	POE Switch 1 labels ports 9/10 as Patti's Closet/Office WAP; the room pills say 10/9, which matches the sheet	Ignore; sheet wins
Modem link	Sheet: modem uplink Router, port WAN 1. PDF: modem LAN to router WAN, modem WAN to "TO ISP WAN"	Decide in Step 3 how the modem and ISP are written
Not on PDF	PDU8 1-3 (no uplink), TV lift (?), Lutron processors (?)	Skipped by the blank/? uplink rule
Site info only	VLAN, IP, MAC, user, password, notes; rack (AV Rack 1, 2, Top, Bottom) in Zone	Ignore; any zone starting Equipment Closet goes in the closet frame (settled Dec 21)
For Steps 4-5 (seen on the PDF)
1. Two run types: POE (orange) to WAPs and touchpanels, Network (blue) to everything else. Every switch port is the same jack, so the output's tag can't tell POE from Network; this needs a decision (possible exception to the standard).
2. Pills: switch end names the far device in a short form (MEDIA AVR, KITCHEN TP); device end reads PORT n (the switch port). Arrowhead at the device end.
3. Placement: closet frame left with modem, router, two switches in a column, closet devices in two staggered columns to their right, AVB switch at the bottom with the SIPAs outside the closet to its right. Room frames in two columns on the right. WiFi-only zones (Elevator Lobby, Service Hall, Dining Room) are small frames across the top. WiFi devices sit at the top of their room frame.
4. Switch blocks show 24-26 ports (PORT 1-26 on #1, 1-24 on #2) though both are SW-505-24P-R.
Network sheet
Done Dec 21; sheet checked by Light (Network-Diagram-Sample-Devices.xlsx). Row 1 holds the titles (IP TABLE, NETWORK TABLE), row 2 the headers, and data starts on row 3. The first row with every device column blank ends the data (the room bank column doesn't count, since it can be longer). Columns are found by header text, so their order is free, and Category, VLAN and IP are ignored. Required columns: TYPE, DEVICE NAME, NETWORK UPLINK, NETWORK PORT.
Column	Meaning
TYPE	MODEM (always NET - MODEM, acts as the main hub), HUB (router, switches, AVB switch) or DEVICE, typed by hand
DEVICE MODEL	Top line on generic blocks. For a hub, the value its block name ends in: <WORD> (<DEVICE MODEL>). Never OFE: network diagrams don't use it, so the model is always typed (CABLE BOX)
DEVICE NAME	Bottom line, and the unique key other rows uplink to (POE SWITCH 1)
ZONE DESCRIPTION	Room frame title. A zone starting EQUIPMENT CLOSET goes in the closet frame, except devices fed by the Motu (see Placement)
NETWORK UPLINK	DEVICE NAME of the hub this device plugs into. WIFI = wireless, placed in its zone with no run. Blank or ? on a DEVICE = skipped. Blank on the MODEM = main hub (also on a HUB, if a job has no modem row). ? on a HUB = still drawn with no line into it, and listed at the end
NETWORK PORT	Port number on the uplink hub. A hub fed by another hub lands on its own port 1 (as video)
POE	POE = power over ethernet run, blank = plain Network run (decided Dec 21)
• Room bank: a table on the main sheet to the right of the device table, laid out like the room frames on the drawing. The title is ROOM BANK, with the column headers LEFT and RIGHT under it. Each room is named once. The code finds the title by its text, reads each row left to right, and stops at the first row with every cell blank. A blank cell leaves that spot empty on the drawing. No dropdowns, since other people use the sheet.
• Sample values follow the PDF where Light ruled it right: AVB SWITCH #1 on POE Switch 2 port 6, SIPA 1-3 (named MUSIC STREAM 1-3 on the sheet) on Motu ports 4, 3, 2, WAP 5 on POE Switch 1 port 13, doorbells WIFI, cable boxes added (model CABLE BOX, POE Switch 2 ports 4, 5), Apple TVs split into model APPLE TV 4K and names APPLE TV 1, 2.
• The modem to router link (modem LAN to router WAN) is written as ROUTER uplink MODEM port 1 (decided Dec 23).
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
NET - ARROW	Arrow, no attributes	None	None
NET - SWITCH (SAVANT MOTU)	Unique (drawn Dec 21, tags checked)	P_PORT_IN_1	P_PORT_OUT_2-5
Tags above are the final set; Light checked the blocks Dec 21.
Every block has DEVICE_TAG (hidden), DEVICE_NAME (bottom line) and a hidden SRC_n per input. DEVICE_MODEL (top line) is on generic blocks only. Exceptions: NET - WIFI DEVICE has DEVICE_TAG and DEVICE_MODEL only; NET - WIFI and NET - ARROW have no attributes; NET - TAG has LABEL only.
Ports, signals, layers and pills
The signal comes from the output's port tag (P_<SIGNAL>_OUT_n), every tag numbered, as in the standard. The signal words are PORT (switches, router) and LAN (modem), both treated as Network. The one exception is POE: a row marked POE is stored as POE in SRC_n (FROM|PORT|POE), so NETCONNECT picks the layer from the drawing alone.
Signal	Layer
PORT	Network
LAN	Network
POE (from the POE column)	POE
A missing layer falls back to the current layer, and layers are never created.
Rules list
Goal (Light, Dec 21): the finished diagram matches 1100 Uptown Network.pdf as closely as possible, in formatting and block placement. Where a rule below is silent, follow the PDF. The sheet still wins on wiring and names.
Port edges (as the PDF; Light confirmed the blocks are drawn this way, Dec 21)
1. Switches: every port on the right edge, port 1 included. Port 1 is still the input (P_PORT_IN_1).
2. Router: WAN on the left edge, ports 1-5 on the right.
3. Modem: LAN on the left edge, WAN on the right, with TO ISP WAN and its line above the modem.
4. Port 1 and the modem are exceptions to the standard's inputs left, outputs right rule. Network only.
Names
1. Room devices: ZONE DESCRIPTION + DEVICE NAME (KITCHEN WAP 1), used for DEVICE_TAG and DEVICE_NAME. Closet devices and hubs: DEVICE NAME only.
2. Curly and straight apostrophes count as the same (Dan's Bath).
Pills
1. A NET - TAG at both ends of every run, on the run's layer.
2. Hub end: the far device's name (KITCHEN TOUCHPANEL). Device end: the hub port (PORT 8).
3. Hub to hub: each end names the other hub (ROUTER, POE SWITCH 1).
4. Modem to router: line only, no pills.
5. POE switch to Motu: pills only, no line. The switch end reads MOTU SWITCH, the Motu end reads the switch port (PORT 6).
6. Pill name overrides: a fixed list in NetCommon gives a hub model its own pill text in place of the sheet's DEVICE NAME (SAVANT MOTU = MOTU SWITCH). The block itself still shows the sheet name.
Closet placement
1. Left column, top to bottom: modem, router, then switches in sheet order.
2. Each switch's closet devices sit to its right in two staggered columns, in port order from the top, starting in the right column and alternating.
3. The Motu sits at the bottom right inside the closet frame. Its devices (SIPAs) sit just outside the frame to its right, in Motu port order from the top. The Motu model is a fixed list in NetCommon, so another model can be added later.
Room placement
1. Two columns of room frames right of the closet, as the PDF. The number of columns comes from the room bank's headers, so a bigger job can add a third.
2. Each room frame goes in its room bank spot (row and column), with frames in a row lined up at the top. A blank cell stays empty. A row where no room has anything to draw is closed up. A room missing from the bank is still drawn, below the last row by feeding switch and lowest port, and is listed at the end so a misspelled zone shows up. For each switch after the first, the first row it feeds (with no row below still fed by a switch above) starts level with the top of that switch.
3. Inside a room: WiFi devices at the top in sheet order, each with its NET - WIFI bubble on the left, then wired devices by switch and port.
4. A WiFi device goes in its zone's room frame. A zone with only WiFi devices gets a small frame in its room bank spot (the top rows, as the PDF), or above the room columns if it isn't in the bank.
5. The SIPAs use the empty left spot beside the last room (Media Room), as the PDF. If that spot is taken, the Motu and SIPAs go below the last row.
Line routing (Light OK'd Dec 21; code in NetCommon Section 4)
1. Switch to closet device: out right, one vertical, then into the device.
2. Verticals from one switch are stepped so they don't cross. Going up, the lowest port is farthest left. Going down, the lowest port is farthest right.
3. Left room column: same shape, straight across. If closet devices are in the way, the line runs above or below them and turns in the gap between the closet and the rooms.
4. Right room column: the line runs in the gap between room rows, turns in the gap between the two columns, then goes into the device.
5. One switch's lines reach the rooms in port order, top to bottom. This decides whether a line uses the gap above or below its room. A line passes through a room only when going around would cross another line, and it never touches a block.
6. Lines sharing a gap are spread evenly.
7. Router to the first switch: out right, down, into port 1 from the right.
8. Router to a lower switch: out right, back left above the first switch, down its left side, back right below it, down, into port 1 from the right.
9. Modem: a short loop on the left from LAN to the router's WAN, no pills. The WAN line leaves the right side, goes up, and runs back left to TO ISP WAN.
10. Motu: pills only on its uplink. To the SIPAs, out right, one vertical just outside the closet frame, then in.
11. WiFi device to its NET - WIFI bubble: a short straight line on the Network layer, no pills.
12. Arrows: a NET - ARROW at both ends of every line, WiFi, modem and TO ISP WAN lines included, on the line's layer with the tip at the line's end. A line stops 1/2" short of a port's justification point, and its pill starts 3 1/2" from that point. The Motu uplink has no line, so no arrows.
Row checks (the row is skipped and listed at the end)
1. The uplink name isn't on the sheet as a hub or modem.
2. The port isn't on that hub, or another row already uses it.
3. A device is on a switch's port 1, which is kept for the uplink.
4. A hub's block isn't in the drawing, or its model holds /.
5. The name is a duplicate, or a name or model holds | or ;.
6. A DEVICE with a blank or ? uplink is skipped without being listed.
7. A row whose DEVICE MODEL starts with LUTRON is always skipped without being listed, even with an uplink. The start word is a fixed list in NetCommon. The Savant Lutron LEAP Bridge starts with SAVANT, so it is drawn, as on the PDF.
8. A HUB whose uplink is ? is still drawn, with no line into it, and is listed at the end. A blank uplink on a HUB isn't listed.
9. TYPE isn't MODEM, HUB or DEVICE, or DEVICE NAME is blank.
10. A HUB has no DEVICE MODEL, or a DEVICE has no ZONE DESCRIPTION.
11. The port is blank or isn't a whole number, on a row with an uplink.
12. A hub's uplink is itself.
13. The block for a MODEM, DEVICE or WiFi device isn't in the drawing, or a row with an uplink has a block with no input 1.
14. The hub that feeds the row was skipped.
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
Dec 21	Standard	Blank or ? uplink rule added to Visio Diagram Block and Naming Standards (Undecided uplinks), with Light's note that some blank-uplink devices may still need drawing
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
Dec 21	Standard	Generic hub rule (same ports on every model = one generic block with its own TYPE) added to Visio Diagram Block and Naming Standards, from the modem block
Dec 21	Goal	The output matches 1100 Uptown Network.pdf as closely as possible, with the same formatting and block placement
Dec 21	POE layer	POE runs use the template layer POE
Dec 21	Pills	One at each end: the switch end names the device, the device end reads PORT n; hub to hub names the other hub
Dec 21	Arrowheads	None
Dec 21	Names	Room devices are zone + device name; closet devices use the device name only
Dec 21	Closet	Hubs in a left column, devices staggered in two columns in port order. The Motu is in the closet with the SIPAs just outside it at the bottom (hard-coded)
Dec 21	Rooms	Two columns (a setting), ordered by switch and port. WiFi devices go in their room; WiFi with no room frame goes above the room groups
Dec 21	Routing	Video's out, vertical, in is the starting point. Light adjusts it later to follow the PDF's placement and route around blocks
Dec 21	Row checks	Bad uplink, bad or used port, missing hub block and duplicate names are skipped and listed. Port 1 on a switch is the uplink only. SRC_n stores POE. Apostrophe styles match
Dec 21	Port edges	As the PDF, and the blocks are drawn that way: switch port 1 on the right, modem LAN left and WAN right
Dec 21	Motu uplink	No line, pills only. The switch pill reads MOTU SWITCH from a pill name list in NetCommon, not the sheet name
Dec 21	Standard	Match the example PDF as closely as possible, added to Visio Diagram Block and Naming Standards
Dec 21	Room order	Optional ROOM ORDER column on the sheet sets each room frame's position, so the layout can match the PDF. Blank = port order
Dec 21	Room bank	A ROOM BANK list on the main sheet (moved there by Light) names each room once, in order, and every device with that zone follows it. Replaces the ROOM ORDER column, to avoid data entry errors
Dec 21	Standard	Room bank added to Visio Diagram Block and Naming Standards as an option, not a requirement. Video doesn't need it
Dec 21	Room table	The room bank is a table with LEFT and RIGHT columns that mirrors the PDF's two columns of rooms, read left to right, row by row. A blank cell is an empty spot. No dropdowns on the sheet. Replaces the single list
Dec 21	Lutron	Lutron devices stay on the sheet but are never on the diagram, and their rooms aren't in the room bank. Replaces the earlier Lutron decision. The Savant Lutron LEAP Bridge is still drawn (on the PDF, POE Switch 2 port 11)
Dec 21	OFE	No OFE on network diagrams. NetCommon has no OFE text, and the cable boxes use the model CABLE BOX, as on the PDF
Dec 21	Code	Claude checks each change list with Light, then writes the code directly in the repo. Light commits
Dec 21	Frames	Every frame (closet, rooms, WiFi-only rooms) is a plain rectangle with square corners, not the PDF's curved, rounded or cut corners
Dec 21	Spacing	Gaps in NetGrid's settings are scaled from the PDF to the NET - DEVICE block (42" x 15")
Dec 21	Closet groups	The first switch's devices start level with the router, later ones level with their own switch. A switch moves down when the devices above it need the space
Dec 21	WiFi device text	DEVICE_MODEL on NET - WIFI DEVICE is a multiple-line attribute, so long models stack onto a second line as on the PDF
Dec 21	Room frames	More space between the DEVICE blocks and the room title (its own setting), and the left wall sits closer to the blocks
Dec 21	Standard	Stacked text added to Visio Diagram Block and Naming Standards, with the steps and code in Visio Diagram Stacked Attribute Text Primer
Dec 21	Routing	A line may pass through a room only when going around would cross another line, and it never touches a block (Kitchen WAP through Guest Bed, as the PDF)
Dec 21	Routing	The ten line routing rules above are settled. Turns go in the gap between the closet and the rooms, not just inside a frame as some do on the PDF
Dec 21	Frames	NETGRID tags each frame (FRAME and its title) so NETCONNECT can find the gaps. A diagram drawn before NetGrid Change 3 needs NETGRID run again
Dec 22	Room rows	The batch of rooms fed by the next switch starts level with the top of that switch, as the PDF, so its lines can run below the closet devices in port order
Dec 22	POE text	The NETWORK word on a device fed by POE goes on the POE layer (orange), as the PDF
Dec 22	Motu lines	The verticals to the SIPAs run 5" outside the closet frame instead of on its edge. The frame keeps its size. Differs from the PDF
Dec 22	Room rows	The first wired row sits 14" below the WiFi-only rooms, so the Guest Bed WAP line runs straight under UPS 1
Dec 22	WiFi lines	NETCONNECT joins each NET - WIFI DEVICE to the NET - WIFI bubble on its left with a short line on the Network layer. No arrowheads or pills
Dec 22	Standard	Line order and room rows (port order, and rooms level with the next hub) added to Visio Diagram Block and Naming Standards
Dec 22	Arrow block	Lines get arrows from a filled block Light draws, NET - ARROW, inserted by NETCONNECT (not drawn by the code). Each routine has its own arrow block, as with the pills. Replaces Arrowheads: None. Every line gets one at both ends, WiFi lines included (replaces no arrowheads on WiFi lines)
Dec 22	Port gap	Lines and arrows stop 1/2" from the port attribute's justification point (a setting in NetConnect), and pills move out 1/2" to fit. WiFi lines and the TO ISP WAN text end don't change
Dec 22	Standard	Arrow block added to Visio Diagram Block and Naming Standards as an option, not a requirement
Dec 23	Undecided hub	A HUB with ? as its uplink is still drawn, with no line into it, and NETGRID now lists it at the end (NetGrid Change 4)
Open items
[x] List the network blocks already drawn (names, ports, attributes) in the block list and Network-Blocks.xlsx (Dec 21)
[x] Light confirms the port edges: as the PDF (port 1 right, modem LAN left and WAN right)
[x] Room order: room bank added to the sheet (Dec 21)
[x] Steps 1-3: extract, compare and build the network sheet (sheet checked Dec 21)
[x] Decide the layer for POE runs (signal words decided Dec 21: PORT and LAN = Network)
[x] Decide pill text and placement for network runs
[x] Settle the network routing rules with Light before any routing code (Dec 21)
