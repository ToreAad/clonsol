(in-package #:clonsol-tests)

;;; DRIBBLE: recording a console session (the book, chapter 9).

(def-suite dribble-suite :in clonsol-suite)
(in-suite dribble-suite)

(test recording-a-console-session-in-the-cart-directory
  (with-cart-home
    (clonsol:new-cart "test-a")
    (with-quiet-console
      (let* ((console (clonsol::make-console))
             (clonsol::*console* console)
             (clonsol::*console-definitions* (make-hash-table)))
        (setf (clonsol::console-package console) (clonsol::ensure-cart-package "test-a"))
        (eval-in-console "(dribble \"økt1.log\")" console)
        (eval-in-console "(cons t 3)" console)
        (eval-in-console "(list 'do 'not 'feed 'the 'weeds)" console)
        (eval-in-console "(dribble)" console)
        (eval-in-console "(+ 1 2)" console)
        (let ((texts (console-texts console)))
          (is (find-if (lambda (line) (search "Tar nå opp i filen" line)) texts))
          (is (find-if (lambda (line) (search "Ferdig med å ta opp i filen" line)) texts)))
        (let* ((file (merge-pathnames "files/økt1.log" (clonsol::cart-home "test-a")))
               (lines (uiop:read-file-lines file :external-format :utf-8)))
          (is (search ";Tar opp i" (first lines)))
          (is (search ";Opptaket startet" (second lines)))
          (is (equal '("cart.test-a> (cons t 3)" "(T . 3)"
                       "cart.test-a> (list 'do 'not 'feed 'the 'weeds)" "(DO NOT FEED THE WEEDS)"
                       "cart.test-a> (dribble)")
                     (subseq lines 2))
              "~S" lines))))))

(test dribble-outside-the-console-is-sbcls
  (let ((file (merge-pathnames "dribble-test.log" (temporary-directory))))
    (finishes (dribble file))
    (finishes (dribble))
    (is (probe-file file))))
