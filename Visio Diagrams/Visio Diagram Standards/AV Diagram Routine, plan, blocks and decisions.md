Audio diagram routine: plan, blocks and decisions
Dec 22, 2026 · @Light
The audio routine starts over from scratch (decided Dec 22), following Diagram Routine Build Primer with the video routine (VidCommon, VidGrid, VidConnect) as the worked model. New code goes in Visio Diagrams\Visio Diagram (AV) LSP, beside 1100 Uptown Audio.pdf, which is the reference drawing. This file replaces the Dec 18 audio plan; nothing from that plan carries over. The earlier .lsp files are in Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (AV) LSP OLD, for reference only. The cross-routine rules are in Diagram Block and Naming Standards. This file is edited from the audio project only.
Plan
Light draws the blocks, tests in AutoCAD and commits. No code is written until Light asks.
Step	What	Output	State
1	Extract the audio rows from the Steiner workbook	SteinerDHome_Audio_Extract.xlsx	Done
2	Compare against the drawing and sort differences	Not set	Not started
3	Build the routine's sheet	Not set	Not started
4	Blocks and attributes	AV-Blocks.xlsx (proposed name)	Some blocks already made; Light to list them
5	Rules list	This file (rules); AV-Blocks.xlsx (block list)	Not started
6	Code: AVCommon, AVGrid, AVConnect (proposed names)	Visio Diagram (AV) LSP	Not started
The Excel files in the Output column are not in the repo. They are in Light's local LISP Visio Diagrams folder, in this diagram's subfolder.
The old files in the OLD folder include AVCommon, AVGrid and AVConnect, so never load them in the same session as the new files.
Audio sheet
Not decided yet (Step 3).
Column	Meaning
Block list
Not decided yet (Step 4). Every name starts with AV - , one block per variation, with no visibility states. Blocks Light has already made are added here once Light lists them.
Block	Kind	Inputs	Outputs
Ports, signals, layers and pills
Not decided yet (Steps 4 and 5). The signal comes from the output's port tag, as in the standard.
Link	Signal
Signal	Layer
Pills: not decided yet.
Arrows: not decided yet (optional in the standard).
Placement: not decided yet.
Line routing: not decided yet. Light sets the rules before any routing code is written.
Files and fixed lists
Not decided yet (Step 6).
File	Holds
Decision log
Date	Topic	Decision
Dec 22	Start over	The audio routine is rebuilt from scratch. The Dec 18 plan is outdated and none of it is copied over. Some blocks are already made and may be used
Dec 22	Step 1 rows (Light)	The audio rows come from Category Consumer Audio Video, plus Steiner rows 71 (Pro Host) and 81-83 (the three SIPA-125SM-10 amps). Claude may add others that belong
Dec 22	Step 1 rows kept and dropped (confirmed by Light)	Kept nine rows: Steiner 62-65, 68, 71, 81-83. Dropped the Consumer Audio Video rows not on 1100 Uptown Audio.pdf: displays and projector (52-59), doorbells (66-67) and TV lift (69), plus empty rows. The AVB Switch (26) is also left out because it is not on the drawing
Dec 22	Step 1 columns	User, Password and MAC Address are dropped. Uplink is renamed Audio Uplink and Port is renamed Audio Port. The values under them are still the Steiner network uplinks and ports, to be replaced with the audio ones in Step 3
Open items
[ ] Light lists the AV blocks already made (block names, and port tags if they are set)
[ ] The audio examples in Diagram Block and Naming Standards come from the earlier audio build. Check them against the new decisions as they are made
