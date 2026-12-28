(in-package #:cart.catch-4)

;;; Catch!, step 4 of 5: Many things.
;;;
;;; Now many things fall at once, and some of them are bombs. Each thing is
;;; a list (KIND X Y), for example (APPLE 30 12), and all the things that
;;; are falling are in a list. For each frame we make new lists from the old
;;; ones with MAPCAR, REMOVE-IF and REMOVE-IF-NOT, as chapters 6 and 7 of the
;;; book show. LET is from chapter 5.
;;;
;;; Catch an apple and you get a point. Catch a bomb and the game is over,
;;; and so it is if you miss three apples.
;;;
;;; MOD is a number function from Common Lisp that the book does not use:
;;; (mod 130 128) is 2, what is left over when you take away as many whole
;;; 128s as you can.

(defvar *basket-x* 60)
(defvar *things* '())
(defvar *score* 0)
(defvar *misses* 0)

(defun init ()
  (setf *basket-x* 60)
  (setf *things* '())
  (setf *score* 0)
  (setf *misses* 0))

;;; A thing is a list with three parts.

(defun kind (thing) (first thing))
(defun thing-x (thing) (second thing))
(defun thing-y (thing) (third thing))

(defun new-thing ()
  "An apple, or now and then a bomb, at a random place at the top."
  (list (if (< (random 10) 2) 'bomb 'apple)
        (random 120)
        -8))

(defun fall (thing)
  "THING one pixel further down: a new list."
  (list (kind thing) (thing-x thing) (+ (thing-y thing) 1)))

(defun caught (thing)
  (and (> (thing-y thing) 104)
       (< (thing-y thing) 116)
       (< (abs (- (thing-x thing) *basket-x*)) 7)))

(defun gone (thing)
  (> (thing-y thing) 128))

(defun apple-p (thing)
  (eq (kind thing) 'apple))

(defun move-basket ()
  (cond ((btn :left) (setf *basket-x* (- *basket-x* 2)))
        ((btn :right) (setf *basket-x* (+ *basket-x* 2))))
  (setf *basket-x* (max 0 (min 120 *basket-x*))))

(defun move-things ()
  (if (= (mod (frame-count) 40) 0)
      (setf *things* (cons (new-thing) *things*)))
  (setf *things* (mapcar #'fall *things*))
  (let ((taken (remove-if-not #'caught *things*))
        (fallen (remove-if-not #'gone *things*)))
    (setf *score* (+ *score* (length (remove-if-not #'apple-p taken))))
    (setf *misses* (+ *misses* (length (remove-if-not #'apple-p fallen))))
    (if (remove-if #'apple-p taken)
        (setf *misses* 3))
    (setf *things* (remove-if #'gone (remove-if #'caught *things*)))))

(defun game-over () (>= *misses* 3))

(defun update ()
  (cond ((game-over) (if (btnp :a) (init)))
        (t (move-basket)
           (move-things))))

(defun draw-thing (thing)
  (spr (if (apple-p thing) 2 3) (thing-x thing) (thing-y thing)))

(defun draw ()
  (cls 12)
  (rectfill 0 120 127 127 3)
  (mapcar #'draw-thing *things*)
  (spr 1 *basket-x* 112)
  (text "Score:" 2 2 7)
  (text *score* 30 2 7)
  (text "Miss:" 86 2 8)
  (text *misses* 110 2 8)
  (if (game-over)
      (text "Game over! Z: play again" 16 60 1)))

;;; Try it yourself:
;;; - Type *things* in the console while the game runs, or (sdraw *things*).
;;; - Make a third kind of thing, a STAR that gives five points. Draw it as
;;;   sprite 4 in the sprite editor.
;;; - Use (dtrace caught) in the console and see how CAUGHT is called.
