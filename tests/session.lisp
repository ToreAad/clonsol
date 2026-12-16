(in-package #:clonsol-tests)

;;; Running the open cart's game (src/session.lisp); backlog item 115.

(def-suite session-suite :in clonsol-suite)
(in-suite session-suite)

(test starting-a-game-calls-init-and-sets-the-clock
  (with-test-loop
    (let ((inits 0))
      (define-test-cart-function init () (incf inits))
      (clonsol::start-game '#:clonsol-test-cart :fps 60)
      (is (= 1 inits))
      (is (eq :game clonsol::*mode*))
      (is (= 60 clonsol::*frame-rate*))
      (is (zerop (clonsol:frame-count))))))

;;; Garbage is collected where a pause does not show.

(test garbage-is-collected-before-init-when-a-game-starts
  (with-test-loop
    (let ((collections 0) (seen nil))
      (define-test-cart-function init () (setf seen collections))
      (counting-collections (collections)
        (clonsol::start-game '#:clonsol-test-cart))
      (is (= 1 collections))
      (is (eql 1 seen) "before INIT, which may start the music"))))

(test garbage-is-collected-early-only-with-a-window
  (flet ((collected-p (platform)
           ;; SBCL makes a new epoch at each collection.
           (let ((clonsol::*platform* platform)
                 (epoch sb-kernel::*gc-epoch*))
             (clonsol::collect-garbage-early)
             (not (eq epoch sb-kernel::*gc-epoch*)))))
    (is (not (collected-p nil)) "not in tests and scripts, which nobody watches")
    (is (collected-p t))))

(test draw-is-skipped-when-update-gives-up-the-frame
  (with-test-loop
    (let ((drawn 0)
          (clonsol::*panel-chooser* (choose-named 'clonsol:skip-frame)))
      (define-test-cart-function update () (error "update broke"))
      (define-test-cart-function draw () (incf drawn))
      (clonsol::start-game '#:clonsol-test-cart)
      (let ((*error-output* (make-broadcast-stream)))
        (clonsol::run-cart-callbacks))
      (is (zerop drawn) "skip-frame skips DRAW too")
      (is (= 1 (clonsol:frame-count)) "but the frame counts"))))

(test stopping-and-forgetting-a-game
  (with-test-loop
    (clonsol::start-game '#:clonsol-test-cart)
    (clonsol::stop-game)
    (is (eq :idle clonsol::*mode*))
    (is (clonsol::game-package) "a stopped game can go on")
    (clonsol::forget-game)
    (is (null (clonsol::game-package)) "a forgotten one cannot")))

(test cart-output-goes-to-the-console-when-there-is-one
  (let ((clonsol::*console* (clonsol::make-console)))
    (clonsol::with-cart-output (format t "fra spillet~%"))
    (is (equal '("fra spillet") (console-texts clonsol::*console*)))))
