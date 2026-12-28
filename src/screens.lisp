(in-package #:clonsol.app)

;;; The console's screens and keys (design.md, "Threading model"; backlog
;;; item 110): what each frame of the frame loop does beyond pacing, and
;;; starting the console. Loaded after everything it shows, so the loop
;;; (loop.lisp) runs these through *FRAME-PARTS* and *FINISH-PARTS* and
;;; never calls them by name.

;;; A running game: its callbacks, and what the UI layer draws over it.

(defun stop-button-shown-p ()
  "A running game gets a stop button when a pen or finger is used, which has
no Esc to press (item 092)."
  (and *ui* (not (eq (pointer-kind) :mouse))))

(defun draw-stop-button ()
  "The stop button in the window's top left corner, over the letterbox."
  (let* ((label (msg :stop-game-button))
         (width (* (ui-cell-width *ui*) (+ 2 (length label))))
         (height (+ 8 (ui-line-height *ui*))))
    (setf (seat-stop-rect *seat*) (list 0 0 width height))
    (ui-fill-rect 0 0 width height :panel)
    (ui-rect 0 0 width height :accent)
    (ui-text label (ui-cell-width *ui*) 4)))

(defun stop-button-click ()
  "A press on the stop button stops the game, as Esc does; true if it did."
  (when (and (seat-stop-rect *seat*) (stop-button-shown-p) (mouse-buttonp 1))
    (destructuring-bind (x y width height) (seat-stop-rect *seat*)
      (when (and (<= x (in-window-x *input*) (+ x width -1)) (<= y (in-window-y *input*) (+ y height -1)))
        (stop-game)
        t))))

(defun run-game-frame ()
  "Run the cart's callbacks, with their output going to the console, then
the watches (item 089); a press on the stop button stops the game instead."
  (unless (stop-button-click)
    (with-cart-output (run-cart-callbacks))
    (when *watches*
      (update-watches)
      (watch-click))))

(defun draw-game-extras ()
  "What the UI layer draws over a running game: the watches and the stop button."
  (when *watches* (draw-watches))
  (if (stop-button-shown-p)
      (draw-stop-button)
      (setf (seat-stop-rect *seat*) nil)))

;;; The screen: the game every frame, the UI only when something changed.

