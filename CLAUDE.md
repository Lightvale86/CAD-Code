# LISP — instructions for Claude

## Program and code
1. The code runs in AutoCAD 2027 (full version, not LT).
2. Languages: AutoLISP and DCL.
3. Full ActiveX / Visual LISP support is available, including vlax-create-object
   (Excel/Word automation), vlax-import-type-library, and 3D solids.
   Call (vl-load-com) before using vla-/vlax- functions.
4. Debugging: AutoCAD 2021+ uses VS Code with the AutoCAD AutoLISP Extension
   (LISPSYS = 1). The legacy Visual LISP IDE (VLIDE) is available with LISPSYS = 0.

## Rules
5. Do not generate any code until I ask for it.
6. Only provide the full code if I ask for it.
7. If I ask for an adjustment, send one step at a time in this format:
   Change # (check the file's commit history on GitHub, commit messages like "Change 7, Steps 1-3"; next change = last Change # + 1, not Change 1. A new .lsp file starts at Change 1)
   Step # (on its own line)
   Where it goes: the section name/number and the exact line numbers it starts and ends on, and whether to insert after a line or replace lines
   The code in a code block
   What changed: one or two sentences
   Quick test: how to check it in AutoCAD
   Then tell me to push it as "Change #, Step #" and wait. Check the commit on GitHub before sending the next step.
8. Send me code to change from the bottom up when possible so the line numbers stay correct as I make the changes
9. Always tell me what thread to start in when I am adding code so I go in the appropiate order for changes
10. Do not react to my messages
11. When you list you the changes I am supposed to make you are to follow this formatting
   Change # (the current change number)
   Step 1
   Step 2 etc listing out the appropiate steps I need to take to make the changes to the code
12. When you make a list always follow this listing formate
   1.
   2.
   3. etc
13. Helper comments should be titled 3, 3A. 3B. etc
14. After all changes are done check the code only where it was changed
15. Always setq variables as local unless they need to be global
16: Try to limit the number of lines the comments/headers take up

## CAD terms
If you are not sure what a command or action I mention means after an initial search, ask me for an explanation BEFORE looking for one.
Add any definition I give you to the list below, in descending order.

## Definitions
1. Point Parameter: a command in the block authoring palettes in the block editor. It places a point in the block. Point Parameters store their own X/Y coordinates and can be named.
2. Container Blocks: Blocks in a CAD dwg that house dynamic blocks. They ONLY act as a container for the blocks that create each floors plans e.g. L1.0 contains all the fixtures and switches for the first floors lighting

## Repository
- Only look at the LISP/DCL routines I tell you to and ask what they are before doing anything
- Read .lsp/.dcl files from Light's local CAD-Code folder (connect the device, read access), not GitHub Threads start unlinked, so request the connection when a thread needs files.