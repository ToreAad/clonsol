(in-package #:cart.space-shooter)

;;; Space shooter: steer the ship with the arrow keys and shoot with Z. The
;;; aliens come from above; if three of them get past, the game is over.
;;;
;;; The shots, the aliens and the stars are lists of lists (X Y), and in
;;; each frame we make new lists from the old ones with MAPCAR and REMOVE-IF,
;;; as chapters 6 and 7 of the book show. FORMAT is from chapter 9, and PUSH,
;;; WHEN and INCF from chapter 10.
;;;
;;; FLOOR and MOD are number functions from Common Lisp that the book does
;;; not use: (floor 13 8) is 1, how many whole eights there are in 13, and
;;; (mod 13 8) is 5, what is left over.

(defvar *ship-x* 60)
(defvar *shots* '())
(defvar *enemies* '())
(defvar *score* 0)
(defvar *lives* 3)

(defparameter *stars*
  '((10 5) (30 40) (50 90) (70 20) (90 70) (110 110) (20 100) (60 60)
    (100 30) (5 70) (80 115) (120 50))
  "Fixed stars that seem to fly past.")

(defun init ()
  (defsfx bang (:speed 2 :wave :noise :effect :drop) c5 c4)
  (defsfx shot (:speed 2 :wave :square :effect :drop) c6)
  (setf *ship-x* 60 *shots* '() *enemies* '() *score* 0 *lives* 3))

(defun move-shot (shot)
  (list (first shot) (- (second shot) 3)))

(defun move-enemy (enemy)
  (list (first enemy) (+ (second enemy) 1)))

(defun above-screen (shot) (< (second shot) -8))
(defun below-screen (enemy) (> (second enemy) 128))

(defun near (a b)
  "True if the things A and B, both lists (X Y), are near each other."
  (and (< (abs (- (first a) (first b))) 6)
       (< (abs (- (second a) (second b))) 6)))

(defun hit (enemy)
  (find-if (lambda (shot) (near enemy shot)) *shots*))

(defun hits (shot)
  (find-if (lambda (enemy) (near enemy shot)) *enemies*))

(defun game-over () (<= *lives* 0))

(defun steer ()
  (if (btn :left) (setf *ship-x* (max 0 (- *ship-x* 2))))
  (if (btn :right) (setf *ship-x* (min 120 (+ *ship-x* 2))))
  (when (btnp :a)
    (push (list *ship-x* 112) *shots*)
    (sfx 'shot)))

(defun new-enemies ()
  "A new alien every second, and more often as time goes by."
  (when (zerop (mod (frame-count) (max 10 (- 30 *score*))))
    (push (list (random 120) -8) *enemies*)))

(defun collisions ()
  (let ((struck (remove-if-not #'hit *enemies*)))
    (when struck (sfx 'bang))
    (incf *score* (length struck))
    (setf *shots* (remove-if #'hits *shots*))
    (setf *enemies* (set-difference *enemies* struck))))

(defun update ()
  (cond ((game-over) (when (btnp :a) (init)))
        (t (steer)
           (new-enemies)
           (setf *shots* (remove-if #'above-screen (mapcar #'move-shot *shots*)))
           (when (evenp (frame-count))
             (setf *enemies* (mapcar #'move-enemy *enemies*)))
           (collisions)
           (let ((past (remove-if-not #'below-screen *enemies*)))
             (setf *lives* (- *lives* (length past)))
             (setf *enemies* (set-difference *enemies* past))))))

(defun draw-star (star)
  (pset (first star) (mod (+ (second star) (floor (frame-count) 2)) 128) 6))

(defun draw ()
  (cls 0)
  (mapcar #'draw-star *stars*)
  (mapcar (lambda (shot) (spr 3 (first shot) (second shot))) *shots*)
  (mapcar (lambda (enemy) (spr 2 (first enemy) (second enemy))) *enemies*)
  (spr 1 *ship-x* 116)
  (text (format nil "Score: ~D" *score*) 2 2 7)
  (text (format nil "Lives: ~D" *lives*) 90 2 8)
  (when (game-over)
    (text "Game over" 46 56 10)
    (text "Z: play again" 38 66 7)))
