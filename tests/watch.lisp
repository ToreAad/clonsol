(in-package #:clonsol-tests)

;;; Watching values while the game runs (backlog item 089).

(def-suite watch-suite :in clonsol-suite)
(in-suite watch-suite)

(defmacro with-watches (&body body)
  `(let ((clonsol::*watches* '())
         (clonsol::*seat* (clonsol::make-seat)))
     ,@body))

(defun watch-lines ()
  (mapcar #'clonsol::watch-line clonsol::*watches*))

(test a-watch-follows-the-game
  (with-test-loop
    (with-watches
      (define-in-test-cart "(defparameter *teller* 0)")
      (define-in-test-cart "(defun update () (incf *teller*))")
      (clonsol::start-game '#:clonsol-test-cart)
      (let ((*package* (find-package '#:clonsol-test-cart)))
        (clonsol:watch (read-from-string "*teller*"))
        (clonsol:watch (read-from-string "(* 10 *teller*)")))
      (steps 1)
      (is (equal '("*TELLER* = 1" "(* 10 *TELLER*) = 10") (watch-lines)))
      (steps 2)
      (is (equal '("*TELLER* = 3" "(* 10 *TELLER*) = 30") (watch-lines)) "frame by frame"))))

(test a-failing-watch-is-shown-and-skipped
  (with-test-loop
    (with-watches
      (let ((panels 0)
            (calls 0))
        (let ((clonsol::*panel-chooser* (lambda (panel) (incf panels)
                                          (funcall (choose-named 'clonsol::stop-cart) panel))))
          (define-in-test-cart "(defun update () nil)")
          (setf (fdefinition (test-cart-symbol "TELL")) (lambda () (incf calls) (error "au")))
          (clonsol::start-game '#:clonsol-test-cart)
          (let ((*package* (find-package '#:clonsol-test-cart)))
            (clonsol:watch (read-from-string "(tell)"))
            (clonsol:watch (read-from-string "(loop)")))
          (steps 3)
          (is (= 0 panels) "no restart panel")
          (is (= 1 calls) "not evaluated again")
          (is (eq :game clonsol::*mode*) "the game goes on")
          (destructuring-bind (failed slow) (watch-lines)
            (is (search "(feil: au)" failed) "~A" failed)
            (is (search "tok for lang tid" slow) "~A" slow)))))))

(defun count-compilations (thunk)
  "The number of times THUNK runs SBCL's compiler, which EVAL also runs for
a form it cannot evaluate itself (a LOOP)."
  (let ((count 0))
    (sb-ext:without-package-locks
      (sb-int:encapsulate 'sb-c::compile-in-lexenv 'count-compilations
                          (lambda (function &rest args) (incf count) (apply function args))))
    (unwind-protect (funcall thunk)
      (sb-ext:without-package-locks
        (sb-int:unencapsulate 'sb-c::compile-in-lexenv 'count-compilations)))
    count))

(test a-watch-is-compiled-once
  (with-test-loop
    (with-watches
      (define-in-test-cart "(defparameter *teller* 0)")
      (define-in-test-cart "(defun update () (incf *teller*))")
      (clonsol::start-game '#:clonsol-test-cart)
      (let ((*package* (find-package '#:clonsol-test-cart)))
        (clonsol:watch (read-from-string "(loop for i to *teller* sum i)")))
      (is (= 1 (count-compilations (lambda () (steps 100)))))
      (is (equal '("(LOOP FOR I TO *TELLER* SUM I) = 5050") (watch-lines))))))

(test a-watch-line-is-printed-again-only-for-a-new-value
  (with-watches
    (clonsol:watch '(+ 1 2))
    (let ((watch (first clonsol::*watches*)))
      (clonsol::update-watch watch)
      (let ((line (clonsol::watch-line watch)))
        (is (equal "(+ 1 2) = 3" line))
        (clonsol::update-watch watch)
        (is (eq line (clonsol::watch-line watch)) "the same number: the same line")
        (setf (clonsol::watch-value watch) (list 1 2))
        (is (equal "(+ 1 2) = (1 2)" (clonsol::watch-line watch)))
        (setf (second (clonsol::watch-value watch)) 5)
        (is (equal "(+ 1 2) = (1 5)" (clonsol::watch-line watch)) "a list may change inside")))))

(test unwatch-removes-watches
  (with-watches
    (clonsol:watch '(+ 1 2))
    (clonsol:watch 'pi)
    (clonsol:watch '(+ 1 2))
    (is (= 2 (length clonsol::*watches*)) "watching again does not add it twice")
    (clonsol:unwatch '(+ 1 2))
    (is (= 1 (length clonsol::*watches*)))
    (clonsol:unwatch)
    (is (null clonsol::*watches*))))

(test watches-survive-reset-cart
  (with-cart-home
    (with-watches
      (clonsol:new-cart "test-a")
      (set-code *counter-code*)
      (clonsol:reload-cart)
      (clonsol:run-cart)
      (let ((*package* (find-package "CART.TEST-A")))
        (clonsol:watch (read-from-string "*count*")))
      (dotimes (i 3) (clonsol::frame-step))
      (is (equal '("*COUNT* = 3") (watch-lines)))
      (clonsol:reset-cart)
      (clonsol::frame-step)
      (is (equal '("*COUNT* = 1") (watch-lines)) "read again in the new package"))))

(test the-strip-draws-below-the-game
  (with-surface-ui (:width 640 :height 400)
    (with-watches
      (clonsol:watch '(+ 1 2))
      (clonsol::update-watches)
      (is (plusp (clonsol::watch-strip-height)))
      (finishes (clonsol::draw-watches))
      (is (= 1 (length (clonsol::seat-watch-rows clonsol::*seat*))))
      (is (inked-box)))))
