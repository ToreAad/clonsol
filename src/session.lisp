(in-package #:clonsol.console)

;;; Running the open cart's game in the console (design.md, "Cart
;;; callbacks" and "Error model"; backlog item 110): starting and stopping
;;; it, and calling its callbacks with the restart panel for their errors
;;; and their output in the console. The frame loop calls them each frame
;;; through the parts screens.lisp gives it.

;;; Garbage collection where it does not show. SBCL stops every thread
;;; while it collects, the audio thread too. Most collections take a few
;;; milliseconds, but the first after a cart's code was compiled and loaded
;;; takes about a tenth of a second (80 to 110 ms measured with the largest
;;; example cart): three frames of a game, and all but a little of the
;;; sound the audio thread keeps queued. So garbage is collected when a
;;; cart's code has been loaded and when a game starts, where a pause is
;;; not seen or heard, and the game starts with all the room there is
;;; before the next collection, which then has little to keep and is short.

(defun collect-garbage-early ()
  "Collect garbage now, rather than in a game's frames. Only with a window
open: without one nobody watches or listens."
  (when *platform*
    (sb-ext:gc))
  nil)

(defvar *game-beside* nil
  "True if the game runs, or was last stopped, beside its code and not in the whole window (beside.lisp).")

(defun game-fills-window-p ()
  "True while the game runs in the whole window: then its frames touch no
files, and it has the keys. Beside the code it is one part of an editor."
  (and (eq *mode* :game) (not *game-beside*)))

(defun stop-game ()
  "Stop running the cart's callbacks, and its sounds (item 072)."
  (setf *mode* :idle)
  (stop-game-sounds)
  (request-redraw)
  nil)

(defun forget-game ()
  "Stop the game and forget its package, so Esc cannot bring it back (item 072)."
  (stop-game)
  (setf *cart-package* nil))

(defun call-with-cart-output (thunk)
  (if *console*
      (with-console-io ((console-io *console*))
        (funcall thunk))
      (funcall thunk)))

(defmacro with-cart-output (&body body)
  "Run BODY with the standard streams going to the console, if there is one,
however the cart was started (Ctrl-R, the Run button or the console)."
  `(call-with-cart-output (lambda () ,@body)))

(defun call-cart (name)
  "Call the cart's callback NAME. An error opens the restart panel, which can
retry it, skip the rest of the frame or stop the cart (then :skip or :stop
is returned)."
  (let ((start (get-internal-real-time))
        (panels *panels-opened*))
    (prog1 (with-cart-restarts ()
             (with-debugger
               (call-callback name)))
      ;; Time spent reading a panel is the user's, not the callback's.
      (when (= panels *panels-opened*)
        (warn-if-slow name start)))))

(defparameter *slow-callback* 1 "Seconds a callback may take before the console says so.")

(defun warn-if-slow (name start)
  "Note in the console when callback NAME took far longer than a frame."
  (let ((seconds (/ (- (get-internal-real-time) start) internal-time-units-per-second)))
    (when (and *console* (> seconds *slow-callback*) (not *panel*))
      (console-say *console* :warning "~A" (msg :slow-callback name (float seconds))))))

(defun start-game (package &key (fps 30))
  "Run PACKAGE's callbacks: INIT now, then UPDATE and DRAW every frame."
  (setf *cart-package* (find-package package)
        *cart-frames* 0
        *last-error* nil
        *game-beside* nil
        *mode* :game)
  (stop-game-sounds)
  (set-frame-rate fps)
  (reset-draw-state)
  ;; After the sounds were stopped and before INIT starts new ones.
  (collect-garbage-early)
  (with-cart-output (call-cart "INIT"))
  nil)

(defun run-cart-callbacks ()
  (let ((update (call-cart "UPDATE")))
    (when (and (eq *mode* :game) (not (member update '(:skip :stop))))
      (call-cart "DRAW")))
  (incf *cart-frames*))
