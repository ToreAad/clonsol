(in-package #:clonsol-tests)

;;; The small files of the game runtime with little to test on their own:
;;; compat.lisp, state.lisp, palette.lisp and safe-points.lisp (backlog item
;;; 115; listed in *SHARED-TEST-FILES* in tests/test-files.lisp).

(def-suite runtime-basics-suite :in clonsol-suite)
(in-suite runtime-basics-suite)

(test a-wrong-argument-count-is-a-program-error
  ;; compat.lisp: explained as the implementation's own error is.
  (signals program-error (clonsol::signal-argument-count-error 3)))

(test the-version-comes-from-the-system
  ;; state.lisp
  (is (stringp (clonsol:version)))
  (is (equal (asdf:component-version (asdf:find-system "clonsol")) (clonsol:version))))

(test the-palette-has-sixteen-named-colours
  ;; palette.lisp
  (is (= 16 (length clonsol::*argb-palette*)))
  (dotimes (i 16)
    (is (= i (clonsol::color-number (clonsol::color-name i))) "colour ~D by its name" i)))

(test a-safe-point-stops-only-when-asked
  ;; safe-points.lisp: SAFE-POINT calls the watchdog's STOP-AT-SAFE-POINT
  ;; only once *STOP-REQUESTED* is set.
  (let ((stops 0))
    (sb-int:encapsulate 'clonsol::stop-at-safe-point 'count
                        (lambda (function) (declare (ignore function)) (incf stops)))
    (unwind-protect
         (progn
           (let ((clonsol::*stop-requested* nil)) (clonsol::safe-point))
           (is (zerop stops))
           (let ((clonsol::*stop-requested* t)) (clonsol::safe-point))
           (is (= 1 stops)))
      (sb-int:unencapsulate 'clonsol::stop-at-safe-point 'count))))

(test a-critical-section-is-marked
  (is (not clonsol::*in-critical-section*))
  (is (eq t (clonsol::critical-section clonsol::*in-critical-section*))))
