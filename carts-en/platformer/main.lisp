(in-package #:cart.platformer)

;;; A platform game: run with the arrow keys, jump with Z, pick up coins and
;;; get to the flag. The course is drawn in the map editor (F4): sprites 16
;;; and 17 have flag 0 (solid ground), sprite 18 flag 1 (coin) and sprite 19
;;; flag 2 (goal).
;;;
;;; From the book: chapters 1-6 (LET and lists), INCF, PUSH, WHEN and UNLESS
;;; from chapter 10, FORMAT from chapter 9 and DOLIST from chapter 11. From
;;; clonsol: MGET, MSET, FGET, TILEMAP, CAMERA, SPR, BTN, BTNP and SFX.
;;;
;;; FLOOR and MOD are number functions from Common Lisp that the book does
;;; not use: (floor 13 8) is 1, how many whole eights there are in 13, and
;;; (mod 13 8) is 5, what is left over.

(defvar *x* 8)
(defvar *y* 104)
(defvar *speed-y* 0)
(defvar *on-ground* nil)
(defvar *facing-left* nil)
(defvar *coins* 0)
(defvar *at-goal* nil)
(defvar *taken* '() "The tiles where the character has taken a coin, as lists (X Y).")

(defparameter *gravity* 1/4 "How much the falling speed grows each frame.")
(defparameter *jump* -4 "The speed upwards when the character jumps.")
(defparameter *course-width* 256 "The course is 32 tiles, 256 pixels wide.")

(defun init ()
  (defsfx coin (:speed 4 :wave :pulse) e5 a5)
  (defsfx jump (:speed 2 :wave :square :effect :slide) c4 g4)
  ;; Put the coins back where they were taken.
  (dolist (tile *taken*)
    (mset (first tile) (second tile) 18))
  (setf *taken* '())
  (setf *x* 8 *y* 104 *speed-y* 0 *coins* 0 *at-goal* nil))

(defun tile (x y)
  "The sprite in the map where the point X, Y is."
  (mget (floor x 8) (floor y 8)))

(defun solid (x y)
  "True if the point X, Y is inside solid ground."
  (fget (tile x y) 0))

(defun move-sideways ()
  (let ((new-x *x*))
    (when (btn :left) (setf new-x (- *x* 1) *facing-left* t))
    (when (btn :right) (setf new-x (+ *x* 1) *facing-left* nil))
    ;; Go only where there is no wall, and not off the course.
    (unless (or (solid new-x (+ *y* 1)) (solid (+ new-x 7) (+ *y* 1))
                (solid new-x (+ *y* 7)) (solid (+ new-x 7) (+ *y* 7))
                (< new-x 0) (> new-x (- *course-width* 8)))
      (setf *x* new-x))))

(defun fall ()
  (when (and *on-ground* (btnp :a))
    (setf *speed-y* *jump*)
    (sfx 'jump))
  (setf *speed-y* (min 3 (+ *speed-y* *gravity*)))
  (let ((new-y (+ *y* *speed-y*)))
    (cond ((and (> *speed-y* 0)
                (or (solid (+ *x* 1) (+ new-y 8)) (solid (+ *x* 6) (+ new-y 8))))
           ;; Lands on the ground: stand on top of the tile.
           (setf *y* (- (* 8 (floor (+ new-y 8) 8)) 8)
                 *speed-y* 0
                 *on-ground* t))
          ((and (< *speed-y* 0)
                (or (solid (+ *x* 1) new-y) (solid (+ *x* 6) new-y)))
           ;; Bumps its head on the ceiling.
           (setf *speed-y* 0))
          (t (setf *y* new-y *on-ground* nil)))))

(defun pick-up ()
  "Take the coin the character is standing on, and see if it is at the goal."
  (let ((middle-x (+ *x* 4))
        (middle-y (+ *y* 4)))
    (when (fget (tile middle-x middle-y) 1)
      (mset (floor middle-x 8) (floor middle-y 8) 0)
      (push (list (floor middle-x 8) (floor middle-y 8)) *taken*)
      (incf *coins*)
      (sfx 'coin))
    (when (fget (tile middle-x middle-y) 2)
      (setf *at-goal* t))))

(defun update ()
  (cond (*at-goal* (when (btnp :a) (init)))
        ((> *y* 128) (init))
        (t (move-sideways)
           (fall)
           (pick-up))))

(defun camera-x ()
  "The camera follows the character, but does not leave the course."
  (max 0 (min (- *course-width* 128) (- *x* 60))))

(defun draw ()
  (cls 12)
  (camera (camera-x) 0)
  (tilemap :w 32 :h 16)
  (spr (if (and (or (btn :left) (btn :right)) *on-ground*) (+ 1 (mod (floor (frame-count) 6) 2)) 1)
       *x* (floor *y*) :flip-x *facing-left*)
  (camera)
  (text (format nil "Coins: ~D" *coins*) 2 2 7)
  (when *at-goal*
    (rectfill 14 54 114 74 1)
    (text "You made it!" 40 57 10)
    (text "Z: play again" 38 65 7)))
