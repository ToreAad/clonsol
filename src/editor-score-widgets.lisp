(in-package #:clonsol.editors)

;;; The sheet music editor's own widgets (design.md, "Editors"; backlog
;;; items 048, 090 and 125): a number field that shows a name for its
;;; value, and the palette's buttons, twice as high as the others, with a
;;; note, a rest or an accidental drawn on them as on the staff
;;; (editor-score-shapes.lisp) and the key that does the same small in the
;;; corner. The editor that owns them is in editor-score.lisp.

;;; Widgets: a number field that shows a name for its value.

(defstruct (choice-field (:include number-field))
  (namer #'princ-to-string))

(defmethod field-text ((field choice-field))
  (let ((label (number-field-label field))
        (name (funcall (choice-field-namer field) (field-value field))))
    (if (string= label "") name (format nil "~A ~A" label name))))

(defmethod field-typable-p ((field choice-field))
  "A name is chosen, not typed: a press in the middle steps on."
  nil)

(defun instrument-name (instrument)
  (msg (intern (format nil "INSTRUMENT-~A" instrument) :keyword)))

(defun length-key (length)
  "The key that chooses LENGTH: 1 2 4 8 for whole to eighth, 6 for a sixteenth."
  (case length (16 "1") (8 "2") (4 "4") (2 "8") (1 "6")))

(defun length-name (length)
  "LENGTH sixteenths named as the notes it is written with: fjerdedelsnote, punktert halvnote."
  (let ((names (msg-list :note-length-names)))
    (format nil "~{~A~^ + ~}"
            (loop for piece in (written-lengths length)
                  collect (let ((plain (position piece '(16 8 4 2 1)))
                                (dotted (position piece '(24 12 6 3))))
                            (if plain (nth plain names) (msg :dotted (nth dotted names))))))))

(defparameter *input-lengths* '(16 8 4 2 1) "The note values the editor writes, whole to sixteenth.")

;;; The palette's buttons.

(defstruct (pick (:include toggle))
  "A toggle shown as a button that is lit while it is the one chosen."
  (picture nil)                         ; what DRAW-PICTURE draws in place of the label, or nil
  (hint nil))                           ; the key that does the same, or nil

(defstruct (picture-button (:include key-button))
  "A key button with a picture in place of its label."
  (picture nil)
  (hint nil))

(defparameter *score-tools* '(:write :erase :select)
  "What a press on the staves does: write a note or move one, take one away, or select a passage.")

(defun score-tool-message (tool &optional (suffix ""))
  (intern (format nil "SCORE-TOOL-~A~A" tool suffix) :keyword))

(defparameter *palette-key-buttons*
  '((:score-button-rest :|0| :picture :rest :hint "0") (:score-button-sharp "+" :picture :sharp :hint "+")
    (:score-button-flat "-" :picture :flat :hint "-") (:score-button-delete :delete))
  "The key buttons beside the note values, for MAKE-KEY-BUTTONS: a message
key for the label (and, with -tooltip, the tooltip), the key, and the
picture and the key's sign.")

(defparameter *more-key-buttons*
  '((:score-button-tie :t)
    (:score-button-up :up) (:score-button-down :down)
    (:score-button-octave-up (:ctrl :up)) (:score-button-octave-down (:ctrl :down))
    (:score-button-left :left) (:score-button-right :right)
    (:score-button-insert-bar :insert) (:score-button-delete-bar (:ctrl :delete))
    (:score-button-copy (:ctrl :c)) (:score-button-cut (:ctrl :x)) (:score-button-paste (:ctrl :v)))
  "The key buttons shown with «Mer»: with the palette's, they do what every
key does, so a piece can be written with a pointer alone (item 090).")

(defun make-score-key-buttons ()
  (make-key-buttons (append *palette-key-buttons* *more-key-buttons*) #'make-picture-button))

(defun make-length-picks ()
  (loop for length in *input-lengths*
        collect (make-pick :picture length :hint (length-key length)
                           :tooltip (msg :length-tooltip (string-capitalize (length-name length))
                                         (length-key length)))))

(defun make-tool-picks ()
  (loop for tool in *score-tools*
        collect (make-pick :label (msg (score-tool-message tool)) :tooltip (msg (score-tool-message tool "-TOOLTIP")))))

(defun draw-face (widget picture label hint color)
  "What is on a palette button: PICTURE, or else LABEL, in its middle, and
the key HINT small in its top left corner."
  (let* ((cell (ui-cell-width *ui*))
         (x (widget-x widget)) (y (widget-y widget))
         (width (widget-width widget)) (height (widget-height widget)))
    (when hint
      (ui-text hint (+ x 3) (+ y 1) :color :dim))
    (if picture
        (draw-picture picture (+ x (floor width 2) (if hint (floor cell 2) 0)) y height color)
        (let* ((text (truncate-text label (floor (- width 4) cell)))
               (margin (floor (- width (* cell (length text))) 2))
               (above (floor (- height (ui-line-height *ui*)) 2)))
          (ui-text text (+ x (max 2 margin)) (+ y above) :color color)))))

(defmethod draw-widget ((pick pick))
  (let ((chosen (toggle-on-p pick)))
    (draw-chosen-frame pick chosen nil :border)
    (draw-face pick (pick-picture pick) (toggle-label pick) (pick-hint pick) :text)))

(defmethod draw-widget ((button picture-button))
  (let ((active (key-button-active-p button)))
    (draw-frame button (if (and active (button-pressed button)) :selection :panel) (if active :accent :border))
    (draw-face button (picture-button-picture button) (button-text button) (picture-button-hint button)
               (if active :text :dim))))
