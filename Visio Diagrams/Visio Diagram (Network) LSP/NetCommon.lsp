;; NetCommon.lsp: network settings and shared functions used by NetGrid and NetConnect.
;; Sections are grouped by the commands that call them.

(vl-load-com)
(setq *ND:LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the network commands, grouped by who reads them.
;; ----------------------------------------------------------------------------
;; NetGrid and NetConnect
(setq *ND:PREFIX* "NET") ; Every block name is "<PREFIX> - <WORD>" (ND:BlockName)
;; Device type -> block word (ALL CAPS). Hubs are found by DEVICE MODEL (ND:HubBlock).
(setq *ND:BLOCKS*
  '(
    ("MODEM"       . "MODEM")
    ("DEVICE"      . "DEVICE")
    ("WIFI DEVICE" . "WIFI DEVICE") ; a DEVICE row whose uplink is WIFI
    ("WIFI"        . "WIFI")        ; bubble beside each WiFi device
   )
)
(setq *ND:PILL-WORD* "TAG")    ; Pill block word (NET - TAG) at each end of a run
(setq *ND:INFO-APP* "NETGRID") ; Xdata app on placed blocks: (type location), read by NetConnect
;; Signal word (SRC_n's third part) -> template layer. Missing layers use the current layer.
(setq *ND:SIGNAL-LAYERS*
  '(
    ("PORT" . "Network") ; switch and router outputs
    ("LAN"  . "Network") ; modem output
    ("POE"  . "POE")     ; rows marked POE on the sheet, in place of the output tag's word
   )
)
;; Hub models drawn as the AVB switch: bottom right of the closet, devices outside the
;; frame, and pills with no line on the uplink.
(setq *ND:AVB-MODELS* '("SAVANT MOTU"))

;; NetGrid only
(setq *ND:HEADER-ROW* 2) ; Row 1 holds table titles; headers on row 2, data from row 3
(setq *ND:NEED-COLS* '("TYPE" "DEVICE NAME" "NETWORK UPLINK" "NETWORK PORT")) ; warned when missing
(setq *ND:BANK-TITLE* "ROOM BANK")         ; Title over the room table; its column headers sit one row below
(setq *ND:CLOSET-NAME* "EQUIPMENT CLOSET") ; Closet frame title; zones starting with it go in the closet
(setq *ND:WIFI-UPLINK* "WIFI")             ; NETWORK UPLINK of a wireless device
(setq *ND:POE-MARK* "POE")                 ; POE column value, and the signal stored in SRC_n
(setq *ND:SKIP-MODELS* '("LUTRON"))        ; Models starting with these are never drawn or listed

;; NetConnect only
(setq *ND:XDATA-APP* "NETCONNECT") ; Xdata app that tags NETCONNECT lines and pills
;; Hub model -> pill text used in place of its DEVICE NAME
(setq *ND:PILL-NAMES* '(("SAVANT MOTU" . "MOTU SWITCH")))

;; ----------------------------------------------------------------------------
;; 2. SHARED BY ALL NETWORK COMMANDS
;; Layer fallback, block names and handles. Called by NetGrid, NetConnect
;; and the sections below.
;; ----------------------------------------------------------------------------
;; Returns name if that layer is in the drawing, otherwise the current layer.
(defun ND:LayerOrCurrent (name)
  (if (and name (tblsearch "LAYER" name))
    name
    (getvar "CLAYER")))

;; Effective block name of an INSERT ename, in capitals.
(defun ND:EffName (ename)
  (strcase (vla-get-EffectiveName (vlax-ename->vla-object ename))))

;; Handle string of an ename.
(defun ND:Handle (ename)
  (cdr (assoc 5 (entget ename))))

;; Ename for a saved handle, or nil when the handle is nil or the entity is deleted.
(defun ND:LiveEnt (handle / e)
  (if (and handle (setq e (handent handle)) (entget e)) e))

;; Full block name for a word: "DEVICE" -> "NET - DEVICE".
(defun ND:BlockName (word)
  (strcat (strcase *ND:PREFIX*) " - " (strcase word)))

;; Block in the drawing named "NET - <WORD> (<MODEL>)" for model, or nil.
;; Plain string compares, since # . * ? are wildcards in wcmatch.
(defun ND:HubBlock (model / pre end blk name hit)
  (if (and model (/= (setq model (strcase (vl-string-trim " \t" model))) ""))
    (progn
      (setq pre (strcat (strcase *ND:PREFIX*) " - ")
            end (strcat "(" model ")"))
      ;; tblnext rewinds on the first pass only (blk is still nil)
      (while (and (not hit) (setq blk (tblnext "BLOCK" (not blk))))
        (setq name (strcase (cdr (assoc 2 blk))))
        (if (and (> (strlen name) (+ (strlen pre) (strlen end)))
                 (= (substr name 1 (strlen pre)) pre)
                 (= (substr name (1+ (- (strlen name) (strlen end)))) end))
          (setq hit (cdr (assoc 2 blk)))))))
  hit)

;; ----------------------------------------------------------------------------
;; 2A. COMMAND START AND END
;; Shared error handler and undo mark. The calling command must declare
;; olderr and markStarted as locals; these helpers set and read them.
;; ----------------------------------------------------------------------------
;; Saves *error*, installs ND:CmdError and starts an undo mark.
(defun ND:StartCmd (cmdName)
  (setq olderr   *error*
        *ND:CMD* cmdName
        *error*  ND:CmdError)
  (vla-StartUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
  (setq markStarted T))

;; Ends the open undo mark, restores *error*, and prints the error unless cancelled.
(defun ND:CmdError (msg)
  (if markStarted
    (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object))))
  (setq markStarted nil
        *error*     olderr)
  (if (not (member msg '("Function cancelled" "quit / exit abort")))
    (princ (strcat "\n" *ND:CMD* " Error: " msg)))
  (princ))

;; Ends the undo mark and restores *error*. Does nothing if ND:StartCmd never ran.
(defun ND:EndCmd ()
  (if markStarted
    (progn
      (vla-EndUndoMark (vla-get-ActiveDocument (vlax-get-acad-object)))
      (setq markStarted nil
            *error*     olderr))))

;; ----------------------------------------------------------------------------
;; 3. SHARED BY NETGRID AND NETCONNECT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 3A. PORT READING
;; ND:ParseTag splits a port tag P_<SIGNAL>_IN_n / P_<SIGNAL>_OUT_n.
;; ND:BuildBlockCache returns an inserted block's ports as (side num signal pt tag), pt in WCS.
;; ----------------------------------------------------------------------------
;; ("OUT" 9 "PORT") for "P_PORT_OUT_9", or nil when tag is not a numbered port.
;; Underscores in the signal become spaces.
(defun ND:ParseTag (tag / p num rest side)
  (setq tag (strcase tag)
        p   (vl-string-position (ascii "_") tag nil T)) ; last underscore
  (if p
    (setq num  (substr tag (+ p 2))
          rest (substr tag 1 p)
          side (cond ((wcmatch rest "P_?*_IN") "IN")
                     ((wcmatch rest "P_?*_OUT") "OUT"))))
  (if (and side
           (/= num "")
           (= (vl-string-trim "0123456789" num) "")
           (> (atoi num) 0))
    (list side
          (atoi num)
          (vl-string-translate "_" " " (substr rest 3 (- (strlen rest) 3 (strlen side)))))))

;; Ports of one INSERT: ("OUT" 9 "PORT" pt "P_PORT_OUT_9") per port tag, in attribute order.
(defun ND:BuildBlockCache (ename / obj att tag port ad pt ports)
  (setq obj (vlax-ename->vla-object ename))
  (if (= :vlax-true (vla-get-HasAttributes obj))
    (foreach att (vlax-invoke obj 'GetAttributes)
      (setq tag (strcase (vla-get-TagString att)))
      (if (setq port (ND:ParseTag tag))
        (setq ad (entget (vlax-vla-object->ename att))
              ;; Left/baseline uses the insertion point; other justifications use the alignment point
              pt (cdr (assoc (if (and (member (cdr (assoc 72 ad)) '(nil 0))
                                      (member (cdr (assoc 74 ad)) '(nil 0))) 10 11) ad))
              ports (cons (append port (list (trans pt (cdr (assoc 210 ad)) 0) tag))
                          ports)))))
  (reverse ports))

;; ----------------------------------------------------------------------------
;; 3B. POLYLINE
;; Draws a lightweight polyline through WCS points on layerName, color ByLayer.
;; ----------------------------------------------------------------------------
(defun ND:CreateLWPolyline (space pts layerName / flatPts sa pline)
  (if pts
    (progn
      ;; Flatten 3D WCS points into the 2D X/Y safearray AddLightWeightPolyline needs
      (setq flatPts (apply 'append (mapcar '(lambda (p) (list (car p) (cadr p))) pts)))
      (setq sa (vlax-make-safearray vlax-vbDouble (cons 0 (1- (length flatPts)))))
      (vlax-safearray-fill sa flatPts)
      (setq pline (vla-AddLightWeightPolyline space sa))
      (vla-put-Layer pline layerName)
      (vla-put-Color pline acByLayer)
      pline)))

;; ----------------------------------------------------------------------------
;; 3C. XDATA HELPERS
;; Write, read and delete-by-tag for any xdata app name. Strings only (1000).
;; Locals start with xd so they never hide a variable the caller's testFn uses.
;; ----------------------------------------------------------------------------
;; Replaces app's xdata on ename with strings. An empty list clears it.
(defun ND:PutXdata (ename app strings)
  (regapp app) ; returns nil if already registered, which is fine
  (entmod
    (append (entget ename)
            (list (list -3 (cons app (mapcar '(lambda (s) (cons 1000 s)) strings)))))))

;; Returns app's 1000 strings on ename in order, or nil when untagged.
(defun ND:GetXdataStrings (ename app)
  (mapcar 'cdr
          (vl-remove-if-not '(lambda (g) (= (car g) 1000))
                            (cdr (assoc app (cdr (assoc -3 (entget ename (list app)))))))))

;; Deletes every polyline or block tagged under app whose string list makes testFn
;; return non-nil. Locked-layer lines are skipped. Returns the number deleted.
(defun ND:DeleteTagged (xdApp xdTest / xdSS xdI xdE xdN)
  (setq xdN 0)
  (if (setq xdSS (ssget "_X" (list '(0 . "LWPOLYLINE,INSERT") (list -3 (list xdApp)))))
    (progn
      (setq xdI 0)
      (repeat (sslength xdSS)
        (setq xdE (ssname xdSS xdI))
        (if (and (apply xdTest (list (ND:GetXdataStrings xdE xdApp)))
                 (not (vl-catch-all-error-p
                        (vl-catch-all-apply 'vla-Delete
                          (list (vlax-ename->vla-object xdE))))))
          (setq xdN (1+ xdN)))
        (setq xdI (1+ xdI)))))
  xdN)

;; ----------------------------------------------------------------------------
;; 3D. BLOCK BOX
;; Box of one INSERT as ((minX minY) (maxX maxY)) in WCS, or nil.
;; GetBoundingBox only; blocks are never exploded (few or no dynamic blocks).
;; ----------------------------------------------------------------------------
(defun ND:BlockBox (ename / mn mx)
  (if (not (vl-catch-all-error-p
             (vl-catch-all-apply 'vla-GetBoundingBox
               (list (vlax-ename->vla-object ename) 'mn 'mx))))
    (progn
      (setq mn (vlax-safearray->list mn)
            mx (vlax-safearray->list mx))
      (list (list (car mn) (cadr mn)) (list (car mx) (cadr mx))))))

;; ----------------------------------------------------------------------------
;; 4. NETGRID AND NETCONNECT INPUT
;; ----------------------------------------------------------------------------

;; ----------------------------------------------------------------------------
;; 4A. LOOKUPS
;; Signal -> layer, TYPE -> full block name, whole numbers.
;; ----------------------------------------------------------------------------
(defun ND:LayerForSignal (sig)
  (ND:LayerOrCurrent (cdr (assoc (strcase (if sig sig "")) *ND:SIGNAL-LAYERS*))))

;; Full block name for a TYPE ("DEVICE" -> "NET - DEVICE"), or nil when not listed.
(defun ND:BlockFor (kind / w)
  (if (setq w (cdr (assoc (strcase (if kind kind "")) *ND:BLOCKS*)))
    (ND:BlockName w)))

;; Whole number above 0 from text, or nil.
(defun ND:PosInt (s / n)
  (if (and s (setq n (distof s 2)) (> n 0) (equal n (fix n) 1e-9)) (fix n)))

;; ----------------------------------------------------------------------------
;; 4B. WORKBOOK READER
;; ND:ReadWorkbook picks an xlsx, lists its sheets, asks which diagram sheet to
;; use and reads it through Excel (one COM call). Returns (sheetName bank row ...); a
;; row is (rowNum ("HEADER" . "value") ...), bank is from ND:RoomBank (nil without one).
;; Read cells with ND:Col. Returns nil on cancel or error. Excel is always closed.
;; ----------------------------------------------------------------------------
;; s with curly apostrophes made straight, so DAN'S BATH matches however it was typed.
;; Codes are Unicode (LISPSYS 1), then the older ANSI ones.
(defun ND:Straight (s / codes)
  (setq codes (vl-string->list s))
  (foreach c '(8216 8217 145 146) (setq codes (subst 39 c codes)))
  (vl-list->string codes))

;; One cell variant as a trimmed string. Whole numbers lose the ".0".
(defun ND:CellStr (v)
  (setq v (vlax-variant-value v))
  (cond
    ((= (type v) 'STR) (vl-string-trim " \t" (ND:Straight v)))
    ((and (numberp v) (< (abs v) 2147483647) (equal v (fix v) 1e-9)) (itoa (fix v)))
    ((numberp v) (vl-princ-to-string v))
    (T "")))

;; Used cells of ws as (rowNum "cell" ...) per row, or nil when empty.
(defun ND:SheetCells (ws / rng v r out)
  (setq rng (vlax-get-property ws 'UsedRange)
        v   (vlax-variant-value (vlax-get-property rng 'Value2))
        r   (vlax-get rng 'Row))
  ;; A single used cell is not an array: no data
  (if (= (type v) 'SAFEARRAY)
    (foreach row (vlax-safearray->list v)
      (setq out (cons (cons r (mapcar 'ND:CellStr row)) out)
            r   (1+ r))))
  (vlax-release-object rng)
  (reverse out))

;; n items of lst from position i (0 = first), fewer at the end of lst.
(defun ND:Slice (lst i n / out)
  (repeat i (setq lst (cdr lst)))
  (repeat n
    (if lst
      (setq out (cons (car lst) out)
            lst (cdr lst))))
  (reverse out))

;; (rowNum . column) of the room bank title, or nil. Column 0 is the first used column.
(defun ND:BankSpot (cells / c hit)
  (foreach r cells
    (if (and (not hit)
             (setq c (vl-position *ND:BANK-TITLE* (mapcar 'strcase (cdr r)))))
      (setq hit (cons (car r) c))))
  hit)

;; Room bank as (("ROOM" "ROOM") ...), one list per row, "" for an empty spot, in capitals.
;; One column per header under the title; the first row with every cell blank ends it.
(defun ND:RoomBank (cells spot / n names bank done)
  (if spot
    (foreach r cells
      (cond
        ((or done (<= (car r) (car spot))))
        ;; Column headers (LEFT, RIGHT): count them up to the first blank
        ((not n)
         (setq n (cond ((vl-position "" (ND:Slice (cdr r) (cdr spot) (length r))))
                       ((- (length (cdr r)) (cdr spot))))))
        ((not (vl-remove "" (setq names (ND:Slice (cdr r) (cdr spot) n)))) (setq done T))
        (T (setq bank (cons (mapcar 'strcase names) bank))))))
  (reverse bank))

;; Device rows by header (in capitals), from the columns left of the room bank only. Rows above
;; the headers are ignored, the first row with those columns blank ends the data, and missing
;; headers in need are warned.
(defun ND:SheetRows (cells spot name need / r row hdrs rows done)
  (foreach line cells
    (setq r   (car line)
          row (if spot (ND:Slice (cdr line) 0 (cdr spot)) (cdr line)))
    (cond
      (done)
      ((< r *ND:HEADER-ROW*))
      ((= r *ND:HEADER-ROW*) (setq hdrs (mapcar 'strcase row)))
      ((not (vl-remove "" row)) (setq done T))
      (T (setq rows (cons (cons r (mapcar 'cons hdrs row)) rows)))))
  (foreach h need
    (if (not (member h hdrs))
      (princ (strcat "\nWarning: sheet " name " has no " h " column."))))
  (reverse rows))

;; Sheet names of wb in tab order.
(defun ND:SheetNames (wb / names)
  (vlax-for ws (vlax-get-property wb 'Worksheets)
    (setq names (cons (vlax-get-property ws 'Name) names)))
  (reverse names))

;; Lists the sheets and returns the picked name; one sheet is used without asking. nil on cancel.
(defun ND:PickSheet (names / i n)
  (if (cdr names)
    (progn
      (setq i 0)
      (foreach s names (princ (strcat "\n  " (itoa (setq i (1+ i))) ". " s)))
      ;; Enter returns nil (cancel); initget 6 refuses zero and negatives
      (while (progn
               (initget 6)
               (and (setq n (getint (strcat "\nDiagram sheet number (1-" (itoa i) "): ")))
                    (> n i)))
        (princ "\nNo sheet with that number."))
      (if n (nth (1- n) names)))
    (car names)))

;; Picked sheet as (name bank row ...), or nil on cancel.
(defun ND:ReadPicked (wb / name ws cells spot)
  (if (setq name (ND:PickSheet (ND:SheetNames wb)))
    (progn
      (setq ws    (vlax-get-property (vlax-get-property wb 'Worksheets) 'Item name)
            cells (ND:SheetCells ws)
            spot  (ND:BankSpot cells))
      (vlax-release-object ws)
      (cons name (cons (ND:RoomBank cells spot)
                       (ND:SheetRows cells spot name *ND:NEED-COLS*))))))

(defun ND:ReadWorkbook (/ path xl wb res)
  (if (setq path (getfiled "Select network workbook" "" "xlsx" 0))
    (if (not (setq xl (vlax-create-object "Excel.Application")))
      (princ "\nCould not start Excel.")
      (progn
        ;; Own Excel instance, so quitting it never closes the user's workbooks
        (vlax-put-property xl 'DisplayAlerts :vlax-false)
        (setq wb (vl-catch-all-apply 'vlax-invoke-method
                   (list (vlax-get-property xl 'Workbooks) 'Open path 0 :vlax-true)))
        (if (vl-catch-all-error-p wb)
          (progn
            (setq wb nil)
            (princ (strcat "\nCould not open " path)))
          (progn
            (setq res (vl-catch-all-apply 'ND:ReadPicked (list wb)))
            (if (vl-catch-all-error-p res)
              (progn
                (princ (strcat "\nError reading the workbook: " (vl-catch-all-error-message res)))
                (setq res nil)))))
        ;; Close without saving, quit and release in reverse order
        (if wb
          (progn
            (vl-catch-all-apply 'vlax-invoke-method (list wb 'Close :vlax-false))
            (vlax-release-object wb)))
        (vl-catch-all-apply 'vlax-invoke-method (list xl 'Quit))
        (vlax-release-object xl)
        (gc))))
  res)

;; Trimmed text under header hdr (ALL CAPS) in row, "" when blank or missing.
(defun ND:Col (row hdr) (cond ((cdr (assoc hdr (cdr row)))) ("")))

;; Last line: set only when the whole file has loaded
(setq *ND:LOADED* T)
