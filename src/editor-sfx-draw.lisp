(in-package #:clonsol.editors)

;;; Laying out and drawing the sound effect editor (design.md, "Editors";
;;; items 026, 141 and 164): its rows of widgets and the piano, the bar
;;; view with what a stroke of the pointer does on it, the tracker view,
;;; and the note under the pointer. The editor, its sound effects, the
;;; changes, playing and the keys are in editor-sfx.lisp.

;;; Layout: three rows of widgets above the bars or the rows of notes.

(defun choice-width (count width)
  "Cells for each of COUNT buttons sharing WIDTH pixels, at most 11; and 7 at
least, six letters of a label, so in a narrow window the buttons take a
second row before their labels are cut to a few letters (item 190)."
  (let ((cells (floor width (ui-cell-width *ui*))))
    (max 7 (min 11 (floor cells count)))))

(defmethod layout-editor ((editor sfx-editor) x y width height)
  (let* ((margin (ui-cell-width *ui*))
         (left (+ x margin))
         (room (- width margin margin))
         (right (+ left room))
         (headings (sfx-headings editor))
         (row1 (place-groups (list (with-cells (list (id-field editor) (overview-button editor) (speed-field editor)
                                                     (loop-start-field editor) (loop-end-field editor)
                                                     (play-button editor) (view-button editor))
                                     (list 12 (key-button-cells (overview-button editor)) 13 16 11 10 10)))
                             left (+ y margin) right (row-height)))
         (row2 (place-groups (list (cons (list (first headings) (heading-cells (first headings)))
                                         (with-cells (wave-buttons editor) (choice-width 8 room))))
                             left row1 right (row-height)))
         (row3 (place-groups (list (append (list (list (second headings) (heading-cells (second headings))))
                                           (with-cells (effect-buttons editor) (choice-width 11 room))
                                           (with-cells (list (volume-field editor) (octave-field editor)) '(14 13))
                                           (key-button-group (sfx-key-buttons editor))))
                             left row2 right (row-height)))
         (top (+ row3 margin))
         (below (- (+ y height) top margin))
         (piano (piano-strip-height below)))
    (place (sfx-piano editor) left (- (+ y height) margin piano) room piano)
    (place (sfx-editor-overview editor) left row1 room (- (+ y height) margin row1))
    (setf (sfx-area editor) (list left top room (- below (if (plusp piano) (+ piano margin) 0)))
          (editor-widgets editor)
          (append (and (overview-shown editor) (list (sfx-editor-overview editor)))
                  (list (id-field editor) (overview-button editor) (speed-field editor)
                        (loop-start-field editor) (loop-end-field editor) (play-button editor)
                        (view-button editor) (volume-field editor) (octave-field editor))
                  (sfx-key-buttons editor)
                  headings (wave-buttons editor) (effect-buttons editor)
                  (and (plusp piano) (list (sfx-piano editor)))))))

(defun piano-strip-height (room)
  "The piano's height when ROOM pixels are left below the widgets: three
lines, less in a low window, and none where it would leave the bar view
less than it needs (see BAR-PARTS)."
  (let* ((line (ui-line-height *ui*))
         (bars (+ 96 (max 16 line) 4 4 8 (* 2 line)))
         (height (min (* 3 line) (- room bars (ui-cell-width *ui*)))))
    (if (< height line) 0 height)))

;;; The bar view: pitch bars, volume bars, and strips for waveform and
;;; effect, each band with its word at the left (item 141).

(defun band-gutter ()
  "The width of the column at the bar view's left that holds the bands' words."
  (* (ui-cell-width *ui*) (1+ (reduce #'max (msg-list :sfx-band-names) :key #'length))))

(defun bars-left (editor)
  "The x where the bar view's first column begins, right of the bands' words."
  (+ (first (sfx-area editor)) (band-gutter)))

(defun bar-parts (editor)
  "The bar view's parts as (part top height): pitch, volume, wave and effect."
  (destructuring-bind (left top width height) (sfx-area editor)
    (declare (ignore left width))
    (let* ((line (ui-line-height *ui*))
           (volume-height (max 16 line (floor height 6)))
           (strips (+ 8 (* 2 line)))
           (pitch-height (max 64 (- height volume-height strips)))
           (volume-top (+ top pitch-height 4))
           (wave-top (+ volume-top volume-height 4)))
      (list (list :pitch top pitch-height)
            (list :volume volume-top volume-height)
            (list :wave wave-top line)
            (list :effect (+ wave-top line) line)))))

(defun column-width (editor)
  (let ((width (- (third (sfx-area editor)) (band-gutter))))
    (max 1 (floor width +sfx-notes+))))

(defun bar-column (editor x)
  "The note under window x X, kept within the 32."
  (max 0 (min (1- +sfx-notes+) (floor (- x (bars-left editor)) (column-width editor)))))

(defun bars-bottom (editor)
  (let ((last (car (last (bar-parts editor)))))
    (+ (second last) (third last))))

(defun pitch-y (part pitch)
  "The top of a bar of PITCH in the pitch band PART, (part top height)."
  (destructuring-bind (name top height) part
    (declare (ignore name))
    (- (+ top height) (ceiling (* height (1+ pitch)) +pitches+))))

(defun octave-lines (editor)
  "The line across the pitch band at each C, from C2 up, as (name y): a bar of a C reaches it."
  (let ((part (assoc :pitch (bar-parts editor))))
    (loop for pitch from 0 below +pitches+ by 12
          collect (list (format nil "C~D" (+ 2 (floor pitch 12))) (pitch-y part pitch)))))

(defun band-labels (editor)
  "What is written at the left of the bands, as (text x y), each a line high:
each band's word at its top, then each C's name at its line on the pitch
band, from the top down, but where it would cover a word or a name above it."
  (let* ((line (ui-line-height *ui*))
         (left (first (sfx-area editor)))
         (pitch (assoc :pitch (bar-parts editor)))
         (lowest (- (+ (second pitch) (third pitch)) line))
         (labels (loop for (nil top) in (bar-parts editor)
                       for word in (msg-list :sfx-band-names)
                       collect (list word left top))))
    (loop for (name y) in (reverse (octave-lines editor))
          for text-y = (max (second pitch) (min lowest (- y (floor line 2))))
          unless (find-if (lambda (label) (< (abs (- (third label) text-y)) line)) labels)
            do (setf labels (append labels (list (list name left text-y)))))
    labels))

(defun bar-part-at (editor y)
  (find-if (lambda (part) (<= (second part) y (+ (second part) (third part) -1)))
           (bar-parts editor)))

(defun part-value (part y)
  "The pitch or volume at window y Y in PART, top being highest."
  (destructuring-bind (name top height) part
    (let* ((levels (if (eq name :pitch) +pitches+ 8))
           (offset (- y top))
           (down (floor (* offset levels) height)))
      (max 0 (min (1- levels) (- levels 1 down))))))

(defun paint-note (editor part y note)
  "NOTE changed by a stroke in PART at window y Y."
  (destructuring-bind (pitch wave volume effect) note
    (ecase (first part)
      (:pitch (list (part-value part y) (brush-wave editor)
                    (if pitch volume (brush-volume editor)) (brush-effect editor)))
      (:volume (list pitch wave (part-value part y) effect))
      (:wave (list pitch (brush-wave editor) volume effect))
      (:effect (list pitch wave volume (brush-effect editor))))))

(defun paint-columns (editor part from to y)
  "Paint notes FROM to TO (either order) with the stroke, straight into the bank so it is heard."
  (let* ((id (sfx-editor-id editor))
         (data (sfx-note-data (sfx-or-empty id))))
    (loop for index from (min from to) to (max from to)
          do (setf (svref data index) (paint-note editor part y (svref data index))))
    (store-sfx id (rebuild-sfx (sfx-or-empty id) :data data))))

(defun start-bar-stroke (editor x y)
  (let ((part (bar-part-at editor y))
        (column (bar-column editor x)))
    (when (and part (>= x (bars-left editor)))
      (setf (sfx-stroke editor) (list part (hold-sfx-changes editor) column)
            (sfx-cursor editor) column)
      (paint-columns editor part column column y)
      t)))

(defun hold-sfx-changes (editor)
  "Hold the changes a stroke makes to the edited sound effect, to perform them as one."
  (let ((id (sfx-editor-id editor)))
    (hold-changes (editor-undo editor) (lambda () (svref *sfx-bank* id)) (sfx-storer editor id))))

(defun continue-bar-stroke (editor x y)
  "Paint from the column after the last one painted to the one under X, Y."
  (destructuring-bind (part held last) (sfx-stroke editor)
    (let* ((column (bar-column editor x))
           (from (if (= column last) column (+ last (signum (- column last)))))
           (y (max (second part) (min (+ (second part) (third part) -1) y))))
      (paint-columns editor part from column y)
      (setf (sfx-stroke editor) (list part held column)
            (sfx-cursor editor) column))))

(defun finish-bar-stroke (editor)
  (destructuring-bind (part held last) (sfx-stroke editor)
    (declare (ignore last))
    (setf (sfx-stroke editor) nil)
    (finish-held held (msg (if (eq (first part) :pitch) :change-note :change-sound)))))

(defmethod widget-press ((view note-view) x y)
  (let ((editor (content-area-editor view)))
    (when (eq (sfx-view editor) :bars)
      (start-bar-stroke editor x y))))

(defmethod widget-drag ((view note-view) x y)
  (let ((editor (content-area-editor view)))
    (when (sfx-stroke editor)
      (continue-bar-stroke editor x y))))

(defmethod widget-release ((view note-view) x y)
  (declare (ignore x y))
  (let ((editor (content-area-editor view)))
    (when (sfx-stroke editor)
      (finish-bar-stroke editor))))

;;; Drawing.

(defun draw-loop-columns (editor sfx top height)
  (when (loops-p sfx)
    (let ((left (bars-left editor)) (column (column-width editor)))
      (ui-fill-rect (+ left (* column (sfx-loop-start sfx))) top
                    (* column (- (sfx-loop-end sfx) (sfx-loop-start sfx))) height :selection))))

(defun draw-note-bars (editor index note)
  "Note INDEX's pitch and volume bars and its waveform and effect cells."
  (let* ((column (column-width editor))
         (x (+ (bars-left editor) (* index column)))
         (bar (max 1 (- column 2))))
    (loop for (part top height) in (bar-parts editor)
          do (draw-note-part part x top bar height note))))

(defun effect-label (effect width)
  "What the effect strip shows for EFFECT in columns WIDTH pixels wide: the
effects' names where the longest fits, else their short forms where the
longest of those fits, else their numbers; every column the same way."
  (flet ((fits-p (key)
           (<= (* (ui-cell-width *ui*) (reduce #'max (msg-list key) :key #'length)) width)))
    (cond ((fits-p :effect-names) (effect-name effect))
          ((fits-p :effect-short-names) (nth effect (msg-list :effect-short-names)))
          (t (princ-to-string effect)))))

(defun draw-note-part (part x top width height note)
  "One part of a note's column in the bar view, WIDTH being its bar's width."
  (destructuring-bind (pitch wave volume effect) note
    (when pitch
      (case part
        (:pitch (draw-bar x top width height (/ (1+ pitch) +pitches+) (wave-colour wave)))
        (:volume (draw-bar x top width height (/ volume 7) :accent))
        (:wave (ui-fill-rect x (+ top 2) width (- height 4) (wave-colour wave)))))
    (when (and (eq part :effect) (plusp effect))
      (ui-text (effect-label effect (+ width 2)) x top :color :text))))

(defun draw-band-labels (editor)
  (loop for (text x y) in (band-labels editor)
        do (ui-text text x y :color :dim)))

(defun draw-octave-lines (editor)
  (let ((left (bars-left editor))
        (width (* (column-width editor) +sfx-notes+)))
    (loop for (nil y) in (octave-lines editor)
          do (ui-fill-rect left y width 1 :border))))

(defun sounding-p (sfx)
  "True if SFX has a note that is not a rest."
  (some #'sfx-note-pitch (sfx-notes sfx)))

(defun empty-hint-lines (editor)
  "How to begin, broken to fit the pitch band of the bar view."
  (let ((width (- (* (column-width editor) +sfx-notes+) (* 2 (ui-cell-width *ui*))))
        (text (msg :sfx-empty-hint (msg :play-button) (msg :overview-button))))
    (loop for paragraph in (split-at text #\Newline)
          append (status-lines paragraph width))))

(defun draw-empty-sfx-hint (editor)
  "How to begin, in the pitch band of a sound effect with no notes, as far as it has room."
  (destructuring-bind (part top height) (assoc :pitch (bar-parts editor))
    (declare (ignore part))
    (let ((line (ui-line-height *ui*))
          (x (+ (bars-left editor) (ui-cell-width *ui*))))
      (loop for text in (empty-hint-lines editor)
            for y from (+ top (floor line 2)) by line
            while (<= (+ y line) (+ top height))
            do (ui-text text x y :color :dim)))))

(defun draw-bars (editor)
  (let ((sfx (edited-sfx editor))
        (data (sfx-note-data (edited-sfx editor)))
        (column (column-width editor))
        (left (bars-left editor))
        (top (second (sfx-area editor))))
    (loop for (part part-top part-height) in (bar-parts editor)
          do (ui-fill-rect left part-top (* column +sfx-notes+) part-height :panel)
             (when (member part '(:pitch :volume)) (draw-loop-columns editor sfx part-top part-height)))
    (draw-band-labels editor)
    (draw-octave-lines editor)
    (dotimes (index +sfx-notes+)
      (draw-note-bars editor index (svref data index)))
    (unless (sounding-p sfx)
      (draw-empty-sfx-hint editor))
    (ui-rect (+ left (* column (sfx-cursor editor))) top column (- (bars-bottom editor) top) :cursor)
    (let ((playing (playing-note editor)))
      (when playing
        (ui-fill-rect (+ left (* column playing)) (- top 4) column 3 :ok)))))

;;; The tracker view: one row of text a note, in two columns if they do not fit in one.

(defun tracker-row-text (index note)
  (destructuring-bind (pitch wave volume effect) note
    (if pitch
        (format nil "~2,'0D  ~4A ~10A ~D  ~A" index (pitch-name pitch) (wave-name wave) volume (effect-name effect))
        (format nil "~2,'0D  ~4A ~10A ~A  ~A" index "..." "" "." ""))))

(defparameter *tracker-fields* '((4 4) (9 10) (20 1) (23 10))
  "Each tracker column's start and width in characters: pitch, waveform, volume, effect.")

(defun tracker-layout (editor)
  "Rows a column, and the width of a column in pixels."
  (destructuring-bind (left top width height) (sfx-area editor)
    (declare (ignore left top))
    (let ((rows (floor height (ui-line-height *ui*))))
      (values (if (>= rows +sfx-notes+) +sfx-notes+ (/ +sfx-notes+ 2))
              (floor width 2)))))

(defun draw-tracker (editor)
  (let ((data (sfx-note-data (edited-sfx editor)))
        (line (ui-line-height *ui*))
        (cell (ui-cell-width *ui*))
        (playing (playing-note editor)))
    (destructuring-bind (left top width height) (sfx-area editor)
      (declare (ignore width height))
      (multiple-value-bind (rows column-width) (tracker-layout editor)
        (dotimes (index +sfx-notes+)
          (multiple-value-bind (column row) (floor index rows)
            (let ((x (+ left (* column column-width)))
                  (y (+ top (* row line))))
              (when (= index (sfx-cursor editor))
                (ui-fill-rect x y (* cell 34) line :selection)
                (destructuring-bind (start size) (nth (sfx-field editor) *tracker-fields*)
                  (ui-rect (+ x (* cell start)) y (* cell size) line :cursor)))
              (ui-text (tracker-row-text index (svref data index)) x y
                       :color (if (eql index playing) :ok :text)))))))))

;;; The note under the pointer, for the status line.

(defun tracker-note-at (editor x y)
  "The note whose row in the tracker view is at X, Y, or nil."
  (destructuring-bind (left top width height) (sfx-area editor)
    (declare (ignore width height))
    (multiple-value-bind (rows column-width) (tracker-layout editor)
      (let ((column (floor (- x left) (max 1 column-width)))
            (row (floor (- y top) (ui-line-height *ui*))))
        (and (< -1 column (/ +sfx-notes+ rows)) (< -1 row rows)
             (+ (* column rows) row))))))

(defun note-at (editor x y)
  "The note under window pixel X, Y in either view, or nil."
  (if (eq (sfx-view editor) :bars)
      (let ((left (bars-left editor))
            (top (second (sfx-area editor))))
        (and (<= left x (1- (+ left (* (column-width editor) +sfx-notes+))))
             (<= top y (1- (bars-bottom editor)))
             (bar-column editor x)))
      (and (inside-p (sfx-note-view editor) x y) (tracker-note-at editor x y))))

(defmethod widget-hover ((view note-view) x y)
  (let* ((editor (content-area-editor view))
         (note (and x (note-at editor x y))))
    (unless (eql note (sfx-hover editor))
      (setf (sfx-hover editor) note)
      (request-redraw))))

;;; The whole editor.

(defun draw-wave-keys (editor)
  "A stripe of each waveform's bar colour along the foot of its button: the
key to the bars' colours (item 141)."
  (loop for button in (wave-buttons editor)
        for wave from 0
        do (ui-fill-rect (1+ (widget-x button)) (- (+ (widget-y button) (widget-height button)) 4)
                         (- (widget-width button) 2) 3 (wave-colour wave))))

(defmethod draw-editor ((editor sfx-editor) x y width height)
  (declare (ignore x width height))
  (mapc #'draw-widget (remove (sfx-editor-overview editor) (editor-widgets editor)))
  (draw-wave-keys editor)
  (if (eq (sfx-view editor) :bars)
      (draw-bars editor)
      (draw-tracker editor))
  (when (overview-shown editor)
    (draw-widget (sfx-editor-overview editor))))
