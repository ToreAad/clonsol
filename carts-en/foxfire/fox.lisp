(in-package #:cart.foxfire)

;;; THE FOX: how Spark runs, jumps and dashes along.
;;;
;;; The place (X and Y) is whole pixels. Speed is measured in sixteenths of
;;; a pixel per frame: the speed 24 is one and a half pixels in each frame.
;;; What does not make a whole pixel is saved in REST-X and REST-Y for the
;;; next frame. The fox is moved one pixel at a time and stops at the pixel
;;; before she would have stood inside a wall. That way she can never go
;;; through anything.

(defstruct fox
  (x 0) (y 0)                 ; the top left corner of the sprite
  (rest-x 0) (rest-y 0)
  (speed-x 0) (speed-y 0)
  (facing 1)                  ; 1 to the right, -1 to the left
  (on-ground nil)
  (grace 0)                   ; frames she can still jump after walking off an edge
  (jump-wish 0)               ; frames a press on Z is remembered before she lands
  (rising nil)                ; true on the way up in a jump
  (air-jumps 0)               ; jumps she has left in the air
  (fire-dashes 0)             ; fire dashes she has left
  (dash-time 0)               ; frames left of the fire dash she is in
  (drop 0))                   ; frames she falls through bridges

(defvar *fox* (make-fox) "Spark.")

;;; The numbers that decide how the fox feels to steer. Try changing them!

(defparameter *run-speed* 24 "The speed she runs at.")
(defparameter *ground-push* 6 "How quickly she gets up speed on the ground.")
(defparameter *air-push* 4 "How quickly she can turn in the air.")
(defparameter *ice-push* 1 "How quickly she gets up speed (and brakes) on ice.")
(defparameter *gravity* 5 "How much her falling speed grows each frame.")
(defparameter *fastest-fall* 60 "She never falls faster than this.")
(defparameter *jump-speed* 64 "The speed upwards in a jump.")
(defparameter *air-jump-speed* 56 "The speed upwards in an air jump.")
(defparameter *dash-speed* 56 "The speed of a fire dash straight ahead or straight up.")
(defparameter *slanted-dash-speed* 40 "The speed each way in a slanted fire dash.")
(defparameter *dash-frames* 7 "How many frames a fire dash lasts.")
(defparameter *spring-speed* 100 "The speed upwards from a springy branch.")

;;; What she has learned. The flames give her new ways to leap.

(defvar *can-fire-dash* nil "True when she has the green flame.")
(defvar *can-air-jump* nil "True when she has the pink flame.")
(defvar *endless-fire-dash* nil "True when she has the violet flame: fire dashes without end.")
(defvar *wind* 0 "How hard the wind pushes her to the right just now (negative: to the left).")

;;; Collisions. The fox is a little narrower than the sprite: 6 pixels wide, 7 high.

(defun crashes-p (x y)
  "True if the fox, with the sprite at X, Y, would stand inside solid ground."
  (or (solid-p (+ x 1) (+ y 1)) (solid-p (+ x 6) (+ y 1))
      (solid-p (+ x 1) (+ y 7)) (solid-p (+ x 6) (+ y 7))))

(defun bridge-below-p (x y)
  "True if the feet are just reaching the top of a bridge or a cloud at X, Y."
  (and (= 0 (mod (+ y 7) 8))
       (or (tile-has-p (+ x 1) (+ y 7) 1) (tile-has-p (+ x 6) (+ y 7) 1))))

(defun stopped-below-p (f y)
  "True if something stops the fox F on the way down to Y."
  (or (crashes-p (fox-x f) y)
      (and (= 0 (fox-drop f)) (bridge-below-p (fox-x f) y))))

(defun under-feet-p (f flag)
  "True if the tile under one of the feet has FLAG."
  (let ((y (+ (fox-y f) 8)))
    (or (tile-has-p (+ (fox-x f) 1) y flag) (tile-has-p (+ (fox-x f) 6) y flag))))

;;; Ice that is smashed.

(defun smash-tile (tx ty)
  "Smash the block of ice in tile TX, TY."
  (change-tile tx ty 0)
  (burst (+ 4 (* 8 tx)) (+ 4 (* 8 ty)) 10 '(7 12 12 6) :speed 30 :gravity 3)
  (sfx 'crack)
  (tell 'shake 3))

(defun smash-around (x y)
  "Smash the blocks of ice the fox would hit with the sprite at X, Y."
  (dolist (corner '((1 1) (6 1) (1 7) (6 7)))
    (let ((px (+ x (first corner)))
          (py (+ y (second corner))))
      (when (tile-has-p px py 4)
        (smash-tile (floor px 8) (floor py 8))))))

;;; Moving, one pixel at a time.

(defun whole-steps (rest speed)
  "Add SPEED to REST. The answer is two values: how many whole pixels it
came to, and the new rest."
  (truncate (+ rest speed) 16))

(defun move-x (f)
  (multiple-value-bind (steps rest) (whole-steps (fox-rest-x f) (fox-speed-x f))
    (setf (fox-rest-x f) rest)
    (dotimes (i (abs steps))
      (let ((new (+ (fox-x f) (signum steps))))
        (when (> (fox-dash-time f) 0)
          (smash-around new (fox-y f)))
        (when (crashes-p new (fox-y f))
          (setf (fox-speed-x f) 0 (fox-rest-x f) 0)
          (return))
        (setf (fox-x f) new)))))

(defun land (f)
  "The fox F hits the ground."
  (when (> (fox-speed-y f) 36)
    (dust (fox-x f) (+ (fox-y f) 7))))

(defun slip-past (f y)
  "The fox F bumped her head on a corner on the way up to Y. If there is
room two pixels to the side, she slips past. True if it worked."
  (dolist (dx '(1 -1 2 -2))
    (unless (crashes-p (+ (fox-x f) dx) y)
      (incf (fox-x f) dx)
      (return t))))

(defun move-up (f steps)
  (dotimes (i steps)
    (let ((new (- (fox-y f) 1)))
      (when (> (fox-dash-time f) 0)
        (smash-around (fox-x f) new))
      (when (and (crashes-p (fox-x f) new) (not (slip-past f new)))
        (setf (fox-speed-y f) 0 (fox-rest-y f) 0)
        (return))
      (setf (fox-y f) new))))

(defun move-down (f steps)
  (dotimes (i steps)
    (let ((new (+ (fox-y f) 1)))
      (when (stopped-below-p f new)
        (land f)
        (setf (fox-speed-y f) 0 (fox-rest-y f) 0)
        (return))
      (setf (fox-y f) new))))

(defun move-y (f)
  (multiple-value-bind (steps rest) (whole-steps (fox-rest-y f) (fox-speed-y f))
    (setf (fox-rest-y f) rest)
    (if (< steps 0)
        (move-up f (- steps))
        (move-down f steps))))

;;; The ground, jumps and falling.

(defun refill-leaps (f)
  "Give the fox her air jump and her fire dash back, as when she lands."
  (setf (fox-air-jumps f) (if *can-air-jump* 1 0))
  (when (= 0 (fox-dash-time f))
    (setf (fox-fire-dashes f) (if *can-fire-dash* 1 0))))

(defun feel-ground (f)
  "Find out if the fox is standing on something."
  (cond ((and (>= (fox-speed-y f) 0) (stopped-below-p f (+ (fox-y f) 1)))
         (setf (fox-on-ground f) t (fox-grace f) 5)
         (refill-leaps f))
        (t (setf (fox-on-ground f) nil)
           (when (> (fox-grace f) 0) (decf (fox-grace f))))))

(defun take-off (f speed)
  "Send the fox upwards with SPEED."
  (setf (fox-speed-y f) (- speed) (fox-rest-y f) 0
        (fox-rising f) t (fox-grace f) 0 (fox-jump-wish f) 0
        (fox-on-ground f) nil))

(defun try-jump (f)
  "Jump if Z was just pressed and the fox has something to jump from."
  (when *z-pressed* (setf (fox-jump-wish f) 5))
  (when (> (fox-jump-wish f) 0)
    (decf (fox-jump-wish f))
    (cond ((and (btn :down) (fox-on-ground f) (under-feet-p f 1)
                (not (crashes-p (fox-x f) (+ (fox-y f) 1))))
           (setf (fox-drop f) 8 (fox-jump-wish f) 0))
          ((> (fox-grace f) 0)
           (take-off f *jump-speed*)
           (dust (fox-x f) (+ (fox-y f) 7))
           (sfx 'jump))
          ((> (fox-air-jumps f) 0)
           (decf (fox-air-jumps f))
           (take-off f *air-jump-speed*)
           (ring (+ (fox-x f) 4) (+ (fox-y f) 6) '(14 14 7))
           (sfx 'air-jump)))))

(defun fall (f)
  "Gravity pulls the fox down. If you let go of Z on the way up, she turns
sooner: that makes a short press a small jump and a long press a high one."
  (unless (fox-on-ground f)
    (let ((gravity (if (and (fox-rising f) (not *z-held*)) (* 3 *gravity*) *gravity*)))
      (setf (fox-speed-y f) (min *fastest-fall* (+ (fox-speed-y f) gravity)))))
  (when (>= (fox-speed-y f) 0)
    (setf (fox-rising f) nil)))

(defun steer (f)
  "Left and right: her speed gets a little closer to running speed each frame."
  (let ((direction (direction-x))
        (push (cond ((not (fox-on-ground f)) *air-push*)
                    ((under-feet-p f 3) *ice-push*)
                    (t *ground-push*))))
    (unless (= 0 direction) (setf (fox-facing f) direction))
    (setf (fox-speed-x f) (closer (fox-speed-x f) (* direction *run-speed*) push))))

;;; Fire dash: a short, quick leap straight ahead, straight up or slanted.

(defun start-fire-dash (f)
  (let ((dx (direction-x))
        (dy (if (btn :up) -1 0)))
    (when (and (= 0 dx) (= 0 dy)) (setf dx (fox-facing f)))
    (unless (= 0 dx) (setf (fox-facing f) dx))
    (let ((speed (if (or (= 0 dx) (= 0 dy)) *dash-speed* *slanted-dash-speed*)))
      (setf (fox-speed-x f) (* dx speed) (fox-speed-y f) (* dy speed)
            (fox-rest-x f) 0 (fox-rest-y f) 0
            (fox-dash-time f) *dash-frames*
            (fox-rising f) nil))
    (unless *endless-fire-dash* (decf (fox-fire-dashes f)))
    (sfx 'dash)
    (tell 'shake 2)))

(defun try-fire-dash (f)
  (when (and *x-pressed* *can-fire-dash* (> (fox-fire-dashes f) 0) (= 0 (fox-dash-time f)))
    (start-fire-dash f)))

(defun continue-fire-dash (f)
  "One frame of a fire dash: full speed, no gravity and a tail of sparks."
  (new-particle (+ (fox-x f) 4 (roll-between -2 2)) (+ (fox-y f) 4 (roll-between -2 2))
                0 0 (+ 6 (roll 8)) (pick (tail-colours)))
  (decf (fox-dash-time f))
  (when (= 0 (fox-dash-time f))
    (setf (fox-speed-x f) (clamp (- *run-speed*) (fox-speed-x f) *run-speed*)
          (fox-speed-y f) (if (< (fox-speed-y f) 0) -24 0))))

(defun tail-colours ()
  "The colours of the sparks from her tail: more of them the more flames the fox has."
  (append '(10 9)
          (if *can-fire-dash* '(11 11) '())
          (if *can-air-jump* '(14 14) '())
          (if *endless-fire-dash* '(13 13 7) '())))

;;; Dangers.

(defun check-dangers (f)
  "Tell if the fox has fallen out of the level or hit something dangerous."
  (let ((x (fox-x f)) (y (fox-y f)))
    (when (or (> y (+ *bottom* 8))
              (dangerous-p (+ x 2) (+ y 3)) (dangerous-p (+ x 5) (+ y 3))
              (dangerous-p (+ x 2) (+ y 7)) (dangerous-p (+ x 5) (+ y 7)))
      (tell 'died))))

;;; One frame of the fox.

(defun update-fox (f)
  (feel-ground f)
  (when (> (fox-drop f) 0) (decf (fox-drop f)))
  (try-fire-dash f)
  (cond ((> (fox-dash-time f) 0)
         (continue-fire-dash f))
        (t (steer f)
           (try-jump f)
           (fall f)))
  (incf (fox-rest-x f) (if (fox-on-ground f) (floor *wind* 2) *wind*))
  (move-x f)
  (move-y f)
  (check-dangers f))

(defun fox-picture (f)
  "Which sprite shows the fox right now."
  (cond ((> (fox-dash-time f) 0) 9)
        ((not (fox-on-ground f)) (if (< (fox-speed-y f) 0) 7 8))
        ((> (abs (fox-speed-x f)) 6) (+ 3 (mod (floor (frame-count) 3) 4)))
        (t (+ 1 (mod (floor (frame-count) 24) 2)))))

(defun place-fox (x y)
  "Put the fox at rest at the point X, Y."
  (setf *fox* (make-fox :x x :y y))
  (refill-leaps *fox*))
