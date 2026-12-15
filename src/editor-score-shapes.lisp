(in-package #:clonsol.editors)

;;; What sheet music looks like (design.md, "Editors"; backlog items 048,
;;; 051 and 125): sizes from the UI font, clefs, accidentals, notes and
;;; rests as shapes, a bar as glyphs with beams and ties, and the small
;;; pictures of notes on the palette's buttons. Nothing here knows of the
;;; editor: editor-score-draw.lisp draws its pieces with these.

(defparameter *paper* 7 "The palette colour the score is drawn on.")
(defparameter *ink* 0 "The colour of the notes and staves.")
(defparameter *score-cursor* 12 "The colour of the cursor and the note it is on.")
(defparameter *score-playing* 8 "The colour of the line where the music plays.")

;;; Sizes, from the UI font: the staff space is two thirds of a line of
;;; text, so the lines and spaces of a staff are easy to tell apart and to hit.

(defvar *staff-space* nil
  "A staff space in pixels to draw with in place of the UI font's: the pictures on buttons are small.")

(defun staff-space ()
  (or *staff-space* (max 6 (round (* 2 (ui-line-height *ui*)) 3))))
(defun staff-pad () (* 2 (staff-space)))                 ; room above and below a staff
(defun staff-slot () (+ (* 4 (staff-space)) (* 2 (staff-pad))))
(defun step-width () (round (* 5 (staff-space)) 4))
(defun bar-lead () (round (* 6 (staff-space)) 5))         ; room before a bar's first note
(defun names-width ()
  "The room left of the staves for the instruments' names, each with the ▾ of its menu."
  (* 12 (ui-cell-width *ui*)))

;;; Where things are on a staff.

(defun step-x (bar-x time)
  "The left of sixteenth TIME in the bar starting at BAR-X."
  (+ bar-x (bar-lead) (* time (step-width))))

(defun top-line-step (clef)
  "The staff position of the top line: f5 in the G clef, a3 in the F clef."
  (if (eq clef :bass) (+ 5 (* 7 3)) (+ 3 (* 7 5))))

(defun position-y (top position)
  "The y of staff POSITION (0 the top line, 8 the bottom line, odd ones the spaces)."
  (+ top (round (* position (staff-space)) 2)))


;;; Drawing shapes.

(defun ui-polyline (points x y scale color &key (thick 2))
  "Lines through POINTS ((x y) in units of SCALE pixels) from X, Y, THICK pixels wide."
  (loop for ((x0 y0) (x1 y1)) on points
        while x1
        do (dotimes (offset thick)
             (ui-line (+ x offset (round (* scale x0))) (+ y (round (* scale y0)))
                      (+ x offset (round (* scale x1))) (+ y (round (* scale y1))) color))))

(defun ellipse-half-width (rx ry dy)
  "Half the width, rounded, of an ellipse with radii RX and RY at DY from its centre."
  (let ((height (/ dy ry)))
    (round (* rx (sqrt (max 0.0 (- 1.0 (expt height 2))))))))

(defun fill-ellipse (cx cy rx ry color &optional (hole-rx 0) (hole-ry 0))
  "A filled ellipse; with HOLE-RX and HOLE-RY, a ring around a hole that size."
  (loop for dy from (- ry) to ry
        for half = (ellipse-half-width rx ry dy)
        for hole = (if (< (abs dy) hole-ry) (ellipse-half-width hole-rx hole-ry dy) 0)
        do (if (plusp hole)
               (progn (ui-line (- cx half) (+ cy dy) (- cx hole) (+ cy dy) color)
                      (ui-line (+ cx hole) (+ cy dy) (+ cx half) (+ cy dy) color))
               (ui-line (- cx half) (+ cy dy) (+ cx half) (+ cy dy) color))))

(defun fill-dot (cx cy radius color)
  (fill-ellipse cx cy radius radius color))

(defparameter *treble-clef*
  '((0.15 0.0) (-0.1 -0.3) (-0.5 -0.1) (-0.5 0.4) (-0.1 0.8) (0.5 0.8) (0.9 0.3) (0.8 -0.4)
    (0.3 -0.9) (-0.3 -1.5) (-0.6 -2.2) (-0.4 -3.0) (0.0 -3.3) (0.2 -2.9) (0.1 -2.2)
    (-0.1 -1.0) (0.1 0.5) (0.2 1.6) (0.0 2.0) (-0.4 1.9) (-0.5 1.6))
  "The G clef as a line, in staff spaces from the G line.")

