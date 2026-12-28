(in-package #:cart.hello)

;;; A small example: a smiley face that bounces around the screen.
;;; The arrow keys move it, and Z changes the colour of the background.

(defvar *x* 60)
(defvar *y* 60)
(defvar *dx* 1)
(defvar *dy* 1)
(defvar *background* 1)

(defun init ()
  (setf *x* 60 *y* 60 *dx* 1 *dy* 1))

(defun update ()
  (when (btn :left) (setf *dx* -1))
  (when (btn :right) (setf *dx* 1))
  (when (btn :up) (setf *dy* -1))
  (when (btn :down) (setf *dy* 1))
  (when (btnp :a) (setf *background* (mod (1+ *background*) 16)))
  (incf *x* *dx*)
  (incf *y* *dy*)
  (when (or (< *x* 0) (> *x* 120)) (setf *dx* (- *dx*)))
  (when (or (< *y* 0) (> *y* 120)) (setf *dy* (- *dy*))))

(defun draw ()
  (cls *background*)
  (text "Hello, world!" 38 4 7)
  (spr 1 *x* *y*))
