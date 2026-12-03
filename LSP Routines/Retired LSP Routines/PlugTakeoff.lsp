(defun c:PlugTakeoff ( / ssContainers i cEnt cObj cName containerNames doc blocksDef dataList process-block-obj scan-nested-def defaultPath filename maxLen idxLoop stdItem hrItem stdCol1 stdCol2 hrCol1 hrCol2 hrCol3 stdRows hrRows pair key strRem idx parseToken token blkLayer plugVal hrVal file)
  (vl-load-com)
  
  ;; Simple Helper: Properly escape double quotes for CSV standard (turns " into "")
  (defun csvEscape (str / i len ch res)
    (if (and str (/= str ""))
      (progn
        (setq i 1 len (strlen str) res "")
        (while (<= i len)
          (setq ch (substr str i 1))
          (if (= ch "\"")
            (setq res (strcat res "\"\""))
            (setq res (strcat res ch))
          )
          (setq i (1+ i))
        )
        res
      )
      ""
    )
  )

  (setq dataList '())

  ;; Function to process any individual block reference object found inside containers
  (defun process-block-obj (blkObj / subName blkLayer plugVal hrVal attTag attVal key)
    (setq subName (vlax-get-property blkObj 'EffectiveName))
    (setq blkLayer (vla-get-layer blkObj))
    (setq plugVal "" hrVal "")
    
    ;; Extract attributes by matching exact Tag Names
    (if (= (vla-get-hasattributes blkObj) :vlax-true)
      (foreach att (vlax-safearray->list (vlax-variant-value (vla-getattributes blkObj)))
        (setq attTag (strcase (vla-get-tagstring att)))
        (setq attVal (vla-get-textstring att))
        (cond
          ((wcmatch attTag "*PLUG_TYPE*") (setq plugVal attVal))
          ((wcmatch attTag "*HR*")        (setq hrVal attVal))
        )
      )
    )
    
    ;; Build aggregation key from Layer + Plug Type + HR value
    (setq key (strcat blkLayer "||" plugVal "||" hrVal))
    
    ;; Increment aggregated count
    (if (assoc key dataList)
      (setq dataList (subst (cons key (1+ (cdr (assoc key dataList))))
                            (assoc key dataList)
                            dataList))
      (setq dataList (cons (cons key 1) dataList))
    )
  )

  ;; Step 1: Select specific container blocks to look inside
  (princ "\nSelect specific container blocks to look inside: ")
  (setq ssContainers (ssget '((0 . "INSERT"))))
  
  (if ssContainers
    (progn
      (setq containerNames '())
      (repeat (setq i (sslength ssContainers))
        (setq cEnt (ssname ssContainers (setq i (1- i))))
        (setq cObj (vlax-ename->vla-object cEnt))
        (setq cName (strcase (vlax-get-property cObj 'EffectiveName)))
        (if (not (member cName containerNames))
          (setq containerNames (cons cName containerNames))
        )
      )

      (princ "\nScanning recursively inside selected container blocks...")
      
      (setq doc (vla-get-activedocument (vlax-get-acad-object)))
      (setq blocksDef (vla-get-blocks doc))

      ;; Recursive function to scan block definitions while ignoring container blocks themselves in the count
      (defun scan-nested-def (bDefName / bDef obj subName)
        (vlax-for bDef blocksDef
          (if (or (= (strcase (vla-get-name bDef)) bDefName)
                  (wcmatch (strcase (vla-get-name bDef)) (strcat "`*U*" bDefName)))
            (if (= (vla-get-IsXref bDef) :vlax-false)
              (vlax-for obj bDef
                (if (= (vla-get-ObjectName obj) "AcDbBlockReference")
                  (progn
                    (setq subName (strcase (vlax-get-property obj 'EffectiveName)))
                    
                    ;; If the inner object is itself a container block, recurse deeper into it without counting it.
                    ;; Otherwise, process it as a plug candidate.
                    (if (member subName containerNames)
                      (scan-nested-def subName)
                      (process-block-obj obj)
                    )
                  )
                )
              )
            )
          )
        )
      )

      ;; Trigger the recursive scan for each selected container block name
      (foreach cName containerNames
        (scan-nested-def cName)
      )

      ;; Step 2: Separate data into Standard vs HR lists (Direct raw counts, no subtraction)
      (setq stdRows '())
      (setq hrRows '())
      
      (foreach pair dataList
        (setq key (car pair))
        
        ;; Helper lambda to extract tokens separated by "||"
        (setq strRem key)
        (setq parseToken
          '(lambda ()
             (if (setq idx (vl-string-search "||" strRem))
               (progn
                 (setq token (substr strRem 1 idx))
                 (setq strRem (substr strRem (+ idx 3)))
                 token
               )
               (progn
                 (setq token strRem)
                 (setq strRem "")
                 token
               )
             )
           )
        )
        
        (setq blkLayer (apply parseToken '()))
        (setq plugVal  (apply parseToken '()))
        (setq hrVal    (apply parseToken '()))
        
        (if (/= hrVal "")
          ;; HR rows: raw count N
          (setq hrRows (cons (list plugVal hrVal (itoa (cdr pair))) hrRows))
          ;; Standard rows: raw count N (no subtraction)
          (setq stdRows (cons (list plugVal (itoa (cdr pair))) stdRows))
        )
      )
      
      ;; Reverse lists to restore natural order
      (setq stdRows (reverse stdRows))
      (setq hrRows (reverse hrRows))
      
      ;; Step 3: Export CSV File Side-by-Side
      (setq defaultPath "\\\\Phtserver-db1\\users\\tnewton\\Desktop\\Automated Takeoffs\\0000 0000 ### Plug Takeoff.csv")
      (setq filename (getfiled "Export Block Summary CSV" defaultPath "csv" 1))
      
      (if filename
        (progn
          (setq file (open filename "w"))
          
          ;; Side-by-side Headers with 1-column gap in the middle
          (write-line "Standard Plug Type,Standard Quantity,,HR Plug Type,Home Run,HR Quantity" file)
          
          (setq maxLen (max (length stdRows) (length hrRows)))
          (setq idxLoop 0)
          
          (while (< idxLoop maxLen)
            (setq stdItem (if (< idxLoop (length stdRows)) (nth idxLoop stdRows) nil))
            (setq hrItem  (if (< idxLoop (length hrRows))  (nth idxLoop hrRows)  nil))
            
            (setq stdCol1 (if stdItem (strcat "\"" (csvEscape (car stdItem)) "\"") ""))
            (setq stdCol2 (if stdItem (cadr stdItem) ""))
            
            (setq hrCol1  (if hrItem  (strcat "\"" (csvEscape (nth 0 hrItem)) "\"") ""))
            (setq hrCol2  (if hrItem  (strcat "\"" (csvEscape (nth 1 hrItem)) "\"") ""))
            (setq hrCol3  (if hrItem  (nth 2 hrItem) ""))
            
            ;; Write row combining Standard side, gap comma, and HR side
            (write-line 
              (strcat stdCol1 "," stdCol2 "," "," hrCol1 "," hrCol2 "," hrCol3) 
              file
            )
            
            (setq idxLoop (1+ idxLoop))
          )
          
          (close file)
          (princ (strcat "\nSuccess! Exported side-by-side matching blocks to: " filename))
        )
        (princ "\nExport cancelled.")
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType PlugTakeoff to run the container-scan raw count side-by-side plug takeoff routine.")
(princ)