(defparameter *bass-clef*
  '((-0.5 0.0) (-0.5 -0.6) (0.0 -1.0) (0.6 -0.9) (1.0 -0.3) (0.9 0.5) (0.4 1.3) (-0.5 2.1))
  "The F clef's curve, in staff spaces from the F line.")

(defun draw-clef (clef x top)
  (let ((space (staff-space)))
    (if (eq clef :bass)
        (let ((y (position-y top 2)))
          (fill-dot (round (- x (* 0.4 space))) y (max 2 (round space 3)) *ink*)
          (ui-polyline *bass-clef* x y space *ink*)
          (fill-dot (round (+ x (* 1.4 space))) (- y (round space 2)) (max 1 (round space 5)) *ink*)
          (fill-dot (round (+ x (* 1.4 space))) (+ y (round space 2)) (max 1 (round space 5)) *ink*))
        (ui-polyline *treble-clef* x (position-y top 6) space *ink*))))

(defun draw-sharp (x y color)
  (let ((space (staff-space)))
    (flet ((at (dx dy) (list (+ x (round (* dx space))) (+ y (round (* dy space))))))
      (destructuring-bind ((ax ay) (bx by)) (list (at -0.2 -1.0) (at -0.2 1.1)) (ui-line ax ay bx by color))
      (destructuring-bind ((ax ay) (bx by)) (list (at 0.2 -1.1) (at 0.2 1.0)) (ui-line ax ay bx by color))
      (dotimes (thick 2)
        (destructuring-bind ((ax ay) (bx by)) (list (at -0.45 -0.25) (at 0.45 -0.45))
          (ui-line ax (+ ay thick) bx (+ by thick) color))
        (destructuring-bind ((ax ay) (bx by)) (list (at -0.45 0.45) (at 0.45 0.25))
          (ui-line ax (+ ay thick) bx (+ by thick) color))))))

