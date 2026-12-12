(in-package #:cart.figur)

;;; Flytt en figur med piltastene. Den ser den veien den går, og beina
;;; beveger seg mens den går.
;;;
;;; Fra boka: kapittel 1-5 (DEFUN, IF, COND, OR, SETF og globale
;;; variabler). Fra clonsol: BTN, SPR, TEXT, CLS, RECTFILL og FRAME-COUNT.
;;;
;;; FLOOR og MOD er tallfunksjoner fra Common Lisp som boka ikke bruker:
;;; (floor 13 8) er 1, hvor mange hele åttere det er i 13, og (mod 13 8)
;;; er 5, det som blir til overs.

(defvar *x* 60)
(defvar *y* 60)
(defvar *mot-venstre* nil)
(defvar *går* nil)

(defun init ()
  (setf *x* 60)
  (setf *y* 80)
  (setf *mot-venstre* nil))

(defun innenfor (tall minst størst)
  "TALL, men ikke mindre enn MINST og ikke større enn STØRST."
  (cond ((< tall minst) minst)
        ((> tall størst) størst)
        (t tall)))

(defun update ()
  (setf *går* (or (btn :left) (btn :right) (btn :up) (btn :down)))
  (if (btn :left) (setf *x* (- *x* 1) *mot-venstre* t))
  (if (btn :right) (setf *x* (+ *x* 1) *mot-venstre* nil))
  (if (btn :up) (setf *y* (- *y* 1)))
  (if (btn :down) (setf *y* (+ *y* 1)))
  (setf *x* (innenfor *x* 0 120))
  (setf *y* (innenfor *y* 20 120)))

(defun bilde ()
  "Figur 1 når den står stille; figur 1 og 2 om hverandre når den går."
  (if *går*
      (+ 1 (mod (floor (frame-count) 6) 2))
      1))

(defun draw ()
  (cls 12)
  (rectfill 0 100 127 127 3)
  (circfill 110 18 8 10)
  (text "Piltastene flytter meg!" 4 4 1)
  (spr (bilde) *x* *y* :flip-x *mot-venstre*))
