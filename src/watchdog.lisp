(in-package #:clonsol.console)

;;; Runaway code (design.md, "Interrupts and runaway code"). The main thread
;;; beats whenever it gets back to its loops; a watchdog thread interrupts it
;;; when it has not for a while, so a busy loop can be stopped with Esc.

(defvar *heartbeat* 0 "Internal real time when the main thread last got back to a loop.")
(defparameter *watchdog-delay* 1 "Seconds without a beat before the main thread is interrupted.")
(defparameter *watchdog-interval* 1/4 "Seconds between interrupts of a busy main thread.")
(defvar *watchdog* nil "The watchdog thread, while it runs.")

(defvar *interrupt-check* 'escape-pressed-p
  "Called on the interrupted main thread: true if the user asked to stop.")

(define-condition user-interrupt (condition)
  ((where :initarg :where :initform :interrupt :reader interrupt-where))
  (:report (lambda (condition stream)
             (declare (ignore condition))
             (write-string (msg :user-interrupt) stream)))
  (:documentation "Signalled when the user stops running code with Esc. WHERE
is :safe-point when the code was stopped in a call of the runtime API, or
:interrupt when the watchdog had to interrupt it."))

(defun beat ()
  "Tell the watchdog the main thread is not stuck."
  (setf *heartbeat* (get-internal-real-time)
        *stop-requested* nil))

(defun stuck-p ()
  (> (- (get-internal-real-time) *heartbeat*)
     (* *watchdog-delay* internal-time-units-per-second)))

(defun watchdog-loop (main-thread)
  "While the main thread is stuck: ask it to stop at a safe point, and if it
reached none since the last time, interrupt it."
  (loop while (and *watchdog* (sb-thread:thread-alive-p main-thread))
        do (sleep *watchdog-interval*)
           (when (stuck-p)
             (if *stop-requested*
                 (ignore-errors (sb-thread:interrupt-thread main-thread 'check-interrupt))
                 (setf *stop-requested* t)))))

(defun start-watchdog (&optional (main-thread sb-thread:*current-thread*))
  (beat)
  (setf *watchdog* t)
  (setf *watchdog* (sb-thread:make-thread (lambda () (watchdog-loop main-thread))
                                          :name "clonsol watchdog")))

(defun stop-watchdog ()
  (let ((thread *watchdog*))
    (setf *watchdog* nil)
    (when (typep thread 'sb-thread:thread)
      (sb-thread:join-thread thread :default nil))))

(defun escape-pressed-p ()
  "Read the window's events here, on the busy main thread, and look for Esc. Other
keys stay queued for the console and editors."
  (when *platform*
    (poll-events)
    (take-escape)))

(defun our-debugger-p ()
  (eq sb-ext:*invoke-debugger-hook* 'clonsol-debugger-hook))

(defun stop-if-asked (where)
  "Open the panel here if the user pressed Esc, else show that code is busy.
Looking for Esc and drawing the note are critical sections; the panel is not,
so code run from it can be stopped in turn."
  (if (critical-section (funcall *interrupt-check*))
      (progn (beat)
             (with-simple-restart (continue (msg :restart-continue))
               (invoke-debugger (make-condition 'user-interrupt :where where)))
             (beat))
      (critical-section (show-busy-overlay))))

(defun stop-at-safe-point ()
  "SAFE-POINT found the watchdog's request: answer it here."
  (setf *stop-requested* nil)
  (when (and (our-debugger-p) (not *in-critical-section*))
    (stop-if-asked :safe-point)))

(defun check-interrupt ()
  "Run on the main thread by the watchdog's interrupt, for code that reached
no safe point. Does nothing in clonsol's critical sections or outside its
debugger (a request from Emacs is left to SLY). Interrupts are enabled again
first: SBCL runs this with them disabled, and the panel it may open must be
interruptible too."
  (unless (or *in-critical-section* (not (our-debugger-p)))
    (sb-sys:with-interrupts
      (stop-if-asked :interrupt))))

(defun show-busy-overlay ()
  "Draw a note that code is still running and Esc stops it."
  (when (and *ui* *platform*)
    (let* ((height (ui-line-height *ui*))
           (text (msg :busy))
           (width (* (ui-cell-width *ui*) (+ 2 (length text))))
           (y (- (ui-height *ui*) (* 2 height))))
      (ui-fill-rect 0 y width height :panel)
      (ui-text text (ui-cell-width *ui*) y :color :warning)
      (present-window))))