(defun draw-flat (x y color)
  (let ((space (staff-space)))
    (ui-polyline '((-0.3 -1.6) (-0.3 0.5)) x y space color :thick 1)
    (ui-polyline '((-0.3 0.0) (0.0 -0.3) (0.35 -0.2) (0.3 0.1) (-0.3 0.5)) x y space color)))

(defun draw-natural (x y color)
  (let ((space (staff-space)))
    (ui-polyline '((-0.25 -1.1) (-0.25 0.5)) x y space color :thick 1)
    (ui-polyline '((0.25 -0.5) (0.25 1.1)) x y space color :thick 1)
    (ui-polyline '((-0.25 -0.25) (0.25 -0.45)) x y space color)
    (ui-polyline '((-0.25 0.45) (0.25 0.25)) x y space color)))

(defun draw-accidental (kind x y color)
  (ecase kind
    (:sharp (draw-sharp x y color))
    (:flat (draw-flat x y color))
    (:natural (draw-natural x y color))))

(defparameter *key-sharp-steps* '(38 35 39 36 33 37 34) "Where the sharps of a key go in the G clef: f5 c5 g5 d5 a4 e5 b4.")
(defparameter *key-flat-steps* '(34 37 33 36 32 35 31) "Where the flats go in the G clef: b4 e5 a4 d5 g4 c5 f4.")

(defun draw-key-signature (key clef x top)
  "KEY's sharps or flats from X on the staff at TOP; the F clef has them two octaves lower."
  (let ((steps (if (plusp key) *key-sharp-steps* *key-flat-steps*))
        (shift (if (eq clef :bass) 14 0))
        (space (staff-space)))
    (loop for step in (subseq steps 0 (abs key))
          for i from 0
          do (draw-accidental (if (plusp key) :sharp :flat)
                              (+ x (round (* 9 space i) 10) (floor space 2))
                              (position-y top (- (top-line-step clef) (- step shift)))
                              *ink*))))

(defun draw-time-signature (time x top)
  (let ((half (floor (ui-line-height *ui*) 2))
        (cell (ui-cell-width *ui*)))
    (loop for number in time
          for position in '(2 6)
          do (let ((text (princ-to-string number)))
               (ui-text text (- x (floor (* cell (length text)) 2)) (- (position-y top position) half)
                        :color *ink* :style :bold)))))

;;; Drawing notes and rests.

(defun head-radii ()
  (let ((space (staff-space)))
    (values (max 3 (round (* 13 space) 20)) (max 2 (floor space 2)))))

(defun draw-ledger-lines (cx top position &optional (color *ink*))
  (multiple-value-bind (rx) (head-radii)
    (flet ((ledger (p) (let ((y (position-y top p)))
                         (ui-line (- cx rx 3) y (+ cx rx 3) y color))))
      (loop for p from -2 downto position by 2 do (ledger p))
      (loop for p from 10 to position by 2 do (ledger p)))))

(defun draw-stem-and-flags (cx y length up color)
  (multiple-value-bind (rx) (head-radii)
    (let* ((space (staff-space))
           (stem-x (if up (+ cx rx -1) (- cx rx)))
           (end (if up (- y (round (* 7 space) 2)) (+ y (round (* 7 space) 2))))
           (flags (case length ((2 3) 1) (1 2) (t 0))))
      (ui-line stem-x y stem-x end color)
      (dotimes (i flags)
        (let ((from (if up (+ end (* i (round space 1.4))) (- end (* i (round space 1.4))))))
          (ui-polyline (if up '((0 0) (0.8 1.0) (0.7 1.8)) '((0 0) (0.8 -1.0) (0.7 -1.8)))
                       stem-x from space color))))))

(defun draw-tie (x0 x1 y below color)
  "A tie from X0 to X1 a little below (or above) Y."
  (let* ((space (staff-space))
         (base (+ y (if below (round (* 3 space) 4) (- (round (* 3 space) 4)))))
         (sag (if below (round space 2) (- (round space 2)))))
    (loop for i from 0 below 8
          do (flet ((point (k) (let ((u (/ k 8.0)))
                                 (list (round (+ x0 (* u (- x1 x0))))
                                       (round (+ base (* sag 4 u (- 1 u))))))))
               (destructuring-bind ((ax ay) (bx by)) (list (point i) (point (1+ i)))
                 (ui-line ax ay bx by color))))))

(defun draw-rest (cx top length color)
  (let* ((space (staff-space))
         (middle (position-y top 4))
         (width (round (* 6 space) 5)))
    (case length
      ((16) (ui-fill-rect (- cx (floor width 2)) (position-y top 2) width (max 2 (floor space 2)) color))
      ((8 12) (ui-fill-rect (- cx (floor width 2)) (- middle (max 2 (floor space 2))) width (max 2 (floor space 2)) color))
      ((4 6) (ui-polyline '((-0.1 -1.5) (0.4 -0.8) (-0.2 -0.2) (0.4 0.5) (-0.1 0.4) (0.2 1.1)) cx middle space color))
      ((2 3) (fill-dot (- cx (round space 3)) (- middle (round space 2)) (max 1 (round space 4)) color)
       (ui-polyline '((-0.3 -0.4) (0.4 -0.6) (-0.1 1.0)) cx middle space color))
      (t (fill-dot (- cx (round space 3)) (- middle (round space 2)) (max 1 (round space 4)) color)
       (fill-dot (- cx (round space 2)) (+ middle (round space 4)) (max 1 (round space 4)) color)
       (ui-polyline '((-0.3 -0.4) (0.5 -0.6) (-0.3 1.6)) cx middle space color)))
    (when (member length '(12 6 3))
      (fill-dot (+ cx width) (- middle (floor space 2)) (max 1 (floor space 5)) color))))

;;; A bar is drawn as glyphs: each note value a note or rest has to be
;;; written with. Eighths and sixteenths in the same beat are beamed (item
;;; 051); ties join the pieces of a note, and notes tied to the next.

(defstruct (mark (:constructor make-mark (note time length x position color accidental tie)))
  note time length x position color accidental
  tie                                   ; :piece or :event: tied to the next glyph
  (up t))

(defun note-mark-p (glyph) (not (rest-p (mark-note glyph))))

(defun bar-glyphs (bar bar-x clef key steps color-of tied-in)
  "The glyphs of BAR drawn from BAR-X: COLOR-OF gives an event's colour from its start."
  (let ((glyphs '()))
    (loop for event in bar
          for (note length) = event
          for start in (event-starts bar)
          for accidental in (bar-accidentals bar key tied-in)
          for color = (funcall color-of start length)
          do (if (and (rest-p note) (= length steps))
                 (push (whole-bar-rest-mark note start length bar-x color) glyphs)
                 (setf glyphs (nconc (event-marks event start bar-x clef color accidental) glyphs))))
    (nreverse glyphs)))

(defun whole-bar-rest-mark (note start length bar-x color)
  "The mark of the pause NOTE that fills its bar, LENGTH steps from START,
in the middle of the bar drawn from BAR-X."
  (make-mark note start 16 (+ bar-x (floor (+ (bar-lead) (* length (step-width))) 2))
             4 color nil nil))

(defun event-marks (event start bar-x clef color accidental)
  "The marks of EVENT from START, the last first: one for each written length
it is split into, the first with ACCIDENTAL, each tied to the next and the
last tied on when the event is."
  (destructuring-bind (note length &rest more-fields) event
    (declare (ignore more-fields))
    (let ((half-step (floor (step-width) 2))
          (place (if (rest-p note) 4 (- (top-line-step clef) (note-step note))))
          (marks '()))
      (loop for (piece . more) on (written-lengths length)
            for time = start then (+ time previous)
            for previous = piece
            for first = t then nil
            do (push (make-mark note time piece (+ (step-x bar-x time) half-step) place
                                color (and first accidental)
                                (cond ((rest-p note) nil)
                                      (more :piece)
                                      ((event-tied-p event) :event)))
                     marks))
      marks)))

(defun beat-length (time)
  "Sixteenths in a beat for beaming: a quarter, or a dotted quarter in 6/8 and 3/8."
  (if (= (second time) 8) 6 4))

(defun same-beat-p (glyph other beat)
  "Whether GLYPH and OTHER start in the same beat, BEAT steps long."
  (= (floor (mark-time glyph) beat) (floor (mark-time other) beat)))

(defun event-starting-at (bar start)
  "The event of BAR that starts at step START."
  (nth (position start (event-starts bar)) bar))

(defun beam-groups (glyphs beat)
  "Runs of at least two eighths and sixteenths in the same beat, to be beamed."
  (let ((groups '()) (run '()))
    (flet ((flush ()
             (when (cdr run) (push (reverse run) groups))
             (setf run '())))
      (dolist (glyph glyphs)
        (if (and (note-mark-p glyph) (< (mark-length glyph) 4))
            (progn (when (and run (not (same-beat-p glyph (first run) beat)))
                     (flush))
                   (push glyph run))
            (flush)))
      (flush))
    (reverse groups)))

(defun beams-of (length)
  "How many beams (or flags) a note LENGTH sixteenths long has."
  (case length ((2 3) 1) (1 2) (t 0)))

(defun stem-x (glyph)
  (multiple-value-bind (rx) (head-radii)
    (if (mark-up glyph) (+ (mark-x glyph) rx -1) (- (mark-x glyph) rx))))

(defun draw-beam-group (group top)
  "Stems to a beam over GROUP, a second beam between sixteenths, and a short one for a lone sixteenth."
  (let* ((space (staff-space))
         (up (> (/ (reduce #'+ group :key #'mark-position) (length group)) 4)))
    (dolist (glyph group) (setf (mark-up glyph) up))
    (let* ((sign (if up -1 1))
           (ys (mapcar (lambda (glyph) (position-y top (mark-position glyph))) group))
           (x0 (stem-x (first group))) (x1 (stem-x (car (last group))))
           (b0 (+ (first ys) (* sign (round (* 7 space) 2))))
           (b1 (+ b0 (clamp (- (car (last ys)) (first ys)) (- space) space))))
      (labels ((beam-y (x) (if (= x1 x0) b0 (round (+ b0 (* (- b1 b0) (/ (- x x0) (- x1 x0)))))))
               (thick-line (from to offset)
                 (dotimes (i (max 2 (round (* 9 space) 20)))
                   (let ((d (* (- sign) (+ offset i))))
                     (ui-line from (+ (beam-y from) d) to (+ (beam-y to) d) *ink*)))))
        ;; Keep every stem at least two and a half spaces long.
        (let ((shift (loop for glyph in group
                           for y in ys
                           maximize (* (- sign) (- (beam-y (stem-x glyph)) (+ y (* sign (round (* 5 space) 2))))))))
          (when (plusp shift) (decf b0 (* (- sign) shift)) (decf b1 (* (- sign) shift))))
        (loop for glyph in group
              for y in ys
              do (ui-line (stem-x glyph) y (stem-x glyph) (beam-y (stem-x glyph)) (mark-color glyph)))
        (thick-line x0 x1 0)
        (loop for (glyph next) on group
              for previous = nil then before
              for before = glyph
              when (= 2 (beams-of (mark-length glyph)))
                do (let ((offset (round (* 3 space) 4)))
                     (cond ((and next (= 2 (beams-of (mark-length next))))
                            (thick-line (stem-x glyph) (stem-x next) offset))
                           ((and previous (= 2 (beams-of (mark-length previous)))))
                           (next (thick-line (stem-x glyph) (+ (stem-x glyph) space) offset))
                           (t (thick-line (- (stem-x glyph) space) (stem-x glyph) offset)))))))))

(defun draw-mark (glyph top &optional (ledger *ink*))
  "A rest, or a note's head, ledger lines (in the colour LEDGER), dot and
accidental (stems and flags come after)."
  (let ((color (mark-color glyph)))
    (if (not (note-mark-p glyph))
        (draw-rest (mark-x glyph) top (mark-length glyph) color)
        (multiple-value-bind (rx ry) (head-radii)
          (let* ((x (mark-x glyph))
                 (position (mark-position glyph))
                 (y (position-y top position))
                 (length (mark-length glyph)))
            (draw-ledger-lines x top position ledger)
            (if (>= length 8)
                (fill-ellipse x y rx ry color (- rx 2) (- ry 1))
                (fill-ellipse x y rx ry color))
            (when (member length '(12 6 3))
              (fill-dot (+ x rx (floor (staff-space) 2)) (if (evenp position) (- y (floor (staff-space) 2)) y)
                        (max 1 (floor (staff-space) 5)) color))
            (when (mark-accidental glyph)
              (draw-accidental (mark-accidental glyph) (- x rx (staff-space)) y color)))))))

(defun draw-mark-tie (glyph next top)
  "The tie from GLYPH to NEXT, when GLYPH is tied and NEXT goes on with the same pitch."
  (multiple-value-bind (rx) (head-radii)
    (draw-tie (+ (mark-x glyph) rx) (- (mark-x next) rx) (position-y top (mark-position glyph))
              (mark-up glyph) (mark-color glyph))))

(defun same-pitch-p (a b)
  (and (not (rest-p a)) (not (rest-p b)) (eql (note-pitch a) (note-pitch b))))

(defun draw-glyphs (glyphs top time)
  "Draw GLYPHS on the staff at TOP; return the last one if it is tied out of the bar."
  (let ((groups (beam-groups glyphs (beat-length time))))
    (dolist (glyph glyphs)
      (setf (mark-up glyph) (> (mark-position glyph) 4))
      (draw-mark glyph top))
    (dolist (group groups) (draw-beam-group group top))
    (dolist (glyph glyphs)
      (when (and (note-mark-p glyph) (< (mark-length glyph) 16)
                 (notany (lambda (group) (member glyph group)) groups))
        (draw-stem-and-flags (mark-x glyph) (position-y top (mark-position glyph)) (mark-length glyph)
                             (mark-up glyph) (mark-color glyph))))
    (loop for (glyph next) on glyphs
          when (mark-tie glyph)
            do (cond ((null next) (return glyph))
                     ((same-pitch-p (mark-note glyph) (mark-note next)) (draw-mark-tie glyph next top))))))

;;; The pictures on the palette's buttons: a note of each value, a dotted
;;; note, a rest, a sharp and a flat, drawn with the staff's own shapes.

(defun draw-picture (picture cx y height color)
  "PICTURE (a note value in sixteenths, :dot, :rest, :sharp or :flat) around CX in the HEIGHT pixels below Y."
  (let* ((*staff-space* (max 4 (floor height 6)))
         (space *staff-space*)
         (middle (+ y (floor height 2)))
         (head-y (+ middle (round (* 3 space) 2))))   ; low, so the stem fits above it
    (case picture
      (:rest (draw-rest cx (- middle (* 2 space)) 4 color))
      ((:sharp :flat) (draw-accidental picture cx middle color))
      (t (let ((value (if (eq picture :dot) 6 picture)))
           (multiple-value-bind (rx ry) (head-radii)
             (if (>= value 8)
                 (fill-ellipse cx head-y rx ry color (- rx 2) (- ry 1))
                 (fill-ellipse cx head-y rx ry color))
             (when (eq picture :dot)
               (fill-dot (+ cx rx (floor space 2) 1) head-y (max 1 (floor space 4)) color))
             (when (< value 16)
               (draw-stem-and-flags cx head-y (if (eq picture :dot) 4 value) t color))))))))
