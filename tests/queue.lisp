(in-package #:clonsol-tests)

(def-suite queue-suite :in clonsol-suite)
(in-suite queue-suite)

(defmacro with-fake-main-thread (&body body)
  "Run BODY with this thread as the main thread and an empty queue. The
globals are set, not bound, so other threads see them too."
  `(let ((old-main clonsol::*main-thread*))
     (setf clonsol::*main-thread* sb-thread:*current-thread*
           clonsol::*queue* (sb-concurrency:make-queue))
     (unwind-protect (progn ,@body)
       (setf clonsol::*main-thread* old-main
             clonsol::*queue* (sb-concurrency:make-queue)))))

(defun drain-until (predicate &optional (seconds 5))
  "Drain the work queue on this thread until PREDICATE is true."
  (loop with deadline = (+ (get-internal-real-time) (* seconds internal-time-units-per-second))
        until (or (funcall predicate) (> (get-internal-real-time) deadline))
        do (clonsol::drain-work-queue)
           (sleep 0.001)))

(test call-in-main-thread-runs-directly-without-a-loop
  (let ((clonsol::*main-thread* nil))
    (is (equal '(1 2) (multiple-value-list (clonsol::call-in-main-thread (lambda () (values 1 2))))))))

(test call-in-main-thread-runs-on-the-main-thread
  (with-fake-main-thread
    (let* ((main sb-thread:*current-thread*)
           (result nil)
           (worker (sb-thread:make-thread
                    (lambda ()
                      (setf result (multiple-value-list
                                    (clonsol::call-in-main-thread
                                     (lambda () (values (eq sb-thread:*current-thread* main) :ok)))))))))
      (drain-until (lambda () result))
      (sb-thread:join-thread worker)
      (is (equal '(t :ok) result)))))

(test errors-reach-the-caller
  (with-fake-main-thread
    (let* ((outcome nil)
           (worker (sb-thread:make-thread
                    (lambda ()
                      (setf outcome
                            (handler-case (clonsol::call-in-main-thread (lambda () (error "boom")))
                              (error (c) (princ-to-string c))))))))
      (drain-until (lambda () outcome))
      (sb-thread:join-thread worker)
      (is (equal "boom" outcome)))))

(test jobs-run-in-order
  (with-fake-main-thread
    (let ((seen '()))
      (dotimes (i 5)
        (let ((i i)) (clonsol::send-to-main-thread (lambda () (push i seen)))))
      (is (= 5 (clonsol::drain-work-queue)))
      (is (equal '(4 3 2 1 0) seen))
      (is (= 0 (clonsol::drain-work-queue))))))

(test drain-stops-at-its-budget
  (with-fake-main-thread
    (dotimes (i 3) (clonsol::send-to-main-thread (lambda () (sleep 0.02))))
    (is (= 1 (clonsol::drain-work-queue 0.01)))
    (is (= 2 (clonsol::drain-work-queue 1)))))

(test a-job-left-by-a-throw-tells-its-caller
  (with-fake-main-thread
    (let* ((outcome nil)
           (caller (sb-thread:make-thread
                    (lambda ()
                      (setf outcome
                            (handler-case (progn (clonsol::call-in-main-thread
                                                  (lambda () (throw 'away nil)))
                                                 :returned)
                              (clonsol::job-abandoned () :abandoned)))))))
      (drain-until (lambda ()
                     (catch 'away (clonsol::drain-work-queue))
                     (not (sb-thread:thread-alive-p caller))))
      (sb-thread:join-thread caller :default nil)
      (is (eq :abandoned outcome)))))
