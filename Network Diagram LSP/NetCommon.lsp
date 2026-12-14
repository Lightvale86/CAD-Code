;; Holds network common functions and constants used by NetGrid and NetConnect.
;; Sections are grouped by the commands that call them.

(vl-load-com)
(setq *NT:COMMON-LOADED* nil) ; set to T on the last line once the file loads
;; ----------------------------------------------------------------------------
;; 1. SETTINGS
;; Globals read by the network commands, grouped by who reads them.
;; ----------------------------------------------------------------------------
;; NetGrid and NetConnect
(setq *NT:SWITCH-NAME* "SWITCH") ; Switch block effective name (ALL CAPS)
(setq *NT:DEVICE-NAME* "DEVICE") ; Device block effective name (ALL CAPS)
;; Sheet Type -> layer. Types not listed, or layers missing from the drawing, use the current layer.
(setq *NT:TYPE-LAYERS*
  '(
    ("NET" . "NETWORK")
    ("POE" . "POE")
   )
)

;; NetGrid only
(setq *NT:SHEET-NAME* "Devices") ; Worksheet read by the device list reader
;; Row 1 headers for columns A-G, in order. A mismatch only prints a warning.
(setq *NT:HEADERS* '("SWITCH" "PORT" "LABEL" "MODEL" "ROOM" "TYPE" "SWITCH MODEL"))

;; NetConnect only
(setq *NT:STUB-LEN* 12.0) ; Horizontal departure distance before 90-degree bend
(setq *NT:LANE-STEP* 6.0) ; Extra stub length per line so each line gets its own vertical lane
(setq *NT:CLEARANCE* 6.0) ; Gap (inches) kept between a rerouted line and any block it goes around
(setq *NT:LANE-CLR* 3.0) ; Gap (inches) kept between a line and the top or bottom of a block it runs above or below
(setq *NT:XDATA-APP* "NETCONNECT") ; Xdata application name used to tag NETCONNECT lines
