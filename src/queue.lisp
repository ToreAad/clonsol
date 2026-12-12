(in-package #:clonsol.runtime)

;;; The main-thread work queue (design.md, "Threading model"). Other threads
;;; hand functions to the main thread, which runs them between frames.

(defvar *main-thread* nil
  "The thread running the frame loop, or nil when no loop is running.")

(defstruct (job (:constructor make-job (function)))
  (function nil :type function)
  (done nil)
  (values '() :type list)
  (condition nil))

(defvar *queue-lock* (sb-thread:make-mutex :name "clonsol work queue"))
(defvar *queue-ready* (sb-thread:make-waitqueue :name "clonsol job finished"))
(defvar *queue* (sb-concurrency:make-queue :name "clonsol jobs")
  "Jobs waiting for the main thread, oldest first.")

(define-condition job-abandoned (error) ()
  (:report "The main thread left the job without finishing it (a restart or a throw).")
  (:documentation "Signalled in the caller of CALL-IN-MAIN-THREAD when its job exited non-locally."))

(defun main-thread-p ()
  "True on the thread running the frame loop, and on any thread when no loop runs."
  (or (null *main-thread*) (eq *main-thread* sb-thread:*current-thread*)))

(defun enqueue-job (job)
  (sb-concurrency:enqueue job *queue*)
  job)

(defun call-in-main-thread (function)
  "Call FUNCTION on the main thread and return its values. Called on the main
thread, or when no frame loop is running, it simply calls FUNCTION. If
FUNCTION signals an error that is not handled there, the error is signalled
again in the calling thread."
  (if (main-thread-p)
      (funcall function)
      (let ((job (enqueue-job (make-job function))))
        (sb-thread:with-mutex (*queue-lock*)
          (loop until (job-done job)
                do (sb-thread:condition-wait *queue-ready* *queue-lock*)))
        (if (job-condition job)
            (error (job-condition job))
            (values-list (job-values job))))))

(defun send-to-main-thread (function)
  "Queue FUNCTION to run on the main thread and return at once."
  (enqueue-job (make-job function))
  nil)

(defun run-job (job)
  "Run JOB here, recording its values, the error that escaped it, or that it
was abandoned by a non-local exit."
  (unwind-protect
       (handler-case (setf (job-values job) (multiple-value-list (funcall (job-function job)))
                           (job-done job) :returned)
         (error (condition) (setf (job-condition job) condition
                                  (job-done job) :failed)))
    (unless (job-done job)
      (setf (job-condition job) (make-condition 'job-abandoned)))
    (critical-section
      (sb-thread:with-mutex (*queue-lock*)
        (setf (job-done job) t)
        (sb-thread:condition-broadcast *queue-ready*)))))

(defun take-job ()
  "The oldest waiting job, removed from the queue, or nil."
  (values (sb-concurrency:dequeue *queue*)))

(defun drain-work-queue (&optional (budget 0.01))
  "Run waiting jobs until none are left or BUDGET seconds have passed; return how many ran."
  (let ((deadline (+ (get-internal-real-time)
                     (round (* budget internal-time-units-per-second)))))
    (loop for job = (take-job)
          for count from 0
          while job
          do (run-job job)
          until (> (get-internal-real-time) deadline)
          finally (return (if job (1+ count) count)))))
