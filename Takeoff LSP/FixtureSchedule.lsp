(defun c:FixtureSchedule ( / ssContainers i cEnt cObj cName containerNames doc blocksDef dataList process-block-obj scan-nested-def defaultPath filename file count pair strRem idx parseToken token cleanMText csvEscape)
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

  ;; Function to process any individual block reference object
  (defun process-block-obj (blkObj / subName desVal descVal pkgVal housingVal ledVal driverVal tempVal wattVal lumenVal beamVal finishVal attTag attVal key prop propName propVal assign-val)
    (setq subName (vlax-get-property blkObj 'EffectiveName))
    
    ;; Initialize attributes
    (setq desVal "" descVal "" pkgVal "" housingVal "" ledVal "" driverVal "" tempVal "" wattVal "" lumenVal "" beamVal "" finishVal "")
    
    ;; Helper to assign values based on tag/property name
    (defun assign-val (tag val)
      (if (and tag val (/= val ""))
        (progn
          (setq tag (strcase tag))
          (cond
            ((wcmatch tag "*DESIG*")    (setq desVal val))
            ((wcmatch tag "*FIX_NAME*") (setq descVal val))
            ((wcmatch tag "*FIX_PKG*")  (setq pkgVal val))
            ((wcmatch tag "*HOUSING*")  (setq housingVal val))
            ((wcmatch tag "*LED*")      (setq ledVal val))
            ((wcmatch tag "*DRIVER*")   (setq driverVal val))
            ((wcmatch tag "*TEMP*")     (setq tempVal val))
            ((wcmatch tag "*WATT*")     (setq wattVal val))
            ((wcmatch tag "*LUMEN*")    (setq lumenVal val))
            ((wcmatch tag "*BEAM*")     (setq beamVal val))
            ((wcmatch tag "*FINISH*")   (setq finishVal val))
          )
        )
      )
    )

    ;; 1. Check Standard Attributes
    (if (and (vlax-property-available-p blkObj 'HasAttributes)
             (= (vla-get-hasattributes blkObj) :vlax-true))
      (foreach att (vlax-safearray->list (vlax-variant-value (vla-getattributes blkObj)))
        (assign-val (vla-get-tagstring att) (vla-get-textstring att))
      )
    )

    ;; 2. Check Dynamic Block Properties (Extracts Visibility States & Block Property Tables)
    (if (vlax-method-applicable-p blkObj 'GetDynamicBlockProperties)
      (foreach prop (vlax-safearray->list (vlax-variant-value (vla-GetDynamicBlockProperties blkObj)))
        (setq propName (vlax-get-property prop 'PropertyName))
        (setq propVal (vlax-get-property prop 'Value))
        (if propVal
          (assign-val propName
            (cond
              ((= (type propVal) 'STR) propVal)
              ((= (type propVal) 'INT) (itoa propVal))
              ((= (type propVal) 'REAL) (rtos propVal 2 2))
              (t (vl-prin1-to-string propVal))
            )
          )
        )
      )
    )
    
    ;; Build unique aggregation key (Name + Attributes, no layer)
    (setq key (strcat subName "||" desVal "||" descVal "||" pkgVal "||" housingVal "||" ledVal "||" driverVal "||" tempVal "||" wattVal "||" lumenVal "||" beamVal "||" finishVal))
    (if (assoc key dataList)
      (setq dataList (subst (cons key (1+ (cdr (assoc key dataList))))
                            (assoc key dataList)
                            dataList))
      (setq dataList (cons (cons key 1) dataList))
    )
  )

  ;; Select specific container blocks to look inside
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

      ;; Recursive function to scan block definitions
      (defun scan-nested-def (bDefName / bDef obj subName)
        (vlax-for bDef blocksDef
          (if (or (= (strcase (vla-get-name bDef)) bDefName)
                  (wcmatch (strcase (vla-get-name bDef)) (strcat "`*U*" bDefName)))
            (if (= (vla-get-IsXref bDef) :vlax-false)
              (vlax-for obj bDef
                (if (= (vla-get-ObjectName obj) "AcDbBlockReference")
                  (progn
                    (setq subName (strcase (vlax-get-property obj 'EffectiveName)))
                    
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
      
      ;; Export CSV File
      (setq defaultPath "G:\\DESIGNS by Address\\0000 0000 ### Street Fixture Takeoff.csv")
      (setq filename (getfiled "Export Block Summary CSV" defaultPath "csv" 1))
      
      (if filename
        (progn
          (setq file (open filename "w"))
          
          ;; CSV Header
          (write-line "Designation,Fixture Name,Fixture Package,Housing #,LED #,Driver Type,Color Temp,Watts,Lumen,Beam Angle,Finish,Quantity" file)
          
          (foreach pair dataList
            (if (> (cdr pair) 0)
              (progn
                (setq key (car pair))
                (setq count (itoa (cdr pair)))
                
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
                
                (setq blkName    (apply parseToken '()))
                (setq desVal     (apply parseToken '()))
                (setq descVal    (apply parseToken '()))
                (setq pkgVal     (apply parseToken '()))
                (setq housingVal (apply parseToken '()))
                (setq ledVal     (apply parseToken '()))
                (setq driverVal  (apply parseToken '()))
                (setq tempVal    (apply parseToken '()))
                (setq wattVal    (apply parseToken '()))
                (setq lumenVal   (apply parseToken '()))
                (setq beamVal    (apply parseToken '()))
                (setq finishVal  (apply parseToken '()))
                
                ;; Write CSV Row
                (write-line 
                  (strcat "\"" (csvEscape desVal) 
                          "\",\"" (csvEscape descVal) 
                          "\",\"" (csvEscape pkgVal) 
                          "\",\"" (csvEscape housingVal) 
                          "\",\"" (csvEscape ledVal) 
                          "\",\"" (csvEscape driverVal) 
                          "\",\"" (csvEscape tempVal) 
                          "\",\"" (csvEscape wattVal) 
                          "\",\"" (csvEscape lumenVal) 
                          "\",\"" (csvEscape beamVal) 
                          "\",\"" (csvEscape finishVal) 
                          "\"," count) 
                  file
                )
              )
            )
          )
          
          (close file)
          (princ (strcat "\nSuccess! Exported matching blocks to: " filename))
        )
        (princ "\nExport cancelled.")
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType FixtureSchedule to run the container-only network-enabled takeoff routine.")
(princ)