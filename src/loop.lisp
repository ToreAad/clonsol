(in-package #:clonsol.console)

;;; The frame loop (design.md, "Threading model"): one place where everything
;;; runs. Each frame it reads the window's events, runs queued work and Slynk
;;; requests, then the console's parts: its keys, the phone, the cart's
;;; callbacks, the screen, autosave. Those parts load after the loop
;;; (screens.lisp), so they are given to it in *FRAME-PARTS* and
;;; *FINISH-PARTS* (backlog item 110); the loop itself is pacing, guarding
;;; and Slynk.

(defstruct (frame-stats (:conc-name stats-))
  (frames 0) (dropped 0) (slowest 0))

(defvar *frame-stats* (make-frame-stats)
  "Frames run, frames dropped because the loop fell behind, and the slowest frame (seconds).")

(defvar *slynk-port* nil "The port Slynk listens on, or nil.")

;;; One frame, without waiting: also what tests call to step the loop.

(defun serve-slynk ()
  "Handle pending Slynk requests here, on the main thread."
  (sb-sys:serve-all-events 0))

(defun handle-platform-events ()
  (when *platform*
    (let ((events (poll-events)))
      (when (member :quit events)
        (request-quit))
      (restart-audio-if-needed)
      (when *ui*
        (multiple-value-bind (width height) (window-size)
          ;; Also when no event said so: a missed resize event must not
          ;; leave the drawing in the old size (item 047).
          (when (or (intersection '(:resized :exposed) events)
                    (/= width (ui-width *ui*))
                    (/= height (ui-height *ui*)))
            (resize-ui width height)))))))

(defvar *internal-errors* '()
  "(part . text) of the last error reported from each part of the frame, in
clonsol's own code, so a fault that repeats every frame is reported once. A
part's entry goes when the part next runs without an error, so the same
fault coming back later is reported again (item 114).")

(defun backtrace-text ()
  (with-output-to-string (out)
    (ignore-errors (sb-debug:print-backtrace :count 25 :stream out))))

(defun report-internal-error (part condition)
  "Tell the user that PART of the frame failed, and the developer why, with a
backtrace on standard error; unless PART failed this way last time. Called
where CONDITION was signalled, so the backtrace shows where."
  (let ((text (or (ignore-errors (princ-to-string condition))
                  (format nil "~S" (type-of condition)))))
    (unless (equal text (cdr (assoc part *internal-errors*)))
      (setf *internal-errors* (acons part text (remove part *internal-errors* :key #'car)))
      (format *error-output* "~&clonsol: error in ~(~A~): ~A~%~@[~A~]" part text
              (unless (typep condition 'storage-condition) (backtrace-text)))
      (finish-output *error-output*)
      (when *console*
        (ignore-errors (console-say *console* :error "~A" (msg :internal-error text)))
        (request-redraw)))))

(defun call-guarded (part thunk)
  "Call THUNK, a part of the frame named PART. An error that escapes it, from
clonsol's own code rather than the user's (which opens the restart panel),
is reported, with a backtrace on standard error, and the frame goes on."
  (block guarded
    (handler-bind ((serious-condition
                     (lambda (condition)
                       (report-internal-error part condition)
                       (return-from guarded nil))))
      (multiple-value-prog1 (funcall thunk)
        (when *internal-errors*
          (setf *internal-errors* (remove part *internal-errors* :key #'car)))))))

(defmacro guarded ((part) &body body)
  "Run BODY as part PART of the frame (see CALL-GUARDED)."
  `(call-guarded ,part (lambda () ,@body)))

(defun frame-start ()
  "What every loop on the main thread does first in a frame, the frame loop
and the nested ones (NESTED-FRAMES) alike: beat, events and input, queued
work, Slynk."
  (beat)
  (guarded (:events)
    (critical-section
      (handle-platform-events)
      (step-input *input*)))
  (guarded (:queue) (drain-work-queue))
  (guarded (:slynk) (serve-slynk)))

(defvar *frame-parts* '()
  "The parts FRAME-STEP runs after FRAME-START, in order: (name function
. flags). FUNCTION is a symbol, so a redefinition takes effect on the next
frame. The flags are :critical for a part the watchdog must not interrupt,
and :nested for one a nested loop runs too (NESTED-FRAMES). screens.lisp
gives the console's: keys, the phone, the game.")

(defvar *finish-parts* '()
  "The parts FRAME-FINISH runs, as *FRAME-PARTS*: the screen, autosave, the
check for code changed on disk (screens.lisp). Every loop runs them all.")

(defun run-parts (parts)
  "Run each of PARTS, guarded, so a fault in one does not end the frame."
  (loop for (part function . flags) in parts
        do (if (member :critical flags)
               (guarded (part) (critical-section (funcall function)))
               (guarded (part) (funcall function)))))

(defun frame-finish ()
  "What every loop on the main thread does last in a frame: *FINISH-PARTS*,
then count it."
  (run-parts *finish-parts*)
  (incf (stats-frames *frame-stats*)))

(defun frame-step ()
  "Run one frame: events, input, queued work, Slynk, then *FRAME-PARTS* and
FRAME-FINISH. Each part is guarded, so a fault in one does not end the loop."
  (frame-start)
  (run-parts *frame-parts*)
  (frame-finish)
  nil)

;;; The fixed-rate loop. A game's frames come at its own rate, 30 a second
;;; or 60 (*FRAME-RATE*). The console, the editors and the loops that wait
;;; for the user have no such limit (design.md, "Display"): their frames come
;;; at *UI-FRAME-RATE*, so a key or the pointer waits half as long for its
;;; frame as it would at 30, and the pointer the UI draws moves evenly.

(defparameter *ui-frame-rate* 60
  "Frames per second while no game runs: the console, the editors, and the
loops that wait for the user inside a frame (NESTED-FRAMES).")

(defvar *nested-loop* nil
  "True while a loop that waits for the user inside a frame runs
(NESTED-FRAMES): the restart panel, the inspector, a line typed for READ.")

(defconstant +clock-rate+ 1000000 "What NOW counts in a second: microseconds.")

(defun now ()
  "Microseconds on a clock that only goes forward, for pacing the frames.
Not GET-INTERNAL-REAL-TIME: on Linux SBCL reads that from the kernel's coarse
clock, which moves a scheduler tick at a time (4 ms on most kernels), and
frames paced by it came up to a tick early or late."
  #+linux (multiple-value-bind (seconds nanoseconds) (sb-unix:clock-gettime sb-unix:clock-monotonic)
            (+ (* seconds +clock-rate+) (floor nanoseconds 1000)))
  #-linux (floor (* (get-internal-real-time) +clock-rate+) internal-time-units-per-second))

(defun loop-frame-rate ()
  "Frames per second now: the game's while it runs, else the UI's."
  (if (and (eq *mode* :game) (not *nested-loop*)) *frame-rate* *ui-frame-rate*))

(defun frame-period ()
  "The time from one frame to the next, as NOW counts it."
  (round +clock-rate+ (loop-frame-rate)))

(defun note-frame-time (start)
  (let ((seconds (/ (- (now) start) +clock-rate+)))
    (setf (stats-slowest *frame-stats*) (max (stats-slowest *frame-stats*) (float seconds)))))

(defun wait-for-frame (next)
  "Sleep until NEXT, a time as NOW counts it; if it has passed by whole
frames, count them as dropped. Returns the time the following frame is due."
  (let* ((period (frame-period))
         (late (- (now) next)))
    (cond ((minusp late)
           (sleep (/ (- late) +clock-rate+))
           (+ next period))
          (t
           (let ((missed (floor late period)))
             (incf (stats-dropped *frame-stats*) missed)
             (+ next (* (1+ missed) period)))))))

(defun run-frames ()
  "Run frames at the game's rate or the UI's (LOOP-FRAME-RATE) until the
loop is asked to stop or restart."
  (loop with next = (+ (now) (frame-period))
        while (eq *loop-state* :running)
        do (let ((start (now)))
             (frame-step)
             (note-frame-time start))
           (setf next (wait-for-frame next))))

;;; Loops that wait for the user inside a frame (item 159).

(defun nested-part-p (part)
  (member :nested (cddr part)))

(defun nested-frames (input done)
  "Run frames, at the UI's rate, until DONE returns true after a
frame's INPUT: return what DONE returned; or nil once the frame loop is asked
to stop. For a loop that waits for the user inside a frame (the restart
panel, the inspector, a line typed for READ). Each frame is FRAME-STEP's,
with INPUT, the function that takes this loop's keys and mouse, guarded in
place of the *FRAME-PARTS* not marked :nested (the console's keys, the
game); so queued work, Slynk, the phone, the screen and autosave go on."
  (let ((*nested-loop* t)
        (*game-deaf* nil))              ; the loop reads the mouse for the user, not for the game
    (loop with next = (+ (now) (frame-period))
          do (frame-start)
             (guarded (:input) (funcall input))
             (let ((result (funcall done)))
               (when result (return result)))
             (unless (eq *loop-state* :running)
               (return nil))
             (run-parts (remove-if-not #'nested-part-p *frame-parts*))
             (frame-finish)
             (setf next (wait-for-frame next)))))

(defun request-quit ()
  "Ask the frame loop to stop after this frame; the window then closes."
  (when *loop-state* (setf *loop-state* :stopping))
  nil)

(defun restart-loop ()
  "Ask the frame loop to start over after this frame, with the current
definitions of its functions, without closing the window."
  (when *loop-state* (setf *loop-state* :restarting))
  nil)

(defun frame-report ()
  "A plist of the loop's statistics."
  (list :frames (stats-frames *frame-stats*)
        :dropped (stats-dropped *frame-stats*)
        :slowest-frame (stats-slowest *frame-stats*)
        :frame-rate (loop-frame-rate)))

;;; Slynk, polled by the frame loop: requests are read and evaluated by
;;; SERVE-SLYNK, so they run on the main thread between frames.

;;; SBCL on Windows cannot wait on a socket with SERVE-EVENT, so there Slynk
;;; reads requests on threads of its own (the :spawn style) and hands each
;;; evaluation to the main thread through the work queue, with the
;;; bindings Slynk made for it.

#+win32
(defparameter *slynk-request-specials*
  '(*package* *readtable* *standard-output* *standard-input* *error-output*
    *trace-output* *query-io* *debug-io* *terminal-io*
    slynk::*emacs-connection* slynk::*pending-sly-interrupts* slynk::*send-counter*
    slynk::*buffer-package* slynk::*buffer-readtable* slynk::*pending-continuations*)
  "The variables a Slynk request is evaluated with.")

#+win32
(defun eval-on-main-thread (function &rest options)
  "An *EVAL-FOR-EMACS-WRAPPERS* function: evaluate on the main thread."
  (declare (ignore options))
  (lambda ()
    (let* ((specials (remove-if-not #'boundp *slynk-request-specials*))
           (values (mapcar #'symbol-value specials)))
      (call-in-main-thread
       (lambda () (progv specials values (funcall function)))))))

#+win32
(pushnew 'eval-on-main-thread slynk:*eval-for-emacs-wrappers*)

(defun start-slynk (port)
  "Start a Slynk server on localhost PORT (0 picks a free one); return the
port, or nil with a warning if it cannot listen there."
  (handler-case
      (setf *slynk-port* (slynk:create-server :port port :dont-close t
                                              :style #-win32 :fd-handler #+win32 :spawn))
    (error (condition)
      (format *error-output* "~&~A~%" (msg :slynk-failed port condition))
      (finish-output *error-output*)
      nil)))

(defun stop-slynk ()
  (when *slynk-port*
    (slynk:stop-server *slynk-port*)
    (setf *slynk-port* nil)))

