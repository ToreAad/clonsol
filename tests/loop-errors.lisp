(in-package #:clonsol-tests)

;;; Errors in clonsol's own code keep the frame loop running (backlog item
;;; 035). Apart from tests/loop.lisp because it uses the cart and console
;;; test helpers, which load later.

(def-suite loop-errors-suite :in clonsol-suite)
(in-suite loop-errors-suite)

(defclass broken-editor (clonsol::editor) ())

(defmethod clonsol::editor-key ((editor broken-editor) event)
  (declare (ignore event))
  (error "the editor broke"))

(defun console-has-p (console text)
  (some (lambda (line) (search text line)) (console-texts console)))

(test an-error-in-an-editor-does-not-end-the-loop
  (with-test-loop
    (let ((clonsol::*console* (clonsol::make-console))
          (clonsol::*ui* nil)
          (clonsol::*tab* :sprites)
          (clonsol::*editors* '())
          (clonsol::*editor-makers* (list (cons :sprites (lambda () (make-instance 'broken-editor)))))
          (clonsol::*internal-errors* '()))
      (push (clonsol::make-key-event :a) (clonsol::in-events clonsol::*input*))
      (finishes (steps 1))
      (is (console-has-p clonsol::*console* "the editor broke"))
      (is (= 1 (clonsol::stats-frames clonsol::*frame-stats*)) "the frame was counted")
      (dotimes (i 3) (push (clonsol::make-key-event :a) (clonsol::in-events clonsol::*input*)))
      (let ((lines (length (console-texts clonsol::*console*))))
        (steps 1)
        (is (= lines (length (console-texts clonsol::*console*))) "the same error is reported once")))))

(test a-broken-platform-does-not-end-the-loop
  (with-test-loop
    (let ((clonsol::*console* (clonsol::make-console))
          (clonsol::*internal-errors* '())
          (drawn 0))
      (define-test-cart-function draw () (incf drawn))
      (clonsol::start-game '#:clonsol-test-cart)
      (let ((clonsol::*platform* :broken))   ; presenting the game fails
        (finishes (steps 3)))
      (is (= 3 drawn) "the game went on running")
      (is (= 3 (clonsol::stats-frames clonsol::*frame-stats*)))
      (is (console-has-p clonsol::*console* (clonsol::msg :internal-error-intro))))))

(test ctrl-r-on-a-broken-cart-says-so
  (with-quiet-console
    (with-cart-home
      (with-test-loop
        (let ((clonsol::*console* (clonsol::make-console))
              (clonsol::*internal-errors* '()))
          (clonsol:new-cart "test-a")
          (setf (clonsol::cart-sfx clonsol::*cart*) '(not a sound effect))
          (push (clonsol::make-key-event :r '(:ctrl)) (clonsol::in-events clonsol::*input*))
          (finishes (steps 1))
          (is (eq :idle clonsol::*mode*))
          (is (console-has-p clonsol::*console* (subseq (clonsol::msg :bad-sfx "") 0 10)))
          (is (not (console-has-p clonsol::*console* (clonsol::msg :internal-error-intro)))
              "a cart's own problem is not called a fault in clonsol"))))))

;;; INIT's output and timing (backlog item 057).

(test ctrl-r-sends-init-output-to-the-console
  (with-quiet-console
    (with-cart-home
      (with-test-loop
        (let ((clonsol::*console* (clonsol::make-console))
              (terminal (make-string-output-stream)))
          (clonsol:new-cart "test-a")
          (setf (fdefinition (intern "INIT" (clonsol::ensure-cart-package "test-a")))
                (lambda () (format t "hei fra init~%")))
          (let ((*standard-output* terminal))
            (push (clonsol::make-key-event :r '(:ctrl)) (clonsol::in-events clonsol::*input*))
            (steps 1))
          (is (console-has-p clonsol::*console* "hei fra init"))
          (is (string= "" (get-output-stream-string terminal))))))))

(defun slow-warning-p (console)
  (console-has-p console (subseq (clonsol::msg :slow-callback "INIT" 1.0) 0 10)))

(test a-slow-init-is-reported
  (with-test-loop
    (let ((clonsol::*console* (clonsol::make-console))
          (clonsol::*slow-callback* 0.05))
      (define-test-cart-function init () (sleep 0.1))
      (clonsol::start-game '#:clonsol-test-cart)
      (is (slow-warning-p clonsol::*console*)))))

(test time-in-the-restart-panel-is-not-reported-as-slow
  (with-test-loop
    (let ((clonsol::*console* (clonsol::make-console))
          (clonsol::*slow-callback* 0.05)
          (clonsol::*panel-chooser* (lambda (panel)
                                      (sleep 0.1)
                                      (funcall (choose-named 'clonsol:skip-frame) panel))))
      (define-test-cart-function init () (error "INIT broke"))
      (clonsol::start-game '#:clonsol-test-cart)
      (is (not (slow-warning-p clonsol::*console*))))))

;;; Reporting an internal error once, and again when it comes back (item 114).

(defun error-reports (console)
  (count-if (lambda (line) (search (subseq (clonsol::msg :internal-error "x") 0 10) line))
            (console-texts console)))

(test a-returning-internal-error-is-reported-again
  (with-test-loop
    (let* ((clonsol::*console* (clonsol::make-console))
           (clonsol::*internal-errors* '())
           (broken t)
           (clonsol::*frame-parts* (list (list :a (lambda () (when broken (error "part a broke"))))))
           (*error-output* (make-broadcast-stream)))
      (steps 3)
      (is (= 1 (error-reports clonsol::*console*)) "an error every frame is reported once")
      (setf broken nil)
      (steps 2)
      (setf broken t)
      (steps 2)
      (is (= 2 (error-reports clonsol::*console*)) "after clean frames, the same error again"))))

(test two-failing-parts-are-each-reported-once
  (with-test-loop
    (let* ((clonsol::*console* (clonsol::make-console))
           (clonsol::*internal-errors* '())
           (clonsol::*frame-parts* (list (list :a (lambda () (error "part a broke")))
                                         (list :b (lambda () (error "part b broke")))))
           (*error-output* (make-broadcast-stream)))
      (steps 4)
      (is (= 2 (error-reports clonsol::*console*)) "each part's error once, though they alternate"))))
