(in-package #:cart.pong)

;;; Pong: you control the left paddle with up and down, the computer the
;;; right one. The first to get 5 points wins. Z starts a new game.
;;;
;;; From the book: chapters 1-5 (DEFUN, COND, AND, OR, SETF) and INCF from
;;; chapter 10. From clonsol: BTN, BTNP, RECTFILL, LINE, TEXT, SFX and
;;; DEFSFX.

(defvar *ball-x* 64)
(defvar *ball-y* 64)
(defvar *ball-dx* 1)
(defvar *ball-dy* 1)
(defvar *left-y* 56)
(defvar *right-y* 56)
(defvar *left-score* 0)
(defvar *right-score* 0)

(defparameter *paddle* 16 "How tall a paddle is.")
(defparameter *winning-score* 5 "The points needed to win.")

(defun make-sounds ()
  (defsfx bounce (:speed 3 :wave :square) c5)
  (defsfx point (:speed 6 :wave :triangle) c4 e4 g4 c5))

(defun new-ball (direction)
  "Put the ball in the middle; it goes right if DIRECTION is 1, left if -1."
  (setf *ball-x* 64 *ball-y* 64 *ball-dx* direction)
  (setf *ball-dy* (if (evenp (frame-count)) 1 -1)))

(defun init ()
  (make-sounds)
  (setf *left-y* 56 *right-y* 56 *left-score* 0 *right-score* 0)
  (new-ball 1))

(defun within (y)
  "Keep a paddle between the line at the top and the bottom of the screen."
  (max 10 (min (- 127 *paddle*) y)))

(defun hits-paddle (paddle-x paddle-y)
  "True if the ball is where the paddle is."
  (and (<= (- paddle-x 2) *ball-x* (+ paddle-x 2))
       (<= (- paddle-y 2) *ball-y* (+ paddle-y *paddle*))))

(defun game-over ()
  (or (>= *left-score* *winning-score*) (>= *right-score* *winning-score*)))

(defun move-paddles ()
  (if (btn :up) (setf *left-y* (- *left-y* 2)))
  (if (btn :down) (setf *left-y* (+ *left-y* 2)))
  ;; The computer follows the ball, but only one pixel at a time.
  (cond ((< (+ *right-y* 8) *ball-y*) (setf *right-y* (+ *right-y* 1)))
        ((> (+ *right-y* 8) *ball-y*) (setf *right-y* (- *right-y* 1))))
  (setf *left-y* (within *left-y*))
  (setf *right-y* (within *right-y*)))

(defun move-ball ()
  (setf *ball-x* (+ *ball-x* *ball-dx*))
  (setf *ball-y* (+ *ball-y* *ball-dy*))
  (cond ((< *ball-y* 11) (setf *ball-dy* 1))
        ((> *ball-y* 125) (setf *ball-dy* -1)))
  (cond ((and (< *ball-dx* 0) (hits-paddle 6 *left-y*))
         (setf *ball-dx* 2)
         (sfx 'bounce))
        ((and (> *ball-dx* 0) (hits-paddle 121 *right-y*))
         (setf *ball-dx* -2)
         (sfx 'bounce))
        ((< *ball-x* 0)
         (incf *right-score*)
         (sfx 'point)
         (new-ball 1))
        ((> *ball-x* 127)
         (incf *left-score*)
         (sfx 'point)
         (new-ball -1))))

(defun update ()
  (cond ((game-over) (if (btnp :a) (init)))
        (t (move-paddles)
           (move-ball))))

(defun draw ()
  (cls 1)
  (line 0 9 127 9 5)
  (line 64 10 64 127 5)
  (text *left-score* 30 1 7)
  (text *right-score* 94 1 7)
  (rectfill 4 *left-y* 7 (+ *left-y* *paddle*) 12)
  (rectfill 120 *right-y* 123 (+ *right-y* *paddle*) 8)
  (rectfill *ball-x* *ball-y* (+ *ball-x* 2) (+ *ball-y* 2) 10)
  (if (game-over)
      (text (if (>= *left-score* *winning-score*) "You won! Z: new game" "Computer won. Z: new game")
            14 60 7)))
