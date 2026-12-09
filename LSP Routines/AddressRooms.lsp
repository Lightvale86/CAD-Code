;;; AddressRooms.lsp  -  ADDRESSEXPORT command
;;;
;;; Select one or more plan blocks (e.g. "L1.0", "L2.0"; click or window them). Every
;;; lighting-control address inside them (C:, S:, D:, KP:, HKP:, K:/LUM:/R: ...) is listed with
;;; the fixtures it is wired to, on the command line and in one CSV beside the drawing:
;;; <drawing>_<block>_Address_Rooms.csv for one block, <drawing>_Address_Rooms.csv for several.
;;;   Address | Room + Fixture Name            | Fixture Type
;;;   D:102.2 | GYM - 3" FIXED DOWNLIGHT       | (12) A3
;;; An address feeding several kinds of fixture gets one line per kind.
;;; Fixture type is the DESIG / LC_DESIG attribute with the count in front; fixtures with no
;;; designation (wall lights, fans) show the count only. Nothing is drawn in the plans.
;;;
;;; How an address is tied to its fixtures:
;;;  - the address block is joined by a circuit ARC to a fixture, and fixtures are chained
;;;    to each other by more arcs; every fixture reached carries a ROOM / LC_ROOM attribute.
;;;  - a keypad address (KP: / HKP:) that is not arced to anything must sit on its keypad:
;;;    its insertion point within 1" of the keypad block's insertion point. The fixtures arced
;;;    to that keypad give the room; with no fixtures the keypad's own LC_KEYPAD_ROOM is used.
;;;  - an address that reaches no fixture and no keypad is written as NOT CONNECTED and listed
;;;    in a warning at the end.
;;; Only the selected blocks' own contents are read; a block selected twice is read once, and
;;; selected blocks with no addresses (title block, other plans) are skipped. Legend samples
;;; ("D:0000") are skipped. An address found in two different blocks is warned about.

(vl-load-com)

(setq *ar-tol* 2.0)      ; arc end to block insertion point, drawing units
(setq *ar-kp-reach* 1.0)  ; keypad address insertion point to its keypad's insertion point

;; ---------- small helpers ----------
(defun ar:upper (s) (if s (strcase (vl-string-trim " " s)) ""))

(defun ar:near (a b) (< (distance (list (car a) (cadr a)) (list (car b) (cadr b))) *ar-tol*))

(defun ar:attribs (ins / e d out)
  ;; ((TAG . value) ...) of an INSERT, works for inserts inside block definitions too
  (setq e (entnext ins))
  (while (and e (= "ATTRIB" (cdr (assoc 0 (setq d (entget e))))))
    (setq out (cons (cons (ar:upper (cdr (assoc 2 d))) (vl-string-trim " " (cdr (assoc 1 d)))) out)
          e (entnext e)))
  (reverse out))

(defun ar:arc-ends (d / c r a0 a1)
  (setq c (cdr (assoc 10 d)) r (cdr (assoc 40 d)) a0 (cdr (assoc 50 d)) a1 (cdr (assoc 51 d)))
  (list (polar c a0 r) (polar c a1 r)))

