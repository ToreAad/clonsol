(in-package #:cart.catch-2)

;;; Catch!, step 2 of 5: Moving.
;;;
;;; Now the game remembers where the basket and the apple are, in global
;;; variables, and the arrow keys move the basket. This is what chapters 4
;;; and 5 of the book show: COND, IF and SETF.
;;;
;;; clonsol calls INIT once when the game starts, and then UPDATE and DRAW
;;; for each frame: UPDATE works out what happens, DRAW draws it.
;;; DEFVAR makes a global variable (a variable that all functions see), like
;;; SETF in chapter 5. The name has stars around it, as is the custom.

(defvar *basket-x* 60)
(defvar *apple-x* 30)
(defvar *apple-y* 0)

(defun init ()
  (setf *basket-x* 60)
  (setf *apple-x* 30)
  (setf *apple-y* 0))

(defun move-basket ()
  "The arrow keys move the basket two pixels sideways, but not off the screen."
  (cond ((btn :left) (setf *basket-x* (- *basket-x* 2)))
        ((btn :right) (setf *basket-x* (+ *basket-x* 2))))
  (setf *basket-x* (max 0 (min 120 *basket-x*))))

(defun move-apple ()
  "The apple falls one pixel, and starts at the top again when it is down."
  (setf *apple-y* (+ *apple-y* 1))
  (if (> *apple-y* 128)
      (setf *apple-y* 0)))

(defun update ()
  (move-basket)
  (move-apple))

(defun draw ()
  (cls 12)
  (rectfill 0 120 127 127 3)
  (spr 2 *apple-x* *apple-y*)
  (spr 1 *basket-x* 112))

;;; Try it yourself:
;;; - Type *basket-x* in the console (F1) while the game runs, and see where
;;;   the basket is.
;;; - Type (setf *apple-x* 100) in the console: the apple jumps away.
;;; - Make the basket go faster.
;;; - Can you make the apple fall faster and faster?
