(in-package #:clonsol-tests)

;;; The console's Gray streams (src/streams.lisp); backlog item 115.

(def-suite streams-suite :in clonsol-suite)
(in-suite streams-suite)

(test standard-output-goes-to-the-console
  ;; FiveAM's progress dots go to *STANDARD-OUTPUT* too, so nothing is
  ;; checked inside WITH-CONSOLE-IO.
  (let ((console (clonsol::make-console)) (column nil))
    (clonsol::with-console-io ((clonsol::console-io console))
      (format t "hei ~A" 1)
      (setf column (sb-gray:stream-line-column *standard-output*))
      (fresh-line)
      (format *error-output* "advarsel~%"))
    (is (= 5 column) "FRESH-LINE knows the column")
    (is (equal '("hei 1" "advarsel") (console-texts console)))
    (is (eq :warning (second (first (aref (clonsol::console-lines console) 1)))) "errors in the warning colour")))

(test the-same-streams-each-time
  (let ((console (clonsol::make-console)))
    (is (eq (clonsol::console-io console) (clonsol::console-io console)))))

(test read-line-takes-a-typed-line
  (let ((console (clonsol::make-console))
        (lines (list "første" "andre")))
    (setf (clonsol::console-line-source console) (lambda () (pop lines)))
    (let ((read (clonsol::with-console-io ((clonsol::console-io console))
                  (list (read-line) (read-char) (progn (unread-char #\a) (read-line))))))
      (is (equal '("første" #\a "andre") read)))))
