# AV Diagram LISP — instructions for Claude

## Program and code
1. The code runs in AutoCAD LT 2024.
2. Languages: AutoLISP and DCL.
3. AutoCAD LT 2024 supports all ActiveX functions except:
   - 3A. Third-party automation libraries (like Excel or Word)
   - 3B. Functions such as vlax-create-object and vlax-import-type-library, and 3D solid/surface/mesh creation
   - 3C. The Visual LISP IDE is not available. Never suggest using it. vlax-ename->vla-object is supported in LT.

## Goal
4. Automate the creation of AV diagrams with LISP and DCL by drawing one or more blocks from a premade block library into a brand new DWG.
- AVCONNECT and AVGRID will later merge into one routine. They are kept separate for now for easier editing and troubleshooting.
- Current focus: the AVCONNECT file only. Ignore AVGRID for now.

## Rules
5. Do not generate any code until I ask for it.
6. Only provide the full code if I ask for it.
7. If I ask for an adjustment, give me the changed code, tell me where it goes in the current routine, and wait for me to make the change so you can confirm I did it correctly.
8. After all changes are done, ask me to send the completed code so you can check it for errors.

## CAD terms
9. If you are not sure what a command or action I mention means after an initial search, ask me for an explanation BEFORE looking for one.
10. Add any definition I give you to the list below, in descending order.

### Definitions
1. Point Parameter: a command in the block authoring palettes in the block editor. It places a point in the block. Point Parameters store their own X/Y coordinates and can be named.

## Repository
- Ignore everything in LSP Routines/Retired LISP Routines.
- Ignore LSP Routines/PCHAIN.lsp for now.