(in-package #:cart.foxfire)

;;; DRAWING: the sky, the mountains, the northern lights, the level and the
;;; numbers at the top.
;;;
;;; The picture is built from the back: first the sky, then what is far
;;; away, and at last what is nearest. What is far away moves slower than
;;; the level when the camera moves. That makes the picture look deep.

(defvar *camera-x* 0 "The point in the level that is at the top left of the screen.")
(defvar *camera-y* 0)
(defvar *shake* 0 "How many more frames the screen will shake.")

(defun camera-goal-x ()
  (clamp *left* (+ (fox-x *fox*) -60 (* 10 (fox-facing *fox*))) (- *right* 128)))

(defun camera-goal-y ()
  (clamp *top* (- (fox-y *fox*) 68) (- *bottom* 128)))

(defun glide (now goal)
  "NOW moved part of the way towards GOAL: the camera glides after the fox."
  (let ((step (truncate (- goal now) 5)))
    (cond ((/= 0 step) (+ now step))
          ((< now goal) (+ now 1))
          ((> now goal) (- now 1))
          (t now))))

(defun update-camera (&optional at-once)
  "Let the camera follow the fox. With AT-ONCE it jumps straight there."
  (setf *camera-x* (if at-once (camera-goal-x) (glide *camera-x* (camera-goal-x)))
        *camera-y* (if at-once (camera-goal-y) (glide *camera-y* (camera-goal-y))))
  (when (> *shake* 0) (decf *shake*)))

;;; The sky.

(defvar *stars* '() "The stars, as lists (X Y TWINKLE).")
(defvar *mountains* (make-array 256 :initial-element 0) "The height of the mountains far away.")

(defparameter *peaks* '((10 34) (44 56) (78 30) (112 62) (150 38) (188 58) (226 40))
  "The mountain peaks far away, as lists (X HEIGHT).")

(defun distance-around (a b)
  "The distance between A and B along a ring that is 256 long."
  (let ((d (mod (- a b) 256)))
    (min d (- 256 d))))

(defun mountain-height (x)
  "The height of the mountains at X: the highest of the peaks, which all slope downwards."
  (let ((highest 6))
    (dolist (peak *peaks*)
      (setf highest (max highest (- (second peak) (distance-around x (first peak))))))
    (+ highest (sway (* x 29) 2))))

(defun make-sky ()
  "Work out the mountains and scatter the stars. Done once, in INIT."
  (dotimes (x 256)
    (setf (aref *mountains* x) (mountain-height x)))
  (setf *stars* '())
  (dotimes (i 46)
    (push (list (roll 128) (roll 84) (roll 64)) *stars*)))

(defun draw-stripes (y0 y1 step colour)
  "Level lines in COLOUR on every STEP-th row from Y0 to Y1. Many lines look
dark and few look light: that is how two colours are blended into each
other, without costing more than a few lines."
  (do ((y y0 (+ y step)))
      ((> y y1))
    (line 0 y 127 y colour)))

(defun draw-night-sky ()
  "Black at the top, turning into night blue."
  (cls (dimmed 1))
  (rectfill 0 0 127 19 0)
  (draw-stripes 20 29 2 0)
  (draw-stripes 31 42 3 0)
  (draw-stripes 45 57 4 0))

(defun draw-stars ()
  (dolist (star *stars*)
    (let ((twinkle (mod (+ (third star) (floor (frame-count) 4)) 64)))
      (unless (< twinkle 4)
        (pset (first star) (second star) (if (< twinkle 40) 6 7))))))

(defun draw-moon (x y)
  (circfill x y 9 7)
  (circfill (- x 3) (- y 2) 2 6)
  (circfill (+ x 3) (+ y 4) 1 6)
  (pset (+ x 4) (- y 4) 6)
  (pset (- x 4) (+ y 4) 6))

(defun draw-mountains (base colour snow-colour)
  "The mountains far away, with snow on the highest peaks. They are drawn as
columns two pixels wide."
  (let ((start (floor *camera-x* 8)))
    (dotimes (i 64)
      (let* ((x (* 2 i))
             (height (aref *mountains* (mod (+ x start) 256)))
             (top (- base height)))
        (rectfill x top (+ x 1) 127 colour)
        (when (> height 34)
          (rectfill x top (+ x 1) (+ top (floor (- height 34) 3)) snow-colour))))))

(defun draw-spruce-shadow (x base)
  "A dark spruce with its top 22 pixels above BASE: three layers of branches,
each wider at the bottom than at the top."
  (dotimes (row 21)
    (let ((half (+ 1 (floor row 4) (floor (mod row 7) 2))))
      (line (- x half) (+ (- base 22) row) (+ x half) (+ (- base 22) row) 0))))

(defun draw-spruces (base)
  "Dark spruces some way off. They move half as fast as the level."
  (let ((start (mod (floor *camera-x* 2) 44)))
    (dotimes (i 4)
      (draw-spruce-shadow (+ 8 (- (* 44 i) start)) (- base (mod (* i 5) 7))))
    (rectfill 0 (- base 2) 127 127 0)))

(defvar *wind-drift* 0 "How far the wind has blown the snow along.")

(defun draw-snowfall (how-many)
  "Snowflakes drifting down. Each flake has its own speed, and the wind takes them along."
  (let ((time (frame-count))
        (x0 (- (floor *wind-drift* 2) (floor *camera-x* 2)))
        (y0 (- (floor *camera-y* 2))))
    (dotimes (i how-many)
      (let ((speed (+ 2 (mod i 3))))
        (pset (mod (+ x0 (* i 53) (floor (* time speed) 8)) 128)
              (mod (+ y0 (* i 37) (floor (* time speed) 3)) 128)
              (if (= 0 (mod i 3)) 6 7))))))

(defun draw-gust ()
  "Lines that rush past when the wind takes hold, so you see which way it blows."
  (let ((time (frame-count)))
    (dotimes (i 7)
      (let ((x (- (mod (- (* i 47) (* time 6)) 160) 16))
            (y (mod (+ (* i 29) (floor time 2)) 128)))
        (line x y (+ x 5 (mod i 3)) y (if (evenp i) 6 13))))))

;;; The northern lights. A curtain is 64 rays side by side. The lower edge
;;; ripples, and the rays are long and short in turn: at the bottom a bright
;;; band, and above it a thin, darker line that fades away upwards.
;;;
;;; Working out a ray takes time. So only one of the three curtains is
;;; worked out in each frame, and the answers are kept in tables that the
;;; drawing reads from. Northern lights move slowly, so nobody can tell.

(defparameter *curtains* '((40 90 13 2) (58 170 14 2) (76 0 11 3))
  "The curtains: the height of the lower edge, a phase that makes them
different, and the light and the dark colour. First the violet one, then
the pink, then the green.")

(defvar *ray-y* (make-array 192 :initial-element 0) "The lower edge of each ray.")
(defvar *ray-length* (make-array 192 :initial-element 0) "The length of each ray; 0 is none.")

(defun work-out-curtain (number strength)
  "Fill in the tables for curtain NUMBER. STRENGTH goes from 0 to 100: the
stronger, the more and the longer the rays."
  (let* ((curtain (nth number *curtains*))
         (y0 (first curtain))
         (phase (second curtain))
         (time (floor (frame-count) 3)))
    (dotimes (i 64)
      (let* ((angle (+ (* i 4) phase))
             (fold (+ (wave (+ (* i 22) (* time 3) phase)) (wave (- (* i 8) time phase))))
             (place (+ i (* 64 number))))
        (setf (aref *ray-y* place)
              (+ y0 (sway (+ angle time) 7) (sway (- (* angle 3) (* time 2)) 2)))
        (setf (aref *ray-length* place)
              (if (and (< (mod (* i 37) 100) strength) (> fold -150))
                  (floor (* (+ 40 strength) (+ 5 (floor (+ fold 254) 18))) 140)
                  0))))))

(defun draw-curtain (number)
  "Draw curtain NUMBER from the tables."
  (let ((light (third (nth number *curtains*)))
        (dark (fourth (nth number *curtains*))))
    (dotimes (i 64)
      (let ((length (aref *ray-length* (+ i (* 64 number))))
            (y (aref *ray-y* (+ i (* 64 number))))
            (x (* 2 i)))
        (when (> length 0)
          (line x (- y length) x y dark)
          (rectfill x (- y (floor length 4)) (+ x 1) y light))))))

(defun draw-northern-lights (strength)
  "The northern lights: one curtain for each flame."
  (when (> strength 0)
    (work-out-curtain (mod (frame-count) 3) strength)
    (dotimes (number 3)
      (draw-curtain number))))

;;; Skypeak itself: the mountain the fox climbs. It is narrow at the top and
;;; wide at the bottom, and the ledges in the level stick out from it. How
;;; wide it is at each height is worked out once and kept in a table.

(defvar *skypeak-width* (make-array 384 :initial-element 0)
  "Half the width of Skypeak for each line down from the top.")

(defun make-skypeak ()
  (dotimes (height 384)
    (setf (aref *skypeak-width* height)
          (+ 22 (floor height 5) (sway (* height 7) 5)))))

(defun draw-skypeak ()
  "The mountain is drawn on every other line. Then it blends with the night
sky and seems to lie far behind the ledges."
  (let ((middle (- (+ *left* 92) *camera-x*))
        (above (- *camera-y* *top*)))
    (do ((y (mod *camera-y* 2) (+ y 2)))
        ((> y 127))
      (let ((half (aref *skypeak-width* (clamp 0 (+ above y) 383))))
        (line (- middle half) y (+ middle half) y 2)))))

;;; The background in each area.

(defvar *northern-lights* 0 "How strong the northern lights are on the Summit, from 0 to 100.")

(defun draw-background ()
  (case *area*
    (forest (draw-night-sky)
            (draw-stars)
            (draw-moon 98 24)
            (draw-mountains 104 2 13)
            (draw-spruces 112))
    (cave (cls 0))
    (mountain (draw-night-sky)
              (draw-skypeak)
              (draw-stars)
              (draw-moon 20 26))
    (summit (draw-night-sky)
            (draw-stars)
            (draw-northern-lights *northern-lights*)
            (draw-mountains 132 2 13))))

;;; The level, the things and the fox.

(defvar *fox-sprite* nil "The sprite to draw the fox with in a scene, or NIL for the usual one.")
(defvar *fox-visible* t "False while the fox is gone after a fall.")

(defun draw-fox ()
  (when *fox-visible*
    (let ((f *fox*))
      (spr (or *fox-sprite* (fox-picture f)) (fox-x f) (fox-y f) :flip-x (< (fox-facing f) 0)))))

(defun draw-level ()
  "The tiles that are on the screen. Only tiles with flag 7 are drawn."
  (let* ((tx (max (floor *camera-x* 8) (floor *left* 8)))
         (ty (max (floor *camera-y* 8) (floor *top* 8)))
         (width (min 17 (- (floor *right* 8) tx)))
         (height (min 17 (- (floor *bottom* 8) ty))))
    (tilemap :cx tx :cy ty :x (* 8 tx) :y (* 8 ty) :w width :h height :layer 128)))

(defun shaken (x phase)
  "X moved a little this way or that while the screen shakes."
  (if (> *shake* 0) (+ x (sway (+ phase (* 90 (frame-count))) 1)) x))

(defun draw-filling ()
  "The rock inside the ground: wide rectangles instead of one sprite per tile.
See MAKE-FILLING in world.lisp."
  (let ((first-row (max 0 (floor (- *camera-y* *top*) 8)))
        (last-row (min (- (length *filling*) 1) (floor (- (+ *camera-y* 127) *top*) 8))))
    (do ((row first-row (+ row 1)))
        ((> row last-row))
      (let ((y (+ *top* (* 8 row))))
        (dolist (run (aref *filling* row))
          (when (and (<= (first run) (+ *camera-x* 127)) (>= (second run) *camera-x*))
            (rectfill (first run) y (second run) (+ y 7) (third run))))))))

(defun draw-world ()
  (camera (shaken *camera-x* 0) (shaken *camera-y* 64))
  (draw-filling)
  (draw-level)
  (draw-things)
  (draw-fox)
  (draw-particles)
  (camera))

;;; The dark in the cave. The cave is drawn as usual. Then the dark is laid
;;; over it as black lines on every other row, with a round hole where the
;;; fox shines. When the troll has given up its flame, it lights the whole cave.

(defun draw-cave-wall ()
  "The wall at the back of the cave: wide columns from above and below."
  (rectfill 0 0 127 127 0)
  (let ((start (floor *camera-x* 12)))
    (dotimes (i 32)
      (let ((height (aref *mountains* (mod (* 4 (+ i start)) 256)))
            (x (* 4 i)))
        (rectfill x 0 (+ x 3) (floor height 2) 1)
        (rectfill x (- 127 (floor height 3)) (+ x 3) 127 1)))))

(defun light-radius ()
  "How far the fox shines. The light flickers a little."
  (+ 34 (sway (* 9 (frame-count)) 1)))

(defun draw-dark (x y radius)
  "Black lines on every other row, except in a circle around X, Y.
On each row ISQRT works out how wide the circle is just there."
  (do ((row (mod *camera-y* 2) (+ row 2)))
      ((> row 127))
    (let ((dy (abs (- row y))))
      (cond ((>= dy radius) (line 0 row 127 row 0))
            (t (let ((half (isqrt (- (* radius radius) (* dy dy)))))
                 (line 0 row (- x half) row 0)
                 (line (+ x half) row 127 row 0)))))))

(defun draw-cave ()
  (draw-cave-wall)
  (draw-world)
  (unless *can-air-jump*
    (draw-dark (- (+ (fox-x *fox*) 4) *camera-x*)
               (- (+ (fox-y *fox*) 4) *camera-y*)
               (light-radius))))

;;; The numbers at the top.

(defun draw-small-flame (x colour has-it)
  (let ((c (if has-it colour 5)))
    (line x 3 x 6 c)
    (line (- x 1) 4 (- x 1) 6 c)
    (line (+ x 1) 5 (+ x 1) 6 c)
    (when has-it (pset x 5 7))))

(defun draw-overview ()
  "The embers and the flames the fox has."
  (spr 14 1 1)
  (shadow-text (two-digits *embers*) 9 2 7)
  (draw-small-flame 112 11 *can-fire-dash*)
  (draw-small-flame 117 14 *can-air-jump*)
  (draw-small-flame 122 13 *endless-fire-dash*))

;;; Big letters for the title. Each letter is seven rows of five characters,
;;; and each character that is not a full stop becomes a little square.

(defparameter *big-letters*
  '((#\F "#####" "#...." "#...." "####." "#...." "#...." "#....")
    (#\O "#####" "#...#" "#...#" "#...#" "#...#" "#...#" "#####")
    (#\X "#...#" "#...#" ".#.#." "..#.." ".#.#." "#...#" "#...#")
    (#\I "#####" "..#.." "..#.." "..#.." "..#.." "..#.." "#####")
    (#\R "####." "#...#" "#...#" "####." "#.#.." "#..#." "#...#")
    (#\E "#####" "#...." "#...." "####." "#...." "#...." "#####")
    (#\T "#####" "..#.." "..#.." "..#.." "..#.." "..#.." "..#..")
    (#\H "#...#" "#...#" "#...#" "#####" "#...#" "#...#" "#...#")
    (#\N "#...#" "##..#" "##..#" "#.#.#" "#..##" "#..##" "#...#")
    (#\D "####." "#...#" "#...#" "#...#" "#...#" "#...#" "####.")
    (#\Space "....." "....." "....." "....." "....." "....." "....."))
  "The letters we need, as squares.")

(defun runs-in-row (string row)
  "The runs of filled squares in ROW of the letters in STRING, as lists
(COLUMN ROW WIDTH). The columns are counted along the whole string, six
for each letter."
  (let ((runs '())
        (start nil))
    (dotimes (i (length string))
      (let ((squares (nth (+ row 1) (assoc (char string i) *big-letters*))))
        (dotimes (column 6)
          (let ((here (+ column (* 6 i))))
            (cond ((and (< column 5) (char= #\# (char squares column)))
                   (unless start (setf start here)))
                  (start
                   (push (list start row (- here start)) runs)
                   (setf start nil)))))))
    runs))

(defvar *runs* '() "The runs in the strings drawn so far, so they are only worked out once.")

(defun big-runs (string)
  "All the runs in STRING. The first time they are worked out; after that they are remembered."
  (let ((known (assoc string *runs* :test #'string=)))
    (unless known
      (setf known (cons string (mapcan (lambda (row) (runs-in-row string row)) '(0 1 2 3 4 5 6))))
      (push known *runs*))
    (rest known)))

(defun draw-big-text (string y size colours)
  "Write STRING with big letters in the middle of the screen: first a dark
outline (each run one pixel bigger on all sides), then the runs in colours."
  (let ((x0 (- 64 (floor (* size (- (* 6 (length string)) 1)) 2)))
        (runs (big-runs string)))
    (dolist (run runs)
      (let ((x (+ x0 (* size (first run))))
            (y1 (+ y (* size (second run)))))
        (rectfill (- x 1) (- y1 1) (+ x (* size (third run))) (+ y1 size 1) 1)))
    (dolist (run runs)
      (let ((x (+ x0 (* size (first run))))
            (y1 (+ y (* size (second run)))))
        (rectfill x y1 (+ x (* size (third run)) -1) (+ y1 size -1)
                  (nth (second run) colours))))))

;;; The title picture.

(defun fire-colours ()
  "The colours down the letters of the title. They move slowly, like flames."
  (let ((colours '(7 10 10 9 9 8 8 9 10))
        (start (mod (floor (frame-count) 6) 3)))
    (subseq colours start (+ start 7))))

(defun draw-snowdrift ()
  "The drift the fox sits on in the title picture, with a blue shadow at the edge."
  (circfill 32 198 92 7)
  (circ 32 198 92 13)
  (circ 32 198 93 13)
  (circfill 124 192 70 6)
  (circ 124 192 70 13))

(defun draw-title-background (strength)
  (draw-night-sky)
  (draw-stars)
  (draw-northern-lights strength)
  (draw-mountains 140 2 13))

(defun draw-title ()
  (draw-title-background 100)
  (draw-snowdrift)
  (sspr 80 0 8 8 34 91 :dw 16 :dh 16)
  (draw-big-text "FOXFIRE" 8 3 (fire-colours))
  (centred-shadow "a tale of the northern lights" 33 7 0)
  (when (< (mod (frame-count) 30) 20)
    (centred-shadow "Press Z" 112 10)))

(defun draw-record (best)
  "The best result so far, if there is one: BEST is (EMBERS FRAMES)."
  (when best
    (centred-shadow (format nil "Best: ~D embers in ~A" (first best) (clock (second best)))
                    41 6 0)))
