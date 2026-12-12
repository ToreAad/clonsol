(in-package #:clonsol-tests)

;;; The console's scrollback (src/scrollback.lisp); backlog item 115.

(def-suite scrollback-suite :in clonsol-suite)
(in-suite scrollback-suite)

(test output-is-cut-into-lines
  (let ((console (clonsol::make-console)))
    (clonsol::console-write-string console "en ")
    (is (= 3 (clonsol::console-output-column console)) "an unfinished line")
    (clonsol::console-write-string console (format nil "linje~%to") :warning)
    (is (equal '("en linje") (console-texts console)))
    (clonsol::console-fresh-line console)
    (is (equal '("en linje" "to") (console-texts console)))
    (is (eq :warning (second (first (aref (clonsol::console-lines console) 1)))) "in its role's colour")))

(test console-say-writes-a-whole-line
  (let ((console (clonsol::make-console)))
    (clonsol::console-write-string console "halv")
    (clonsol::console-say console :error "~A og ~A" 1 2)
    (is (equal '("halv" "1 og 2") (console-texts console)))))

(test the-scrollback-keeps-the-newest-lines
  (let ((console (clonsol::make-console))
        (clonsol::*scrollback-limit* 3))
    (dotimes (i 5) (clonsol::console-say console :text "~D" i))
    (is (equal '("2" "3" "4") (console-texts console)))))

(test the-scrollback-drops-old-lines-a-chunk-at-a-time
  (let ((console (clonsol::make-console))
        (clonsol::*scrollback-limit* 20))
    (dotimes (i 25) (clonsol::console-say console :text "~D" i))
    (is (<= (length (clonsol::console-lines console)) 20))
    (is (equal "24" (car (last (console-texts console)))) "the newest kept")
    (is (equal "6" (first (console-texts console))) "two lines dropped at a time")))

(defun bytes-consed-writing (count)
  "Bytes allocated writing COUNT characters one at a time on one line."
  (let* ((console (clonsol::make-console))
         (stream (clonsol::streams-output (clonsol::console-io console)))
         (clonsol::*longest-line* (* 2 count))
         (before (sb-ext:get-bytes-consed)))
    (dotimes (i count) (write-char #\a stream))
    (prog1 (- (sb-ext:get-bytes-consed) before)
      (assert (= count (clonsol::console-output-column console))))))

(defun lines-moved-writing (count)
  "Lines moved in the scrollback writing COUNT lines past a limit of COUNT."
  (let ((console (clonsol::make-console))
        (clonsol::*scrollback-limit* count)
        (moved 0))
    (sb-int:encapsulate 'clonsol::drop-oldest-lines 'count-moves
                        (lambda (next lines drop)
                          (incf moved (- (length lines) drop))
                          (funcall next lines drop)))
    (unwind-protect
         (dotimes (i (* 2 count)) (clonsol::console-write-string console (format nil "~D~%" i)))
      (sb-int:unencapsulate 'clonsol::drop-oldest-lines 'count-moves))
    moved))

(test writing-costs-in-proportion-to-what-is-written
  (bytes-consed-writing 1000)           ; warm up
  (let ((small (bytes-consed-writing 5000)) (large (bytes-consed-writing 10000)))
    (is (< large (* 3 small)) "characters one at a time: ~D bytes for 5,000, ~D for 10,000" small large))
  (let ((small (lines-moved-writing 5000)) (large (lines-moved-writing 10000)))
    (is (< large (* 3 small)) "lines past the limit: ~D moved for 5,000, ~D for 10,000" small large)
    (is (< large (* 10 10000)) "a few moves per line")))

(test the-console-package-is-kept-by-name
  (let ((console (clonsol::make-console)))
    (is (eq (find-package '#:clonsol-user) (clonsol::console-package console)))
    (setf (clonsol::console-package console) (find-package '#:clonsol-tests))
    (is (equal "CLONSOL-TESTS" (clonsol::console-package-name console)))))
