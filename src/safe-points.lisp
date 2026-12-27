(in-package #:clonsol.runtime)

;;; Safe points and critical sections, apart from the work queue so that the
;;; game runtime (the `clonsol/player' system, design.md, "Games in a
;;; browser") has them too. With no watchdog, as in the browser, nothing
;;; sets *STOP-REQUESTED* and SAFE-POINT never stops.

(declaim (ftype function stop-at-safe-point)) ; watchdog.lisp, in the console only

;;; Stopping runaway code safely (design.md, "Interrupts and runaway code").
;;; The watchdog (watchdog.lisp) first sets *STOP-REQUESTED*; the runtime API
;;; that games call all the time checks it at SAFE-POINT and looks for Esc
;;; there. Only code that reaches no safe point is interrupted with
;;; INTERRUPT-THREAD, and never inside a CRITICAL-SECTION of clonsol's own.

(defvar *stop-requested* nil
  "Set by the watchdog when the main thread is busy; cleared at a safe point.")

(defvar *in-critical-section* nil
  "True while the main thread is in clonsol's own code that an interrupt must
not enter: calls to raclette, input, the work queue, the audio mailbox, drawing the UI.")

(defmacro critical-section (&body body)
  "Run BODY where the watchdog's interrupt leaves the main thread alone."
  `(let ((*in-critical-section* t))
     ,@body))

(declaim (inline safe-point))
(defun safe-point ()
  "Called by the runtime API: stop here if the watchdog asked and Esc was pressed."
  (when *stop-requested*
    (stop-at-safe-point)))
