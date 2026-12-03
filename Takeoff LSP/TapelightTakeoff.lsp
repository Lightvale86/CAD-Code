(defun c:TapelightTakeoff ( / cleanMText xmlEscape splitKey getDynLength ssContainers i cEnt cObj cName containerNames
                           doc blocksDef blockDict scan-nested-def dataList process-block-obj
                           defaultPath filename file sortedGroups curRoom roomItems pair tokens fixName roomStr lengthVal grp)
  (vl-load-com)

  ;; Helper 1: Clean MText
  (defun cleanMText (str / i len ch res)
    (if (and str (/= str ""))
      (progn
        (setq i 1 len (strlen str) res "")
        (while (<= i len)
          (setq ch (substr str i 1))
          (cond
            ((= ch "\\")
             (if (and (< i len) (= (strcase (substr str (1+ i) 1)) "P"))
               (progn (setq res (strcat res " ")) (setq i (1+ i)))
               (if (and (< i len) (member (strcase (substr str (1+ i) 1)) '("f" "H" "W" "C" "T" "Q" "A")))
                 (while (and (<= i len) (/= (substr str i 1) ";")) (setq i (1+ i)))
                 (setq i (1+ i))
               )
             )
            )
            ((or (= ch "{") (= ch "}")) nil)
            (t (setq res (strcat res ch)))
          )
          (setq i (1+ i))
        )
        res
      )
      ""
    )
  )

  ;; Helper 2: Escape XML
  (defun xmlEscape (str / i len ch res)
    (setq str (cleanMText str))
    (if (and str (/= str ""))
      (progn
        (setq i 1 len (strlen str) res "")
        (while (<= i len)
          (setq ch (substr str i 1))
          (cond
            ((= ch "&")  (setq res (strcat res "&amp;")))
            ((= ch "<")  (setq res (strcat res "&lt;")))
            ((= ch ">")  (setq res (strcat res "&gt;")))
            ((= ch "\"") (setq res (strcat res "&quot;")))
            ((= ch "'")  (setq res (strcat res "&apos;")))
            (t           (setq res (strcat res ch)))
          )
          (setq i (1+ i))
        )
        res
      )
      ""
    )
  )

  ;; Helper 3: Split "||"-Delimited Key
  (defun splitKey (str / idx res)
    (setq res '())
    (while (setq idx (vl-string-search "||" str))
      (setq res (append res (list (substr str 1 idx))))
      (setq str (substr str (+ idx 3)))
    )
    (append res (list str))
  )

  ;; Helper 4: Extract Dynamic Stretch Length and convert inches to feet (/ 12.0)
  (defun getDynLength (blkObj / dynProps prop propName val lenFound)
    (setq lenFound 0.0)
    (if (and blkObj (= (vla-get-IsDynamicBlock blkObj) :vlax-true))
      (if (not (vl-catch-all-error-p (setq dynProps (vl-catch-all-apply 'vla-getdynamicblockproperties (list blkObj)))))
        (foreach prop (vlax-safearray->list (vlax-variant-value dynProps))
          (setq propName (strcase (vla-get-propertyname prop)))
          (if (or (wcmatch propName "*DIST*") (wcmatch propName "*LEN*") (wcmatch propName "*LENGTH*"))
            (progn
              (setq val (vlax-variant-value (vla-get-value prop)))
              (if (and (numberp val) (> val 0.0))
                (setq lenFound (/ val 12.0))
              )
            )
          )
        )
      )
    )
    lenFound
  )

  (setq dataList '())

  ;; Function to process block references (Strictly filters out non-stretched blocks)
  (defun process-block-obj (blkObj / attsVar attList attTag attVal fixNameVal roomVal lenVal key existing)
    (setq fixNameVal "" roomVal "")
    (if (and blkObj (= (vla-get-objectname blkObj) "AcDbBlockReference"))
      (progn
        (vl-catch-all-apply 'vla-update (list blkObj))
        
        ;; 1. Extract dynamic stretch length FIRST. If 0.0, skip processing entirely.
        (setq lenVal (getDynLength blkObj))
        
        (if (> lenVal 0.0)
          (progn
            ;; 2. Extract attributes (FIX_NAME and ROOM / LC_ROOM)
            (if (and (= (vla-get-hasattributes blkObj) :vlax-true)
                     (setq attsVar (vl-catch-all-apply 'vla-getattributes (list blkObj)))
                     (not (vl-catch-all-error-p attsVar))
                     (setq attList (vl-catch-all-apply 'vlax-safearray->list (list (vlax-variant-value attsVar))))
                     (not (vl-catch-all-error-p attList)))
              (foreach att attList
                (if (and att (not (vl-catch-all-error-p (vl-catch-all-apply 'vla-get-tagstring (list att)))))
                  (progn
                    (setq attTag (strcase (vla-get-tagstring att)))
                    (setq attVal (vla-get-textstring att))
                    (cond
                      ((wcmatch attTag "*FIX_NAME*")      (setq fixNameVal attVal))
                      ((or (= attTag "ROOM") (= attTag "LC_ROOM")) (setq roomVal attVal))
                    )
                  )
                )
              )
            )

            (if (= roomVal "") (setq roomVal "UNASSIGNED"))
            (setq key (strcat fixNameVal "||" roomVal))
            
            ;; Accumulate cumulative lengths
            (if (setq existing (assoc key dataList))
              (setq dataList (subst (cons key (+ (cdr existing) lenVal)) existing dataList))
              (setq dataList (cons (cons key lenVal) dataList))
            )
          )
        )
      )
    )
  )

  ;; Selection & Recursive Scan
  (princ "\nSelect specific container blocks to look inside: ")
  (setq ssContainers (ssget '((0 . "INSERT"))))

  (if ssContainers
    (progn
      (setq containerNames '())
      (repeat (setq i (sslength ssContainers))
        (setq cEnt (ssname ssContainers (setq i (1- i))))
        (setq cObj (vlax-ename->vla-object cEnt))
        (setq cName (strcase (vlax-get-property cObj 'EffectiveName)))
        (if (not (member cName containerNames)) (setq containerNames (cons cName containerNames)))
      )

      (princ "\nScanning recursively for stretch-action elements...")
      (setq doc (vla-get-activedocument (vlax-get-acad-object)))
      (setq blocksDef (vla-get-blocks doc))

      (setq blockDict '())
      (vlax-for bDef blocksDef
        (if (/= (substr (vla-get-name bDef) 1 1) "*")
          (setq blockDict (cons (cons (strcase (vla-get-name bDef)) bDef) blockDict))
        )
      )

      (defun scan-nested-def (bDefName / foundBDefs bDef obj subName)
        (setq foundBDefs '())
        (foreach pair blockDict (if (= (car pair) bDefName) (setq foundBDefs (cons (cdr pair) foundBDefs))))
        (foreach bDef foundBDefs
          (if (= (vla-get-IsXref bDef) :vlax-false)
            (vlax-for obj bDef
              (if (and obj (= (vla-get-ObjectName obj) "AcDbBlockReference"))
                (progn
                  (setq subName (strcase (vlax-get-property obj 'EffectiveName)))
                  (if (member subName containerNames) (scan-nested-def subName) (process-block-obj obj))
                )
              )
            )
          )
        )
      )

      (foreach cName containerNames (scan-nested-def cName))

      ;; Excel XML Export
      (setq defaultPath "G:\\DESIGNS by Address\\0000 0000 ### Linear Takeoff.xml")
      (setq filename (getfiled "Export Linear Takeoff Workbook" defaultPath "xml" 1))

      (if filename
        (progn
          (setq file (open filename "w"))
          (write-line "<?xml version=\"1.0\"?>" file)
          (write-line "<?mso-application progid=\"Excel.Sheet\"?>" file)
          (write-line "<Workbook xmlns=\"urn:schemas-microsoft-com:office:spreadsheet\"" file)
          (write-line " xmlns:o=\"urn:schemas-microsoft-com:office:office\"" file)
          (write-line " xmlns:x=\"urn:schemas-microsoft-com:office:excel\"" file)
          (write-line " xmlns:ss=\"urn:schemas-microsoft-com:office:spreadsheet\">" file)
          (write-line " <Styles>" file)
          (write-line "  <Style ss:ID=\"Header\"><Font ss:Bold=\"1\"/></Style>" file)
          (write-line "  <Style ss:ID=\"RoomBanner\"><Font ss:Bold=\"1\" ss:Color=\"#000080\"/><Interior ss:Color=\"#E6F2FF\" ss:Pattern=\"Solid\"/></Style>" file)
          (write-line " </Styles>" file)

          (write-line " <Worksheet ss:Name=\"Linear Takeoff\">" file)
          (write-line "  <Table>" file)
          (write-line "   <Row>" file)
          (write-line "    <Cell ss:StyleID=\"Header\"><Data ss:Type=\"String\">Fixture Name</Data></Cell>" file)
          (write-line "    <Cell ss:StyleID=\"Header\"><Data ss:Type=\"String\">Total Length (FT)</Data></Cell>" file)
          (write-line "   </Row>" file)

          ;; Group data by Room alphabetically
          (setq sortedGroups '())
          (foreach pair dataList
            (setq tokens (splitKey (car pair)))
            (setq fixName (nth 0 tokens))
            (setq roomStr (nth 1 tokens))
            (setq grp (assoc roomStr sortedGroups))
            (if grp
              (setq sortedGroups (subst (cons roomStr (append (cdr grp) (list pair))) grp sortedGroups))
              (setq sortedGroups (append sortedGroups (list (cons roomStr (list pair)))))
            )
          )
          (setq sortedGroups (vl-sort sortedGroups '(lambda (a b) (< (car a) (car b)))))

          ;; Write XML Rows (Option B: Banner -> Items -> Spacer)
          (foreach group sortedGroups
            (setq curRoom (car group))
            (setq roomItems (cdr group))

            ;; 1. Banner Row
            (write-line "   <Row>" file)
            (write-line (strcat "    <Cell ss:StyleID=\"RoomBanner\"><Data ss:Type=\"String\">--- " (xmlEscape curRoom) " ---</Data></Cell>") file)
            (write-line "    <Cell/>" file)
            (write-line "   </Row>" file)

            ;; 2. Item Rows
            (foreach pair roomItems
              (setq tokens (splitKey (car pair)))
              (write-line "   <Row>" file)
              (write-line (strcat "    <Cell><Data ss:Type=\"String\">" (xmlEscape (nth 0 tokens)) "</Data></Cell>") file)
              (write-line (strcat "    <Cell><Data ss:Type=\"Number\">" (rtos (cdr pair) 2 2) "</Data></Cell>") file)
              (write-line "   </Row>" file)
            )

            ;; 3. Spacer Row
            (write-line "   <Row>" file)
            (write-line "    <Cell/>" file)
            (write-line "    <Cell/>" file)
            (write-line "   </Row>" file)
          )

          (write-line "  </Table>" file)
          (write-line " </Worksheet>" file)
          (write-line "</Workbook>" file)
          (close file)
          (princ (strcat "\nSuccess! Exported linear takeoff to: " filename))
        )
        (princ "\nExport cancelled.")
      )
    )
    (princ "\nNo container blocks selected.")
  )
  (princ)
)

(princ "\nType LinearTakeoff to run the filtered stretch-length takeoff routine.")
(princ)