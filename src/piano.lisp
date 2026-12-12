(in-package #:clonsol.shell)

;;; The piano (items 091 and 164): two rows of the computer keyboard, as on
;;; a tracker, and a widget of the same 25 keys for a pointer, which the
;;; sound effect editor and the sheet music editor show below their notes.

;;; Two rows of the computer keyboard, as on a tracker.

(defparameter *piano-keys*
  '(:z :s :x :d :c :v :g :b :h :n :j :m
    :q :|2| :w :|3| :e :r :|5| :t :|6| :y :|7| :u :i)
  "Keys for the notes from C upwards: Z S X D C V G B H N J M, then Q 2 W 3 E R 5 T 6 Y 7 U I.")

(defun piano-offset (key)
  (position key *piano-keys*))

;;; The piano on screen (item 091): the same 25 keys, for a pointer. A
;;; press enters a note as the key does; a drag plays the keys it passes
;;; without entering them. Its owner gives it ON-PRESS and ON-PASS.

(defstruct (piano (:include widget))
  (octave 4)                            ; the octave of its lowest C, for the labels (may be bound)
  (held nil)                            ; the key offset under a press, or nil
  (marked nil)                          ; a key offset to show in colour, or nil (may be bound)
  (names nil)                           ; nil, or a letter for each white key from C, as a string
  (on-press nil)                        ; called with an offset when a key is pressed
  (on-pass nil))                        ; called with an offset when a drag reaches a key

(defparameter *white-semitones* '(0 2 4 5 7 9 11))

(defun piano-white-count () (1+ (* 2 (length *white-semitones*))))   ; two octaves and a C

(defun piano-white-offset (index)
  "The offset from C of white key INDEX."
  (multiple-value-bind (octave white) (floor index (length *white-semitones*))
    (+ (* 12 octave) (nth white *white-semitones*))))

(defun piano-black-offsets ()
  "Each black key's offset from C, with the white key it lies after."
  (loop for index below (1- (piano-white-count))
        for offset = (piano-white-offset index)
        when (member (mod offset 12) '(0 2 5 7 9))
          collect (cons (1+ offset) index)))

(defun piano-white-width (piano)
  (max 1 (floor (widget-width piano) (piano-white-count))))

(defun black-key (piano index)
  "The black key after white key INDEX, as a widget for its rectangle."
  (let* ((white (piano-white-width piano))
         (width (max 2 (round (* 3 white) 5))))
    (make-widget :x (+ (widget-x piano) (* (1+ index) white) (- (floor width 2))) :y (widget-y piano)
                 :width width :height (round (* 3 (widget-height piano)) 5))))

(defun black-key-rect (piano index)
  "The rectangle of the black key after white key INDEX: left, top, width and height."
  (widget-rect (black-key piano index)))

(defun piano-offset-at (piano x y)
  "The key offset at X, Y: a black key where one is, else the white key below."
  (or (loop for (offset . index) in (piano-black-offsets)
            when (inside-p (black-key piano index) x y)
              return offset)
      (piano-white-offset (min (1- (piano-white-count))
                               (max 0 (floor (- x (widget-x piano)) (piano-white-width piano)))))))

(defmethod widget-press ((piano piano) x y)
  (let ((offset (piano-offset-at piano x y)))
    (setf (piano-held piano) offset)
    (notify (piano-on-press piano) offset)))

(defmethod widget-drag ((piano piano) x y)
  (when (inside-p piano x y)
    (let ((offset (piano-offset-at piano x y)))
      (unless (eql offset (piano-held piano))
        (setf (piano-held piano) offset)
        (notify (piano-on-pass piano) offset)))))

(defmethod widget-release ((piano piano) x y)
  (declare (ignore x y))
  (setf (piano-held piano) nil)
  (request-redraw))

(defparameter *piano-marked* 12 "The colour of the key a piano marks.")

(defun piano-key-colour (piano offset plain)
  "PLAIN, or the colour that shows key OFFSET is held or marked."
  (cond ((eql offset (piano-held piano)) :cursor)
        ((eql offset (bound-value (piano-marked piano))) *piano-marked*)
        (t plain)))

(defun piano-key-label (piano index offset)
  "What is written on white key INDEX, OFFSET semitones from C: its letter
where the piano names its keys and they are wide enough, else C and the octave on each C."
  (let ((names (piano-names piano)))
    (cond ((and names (>= (piano-white-width piano) (+ 4 (ui-cell-width *ui*))))
           (string (char names (mod index (length names)))))
          ((zerop (mod offset 12))
           (format nil "C~D" (+ (bound-value (piano-octave piano)) (floor offset 12)))))))

(defun draw-key-label (label x bottom white)
  "LABEL at the foot of the white key WHITE pixels wide at X: a letter in its middle, more at its left."
  (let ((room (- white (ui-cell-width *ui*))))
    (ui-text label (+ x (if (= 1 (length label)) (floor room 2) 3))
             (- bottom (ui-line-height *ui*) 1) :color 0)))

(defmethod draw-widget ((piano piano))
  (let ((white (piano-white-width piano))
        (x0 (widget-x piano)) (y0 (widget-y piano)) (height (widget-height piano)))
    (dotimes (index (piano-white-count))
      (let* ((x (+ x0 (* index white)))
             (offset (piano-white-offset index))
             (label (piano-key-label piano index offset)))
        (ui-fill-rect x y0 white height (piano-key-colour piano offset 7))
        (ui-rect x y0 white height :border)
        (when label (draw-key-label label x (+ y0 height) white))))
    (loop for (offset . index) in (piano-black-offsets)
          do (destructuring-bind (x y width black-height) (black-key-rect piano index)
               (ui-fill-rect x y width black-height (piano-key-colour piano offset 0))))))
