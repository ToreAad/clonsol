(in-package #:clonsol-tests)

;;; The frame loop, stepped by hand without a window.

(def-suite loop-suite :in clonsol-suite)
(in-suite loop-suite)

(defpackage #:clonsol-test-cart (:use #:cl #:clonsol))

(defmacro with-test-loop (&body body)
  "Run BODY with fresh loop state, no window, and the test cart package empty."
  `(let ((clonsol::*platform* nil)
         (clonsol::*input* (clonsol::make-input))
         (clonsol::*mode* :idle)
         (clonsol::*cart-package* nil)
         (clonsol::*cart-frames* 0)
         (clonsol::*last-error* nil)
         (clonsol::*frame-rate* 30)
         (clonsol::*frame-stats* (clonsol::make-frame-stats))
         (*error-output* (make-broadcast-stream)))
     (do-symbols (symbol '#:clonsol-test-cart)
       (when (eq (symbol-package symbol) (find-package '#:clonsol-test-cart))
         (fmakunbound symbol)
         (makunbound symbol)))
     ,@body))

(defmacro define-test-cart-function (name lambda-list &body body)
  "Define NAME in the test cart package at run time, as a cart would."
  `(setf (fdefinition (intern ,(symbol-name name) '#:clonsol-test-cart))
         (lambda ,lambda-list ,@body)))

(defmacro counting-collections ((counter) &body body)
  "Run BODY counting in COUNTER the calls of COLLECT-GARBAGE-EARLY."
  `(progn
     (sb-int:encapsulate 'clonsol::collect-garbage-early 'count-collections
                         (lambda (next &rest arguments) (incf ,counter) (apply next arguments)))
     (unwind-protect (progn ,@body)
       (sb-int:unencapsulate 'clonsol::collect-garbage-early 'count-collections))))

(defun steps (n)
  (dotimes (i n) (clonsol::frame-step)))

(test callbacks-run-every-frame
  (with-test-loop
    (let ((log '()))
      (define-test-cart-function init () (push :init log))
      (define-test-cart-function update () (push :update log))
      (define-test-cart-function draw () (push :draw log))
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 2)
      (is (equal '(:init :update :draw :update :draw) (reverse log)))
      (is (= 2 (clonsol:frame-count)))
      (is (= (/ 2.0 30) (clonsol:seconds))))))

(test missing-callbacks-are-skipped
  (with-test-loop
    (define-test-cart-function draw () (clonsol:cls 3))
    (clonsol::start-game '#:clonsol-test-cart)
    (finishes (steps 1))
    (is (= 3 (clonsol:pget 0 0)))))

(test redefining-draw-changes-the-next-frame
  (with-test-loop
    (define-test-cart-function draw () (clonsol:cls 8))
    (clonsol::start-game '#:clonsol-test-cart)
    (steps 1)
    (is (= 8 (clonsol:pget 5 5)))
    (define-test-cart-function draw () (clonsol:cls 11))
    (steps 1)
    (is (= 11 (clonsol:pget 5 5)))))

(test an-error-in-a-callback-stops-the-cart
  (with-test-loop
    (define-test-cart-function update () (error "oops"))
    (clonsol::start-game '#:clonsol-test-cart)
    (steps 1)
    (is (eq :idle clonsol::*mode*))
    (is (search "oops" (princ-to-string clonsol::*last-error*)))
    (finishes (steps 2))))

(test buttons-reach-the-cart
  (with-test-loop
    (let ((pressed nil))
      (define-test-cart-function update () (setf pressed (clonsol:btnp :a)))
      (clonsol::start-game '#:clonsol-test-cart)
      (clonsol::input-key-down clonsol::*input* :z)
      (steps 1)
      (is (eq t pressed)))))

(test sixty-fps-carts
  (with-test-loop
    (clonsol::start-game '#:clonsol-test-cart :fps 60)
    (is (= 60 clonsol::*frame-rate*))
    (is (= 60 (clonsol::in-fps clonsol::*input*)))))

(test queued-work-runs-in-the-frame
  (with-test-loop
    (let ((clonsol::*queue* (sb-concurrency:make-queue)) (ran nil))
      (clonsol::send-to-main-thread (lambda () (setf ran t)))
      (steps 1)
      (is (eq t ran)))))

(test the-loop-keeps-its-rate-and-counts-dropped-frames
  (with-test-loop
    (let ((frames 0))
      (define-test-cart-function update ()
        (incf frames)
        (when (= frames 5) (sleep 0.2))
        (when (>= frames 15) (clonsol::request-quit)))
      (clonsol::start-game '#:clonsol-test-cart)
      (let ((clonsol::*loop-state* :running)
            (start (get-internal-real-time)))
        (clonsol::run-frames)
        (let ((elapsed (/ (- (get-internal-real-time) start) internal-time-units-per-second)))
          (is (= 15 frames))
          ;; 15 frames at 30 fps is 0.5 s; the slow frame drops about 5 more.
          ;; A busy machine only makes the loop slower and drop more, so the
          ;; lower bounds hold on any machine and only the upper ones wait
          ;; for CLONSOL_TIMING_TESTS.
          (let ((dropped (getf (clonsol::frame-report) :dropped)))
            (is (<= 0.6 elapsed) "took ~,2F s" elapsed)
            (is (<= 4 dropped) "dropped ~D frames" dropped)
            (is-in-time (<= elapsed 1.0) "took ~,2F s" elapsed)
            (is-in-time (<= dropped 7) "dropped ~D frames" dropped)))))))

(test a-game-sets-the-pace-while-it-runs-and-the-ui-otherwise
  (with-test-loop
    (let ((clonsol::*nested-loop* nil)
          (ui clonsol::*ui-frame-rate*))
      (is (= ui (clonsol::loop-frame-rate)) "the console and the editors")
      (is (= (round 1000000 ui) (clonsol::frame-period)))
      (clonsol::start-game '#:clonsol-test-cart)
      (is (= 30 (clonsol::loop-frame-rate)) "a game at its own rate")
      (is (= (round 1000000 30) (clonsol::frame-period)))
      (let ((clonsol::*nested-loop* t))
        (is (= ui (clonsol::loop-frame-rate)) "a loop that waits for the user over the game"))
      (clonsol::start-game '#:clonsol-test-cart :fps 60)
      (is (= 60 (clonsol::loop-frame-rate)))
      (setf clonsol::*mode* :idle)
      (is (= ui (clonsol::loop-frame-rate)) "the UI again once the game has stopped")
      (is (= ui (getf (clonsol::frame-report) :frame-rate))))))

(test the-loops-clock-counts-microseconds-and-never-goes-back
  (let ((start (clonsol::now)))
    (sleep 0.002)
    (let ((elapsed (- (clonsol::now) start)))
      ;; SBCL's own clock on Linux moves 4 ms at a time, so two readings
      ;; 2 ms apart are often the same; this one is read to the microsecond.
      #+linux (is (<= 2000 elapsed) "~D microseconds after a sleep of 2000" elapsed)
      (is (<= 0 elapsed 1000000)))
    (is (loop repeat 1000
              for before = (clonsol::now) then after
              for after = (clonsol::now)
              always (<= before after)))))

(test restart-and-quit-requests
  (let ((clonsol::*loop-state* :running))
    (clonsol::restart-loop)
    (is (eq :restarting clonsol::*loop-state*))
    (clonsol::request-quit)
    (is (eq :stopping clonsol::*loop-state*)))
  (let ((clonsol::*loop-state* nil))
    (clonsol::request-quit)
    (is (null clonsol::*loop-state*))))


;;; Key repeat (item 058).

(test held-escape-switches-once
  (with-test-loop
    (let ((clonsol::*ui* nil) (clonsol::*console* nil))
      (clonsol::start-game '#:clonsol-test-cart)
      (let ((modes '()))
        (dolist (repeat '(nil t t))
          (is (clonsol::handle-global-key (clonsol::make-key-event :escape '() repeat))
              "a repeat is taken too, so it reaches no editor")
          (push clonsol::*mode* modes))
        (is (equal '(:idle :idle :idle) (reverse modes))))
      (clonsol::handle-global-key (clonsol::make-key-event :escape))
      (is (eq :game clonsol::*mode*) "a new press switches back"))))

;;; Loops that wait for the user inside a frame (item 159).

(defmacro as-main-thread (() &body body)
  "Run BODY without a window as the frame loop's thread: other threads see
this as the main thread, and the frame loop is running."
  `(progn
     ;; Set globally, not bound: other threads must see this is the main thread.
     (setf clonsol::*main-thread* sb-thread:*current-thread*)
     (unwind-protect
          (let ((clonsol::*loop-state* :running)
                (clonsol::*platform* nil)
                (clonsol::*ui* nil)
                (clonsol::*input* (clonsol::make-input))
                (clonsol::*frame-stats* (clonsol::make-frame-stats)))
            ,@body)
       (setf clonsol::*main-thread* nil))))

(defun call-later (seconds function)
  "A thread that calls FUNCTION after SECONDS, so a test of a loop that
waits can end it, or fail instead of hanging."
  (sb-thread:make-thread (lambda () (sleep seconds) (funcall function))))

(defun main-thread-job (function)
  "A thread that calls FUNCTION in the main thread and returns whether it
ran there."
  (let ((main clonsol::*main-thread*))
    (sb-thread:make-thread
     (lambda ()
       (clonsol::call-in-main-thread
        (lambda () (funcall function) (eq sb-thread:*current-thread* main)))))))

(test nested-frames-run-queued-work-and-the-nested-parts
  (as-main-thread ()
    (let* ((ran '())
           (done nil)
           (clonsol::*frame-parts* (list (list :keys (lambda () (push :keys ran)))
                                         (list :phone (lambda () (push :phone ran)) :nested)))
           (clonsol::*finish-parts* (list (list :screen (lambda () (push :screen ran)))))
           (job (main-thread-job (lambda () (setf done :job)))))
      (call-later 5 (lambda () (unless done (setf done :timed-out))))
      ;; Two frames at least, so the first is seen whole.
      (is (eq :job (clonsol::nested-frames (lambda () (push :input ran))
                                           (lambda () (and (< 1 (count :input ran)) done))))
          "the job ran and ended the loop")
      (is (eq t (sb-thread:join-thread job :default :timed-out)) "on the main thread, and returned")
      (is (not (member :keys ran)) "the console's keys are this loop's input's")
      (is (equal '(:input :phone :screen) (subseq (reverse ran) 0 3))))))

(test nested-frames-end-when-the-loop-stops-and-guard-their-input
  (as-main-thread ()
    (let ((*error-output* (make-broadcast-stream))
          (clonsol::*internal-errors* '())
          (clonsol::*console* nil)
          (clonsol::*frame-parts* '())
          (clonsol::*finish-parts* '())
          (frames 0))
      (is (null (clonsol::nested-frames (lambda ()
                                          (when (= 3 (incf frames)) (clonsol::request-quit))
                                          (error "the input broke"))
                                        (constantly nil)))
          "a closed window ends it")
      (is (= 3 frames) "an error in the input does not end it")
      (is (assoc :input clonsol::*internal-errors*) "but is reported"))))
