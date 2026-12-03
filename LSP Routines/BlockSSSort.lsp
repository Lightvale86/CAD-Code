(defun BSSS (first dir / bss bent blist blsort1 coord clist csort); = Block Selection Set Sort
  ;; Results in sorted list of Block entity names, for further processing by other code.
  ;; 'first' = first column/row position to sort by: T/B/L/R
  ;; 'dir' = direction to sort that column/row, starting at L/R [if T/B above] or T/B [if L/R above]
  ;; Usage: (bsss "t" "l") sorts with top row first in left-to-right order, followed by rows below, also left to right.
  (setq
    blsort2 nil ; in case from prior use
    bss (ssget '((0 . "INSERT"))); = Block Selection Set by user
  ); setq
  (repeat (sslength bss); list of lists of insertion points & entity names
    (setq
      bent (ssname bss 0)
      blist
        (cons
          (list ; pair insertion point with entity name
            (cdr (assoc 10 (entget bent))); insertion point
            bent ; entity name
          ); list
          blist
        ); cons & blist
    ); setq
    (ssdel bent bss)
  ); repeat
  (setq blsort1; list sorted in one direction
    (vl-sort
      blist
      '(lambda (a b)
        (cond
          ((= (strcase first) "L") (< (caar a) (caar b))); smaller X first
          ((= (strcase first) "R") (> (caar a) (caar b))); larger X first
          ((= (strcase first) "B") (< (cadar a) (cadar b))); smaller Y first
          ((= (strcase first) "T") (> (cadar a) (cadar b))); larger Y first
        ); cond
      ); lambda
    ); vl-sort
  ); setq
  (while blsort1 ; still something left
    (setq
      coord ; relevant coordinate of first item determining column/row
        (cond
          ((wcmatch (strcase first) "L,R") (caaar blsort1)); X of first item
          ((wcmatch (strcase first) "B,T") (cadaar blsort1)); Y of first item
        ); cond
      clist (list (car blsort1)); start list of those with same coordinate
      blsort1 (cdr blsort1); remove first item
    ); setq
    (while
      (and
        blsort1 ; still something left
        (equal 
          (cond
            ((wcmatch (strcase first) "L,R") (caaar blsort1)); X of next item
            ((wcmatch (strcase first) "B,T") (cadaar blsort1)); Y of next item
          ); cond
          coord ; at same coordinate
          1e-4 ; precision [edit to suit]
        ); equal
      ); and
      (setq
        clist (cons (car blsort1) clist); add to list with same coordinate
        blsort1 (cdr blsort1); remove from overall list
      ); setq
    ); while
    (setq
      csort ; those at same coordinate sorted in secondary direction
      (vl-sort
        clist
        '(lambda (a b)
          (cond
            ((= (strcase dir) "L") (< (caar a) (caar b))); smaller X first
            ((= (strcase dir) "R") (> (caar a) (caar b))); larger X first
            ((= (strcase dir) "B") (< (cadar a) (cadar b))); smaller Y first
            ((= (strcase dir) "T") (> (cadar a) (cadar b))); larger Y first
          ); cond
        ); lambda
      ); vl-sort
      blsort2 (append blsort2 csort); add sorted sub-list to cumulative list sorted in 2 directions
    ); setq
  ); while
  (setq blsort2 (mapcar 'cadr blsort2)); strip insertion points, leave only entity names
); defun