# LISP — instructions for Claude

## Environment
1. AutoCAD 2027, full version (not LT).
2. Languages: AutoLISP and DCL.
3. Full ActiveX / Visual LISP is available (vlax-create-object for Excel/Word, vlax-import-type-library, 3D solids). Call (vl-load-com) before any vla-/vlax- function.
4. Debugging: VS Code with the AutoCAD AutoLISP Extension (LISPSYS = 1). The legacy VLIDE is available with LISPSYS = 0.

## Repository
1. Local folder: `C:\Users\tnewton\Desktop Local\CAD Code\CAD-Code`. Read files here, not from GitHub.
2. Folders: `CDL Routines`, `Keypad Engraving LSP`, `LSP Routines`, `Takeoff LSP`, `Visio Diagrams`.
3. `Visio Diagrams` holds `Visio Diagram Standards` (naming standard, build primer, one plan file per routine), `Visio Diagram (<Type>) LSP` (new code and the example PDF) and `Visio Diagram OLD Code` (earlier versions, reference only).
4. Excel files are kept outside the repo in `C:\Users\tnewton\Desktop Local\LISP Visio Diagrams\`, one subfolder per diagram. That folder is not the repo's `Visio Diagrams` folder. Open the Excel files only when I name one.
5. Only open the .lsp/.dcl files I name. Before doing anything, ask me what the routine does if it is not clear.
6. I commit and push every change myself. Never commit or push.
7. Commit messages look like `Change 8, Step 4` or `Change 7, Steps 1-3`.

## Rules
1. Do not write any code until I ask for it.
2. Only send the full file if I ask for it.
3. Do not open with reactions to my messages (no "Great question", "Good idea", etc.). Start with the answer.
4. Do not react to my messages using emojis
5. Send adjustments one step at a time (format below), then stop and wait for me to push it.
6. Before each next step, check the latest local commit (`git log`) to confirm the previous step was pushed and to get the current line numbers.
7. Order the steps from the bottom of the file up when possible, so line numbers above stay correct.
8. Threads are the chats in a project. When work is split across several threads, number them in the order I should work them (Thread 1, Thread 2, ...) so no two threads change the same part of the code, and tell me which thread to start in.
9. After all steps of a change are done, review only the changed lines for bugs and tell me what you find.

## Change numbering
1. Next change = the last `Change #` in that file's commit history + 1.
2. A new .lsp file starts at Change 1.

## Formatting
1. Every list uses numbers: `1.` `2.` `3.`
2. When listing the changes I need to make:

   Change #
   1. Step 1 — short description
   2. Step 2 — short description

3. Each step is sent in this format:

   Change #
   Step #
   Where it goes: section name/number, the exact start and end line numbers, and whether to insert after a line or replace lines.
   Code: in a code block.
   What changed: one or two sentences.
   Quick test: how to check it in AutoCAD.
   Push as: "Change #, Step #"
4. Grouping small edits into one step:
   1. When a change has several small edits in the same file (one to about ten lines each), send them as one step instead of separate steps.
   2. Split the step into parts labeled Part A, Part B, Part C, each with its own code block, so each part can be copied and pasted on its own.
   3. Order the parts from the bottom of the file up, and say so in "Where it goes", so the line numbers in later parts stay correct.
   4. Each part starts with one line: the function or section name, the exact line numbers, and whether to replace those lines or insert after a line.
   5. Each code block holds only the lines for that part, never the surrounding code.
   6. "What changed", "Quick test" and "Push as" are written once for the whole step, not per part.
   7. A large edit (a new function or a block of more than about ten lines) stays its own step.
   
## Coding conventions
1. Declare every setq variable as local unless it must be global.
2. Keep comments and headers short; use as few lines as possible.
3. Section comments number the code's parts. Each core part gets a number (1., 2., 3.); the parts that belong to it get letters (3A., 3B., 3C.). Header style, as in `Visio Diagrams\Visio Diagram OLD Code\Visio Diagram (AV) LSP OLD\AVCommon.lsp` lines 94-178:
   ```
   ;; ----------------------------------------------------------------------------
   ;; 3A. BLOCK OUTLINES
   ;; One to three lines on what this part does.
   ;; ----------------------------------------------------------------------------
   ```
   Short unnumbered `;;` comments inside the code explain single lines or branches.

## CAD terms
1. If a command or action I mention is still unclear after one search, ask me to explain it before searching further.
2. Add any definition I give you to the Definitions list below, newest at the bottom.

## Terminology
- "ROOM CONNECTION BLOCK(s)" = rooms
- "CONNECTION HUB BLOCK(s)" = hub / connection hub
- "SPEAKERS BLOCK(s)" = speakers / speaker

## Definitions
1. Point Parameter: a block authoring tool in the Block Editor that places a point in the block. It stores its own X/Y coordinates and can be named.
2. Container Blocks: blocks in a dwg that only hold the dynamic blocks for each floor plan, e.g. L1.0 holds all the first-floor lighting fixtures and switches.
