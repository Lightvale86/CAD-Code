(defun c:SwitchSchedule ( / ssContainers i cEnt cObj cName containerNames doc blocksDef dataList process-block-obj scan-nested-def defaultPath filename file count pair strRem idx parseToken token cleanMText csvEscape)
  (vl-load-com)
  
  ;; Helper 1: Pure AutoLISP MText cleaner (Strips CAD formatting like \f...;, \P, {}, etc.)
  (defun cleanMText (str / i len ch inBrace inSlash res)
    (if (and str (/= str ""))
      (progn
        (setq i 1 len (strlen str) res "" inBrace nil inSlash nil)
        (while (<= i len)
          (setq ch (substr str i 1))
          (cond
            ;; Handle backslash formatting codes (\P, \L, \f...;)
            ((= ch "\\")
             (if (and (< i len) (= (strcase (substr str (1+ i) 1)) "P"))
               (progn (setq res (strcat res " ")) (setq i (1+ i))) ; Replace \P linebreaks with a space
               (if (and (< i len) (member (strcase (substr str (1+ i) 1)) '("f" "H" "W" "C" "T" "Q" "A")))
                 ;; Skip formatting tags until semi-colon ';'
                 (while (and (<= i len) (/= (substr str i 1) ";"))
                   (setq i (1+ i))
                 )
                 (setq i (1+ i)) ; Skip escaped backslash or single char code
               )
             )
            )
            ;; Skip grouping braces { }
            ((or (= ch "{") (= ch "}")) nil)
            ;; Keep standard characters
            (t (setq res (strcat res ch)))
          )
          (setq i (1+ i))
        )
        res
      )
      ""
    )
  )

  ;; Helper 2: Clean MText and properly escape double quotes for CSV (turns " into "")
  (defun csvEscape (str / i len ch res)
    (setq str (cleanMText str))
    (setq i 1 len (strlen str) res "")
    (while (<= i len)
      (setq ch (substr str i 1))
      (if (= ch "\"")
        (setq res (strcat res "\"\"")) ; Double up quotes for CSV standard
        (setq res (strcat res ch))
      )
      (setq i (1+ i))
    )
    res
  )

  (setq dataList '())

  ;; Function to process any individual block reference object looking for ROOM and SWITCH_#
  (defun process-block-obj (blkObj / subName roomVal switchVal attTag attVal dynProps prop propName propVal key)
    (setq subName (vlax-get-property blkObj 'EffectiveName))
    (setq roomVal "")
    (setq switchVal "")
    
    ;; 1. Check Traditional Attributes for ROOM and SWITCH_#
    (if (= (vla-get-hasattributes blkObj) :vlax-true)
      (foreach att (vlax-safearray->list (vlax-variant-value (vla-getattributes blkObj)))
        (setq attTag (strcase (vla-get-tagstring att)))
        (setq attVal (vla-get-textstring att))
        (cond
          ((= attTag "ROOM")     (setq roomVal attVal))
          ((= attTag "SWITCH_#") (setq switchVal attVal))
        )
      )
    )
    
    ;; 2. Fallback: Check Dynamic Block Properties if attributes were blank
    (if (or (= roomVal "") (= switchVal ""))
      (progn
        (setq dynProps (vl-catch-all-apply 'vla-GetDynamicBlockProperties (list blkObj)))
        (if (and dynProps (not (vl-catch-all-error-p dynProps)))
          (foreach prop (vlax-safearray->list (vlax-variant-value dynProps))
            (setq propName (strcase (vla-get-propertyname prop)))
            (setq propVal (vlax-get-property prop 'Value))
            (cond
              ((and (= roomVal "") (= propName "ROOM"))     (setq roomVal (vl-princ-to-string propVal)))
              ((and (= switchVal "") (= propName "SWITCH_#")) (setq switchVal (vl-princ-to-string propVal)))
            )
          )
        )
      )
    )
    
    ;; If a switch was found, add it to our tally (grouped by Switch Type and Room)
    (if (and switchVal (/= switchVal ""))
      (progn
        (setq key (strcat subName "||" switchVal "||" roomVal))
        (if (assoc key dataList)
          (setq dataList (subst (cons key (1+ (cdr (assoc key dataList))))
                                (assoc key dataList)
                                dataList))
          (setq dataList (cons (cons key 1) dataList))
        )
      )
    )
  )

  ;; Step 1: Select specific container blocks to look inside
  (princ "\nSelect container blocks to scan: ")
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
                    ;; Otherwise, process it as a switch candidate.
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
      
      ;; Step 2: Export CSV File (Default path set to G:\DESIGNS by Address)
      (setq defaultPath "G:\\DESIGNS by Address\\0000 0000 ### Switch Schedule.csv")
      (setq filename (getfiled "Export Switch Schedule CSV" defaultPath "csv" 1))
      
      (if filename
        (progn
          (setq file (open filename "w"))
          
          ;; Reordered CSV Header (Switch Type, Room, and Quantity)
          (write-line "Switch Type,Room,Quantity" file)
          
          (foreach pair dataList
            (setq key (car pair))
            (setq count (itoa (cdr pair)))
            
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
            
            (setq blkName   (apply parseToken '()))
            (setq switchVal (apply parseToken '()))
            (setq roomVal   (apply parseToken '()))
            
            ;; Write CSV Row matching Switch Type, Room, and Quantity order
            (write-line 
              (strcat "\"" (csvEscape switchVal) 
                      "\",\"" (csvEscape roomVal) 
                      "\",\"" count "\"") 
              file
            )
          )
          
          (close file)
          (princ (strcat "\nSuccess! Exported switch schedule to: " filename))
        )
        (princ "\nExport cancelled.")
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType SwitchSchedule to run the updated switch schedule takeoff routine.")
(princ)