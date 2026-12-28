(in-package #:clonsol.editors)

;;; Laying out and drawing the sound effect editor (design.md, "Editors";
;;; items 026, 141 and 164): its panels of widgets and the piano, the bar
;;; view with what a stroke of the pointer does on it, the tracker view,
;;; and the note under the pointer. The editor, its sound effects, the
;;; changes, playing and the keys are in editor-sfx.lisp.

;;; Layout: at the left of a wide window the list of the sounds; then a
;;; panel with the sound effect's own settings over its notes, and under it
;;; a panel with the brush, which the notes are written with, and the piano.

(defun sounds-width (width)
  "The width of the list of sounds in an editor WIDTH pixels wide, or 0 where
the rest needs the room."
  (let ((cell (ui-cell-width *ui*)))
    (if (>= width (* 112 cell)) (min (* 30 cell) (floor width 5)) 0)))

(defun lay-out-sound-list (editor heading list buttons x y width height)
  "Give EDITOR a panel at X, Y with HEADING, LIST and at its foot BUTTONS, if any."
  (let* ((gap (editor-gap))
         (left (+ x gap)) (inner (- width gap gap))
         (row (row-height))
         (foot (- (+ y height) gap row)))
    (add-panel editor x y width height)
    (place heading left (+ y gap) inner row)
    (place list left (+ y gap row) inner (max 1 (- foot gap y gap row)))
    (if buttons
        (place-row (with-cells buttons 10) left foot inner :most nil)
        (setf (widget-height list) (max 1 (- (+ y height) gap (widget-y list)))))))

(defun sound-rows (editor cells listed)
  "The rows of the sound effect's own widgets, for PLACE-ROW: one where they
have room in CELLS, else two."
  (let ((first (append (with-cells (list (play-button editor) (id-field editor)) '(10 12))
                       (and (not listed) (with-cells (list (overview-button editor)) 8))))
        (fields (with-cells (list (speed-field editor) (loop-start-field editor) (loop-end-field editor)) '(12 16 10)))
        (last (with-cells (cons (view-button editor) (last (sfx-key-buttons editor) 2)) '(9 4 4))))
    (if (<= (* 9/10 (row-cells (append first fields last))) cells)
        (list (append first fields last))
        (list (append first last) fields))))

(defun brush-rows (editor cells &optional low)
  "The rows of the brush's widgets: the waveforms, the effects, and the
volume, the octave and what clears a note, which go after the effects where
they fit. In a narrow window the choices take two rows, four in each, unless
it is LOW too."
  (let* ((heads (loop for heading in (sfx-headings editor) collect (list heading 11)))
         (each (max 1 (min 12 (floor (- cells 13) 8))))
         (waves (with-cells (wave-buttons editor) each))
         (effects (with-cells (effect-buttons editor) each))
         (rest (with-cells (list* (volume-field editor) (octave-field editor) (subseq (sfx-key-buttons editor) 0 2))
                 '(14 13 7 9))))
    (cond ((and low (< each 8))
           (list waves effects rest))
          ((< each 8)
           (list (subseq waves 0 4) (append (nthcdr 4 waves) (list (list nil each)))
                 (subseq effects 0 4) (nthcdr 4 effects) rest))
          ((<= (row-cells (append effects rest)) (- cells 11))
           (list (cons (first heads) waves) (cons (second heads) (append effects rest))))
          (t (list (cons (first heads) waves) (cons (second heads) effects) rest)))))

(defun wave-row-p (row)
  (find-if #'wave-button-p row :key #'first))

(defun place-rows (rows x y width narrow wave-height)
  "Place ROWS under each other; in a NARROW window each fills WIDTH. Return the y below them."
  (dolist (row rows y)
    (setf y (place-row row x y width :height (if (wave-row-p row) wave-height (row-height)) :most (if narrow nil 1)))))

(defun lay-out-sound (editor x y width height listed)
  "The sound effect's panel and the brush's in the WIDTH by HEIGHT pixels at X, Y."
  (let* ((gap (editor-gap)) (line (ui-line-height *ui*))
         (left (+ x gap)) (room (max 1 (- width gap gap)))
         (cells (floor room (ui-cell-width *ui*)))
         (narrow (< cells 77))
         (low (< height (* 28 line)))
         (wave-height (if low (row-height) (max (row-height) (round (* 9/4 line)))))
         (below (place-rows (sound-rows editor cells listed) left (+ y gap) room narrow (row-height)))
         (notes-top (+ below (floor gap 2)))
         (brush (brush-rows editor cells low))
         (brush-height (place-rows brush left 0 room narrow wave-height))
         (piano (piano-strip-height (- (+ y height) notes-top brush-height (* 4 gap))))
         (foot (+ gap brush-height (if (plusp piano) (+ (floor gap 2) piano) 0) gap))
         (foot-top (max notes-top (- (+ y height) foot)))
         (notes-height (max 1 (- foot-top gap gap notes-top))))
    (add-panel editor x y width (- foot-top gap y))
    (add-panel editor x foot-top width (- (+ y height) foot-top))
    (place-rows brush left (+ foot-top gap) room narrow wave-height)
    (place (sfx-piano editor) left (max 0 (- (+ y height) gap piano)) room piano)
    (place (sfx-editor-overview editor) left below room (max 1 (- (+ y height) gap below)))
    (setf (sfx-area editor) (list left notes-top room notes-height))))

(defmethod layout-editor ((editor sfx-editor) x y width height)
  (forget-panels editor)
  (let* ((gap (editor-gap))
         (list-width (sounds-width width))
         (listed (plusp list-width))
         (top (+ y gap)) (tall (max 1 (- height gap gap)))
         (left (+ x gap (if listed (+ list-width gap) 0)))
         (outer (max 1 (- (+ x width) left gap))))
    (lay-out-sound editor left top outer tall listed)
    (when listed
      (lay-out-sound-list editor (sfx-list-heading editor) (sfx-list editor)
                          (list (new-sound-button editor) (overview-button editor)) (+ x gap) top list-width tall))
    (setf (editor-widgets editor)
          (append (and (overview-shown editor) (list (sfx-editor-overview editor)))
                  (and listed (list (sfx-list-heading editor) (sfx-list editor) (new-sound-button editor)))
                  (list (play-button editor) (id-field editor) (overview-button editor) (speed-field editor)
                        (loop-start-field editor) (loop-end-field editor) (view-button editor)
                        (volume-field editor) (octave-field editor))
                  (sfx-key-buttons editor)
                  (and (>= (floor outer (ui-cell-width *ui*)) 78) (sfx-headings editor))
                  (wave-buttons editor) (effect-buttons editor)
                  (and (plusp (widget-height (sfx-piano editor))) (list (sfx-piano editor)))))))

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

(defun pitch-top (top height pitch)
  "The top of a bar of PITCH in a pitch band HEIGHT high from TOP."
  (- (+ top height) (ceiling (* height (1+ pitch)) +pitches+)))

(defun pitch-y (part pitch)
  "The top of a bar of PITCH in the pitch band PART, (part top height)."
  (pitch-top (second part) (third part) pitch))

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

(defun draw-columns (editor from to top height colour)
  "Fill the columns of notes FROM up to TO, over the HEIGHT pixels from TOP."
  (let ((column (column-width editor)))
    (ui-fill-rect (+ (bars-left editor) (* from column)) top (* column (- to from)) height colour)))

(defun draw-note-bars (editor index note faded)
  "Note INDEX's parts in the bands. FADED has each waveform's colour as it is under the notes."
  (let* ((column (column-width editor))
         (x (+ (bars-left editor) (* index column)))
         (bar (max 1 (- column 2))))
    (loop for (part top height) in (bar-parts editor)
          do (draw-note-part part x top bar height note (svref faded (min 6 (second note)))))))

(defun effect-label (effect width)
  "What the effect strip shows for EFFECT in columns WIDTH pixels wide: the
effects' names where the longest fits, else their short forms where the
longest of those fits, else their numbers; every column the same way."
  (flet ((fits-p (key)
           (<= (* (ui-cell-width *ui*) (reduce #'max (msg-list key) :key #'length)) width)))
    (cond ((fits-p :effect-names) (effect-name effect))
          ((fits-p :effect-short-names) (nth effect (msg-list :effect-short-names)))
          (t (princ-to-string effect)))))

(defun draw-pitch (x top width height pitch colour faded)
  "PITCH as a cap in COLOUR on a FADED bar, in a pitch band HEIGHT high from TOP."
  (draw-bar x top width height (/ (1+ pitch) +pitches+) faded)
  (ui-fill-rect x (pitch-top top height pitch) width
                (max 2 (floor height +pitches+)) colour))

(defun draw-note-part (part x top width height note faded)
  "One part of a note's column in the bar view, WIDTH being its bar's width."
  (destructuring-bind (pitch wave volume effect) note
    (when pitch
      (case part
        (:pitch (draw-pitch x top width height pitch (wave-colour wave) faded))
        (:volume (draw-bar x top width height (/ volume 7) :accent))
        (:wave (ui-fill-rect x (+ top 2) width (- height 4) (wave-colour wave)))))
    (when (and (eq part :effect) (plusp effect))
      (ui-text (effect-label effect (+ width 2)) x top :color :text))))

(defun draw-band-labels (editor)
  (loop for (text x y) in (band-labels editor)
        do (ui-label text x y :color :dim)))

(defun draw-octave-lines (editor)
  (let ((left (bars-left editor))
        (width (* (column-width editor) +sfx-notes+)))
    (loop for (nil y) in (octave-lines editor)
          do (ui-fill-rect left y width 1 :border))))

(defun draw-black-key-rows (editor)
  "The rows of the pitch band where a piano's black keys are, a little lighter, as in a piano roll."
  (destructuring-bind (part top height) (assoc :pitch (bar-parts editor))
    (declare (ignore part))
    (let ((row (floor height +pitches+)) (colour (mixed-color :panel :well 2/5)))
      (when (>= row 4)
        (loop for pitch below +pitches+
              for y = (pitch-top top height pitch)
              when (member (mod pitch 12) '(1 3 6 8 10))
                do (ui-fill-rect (bars-left editor) y (* (column-width editor) +sfx-notes+) row colour))))))

(defun draw-beat-lines (editor top height)
  "A line before every fourth note, to count by."
  (loop for note from 4 below +sfx-notes+ by 4
        do (ui-fill-rect (+ (bars-left editor) (* note (column-width editor)) -1) top 1 height
                         (if (zerop (mod note 8)) :border (mixed-color :border :well 1/2)))))

(defun draw-bar-ground (editor sfx)
  "What is behind the notes: the bands, the loop, the column of the cursor and the lines."
  (let ((cursor (sfx-cursor editor)))
    (loop for (part top height) in (bar-parts editor)
          do (draw-columns editor 0 +sfx-notes+ top height :well)
             (when (eq part :pitch) (draw-black-key-rows editor))
             (when (and (loops-p sfx) (member part '(:pitch :volume)))
               (draw-columns editor (sfx-loop-start sfx) (sfx-loop-end sfx) top height (mixed-color :selection :well 1/2)))
             (draw-columns editor cursor (1+ cursor) top height (mixed-color :selection :well 7/10))
             (draw-beat-lines editor top height))))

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
            do (ui-label text x y :color :dim)))))

(defun draw-bars (editor)
  (let ((sfx (edited-sfx editor))
        (data (sfx-note-data (edited-sfx editor)))
        (column (column-width editor))
        (left (bars-left editor))
        (top (second (sfx-area editor)))
        (faded (map 'vector (lambda (colour) (mixed-color colour :well 1/4)) *wave-colours*)))
    (draw-bar-ground editor sfx)
    (draw-band-labels editor)
    (draw-octave-lines editor)
    (dotimes (index +sfx-notes+)
      (draw-note-bars editor index (svref data index) faded))
    (unless (sounding-p sfx)
      (draw-empty-sfx-hint editor))
    (ui-rect (+ left (* column (sfx-cursor editor))) top column (- (bars-bottom editor) top) :cursor)
    (let ((playing (playing-note editor)))
      (when playing
        (ui-fill-rect (+ left (* column playing)) top 2 (- (bars-bottom editor) top) :ok)
        (draw-columns editor playing (1+ playing) top 3 :ok)))))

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
      (ui-fill-rect left top width height :well)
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

(defmethod draw-widget ((button wave-button))
  "The waveform's picture in the colour of its bars over its name, or in a
low button its name on a stripe of that colour (item 141)."
  (let* ((line (ui-line-height *ui*))
         (height (widget-height button)) (width (widget-width button))
         (x (widget-x button)) (y (widget-y button))
         (wave (wave-button-wave button))
         (picture (- height line 6)))
    (cond ((< picture (* 3/5 line))
           (call-next-method)
           (ui-fill-rect (1+ x) (- (+ y height) 4) (- width 2) 3 (wave-colour wave)))
          (t (draw-button-ground button :chosen (button-chosen-p button) :pressed (button-pressed button))
             (draw-wave wave (+ x (floor width 8)) (+ y 6) (floor (* 3/4 width)) (- picture 3))
             (let ((label (fit-label (button-text button) (- width 4))))
               (ui-label label (+ x (floor (- width (label-pixels label)) 2)) (- (+ y height) line 2)))))))

(defmethod draw-editor ((editor sfx-editor) x y width height)
  (declare (ignore x y width height))
  (draw-panels editor)
  (mapc #'draw-widget (remove (sfx-editor-overview editor) (editor-widgets editor)))
  (if (eq (sfx-view editor) :bars)
      (draw-bars editor)
      (draw-tracker editor))
  (when (overview-shown editor)
    (draw-widget (sfx-editor-overview editor))))
