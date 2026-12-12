(in-package #:clonsol-tests)

;;; STEP: the book's examples from chapters 4 and 8.

(def-suite step-suite :in clonsol-suite)
(in-suite step-suite)

(defun define-with-cart-policy (&rest definitions)
  "Evaluate DEFINITIONS compiled as the console and carts compile code."
  (with-compilation-unit (:policy clonsol::*cart-policy* :override t)
    (mapc #'eval definitions)))

(defun stepped (form &rest commands)
  "What stepping FORM prints when the lines COMMANDS are typed, and its value."
  (let* ((out (make-string-output-stream))
         (*query-io* (make-two-way-stream
                      (make-string-input-stream (format nil "~{~A~%~}" commands)) out))
         (value (with-compilation-unit (:policy clonsol::*cart-policy* :override t)
                  (eval `(step ,form)))))
    (values (get-output-stream-string out) value)))

(defun count-prompts (text)
  (loop for start = 0 then (+ found 3)
        for found = (search " : " text :start2 start)
        while found
        count t))

(defun output-lines (text)
  (remove "" (uiop:split-string text :separator '(#\Newline)) :test #'string=))

(test a-recursive-function-walked-to-the-end
  (define-with-cart-policy '(defun fact (n) (cond ((zerop n) 1) (t (* n (fact (- n 1)))))))
  (multiple-value-bind (output value) (apply #'stepped '(fact 3) (make-list 40 :initial-element "n"))
    (is (= 6 value))
    (let ((lines (output-lines output)))
      (is (equal "(FACT 3) : " (first lines)) "~S" lines)
      (is (= 3 (count-if (lambda (line) (search "(FACT (- N 1)) : " line)) lines)) "every recursive call is a step")
      ;; SBCL on Windows does not report the outermost call's return.
      #-win32 (is (equal "6" (car (last lines))) "the last step shows the result")
      (let ((calls (remove-if-not (lambda (line) (search "(FACT (- N 1)) : " line)) lines)))
        (is (apply #'< (mapcar (lambda (line) (position #\( line)) calls))
            "each recursive call is further in: ~S" lines)))))

(test my-abs-from-chapter-4
  (define-with-cart-policy '(defun my-abs (x) (if (< x 0) (- x) x)))
  (multiple-value-bind (output value) (stepped '(my-abs -5) "n" "n" "n")
    (is (= 5 value))
    (is (equal '("(MY-ABS -5) : " "5") (output-lines output)))))

(test other-commands
  (define-with-cart-policy '(defun fact (n) (cond ((zerop n) 1) (t (* n (fact (- n 1)))))))
  (multiple-value-bind (output value) (stepped '(fact 4) "f")
    (is (= 24 value))
    (is (= 1 (count-prompts output)) "f runs to the end without stopping: ~S" output))
  (multiple-value-bind (output value) (stepped '(fact 2) "?" "s")
    (is (= 2 value))
    (is (search "n (eller Enter) går til neste steg" output) "? lists the commands")
    (is (= 2 (count-prompts output)) "s takes the whole call as one step: ~S" output))
  (is (equal '(nil t) (multiple-value-list (with-simple-restart (abort "test") (stepped '(fact 2) "q"))))
      "q gives up"))
