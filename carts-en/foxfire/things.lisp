(in-package #:cart.foxfire)

;;; THINGS: everything that stands in the level and does something: embers,
;;; cairns, icicles, gloombugs, springy branches, the flames and those you
;;; meet.
;;;
;;; Each thing is made from a mark on the map (see world.lisp). UPDATE-THINGS
;;; lets each thing do its part in every frame, and DRAW-THINGS draws them.

(defstruct thing
  kind                        ; what it is: EMBER, CAIRN, ICICLE ...
  x y                         ; the top left corner, in pixels
  mark                        ; the mark on the map it came from
  (state 'waiting)
  (counter 0)
  (speed 0)
  (rest 0)
  (gone nil))                 ; true when it should not be there any more

(defvar *things* '() "The things in the area the fox is in.")
(defvar *taken* '() "The marks of the embers and flames that are taken.")
(defvar *lit* '() "The marks of the cairns that are lit.")
(defvar *talked-to* '() "Those the fox has talked to.")
(defvar *embers* 0 "How many embers the fox has gathered.")
(defvar *ember-run* 0 "How many embers were taken right after each other.")
(defvar *ember-clock* 0 "Frames until the run of embers is broken.")

(defun make-things ()
  "Make the things in the area anew from the marks. Embers and flames that
are taken do not come back."
  (setf *things* '())
  (dolist (mark *marks*)
    (when (and (mark-in-area-p mark)
               (not (eq 'start (first mark)))
               (not (member mark *taken*)))
      (push (make-thing :kind (first mark) :mark mark
                        :x (* 8 (second mark)) :y (* 8 (third mark)))
            *things*))))

(defun touches-p (thing dx dy width height)
  "True if the fox touches the rectangle that begins DX, DY from the
corner of the thing and is WIDTH by HEIGHT pixels."
  (let ((x (+ (thing-x thing) dx))
        (y (+ (thing-y thing) dy))
        (f *fox*))
    (and (< (+ (fox-x f) 1) (+ x width)) (> (+ (fox-x f) 7) x)
         (< (+ (fox-y f) 1) (+ y height)) (> (+ (fox-y f) 8) y))))

;;; Embers.

(defun ember-sound ()
  "Each ember in a run rings a little higher than the one before."
  (setf *ember-run* (if (> *ember-clock* 0) (min 3 (+ *ember-run* 1)) 1)
        *ember-clock* 40)
  (nth (- *ember-run* 1) '(ember-1 ember-2 ember-3)))

(defun update-ember (thing)
  (when (touches-p thing 1 1 6 6)
    (push (thing-mark thing) *taken*)
    (setf (thing-gone thing) t)
    (incf *embers*)
    (burst (+ (thing-x thing) 4) (+ (thing-y thing) 4) 8 '(10 10 7 9) :speed 20 :gravity 0)
    (sfx (ember-sound))))

;;; Cairns: where the fox starts again after a fall.

(defun lit-p (thing)
  (member (thing-mark thing) *lit*))

(defun update-cairn (thing)
  (when (and (not (lit-p thing)) (touches-p thing 0 0 8 8))
    (push (thing-mark thing) *lit*)
    (burst (+ (thing-x thing) 4) (thing-y thing) 14 '(10 9 7) :speed 18 :up 16)
    (sfx 'cairn)
    (tell 'cairn (thing-x thing) (thing-y thing))))

;;; Icicles: hang still until the fox walks under, shake a little and fall.

(defun under-icicle-p (thing)
  (let ((f *fox*))
    (and (< (abs (- (+ (fox-x f) 4) (+ (thing-x thing) 4))) 11)
         (> (fox-y f) (thing-y thing))
         (< (- (fox-y f) (thing-y thing)) 72))))

(defun icicle-falls (thing)
  (setf (thing-speed thing) (min 64 (+ (thing-speed thing) 5)))
  (multiple-value-bind (steps rest) (truncate (+ (thing-rest thing) (thing-speed thing)) 16)
    (setf (thing-rest thing) rest)
    (incf (thing-y thing) steps))
  (when (or (solid-p (+ (thing-x thing) 4) (+ (thing-y thing) 7))
            (> (thing-y thing) *bottom*))
    (burst (+ (thing-x thing) 4) (+ (thing-y thing) 6) 6 '(7 12 6) :speed 16)
    (sfx 'crack)
    (setf (thing-state thing) 'smashed (thing-counter thing) 50)))

(defun icicle-back (thing)
  (setf (thing-y thing) (* 8 (third (thing-mark thing)))
        (thing-speed thing) 0 (thing-rest thing) 0
        (thing-state thing) 'waiting))

(defun update-icicle (thing)
  (case (thing-state thing)
    (waiting (when (under-icicle-p thing)
               (setf (thing-state thing) 'shaking (thing-counter thing) 9)))
    (shaking (when (= 0 (decf (thing-counter thing)))
               (setf (thing-state thing) 'falling)))
    (falling (icicle-falls thing))
    (smashed (when (= 0 (decf (thing-counter thing)))
               (icicle-back thing))))
  (when (and (not (eq 'smashed (thing-state thing))) (touches-p thing 2 1 4 6))
    (tell 'died)))

;;; Gloombugs: patter back and forth. A fire dash chases them away.

(defun gloombug-turns-p (thing)
  "True if the gloombug has a wall in front of it or no ground to walk on."
  (let ((ahead (+ (thing-x thing) (if (> (thing-speed thing) 0) 8 -1))))
    (or (solid-p ahead (+ (thing-y thing) 4))
        (not (or (solid-p ahead (+ (thing-y thing) 9))
                 (tile-has-p ahead (+ (thing-y thing) 9) 1))))))

(defun update-gloombug (thing)
  (when (= 0 (thing-speed thing)) (setf (thing-speed thing) -6))
  (when (gloombug-turns-p thing)
    (setf (thing-speed thing) (- (thing-speed thing)) (thing-rest thing) 0))
  (multiple-value-bind (steps rest) (truncate (+ (thing-rest thing) (thing-speed thing)) 16)
    (setf (thing-rest thing) rest)
    (incf (thing-x thing) steps))
  (when (touches-p thing 1 2 6 6)
    (cond ((> (fox-dash-time *fox*) 0)
           (setf (thing-gone thing) t)
           (burst (+ (thing-x thing) 4) (+ (thing-y thing) 4) 12 '(2 2 13 10) :speed 26)
           (sfx 'crack)
           (setf (fox-fire-dashes *fox*) 1)
           (tell 'shake 3))
          (t (tell 'died)))))

;;; Springy branches that send the fox flying.

(defun update-spring (thing)
  (when (> (thing-counter thing) 0) (decf (thing-counter thing)))
  (when (and (>= (fox-speed-y *fox*) 0) (touches-p thing 0 4 8 4))
    (let ((f *fox*))
      (setf (fox-speed-y f) (- *spring-speed*) (fox-rest-y f) 0
            (fox-rising f) nil (fox-dash-time f) 0)
      (setf (fox-air-jumps f) (if *can-air-jump* 1 0)
            (fox-fire-dashes f) (if *can-fire-dash* 1 0)))
    (setf (thing-counter thing) 8)
    (burst (+ (thing-x thing) 4) (+ (thing-y thing) 4) 5 '(7 6 11) :speed 14 :up 10)
    (sfx 'spring)))

;;; The flames and the exit.

(defun flame-free-p ()
  "The troll does not give up the flame before the fox has talked to it."
  (or (not (eq *area* 'cave)) (member 'troll *talked-to*)))

(defun update-flame (thing)
  (when (and (flame-free-p) (touches-p thing 3 3 10 12))
    (push (thing-mark thing) *taken*)
    (setf (thing-gone thing) t)
    (tell 'flame (+ (thing-x thing) 8) (+ (thing-y thing) 8))))

(defun update-exit (thing)
  (when (touches-p thing 0 -8 8 16)
    (tell 'exit)))

;;; Those you meet. The first time they start talking by themselves; after
;;; that you can talk to them again with the up arrow.

(defparameter *character-sizes*
  '((grandma 16 16) (owl 8 8) (hare 8 8) (reindeer 16 16) (troll 24 24))
  "How many pixels wide and high each of them is.")

(defun character-near-p (thing)
  (let ((size (rest (assoc (thing-kind thing) *character-sizes*))))
    (touches-p thing -10 (- (second size) 16) (+ (first size) 20) 20)))

(defun update-character (thing)
  (let ((kind (thing-kind thing)))
    (setf (thing-state thing) 'waiting)
    (when (and (character-near-p thing) (fox-on-ground *fox*))
      (cond ((not (member kind *talked-to*))
             (push kind *talked-to*)
             (tell 'talk kind))
            (t (setf (thing-state thing) 'can-talk)
               (when *up-pressed*
                 (tell 'talk (list kind 'again))))))))

;;; All of them.

(defun on-screen-p (thing)
  "True if the thing is on the screen or just outside it."
  (and (< (abs (- (thing-x thing) (fox-x *fox*))) 150)
       (< (abs (- (thing-y thing) (fox-y *fox*))) 150)))

(defun update-one-thing (thing)
  (case (thing-kind thing)
    (ember (update-ember thing))
    (cairn (update-cairn thing))
    (icicle (update-icicle thing))
    (gloombug (update-gloombug thing))
    (spring (update-spring thing))
    (flame (update-flame thing))
    (exit (update-exit thing))
    (t (update-character thing))))

(defun update-things ()
  (when (> *ember-clock* 0) (decf *ember-clock*))
  (dolist (thing *things*)
    (when (on-screen-p thing)
      (update-one-thing thing)))
  (setf *things* (delete-if #'thing-gone *things*)))

;;; Snow that slides. Tiles with flag 5 carry the fox only for a little
;;; while. Each slide is a list (TILE-X TILE-Y COUNTER).

(defvar *slides* '() "The tiles that are about to slide, or have slid and will come back.")

(defun start-slide (tx ty)
  (unless (find-if (lambda (slide) (and (= tx (first slide)) (= ty (second slide)))) *slides*)
    (push (list tx ty 0) *slides*)
    (change-tile tx ty 30)))

(defun check-slides ()
  "Start a slide under the fox if she stands on fragile snow."
  (let ((f *fox*))
    (when (fox-on-ground f)
      (dolist (dx '(1 6))
        (let ((x (+ (fox-x f) dx)) (y (+ (fox-y f) 8)))
          (when (tile-has-p x y 5)
            (start-slide (floor x 8) (floor y 8))))))))

(defun fox-in-tile-p (tx ty)
  (let ((f *fox*))
    (and (< (fox-x f) (+ 8 (* 8 tx))) (> (+ (fox-x f) 8) (* 8 tx))
         (< (fox-y f) (+ 8 (* 8 ty))) (> (+ (fox-y f) 8) (* 8 ty)))))

(defun update-one-slide (slide)
  "Count up. After 12 frames the snow slides; after 100 it settles again."
  (let ((tx (first slide)) (ty (second slide)))
    (incf (third slide))
    (cond ((= 12 (third slide))
           (mset tx ty 0)
           (burst (+ 4 (* 8 tx)) (+ 2 (* 8 ty)) 6 '(7 6 6) :speed 10 :gravity 3))
          ((and (>= (third slide) 100) (not (fox-in-tile-p tx ty)))
           (mset tx ty 29)
           (setf (third slide) -1)))))

(defun update-slides ()
  (check-slides)
  (dolist (slide *slides*)
    (update-one-slide slide))
  (setf *slides* (delete-if (lambda (slide) (< (third slide) 0)) *slides*)))

;;; Drawing.

(defun draw-flame (x y colour)
  "The big flame at X, Y, in the colour COLOUR with a bright core."
  (let ((sprite (if (< (mod (frame-count) 12) 6) 120 122)))
    (paint-as 7 colour)
    (spr sprite x y :w 2 :h 2)
    (paint-as 7 7)
    (circfill (+ x 7) (+ y 11) 2 7)))

(defun flame-colour (&optional (area *area*))
  (case area (forest 11) (cave 14) (t 13)))

(defun draw-character (thing)
  (let ((x (thing-x thing)) (y (thing-y thing))
        (turn (< (fox-x *fox*) (thing-x thing))))
    (case (thing-kind thing)
      (grandma (spr 112 x y :w 2 :h 2 :flip-x turn))
      (owl (spr (if (< (mod (frame-count) 90) 6) 17 16) x y))
      (hare (spr (if (< (mod (frame-count) 40) 20) 18 19) x y :flip-x turn))
      (reindeer (spr 130 x y :w 2 :h 2 :flip-x turn))
      (troll (spr 141 x (+ y (if (< (mod (frame-count) 60) 30) 0 1)) :w 3 :h 3)))
    (when (eq 'can-talk (thing-state thing))
      (shadow-text "^" (+ x 2) (- y 8 (mod (floor (frame-count) 8) 2)) 10))))

(defun draw-one-thing (thing)
  (let ((x (thing-x thing)) (y (thing-y thing)))
    (case (thing-kind thing)
      (ember (spr (nth (mod (floor (+ (frame-count) x) 5) 4) '(12 14 13 14))
                  x (+ y (sway (+ (* 6 (frame-count)) (* 9 x)) 1))))
      (cairn (spr (cond ((not (lit-p thing)) 25)
                        ((< (mod (frame-count) 8) 4) 26)
                        (t 27))
                  x y))
      (icicle (unless (eq 'smashed (thing-state thing))
                (spr 22 (+ x (if (eq 'shaking (thing-state thing)) (- (mod (frame-count) 3) 1) 0)) y)))
      (gloombug (spr (if (< (mod (frame-count) 16) 8) 20 21) x y :flip-x (> (thing-speed thing) 0)))
      (spring (spr (if (> (thing-counter thing) 0) 24 23) x y))
      (flame (draw-flame x (+ y (sway (* 5 (frame-count)) 1)) (flame-colour)))
      (exit nil)
      (t (draw-character thing)))))

(defun draw-things ()
  (dolist (thing *things*)
    (when (on-screen-p thing)
      (draw-one-thing thing))))
