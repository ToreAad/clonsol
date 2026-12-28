(in-package #:clonsol.shell)

;;; Pictures of sound effects, and the overview of all 64 (backlog item
;;; 141): a grid of 8 by 8 cells, each with the sound effect's number, its
;;; name when it has one, and a small picture of its pitches in its
;;; waveforms' colours; empty ones dim. The sound effect editor opens it
;;; from the "Lyd" field and the music editor from each channel's, and a
;;; press on a cell chooses that sound effect.

(defparameter *wave-colours* #(12 9 8 14 13 11 6)
  "The palette colour each waveform's bars are drawn in, the waveform buttons'
key and the overview's pictures.")

(defun wave-colour (wave)
  (aref *wave-colours* (min 6 wave)))

(defun draw-bar (x top width height fraction colour)
  "A bar WIDTH wide standing on the bottom of the HEIGHT rows from TOP, FRACTION of them high."
  (let ((size (ceiling (* height fraction))))
    (ui-fill-rect x (- (+ top height) size) width size colour)))

(defun draw-preview-bars (sfx x y column height)
  "SFX's pitches as bars COLUMN pixels apart from X, standing in the HEIGHT pixels from Y."
  (loop for note across (sfx-notes sfx)
        for left from x by column
        do (let ((pitch (sfx-note-pitch note)))
             (when pitch
               (draw-bar left y (max 1 (1- column)) height (/ (1+ pitch) +pitches+)
                         (wave-colour (sfx-note-waveform note)))))))

(defun pitch-range (sfx)
  "The lowest and the highest pitch of SFX, an octave apart or more; nil without notes."
  (let ((pitches (loop for note across (sfx-notes sfx)
                       when (sfx-note-pitch note) collect it)))
    (when pitches
      (let* ((low (reduce #'min pitches)) (high (reduce #'max pitches))
             (more (max 0 (- 12 (- high low)))))
        (values (- low (floor more 2)) (+ high (ceiling more 2)))))))

(defun draw-notes (sfx x y width height &key (part 1))
  "SFX's notes as short lines, as in a piano roll, in WIDTH by HEIGHT pixels:
the lowest at the bottom and the highest at the top. PART, from 0 to 1, is
how much of their colour they have."
  (multiple-value-bind (low high) (pitch-range sfx)
    (when low
      (let ((cap (max 2 (min (floor height 6) (ceiling (ui-line-height *ui*) 4)))))
        (loop for note across (sfx-notes sfx)
              for i from 0
              for pitch = (sfx-note-pitch note)
              for left = (floor (* i width) +sfx-notes+)
              for right = (floor (* (1+ i) width) +sfx-notes+)
              when pitch
                do (ui-fill-rect (+ x left) (+ y (floor (* (- height cap) (- high pitch)) (- high low)))
                                 (max 1 (- right left 1)) cap
                                 (mixed-color (wave-colour (sfx-note-waveform note)) :well part)))))))

(defparameter *wave-lines*
  (flet ((pulse (width)
           (loop for start in '(0 1/2)
                 append (list start 1 start 0 (+ start width) 0 (+ start width) 1) into points
                 finally (return (append points '(1 1))))))
    (vector '(0 1/2 1/8 0 3/8 1 5/8 0 7/8 1 1 1/2)
            '(0 1 1/2 0 1/2 1 1 0 1 1)
            (pulse 1/4) (pulse 1/8) (pulse 1/20)
            (loop for i from 0 to 24
                  for height = (sin (* pi (/ i 6)))
                  append (list (/ i 24) (/ (- 1 height) 2)))
            '(0 1/2 1/16 1/8 1/8 3/4 3/16 1/3 1/4 1 3/8 0 7/16 5/8 1/2 1/4 5/8 7/8 11/16 1/8 3/4 2/3 13/16 2/5 7/8 1 1 1/4)))
  "Two waves of each waveform, as the x y ... of a line in a box one wide and one high, y downwards.")

(defun draw-wave (wave x y width height)
  "The shape of WAVE in its colour, in the WIDTH by HEIGHT pixels at X, Y."
  (ui-smooth-line (loop for (across down) on (aref *wave-lines* (min 6 wave)) by #'cddr
                     collect (+ x (* across width)) collect (+ y (* down height)))
               :color (wave-colour wave) :thickness (max 1.5 (/ (ui-line-height *ui*) 14))))

;;; The overview.

(defconstant +overview-side+ 8 "Cells in each row and column of the overview.")

(defstruct (sfx-overview (:include widget))
  (selected nil)                        ; the sound effect marked, or nil
  (on-choose nil))                      ; called with a sound effect's number when one is chosen

(defun overview-cell-size (overview)
  "The width and height of a cell of OVERVIEW."
  (values (max 1 (floor (widget-width overview) +overview-side+))
          (max 1 (floor (widget-height overview) +overview-side+))))

(defun overview-cell-rect (overview id)
  "The rectangle (x y width height) of sound effect ID's cell."
  (multiple-value-bind (width height) (overview-cell-size overview)
    (multiple-value-bind (row column) (floor id +overview-side+)
      (list (+ (widget-x overview) (* column width)) (+ (widget-y overview) (* row height))
            width height))))

(defun overview-id-at (overview x y)
  "The sound effect whose cell is at window pixel X, Y, or nil."
  (when (inside-p overview x y)
    (multiple-value-bind (width height) (overview-cell-size overview)
      (let ((column (min (1- +overview-side+) (floor (- x (widget-x overview)) width)))
            (row (min (1- +overview-side+) (floor (- y (widget-y overview)) height))))
        (+ column (* row +overview-side+))))))

(defun overview-label (id)
  "The words in sound effect ID's cell: its number, and its name when it has one."
  (let* ((sfx (svref *sfx-bank* id))
         (name (and sfx (sfx-name sfx))))
    (if name
        (format nil "~D ~(~A~)" id name)
        (princ-to-string id))))

(defun overview-cells (overview)
  "What OVERVIEW shows, a plist for each of the 64 cells: :id, :rect, :label,
and :empty when there is no sound effect of that number."
  (loop for id below (* +overview-side+ +overview-side+)
        collect (list :id id :rect (overview-cell-rect overview id) :label (overview-label id)
                      :empty (null (svref *sfx-bank* id)))))

(defun choose-in-overview (overview id)
  (setf (sfx-overview-selected overview) id)
  (notify (sfx-overview-on-choose overview) id))

(defmethod widget-press ((overview sfx-overview) x y)
  (let ((id (overview-id-at overview x y)))
    (when id (choose-in-overview overview id))))

(defmethod widget-key ((overview sfx-overview) event)
  "The arrows move the mark, Enter chooses the sound effect marked."
  (let* ((key (key-event-key event))
         (selected (or (sfx-overview-selected overview) 0))
         (delta (case key (:left -1) (:right 1) (:up (- +overview-side+)) (:down +overview-side+))))
    (cond (delta (setf (sfx-overview-selected overview) (mod (+ selected delta) (* +overview-side+ +overview-side+)))
                 (request-redraw)
                 t)
          ((member key '(:return :keypad-enter :space))
           (choose-in-overview overview selected)
           t))))

(defun draw-overview-cell (overview cell)
  (destructuring-bind (&key id rect label empty) cell
    (destructuring-bind (x y width height) rect
      (let* ((line (ui-line-height *ui*))
             (marked (eql id (sfx-overview-selected overview)))
             (sfx (svref *sfx-bank* id))
             (picture-top (+ y line 2))
             (picture-height (- (+ y height) picture-top 3)))
        (ui-fill-rect x y width height (if marked :selection :panel))
        (ui-rect x y width height (if marked :cursor :border))
        (ui-text (truncate-text label (max 1 (floor (- width 4) (ui-cell-width *ui*))))
                 (+ x 3) (1+ y) :color (if empty :dim :text))
        (when (and sfx (>= picture-height 4))
          (draw-preview-bars sfx (+ x 3) picture-top (max 1 (floor (- width 6) +sfx-notes+))
                             picture-height))))))

(defmethod draw-widget ((overview sfx-overview))
  (draw-frame overview :panel :accent)
  (with-ui-clip ((widget-x overview) (widget-y overview) (widget-width overview) (widget-height overview))
    (dolist (cell (overview-cells overview))
      (draw-overview-cell overview cell))))
