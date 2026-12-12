(in-package #:clonsol-tests)

;;; Seats (src/seat.lisp): the shell's state per screen; backlog item 115.

(def-suite seat-suite :in clonsol-suite)
(in-suite seat-suite)

(test a-seat-brings-its-own-ui-and-input
  (let* ((input (clonsol::make-input))
         (seat (clonsol::make-seat :ui :phones-ui :input input))
         (clonsol::*ui* :windows-ui)
         (clonsol::*enter-seat-hook* nil))
    (clonsol::with-seat (seat)
      (is (eq seat clonsol::*seat*))
      (is (eq :phones-ui clonsol::*ui*))
      (is (eq input clonsol::*input*)))
    (is (eq :windows-ui clonsol::*ui*) "and gives them back")))

(test the-windows-seat-uses-the-platforms
  (let ((clonsol::*ui* :windows-ui)
        (clonsol::*enter-seat-hook* nil))
    (clonsol::with-seat ((clonsol::make-seat))
      (is (eq :windows-ui clonsol::*ui*)))))

(test entering-and-leaving-a-seat-lays-out-for-the-seat-then-current
  (let* ((seen '())
         (outer (clonsol::make-seat))
         (inner (clonsol::make-seat))
         (clonsol::*seat* outer)
         (clonsol::*enter-seat-hook* (lambda () (push clonsol::*seat* seen))))
    (clonsol::with-seat (inner) (push :body seen))
    (is (equal (list outer :body inner) seen))
    (setf seen '())
    (ignore-errors (clonsol::with-seat (inner) (error "x")))
    (is (eq outer (first seen)) "also when the body leaves by an error")))
