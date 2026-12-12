(in-package #:cart.pong)

;;; Pong: du styrer den venstre racketen med opp og ned, datamaskinen den
;;; høyre. Den som først får 5 poeng, vinner. Z starter et nytt spill.
;;;
;;; Fra boka: kapittel 1-5 (DEFUN, COND, AND, OR, SETF) og INCF fra
;;; kapittel 10. Fra clonsol: BTN, BTNP, RECTFILL, LINE, TEXT, SFX og
;;; DEFSFX.

(defvar *ball-x* 64)
(defvar *ball-y* 64)
(defvar *ball-dx* 1)
(defvar *ball-dy* 1)
(defvar *venstre-y* 56)
(defvar *høyre-y* 56)
(defvar *poeng-venstre* 0)
(defvar *poeng-høyre* 0)

(defparameter *racket* 16 "Hvor høy en racket er.")
(defparameter *seier* 5 "Poengene som trengs for å vinne.")

(defun lag-lyder ()
  (defsfx sprett (:speed 3 :wave :square) c5)
  (defsfx poeng (:speed 6 :wave :triangle) c4 e4 g4 c5))

(defun ny-ball (retning)
  "Legg ballen på midten; den går mot høyre hvis RETNING er 1, mot venstre hvis -1."
  (setf *ball-x* 64 *ball-y* 64 *ball-dx* retning)
  (setf *ball-dy* (if (evenp (frame-count)) 1 -1)))

(defun init ()
  (lag-lyder)
  (setf *venstre-y* 56 *høyre-y* 56 *poeng-venstre* 0 *poeng-høyre* 0)
  (ny-ball 1))

(defun innenfor (y)
  "Hold en racket mellom streken øverst og bunnen av skjermen."
  (max 10 (min (- 127 *racket*) y)))

(defun treffer-racket (racket-x racket-y)
  "Sant hvis ballen er der racketen er."
  (and (<= (- racket-x 2) *ball-x* (+ racket-x 2))
       (<= (- racket-y 2) *ball-y* (+ racket-y *racket*))))

(defun slutt ()
  (or (>= *poeng-venstre* *seier*) (>= *poeng-høyre* *seier*)))

(defun flytt-rackets ()
  (if (btn :up) (setf *venstre-y* (- *venstre-y* 2)))
  (if (btn :down) (setf *venstre-y* (+ *venstre-y* 2)))
  ;; Datamaskinen følger etter ballen, men bare ett punkt om gangen.
  (cond ((< (+ *høyre-y* 8) *ball-y*) (setf *høyre-y* (+ *høyre-y* 1)))
        ((> (+ *høyre-y* 8) *ball-y*) (setf *høyre-y* (- *høyre-y* 1))))
  (setf *venstre-y* (innenfor *venstre-y*))
  (setf *høyre-y* (innenfor *høyre-y*)))

(defun flytt-ball ()
  (setf *ball-x* (+ *ball-x* *ball-dx*))
  (setf *ball-y* (+ *ball-y* *ball-dy*))
  (cond ((< *ball-y* 11) (setf *ball-dy* 1))
        ((> *ball-y* 125) (setf *ball-dy* -1)))
  (cond ((and (< *ball-dx* 0) (treffer-racket 6 *venstre-y*))
         (setf *ball-dx* 2)
         (sfx 'sprett))
        ((and (> *ball-dx* 0) (treffer-racket 121 *høyre-y*))
         (setf *ball-dx* -2)
         (sfx 'sprett))
        ((< *ball-x* 0)
         (incf *poeng-høyre*)
         (sfx 'poeng)
         (ny-ball 1))
        ((> *ball-x* 127)
         (incf *poeng-venstre*)
         (sfx 'poeng)
         (ny-ball -1))))

(defun update ()
  (cond ((slutt) (if (btnp :a) (init)))
        (t (flytt-rackets)
           (flytt-ball))))

(defun draw ()
  (cls 1)
  (line 0 9 127 9 5)
  (line 64 10 64 127 5)
  (text *poeng-venstre* 30 1 7)
  (text *poeng-høyre* 94 1 7)
  (rectfill 4 *venstre-y* 7 (+ *venstre-y* *racket*) 12)
  (rectfill 120 *høyre-y* 123 (+ *høyre-y* *racket*) 8)
  (rectfill *ball-x* *ball-y* (+ *ball-x* 2) (+ *ball-y* 2) 10)
  (if (slutt)
      (text (if (>= *poeng-venstre* *seier*) "Du vant! Z: nytt spill" "Maskinen vant. Z: nytt spill")
            12 60 7)))
