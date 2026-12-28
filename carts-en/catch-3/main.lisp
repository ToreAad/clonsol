(in-package #:cart.catch-3)

;;; Catch!, step 3 of 5: Catching.
;;;
;;; Now it becomes a game: catch the apple and you get a point, and if you
;;; miss three apples, the game is over. A new apple appears at a random
;;; place. Everything here is from chapters 1-5 of the book: AND, ABS,
;;; RANDOM, COND and SETF.

(defvar *basket-x* 60)
(defvar *apple-x* 30)
(defvar *apple-y* 0)
(defvar *score* 0)
(defvar *misses* 0)

(defun new-apple ()
  "A new apple at the top, at a random place across the screen."
  (setf *apple-x* (random 120))
  (setf *apple-y* -8))

(defun init ()
  (setf *basket-x* 60)
  (setf *score* 0)
  (setf *misses* 0)
  (new-apple))

(defun move-basket ()
  (cond ((btn :left) (setf *basket-x* (- *basket-x* 2)))
        ((btn :right) (setf *basket-x* (+ *basket-x* 2))))
  (setf *basket-x* (max 0 (min 120 *basket-x*))))

(defun caught ()
  "True if the apple is down by the basket and right above it."
  (and (> *apple-y* 104)
       (< *apple-y* 116)
       (< (abs (- *apple-x* *basket-x*)) 7)))

(defun move-apple ()
  (setf *apple-y* (+ *apple-y* 1))
  (cond ((caught)
         (setf *score* (+ *score* 1))
         (new-apple))
        ((> *apple-y* 128)
         (setf *misses* (+ *misses* 1))
         (new-apple))))

(defun game-over ()
  "True when three apples have fallen to the ground."
  (>= *misses* 3))

(defun update ()
  (cond ((game-over) (if (btnp :a) (init)))
        (t (move-basket)
           (move-apple))))

(defun draw ()
  (cls 12)
  (rectfill 0 120 127 127 3)
  (spr 2 *apple-x* *apple-y*)
  (spr 1 *basket-x* 112)
  (text "Score:" 2 2 7)
  (text *score* 30 2 7)
  (text "Miss:" 86 2 8)
  (text *misses* 110 2 8)
  (if (game-over)
      (text "Game over! Z: play again" 16 60 1)))

;;; Try it yourself:
;;; - Let the player miss five apples instead of three.
;;; - Make the basket wider for CAUGHT (change 7 to 10). Is it too easy?
;;; - Make the apple fall faster the more points you have:
;;;   (setf *apple-y* (+ *apple-y* 1 ...)) - what should go where the dots are?
