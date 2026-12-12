(in-package #:clonsol.runtime)

;;; The running game's clock and callbacks (design.md, "Cart callbacks" and
;;; "Time"), shared by the console's frame loop (loop.lisp) and the
;;; browser's player (player.lisp).

(defvar *frame-rate* 30 "Frames per second: 30, or 60 for carts that ask.")

(defvar *mode* :idle "What the loop shows: :game runs the cart, :idle the welcome screen.")
(defvar *cart-package* nil "The package whose INIT, UPDATE and DRAW the loop calls.")
(defvar *cart-frames* 0 "Frames since the cart started.")

(defun game-package ()
  "The package of the game the loop runs, or nil (for code loaded before this file)."
  *cart-package*)

;;; Cart callbacks are looked up by name on every call, so redefining one
;;; takes effect on the next frame, and a missing one is skipped.

(defun cart-callback (name)
  (let ((symbol (and *cart-package* (find-symbol name *cart-package*))))
    (and symbol (fboundp symbol) symbol)))

(defun call-callback (name)
  (let ((function (cart-callback name)))
    (when function (funcall function))))

(defun stop-game-sounds ()
  "Stop every sound effect and the music (item 072)."
  (sfx-stop)
  (music-stop))

(defun set-frame-rate (fps)
  (setf *frame-rate* fps
        (in-fps *input*) fps))

(defun frame-count ()
  "Frames since the cart started."
  *cart-frames*)

(defun seconds ()
  "Seconds since the cart started, counted in frames, as a float."
  (float (/ *cart-frames* *frame-rate*)))

(defun condition-text (condition)
  "CONDITION's report, or its type when the report itself fails."
  (let ((*print-length* 10) (*print-level* 4) (*print-circle* t))
    (or (ignore-errors (princ-to-string condition))
        (format nil "~S" (type-of condition)))))