;; A node is (kind point text room): kind ADDR / FIX / KP.
(defun ar:classify (ins / att pt a r)
  (setq att (ar:attribs ins) pt (cdr (assoc 10 (entget ins))))
  (cond
    ((setq a (vl-some '(lambda (p) (if (wcmatch (car p) "ADDRESS*") p)) att))
     (list 'ADDR pt (cdr a) (car a)))
    ((setq r (assoc "LC_KEYPAD_ROOM" att))
     (list 'KP pt nil (cdr r)))
    ((setq r (vl-some '(lambda (p) (if (member (car p) '("ROOM" "LC_ROOM")) p)) att))
     ;; (FIX point designation room fixture-name)
     (list 'FIX pt
           (cond ((cdr (assoc "DESIG" att))) ((cdr (assoc "LC_DESIG" att))) (""))
           (cdr r)
           (cond ((cdr (assoc "FIX_NAME" att))) ((cdr (assoc "LC_FIX_NAME" att))) (""))))))

;; Collect nodes and arc edges from a list of entity names.
(defun ar:collect (enames / nodes edges d n)
  (foreach e enames
    (setq d (entget e))
    (cond
      ((and (= "INSERT" (cdr (assoc 0 d))) (= 1 (cdr (assoc 66 d))))
       (if (setq n (ar:classify e)) (setq nodes (cons n nodes))))
      ((= "ARC" (cdr (assoc 0 d)))
       (setq edges (cons (ar:arc-ends d) edges)))))
  (list nodes edges))

(defun ar:block-enames (name / e out)
  ;; top-level entities of a block definition (attributes stay reachable via entnext)
  (setq e (tblobjname "BLOCK" name))
  (while (setq e (entnext e))
    (if (/= "ATTRIB" (cdr (assoc 0 (entget e)))) (setq out (cons e out))))
  (reverse out))

(defun ar:ss->list (ss / i out)
  (if ss (repeat (setq i (sslength ss)) (setq out (cons (ssname ss (setq i (1- i))) out))))
  out)

;; ---------- walking the arcs ----------
(defun ar:node-at (pt nodes)
  (vl-some '(lambda (n) (if (ar:near pt (cadr n)) n)) nodes))

(defun ar:fixtures-from (start nodes edges / todo seen fix p q n)
  ;; breadth-first over arc ends; passes through fixtures and bare arc joints,
  ;; stops at other addresses and keypads. Returns the fixture nodes reached.
  (setq todo (list start) seen (list start))
  (while todo
    (setq p (car todo) todo (cdr todo))
    (foreach ed edges
      (setq q (cond ((ar:near p (car ed)) (cadr ed)) ((ar:near p (cadr ed)) (car ed))))
      (if (and q (not (vl-some '(lambda (s) (ar:near s q)) seen)))
        (progn
          (setq seen (cons q seen) n (ar:node-at q nodes))
          (cond
            ((null n) (setq todo (cons q todo)))
            ((eq (car n) 'FIX)
             (setq fix (cons n fix) todo (cons q todo))))))))
  (reverse fix))

(defun ar:group (fixtures / groups key g)
  ;; -> ((room name desig count) ...) in the order first reached
  (foreach f fixtures
    (setq key (list (cadddr f) (nth 4 f) (caddr f)))
    (if (setq g (assoc key groups))
      (setq groups (subst (list key (1+ (cadr g))) g groups))
      (setq groups (append groups (list (list key 1))))))
  (mapcar '(lambda (g) (append (car g) (list (cadr g)))) groups))

(defun ar:room-fix (room name)
  (cond ((and (/= "" room) (/= "" name)) (strcat room " - " name))
        ((/= "" room) room)
        ((/= "" name) name)
        ("?")))

(defun ar:fix-type (desig n)
  (strcat "(" (itoa n) ")" (if (/= "" desig) (strcat " " desig) "")))

(defun ar:touches-arc (pt edges)
  (vl-some '(lambda (ed) (or (ar:near pt (car ed)) (ar:near pt (cadr ed)))) edges))

(defun ar:kp-at (pt nodes)
  ;; the keypad block whose insertion point is within *ar-kp-reach* of pt
  (vl-some '(lambda (n) (if (and (eq (car n) 'KP) (<= (distance (list (car pt) (cadr pt)) (list (car (cadr n)) (cadr (cadr n)))) *ar-kp-reach*)) n)) nodes))

;; A row is (address ((room+fixture-name  fixture-type) ...)) - one line per kind of fixture.
(defun ar:resolve (nodes edges / out kp groups lines)
  (foreach n nodes
    (if (and (eq (car n) 'ADDR) (/= "" (caddr n)) (not (wcmatch (caddr n) "*0000*")))
      (progn
        (setq kp nil)
        (if (and (wcmatch (cadddr n) "ADDRESS*KEYPAD*") (not (ar:touches-arc (cadr n) edges)))
          (setq kp (ar:kp-at (cadr n) nodes)))
        (setq groups (ar:group (ar:fixtures-from (cadr (if kp kp n)) nodes edges)))
        (setq lines
          (if groups
            (mapcar '(lambda (g) (list (ar:room-fix (car g) (cadr g)) (ar:fix-type (caddr g) (cadddr g)))) groups)
            ;; nothing wired: keypad's own room, else not connected
            (list (list (if (and kp (/= "" (cadddr kp))) (cadddr kp) "NOT CONNECTED") ""))))
        (setq out (cons (list (caddr n) lines) out)))))
  out)

(defun ar:join (lst sep / s)
  (setq s (car lst))
  (foreach x (cdr lst) (setq s (strcat s sep x)))
  s)

;; ---------- sorting: by link then position, e.g. D:101.3 < S:101.5 < D:102.2 ----------
(defun ar:key (addr / body dot)
  (setq body (if (vl-string-search ":" addr) (substr addr (+ 2 (vl-string-search ":" addr))) addr)
        body (vl-string-trim " " body)
        dot (vl-string-search "." body))
  (if (and dot (wcmatch body "#*"))
    (list (atoi (substr body 1 dot)) (atoi (substr body (+ 2 dot))) addr)
    (list 99999 0 addr)))

(defun ar:sort (rows)
  (vl-sort rows
    '(lambda (a b / ka kb)
       (setq ka (ar:key (car a)) kb (ar:key (car b)))
       (cond ((/= (car ka) (car kb)) (< (car ka) (car kb)))
             ((/= (cadr ka) (cadr kb)) (< (cadr ka) (cadr kb)))
             (t (< (caddr ka) (caddr kb)))))))

;; ---------- output ----------
(defun ar:csv-field (s) (strcat "\"" (vl-string-subst "\"\"" "\"" s) "\""))

(defun ar:write-csv (rows base / fn f)
  (setq fn (strcat (getvar "DWGPREFIX") base "_Address_Rooms.csv"))
  (if (setq f (open fn "w"))
    (progn
      (write-line "Address,Room + Fixture Name,Fixture Type" f)
      (foreach r rows
        (foreach ln (cadr r)
          (write-line (strcat (ar:csv-field (car r)) "," (ar:csv-field (car ln)) "," (ar:csv-field (cadr ln))) f)))
      (close f)
      fn)))

;; ---------- gathering from the picked plan block ----------
(defun ar:gather-block (blkname / g res seen)
  ;; blkname is the definition the picked INSERT uses (a dynamic block's *U copy is fine)
  (setq g (ar:collect (ar:block-enames blkname)))
  (setq res (ar:resolve (car g) (cadr g)))
  ;; one row per address
  (foreach r res (if (not (assoc (car r) seen)) (setq seen (cons r seen))))
  (ar:sort seen))

(defun ar:pick-blocks (/ ss i e d defs xrefs)
  ;; -> ((definition-name . display-name) ...), each definition once
  (princ "\nSelect the plan block(s) that hold the addresses and fixtures")
  (if (setq ss (ssget '((0 . "INSERT"))))
    (repeat (setq i (sslength ss))
      (setq e (ssname ss (setq i (1- i))) d (entget e))
      (cond
        ((= 4 (logand 4 (cdr (assoc 70 (tblsearch "BLOCK" (cdr (assoc 2 d)))))))
         (setq xrefs (1+ (cond (xrefs) (0)))))
        ((not (assoc (cdr (assoc 2 d)) defs))
         (setq defs (cons (cons (cdr (assoc 2 d)) (ar:display-name e)) defs))))))
  (if xrefs (princ (strcat "\n" (itoa xrefs) " xref(s) skipped - open the xref drawing and run it there.")))
  (reverse defs))

(defun ar:display-name (ins / n)
  (setq n (vl-catch-all-apply 'vla-get-EffectiveName (list (vlax-ename->vla-object ins))))
  (if (vl-catch-all-error-p n) (cdr (assoc 2 (entget ins))) n))

(defun ar:safe-file (s / out ch)
  (setq out "")
  (foreach c (vl-string->list s)
    (setq ch (chr c) out (strcat out (if (wcmatch ch "[<>:\"/\|?`*]") "_" ch))))
  out)

(defun ar:report (rows)
  (foreach r rows
    (foreach ln (cadr r)
      (princ (strcat "\n  " (car r) "  |  " (car ln) "  |  " (cadr ln))))))

(defun ar:dupes (rows / seen out)
  ;; addresses that appear more than once across the selected blocks
  (foreach r rows
    (if (member (car r) seen)
      (if (not (member (car r) out)) (setq out (cons (car r) out)))
      (setq seen (cons (car r) seen))))
  (reverse out))

;; ---------- export ----------
;; blocks: ((definition-name . display-name) ...)  -> CSV path, or nil if it could not be written
(defun ar:export (blocks / rows r used dup base csv skipped)
  (setq skipped 0)
  (foreach b blocks
    (setq r (ar:gather-block (car b)))
    (if r
      (progn
        (princ (strcat "\n" (itoa (length r)) " addresses in \"" (cdr b) "\""))
        (setq rows (append rows r) used (cons (cdr b) used)))
      (setq skipped (1+ skipped))))
  (if (> skipped 0)
    (princ (strcat "\n" (itoa skipped) " selected block(s) with no addresses skipped.")))
  (if (null rows)
    (progn (princ "\nNothing to export.") nil)
    (progn
      (setq rows (ar:sort rows))
      (ar:report rows)
      (if (setq dup (ar:dupes rows))
        (princ (strcat "\nWARNING - address used in more than one block: " (ar:join dup ", "))))
      (if (setq dup (vl-remove nil (mapcar '(lambda (x) (if (= "NOT CONNECTED" (car (car (cadr x)))) (car x))) rows)))
        (princ (strcat "\nWARNING - not connected (no arc, and not within 1\" of a keypad's insertion point): "
                       (ar:join dup ", "))))
      ;; one block: <dwg>_<block>_Address_Rooms.csv, several: <dwg>_Address_Rooms.csv
      (setq base (vl-filename-base (getvar "DWGNAME")))
      (if (= 1 (length used)) (setq base (strcat base "_" (ar:safe-file (car used)))))
      (if (setq csv (ar:write-csv rows base))
        (princ (strcat "\nSaved " csv))
        (princ "\nCould not write the CSV - is it open in Excel? Close it and run again."))
      csv)))

;; ---------- command ----------
(defun c:ADDRESSEXPORT (/ blocks)
  (if (setq blocks (ar:pick-blocks))
    (ar:export blocks)
    (princ "\nNo blocks selected."))
  (princ))

;; scripted use: (ar:export-blocks '("L1.0" "L2.0"))
(defun ar:export-blocks (names)
  (ar:export (mapcar '(lambda (n) (cons n n)) names)))

(princ "\nADDRESSEXPORT loaded: select the plan block(s) to list their addresses, rooms and fixtures.")
(princ)
