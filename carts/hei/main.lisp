(in-package #:cart.hei)

;;; Et lite eksempel: et smilefjes som spretter rundt på skjermen.
;;; Piltastene flytter det, og Z bytter farge på bakgrunnen.

(defvar *x* 60)
(defvar *y* 60)
(defvar *dx* 1)
(defvar *dy* 1)
(defvar *bakgrunn* 1)

(defun init ()
  (setf *x* 60 *y* 60 *dx* 1 *dy* 1))

(defun update ()
  (when (btn :left) (setf *dx* -1))
  (when (btn :right) (setf *dx* 1))
  (when (btn :up) (setf *dy* -1))
  (when (btn :down) (setf *dy* 1))
  (when (btnp :a) (setf *bakgrunn* (mod (1+ *bakgrunn*) 16)))
  (incf *x* *dx*)
  (incf *y* *dy*)
  (when (or (< *x* 0) (> *x* 120)) (setf *dx* (- *dx*)))
  (when (or (< *y* 0) (> *y* 120)) (setf *dy* (- *dy*))))

(defun draw ()
  (cls *bakgrunn*)
  (text "Hei, verden!" 40 4 7)
  (spr 1 *x* *y*))
