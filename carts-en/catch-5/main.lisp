(in-package #:cart.catch-5)

;;; Catch!, step 5 of 5: A finished game.
;;;
;;; The last step finishes the game: a start screen, sounds, a level that
;;; gets harder the more points you have, and a best score that is
;;; remembered while clonsol is open. New here: FORMAT from chapter 9, and
;;; INCF, WHEN and UNLESS from chapter 10. The sounds are made with DEFSFX:
;;; notes such as C5 and E5, with a wave and an effect (try changing them, or
;;; look at them in the sound editor with F5).
;;;
;;; MOD is a number function from Common Lisp that the book does not use:
;;; (mod 130 128) is 2, what is left over when you take away as many whole
;;; 128s as you can.
;;; FLOOR divides and rounds down: (floor 25 10) is 2.

(defvar *basket-x* 60)
(defvar *things* '())
(defvar *score* 0)
(defvar *misses* 0)
(defvar *best* 0)
(defvar *playing* nil "True during play, NIL on the start screen and after the end.")

(defun init ()
  (defsfx yum (:speed 3 :wave :pulse) e5 g5)
  (defsfx plop (:speed 6 :wave :triangle :effect :drop) c3)
  (defsfx bang (:speed 4 :wave :noise :effect :fade-out) c4 c3)
  (setf *basket-x* 60 *things* '() *score* 0 *misses* 0 *playing* nil))

(defun kind (thing) (first thing))
(defun thing-x (thing) (second thing))
(defun thing-y (thing) (third thing))
(defun apple-p (thing) (eq (kind thing) 'apple))

(defun level ()
  "Level 1 to begin with, one more for every ten points."
  (+ 1 (floor *score* 10)))

(defun new-thing ()
  (list (if (< (random 10) 2) 'bomb 'apple) (random 120) -8))

(defun fall (thing)
  "THING further down, faster the higher the level is."
  (list (kind thing) (thing-x thing) (+ (thing-y thing) (level))))

(defun caught (thing)
  (and (> (thing-y thing) 104)
       (< (thing-y thing) 116)
       (< (abs (- (thing-x thing) *basket-x*)) 7)))

(defun gone (thing) (> (thing-y thing) 128))

(defun move-basket ()
  (when (btn :left) (decf *basket-x* 2))
  (when (btn :right) (incf *basket-x* 2))
  (setf *basket-x* (max 0 (min 120 *basket-x*))))

(defun time-for-new-thing-p ()
  "True when it is time for a new thing: more often the higher the level is."
  (= 0 (mod (frame-count) (max 10 (- 40 (* 5 (level)))))))

(defun receive (taken fallen)
  "Points for the apples TAKEN, misses for the apples FALLEN, and the end for a bomb."
  (let ((apples (remove-if-not #'apple-p taken))
        (bombs (remove-if #'apple-p taken)))
    (when apples (sfx 'yum))
    (incf *score* (length apples))
    (let ((missed (length (remove-if-not #'apple-p fallen))))
      (when (> missed 0) (sfx 'plop))
      (incf *misses* missed))
    (when bombs
      (sfx 'bang)
      (setf *misses* 3))))

(defun move-things ()
  (when (time-for-new-thing-p) (push (new-thing) *things*))
  (setf *things* (mapcar #'fall *things*))
  (receive (remove-if-not #'caught *things*) (remove-if-not #'gone *things*))
  (setf *things* (remove-if #'gone (remove-if #'caught *things*))))

(defun game-over-p () (>= *misses* 3))

(defun start ()
  (setf *things* '() *score* 0 *misses* 0 *playing* t))

(defun update ()
  (cond ((not *playing*) (when (btnp :a) (start)))
        ((game-over-p) (setf *best* (max *best* *score*))
                       (setf *playing* nil))
        (t (move-basket)
           (move-things))))

(defun draw-thing (thing)
  (spr (if (apple-p thing) 2 3) (thing-x thing) (thing-y thing)))

(defun draw-start-screen ()
  (rectfill 6 36 121 92 1)
  (text "CATCH!" 52 42 10)
  (text "Catch apples, not bombs." 16 56 7)
  (text (format nil "Best: ~D" *best*) 50 68 6)
  (text "Z: start" 48 80 11))

(defun draw ()
  (cls 12)
  (rectfill 0 120 127 127 3)
  (mapcar #'draw-thing *things*)
  (spr 1 *basket-x* 112)
  (text (format nil "Score: ~D" *score*) 2 2 7)
  (text (format nil "Level ~D" (level)) 50 2 1)
  (text (format nil "Miss: ~D" *misses*) 94 2 8)
  (unless *playing* (draw-start-screen)))

;;; Try it yourself:
;;; - Make a sound of its own for a new level, and play it when LEVEL goes up.
;;; - Give the player an extra life for every 25 points.
;;; - Make a background in the map editor (F4) and draw it with (tilemap) in DRAW.
;;; - Give the game a new name, and show it to someone!