(defun draw-screen ()
  "Draw the current screen: the game every frame, the UI only when something changed."
  (cond ((and (game-fills-window-p) (not *panel*) (not (console-waiting-p)))
         (if *ui*
             (present-game :reserve (watch-strip-height) :after #'draw-game-extras)
             (present-game)))
        ((and *ui* (ui-dirty *ui*))
         (setf (ui-dirty *ui*) nil)
         (cond (*inspector* (draw-inspector *inspector*))
               (*panel* (draw-panel-screen *panel*))
               (*console* (draw-shell))
               (t (ui-clear :background)))
         (present-window))))

;;; Keys the whole console answers to.

(defun resume-game ()
  "Go back to the stopped cart where it was, without calling INIT: beside its
code if it ran there and there still is room, else in the whole window."
  (when (game-of-open-cart-p)
    (setf *mode* :game
          *game-beside* (and *game-beside* (shown-beside) t)))
  nil)

(defun escape-key (event)
  "Esc stops a running game; in the console and the editors it first closes
what is open there (item 128), and only then goes back to the game. Its key
repeat is taken and ignored (item 058)."
  (when (eq (key-event-key event) :escape)
    (unless (key-event-repeat event)
      (cond ((game-fills-window-p) (stop-game))
            ((and *console* (shell-escape)))
            ((eq *mode* :game) (stop-game))
            (t (resume-game))))
    t))

(defun handle-global-key (event)
  "Act on EVENT if it is a key for the whole console; return true if it was.
Key repeat changes the font size again, but never repeats Esc or Ctrl-R."
  (let ((step (font-size-step event)))
    (cond ((and step *ui*)
           (set-ui-font-size (+ (ui-size *ui*) step))
           t)
          ((escape-key event))
          ((chord-p event '(:ctrl :r))
           (unless (key-event-repeat event) (run-key))
           t)
          ((chord-p event '(:ctrl :s))
           (save-key)
           t)
          (t nil))))

(defun handle-keys ()
  "Take this frame's key events and typed text: the global keys first, then
the console when no game is running."
  (let ((events (remove-if #'handle-global-key (take-key-events))))
    (if (and *console* (not (game-fills-window-p)))
        (handle-shell-input events)
        (take-text)))
  (when *platform* (set-window-title (window-title))))

;;; The parts of a frame the loop runs (see FRAME-STEP and FRAME-FINISH).

(defun web-part ()
  "Serve the phone, when the editors are served to a browser (item 093); in
a loop that waits for the user in the window, its input is held (item 159)."
  (when *web* (web-frame :hold-input *nested-loop*)))

(defun game-part ()
  "A frame of the game, in the whole window or beside its code; one beside
its code stops when that is no longer shown."
  (let ((place (and *game-beside* (shown-beside))))
    (cond ((not (eq *mode* :game)))
          (place (run-beside-frame place))
          (*game-beside* (stop-game))
          (t (run-game-frame)))))

(defun screen-part ()
  (when *platform* (draw-screen)))

(defun settings-part ()
  "Write a font size changed with Ctrl-+ or Ctrl-- once the key is let go."
  (unless (some #'key-held-p '(:+ := :keypad-+ :- :keypad--))
    (write-unwritten-settings)))

(setf *frame-parts* '((:keys handle-keys)
                      (:web web-part :critical :nested)
                      (:game game-part))
      *finish-parts* '((:screen screen-part :critical)
                       (:autosave maybe-autosave)
                       (:unsaved maybe-check-unsaved)
                       (:disk take-disk-changes)
                       (:settings settings-part)))

;;; Starting the console.

(defun start-for-the-first-time ()
  "Put the example carts not installed before among the user's own (all of
them on the first start); true if this was the first start and they are
there. A failed install is reported, and then no welcome says they are
(item 166)."
  (let ((first (ignore-errors (first-start-p))))
    (handler-case (progn (install-example-carts)
                         (and first t))
      (error (condition)
        (report-internal-error :examples condition)
        nil))))

(define-condition startup-error (error)
  ((cause :initarg :cause :reader startup-error-cause))
  (:report (lambda (condition stream)
             (write-string (condition-text (startup-error-cause condition)) stream)))
  (:documentation "clonsol could not open its window, renderer or sound."))

(defmacro with-startup-errors (&body body)
  "Run BODY, turning any error into a STARTUP-ERROR for MAIN to report."
  `(handler-case (progn ,@body)
     (error (condition) (error 'startup-error :cause condition))))

(defun open-console-window ()
  (with-startup-errors
    (open-platform :title (msg :window-title))
    (open-window-ui)
    (show-system-cursor nil)))

(defun run-console (&key (slynk-port 4005) (window t) web web-url web-owner)
  "Open the window, start Slynk on SLYNK-PORT (nil for none), serve the
editors to a browser on port WEB (nil for none; item 093), through a proxy
at WEB-URL if given (item 123) and only to the Tailscale login WEB-OWNER if
given (item 124), and run the frame loop on this thread until
the window is closed."
  (setf *main-thread* sb-thread:*current-thread*
        *frame-stats* (make-frame-stats))
  ;; Everything is started inside the UNWIND-PROTECT, so a failure on the
  ;; way (a missing font) still closes what was opened (item 166).
  (unwind-protect
       (progn
         (when window
           (open-console-window))
         (start-watchdog)
         (start-audio)
         (when (and slynk-port (start-slynk slynk-port))
           (format t "~&Slynk: localhost:~D~%" *slynk-port*)
           (finish-output))
         (setf *console* (make-greeting-console :first-start (start-for-the-first-time)))
         (when web
           (with-console-io ((console-io *console*))
             (web-start :port web :url web-url :owner web-owner))
           (when *web*
             (format t "~&Web: ~A~%" (web-url *web*))
             (finish-output)))
         (loop do (setf *loop-state* :running)
                  (run-frames)
               while (eq *loop-state* :restarting)))
    (setf *loop-state* nil)
    ;; Each clean-up runs whatever the one before did.
    (dolist (step (list #'web-stop #'safe-autosave #'write-unwritten-settings #'stop-watchdog
                        #'stop-audio #'stop-slynk #'close-ui #'close-platform))
      (handler-case (funcall step)
        (error (condition)
          (format *error-output* "~&clonsol: error while stopping: ~A~%" condition))))
    (setf *main-thread* nil))
  0)
