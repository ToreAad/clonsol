(in-package #:clonsol-tests)

;;; The game's clock and callbacks (src/game.lisp), the same in the console
;;; and the browser's player; backlog item 115.

(def-suite game-suite :in clonsol-suite)
(in-suite game-suite)

(test the-clock-counts-frames
  (let ((clonsol::*cart-frames* 45) (clonsol::*frame-rate* 30))
    (is (= 45 (clonsol:frame-count)))
    (is (= 1.5 (clonsol:seconds)))))

(test callbacks-are-looked-up-by-name-each-time
  (with-test-loop
    (let ((clonsol::*cart-package* (find-package '#:clonsol-test-cart)))
      (is (null (clonsol::call-callback "UPDATE")) "a missing callback is skipped")
      (define-test-cart-function update () :first)
      (is (eq :first (clonsol::call-callback "UPDATE")))
      (define-test-cart-function update () :second)
      (is (eq :second (clonsol::call-callback "UPDATE")) "a redefinition is used at once"))))

(define-condition unprintable-condition (error) ()
  (:report (lambda (condition stream) (declare (ignore condition stream)) (error "cannot print"))))

(test a-condition-that-cannot-be-printed-shows-its-type
  (is (equal "hei" (clonsol::condition-text (make-condition 'simple-error :format-control "hei"))))
  (is (search "UNPRINTABLE-CONDITION" (clonsol::condition-text (make-condition 'unprintable-condition)))))
