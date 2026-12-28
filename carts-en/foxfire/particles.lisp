(in-package #:cart.foxfire)

;;; PARTICLES: sparks, sprays of snow and dust. A particle is a point with a
;;; speed that lives for a few frames. Its place and speed are measured in
;;; sixteenths of a pixel, so it can move slower than one pixel per frame.

(defstruct particle
  x y speed-x speed-y life colour gravity)

(defvar *particles* '() "All the particles alive right now.")

(defparameter *most-particles* 90 "We never make more than this, so the game never gets slow.")

(defun new-particle (x y speed-x speed-y life colour &optional (gravity 0))
  "Make a particle at the point X, Y."
  (when (< (length *particles*) *most-particles*)
    (push (make-particle :x (* 16 x) :y (* 16 y) :speed-x speed-x :speed-y speed-y
                         :life life :colour colour :gravity gravity)
          *particles*)))

(defun update-particles ()
  (dolist (p *particles*)
    (incf (particle-x p) (particle-speed-x p))
    (incf (particle-y p) (particle-speed-y p))
    (incf (particle-speed-y p) (particle-gravity p))
    (decf (particle-life p)))
  (setf *particles* (delete-if (lambda (p) (<= (particle-life p) 0)) *particles*)))

(defun draw-particles ()
  (dolist (p *particles*)
    (pset (floor (particle-x p) 16) (floor (particle-y p) 16) (particle-colour p))))

(defun pick (list)
  "A random element of LIST."
  (nth (roll (length list)) list))

(defun burst (x y how-many colours &key (speed 24) (life 14) (gravity 2) (up 0))
  "HOW-MANY particles that burst out from X, Y in the colours COLOURS."
  (dotimes (i how-many)
    (new-particle x y
                  (roll-between (- speed) speed)
                  (- (roll-between (- speed) speed) up)
                  (+ life (roll life))
                  (pick colours)
                  gravity)))

(defun ring (x y colours)
  "A ring of sparks around X, Y."
  (dotimes (i 12)
    (new-particle x y (sway (* i 21) 22) (sway (+ 64 (* i 21)) 22) 12 (pick colours))))

(defun dust (x y)
  "A little cloud of dust at the feet."
  (dotimes (i 4)
    (new-particle (+ x (roll 5)) y (roll-between -10 10) (- (roll 8)) 8 (pick '(7 6 6)))))
