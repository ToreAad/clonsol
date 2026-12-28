(in-package #:cart.walker)

;;; Move a character with the arrow keys. It faces the way it walks, and its
;;; legs move while it walks.
;;;
;;; From the book: chapters 1-5 (DEFUN, IF, COND, OR, SETF and global
;;; variables). From clonsol: BTN, SPR, TEXT, CLS, RECTFILL and FRAME-COUNT.
;;;
;;; FLOOR and MOD are number functions from Common Lisp that the book does
;;; not use: (floor 13 8) is 1, how many whole eights there are in 13, and
;;; (mod 13 8) is 5, what is left over.

(defvar *x* 60)
(defvar *y* 60)
(defvar *facing-left* nil)
(defvar *walking* nil)

(defun init ()
  (setf *x* 60)
  (setf *y* 80)
  (setf *facing-left* nil))

(defun within (number smallest largest)
  "NUMBER, but not less than SMALLEST and not greater than LARGEST."
  (cond ((< number smallest) smallest)
        ((> number largest) largest)
        (t number)))

(defun update ()
  (setf *walking* (or (btn :left) (btn :right) (btn :up) (btn :down)))
  (if (btn :left) (setf *x* (- *x* 1) *facing-left* t))
  (if (btn :right) (setf *x* (+ *x* 1) *facing-left* nil))
  (if (btn :up) (setf *y* (- *y* 1)))
  (if (btn :down) (setf *y* (+ *y* 1)))
  (setf *x* (within *x* 0 120))
  (setf *y* (within *y* 20 120)))

(defun picture ()
  "Sprite 1 when it stands still; sprites 1 and 2 in turn when it walks."
  (if *walking*
      (+ 1 (mod (floor (frame-count) 6) 2))
      1))

(defun draw ()
  (cls 12)
  (rectfill 0 100 127 127 3)
  (circfill 110 18 8 10)
  (text "The arrow keys move me!" 4 4 1)
  (spr (picture) *x* *y* :flip-x *facing-left*))
