(in-package #:clonsol-tests)

;;; PPMX: the book's examples from chapter 14.

(def-suite ppmx-suite :in clonsol-suite)
(in-suite ppmx-suite)

(defun ppmx-lines (form)
  "The non-blank lines PPMX prints for FORM."
  (remove "" (uiop:split-string (with-output-to-string (*standard-output*)
                                  (eval `(clonsol-toolkit:ppmx ,form)))
                                :separator '(#\Newline))
          :test #'string=))

(test macros-of-ones-own
  (eval '(defmacro lengthy-incf (var) `(setf ,var (+ ,var 1))))
  (eval '(defmacro simple-incf (var &optional (amount 1)) (list 'setq var (list '+ var amount))))
  (is (equal '("Første trinn av ekspansjon:" "(SETF A (+ A 1))" "Sluttekspansjon:" "(SETQ A (+ A 1))")
             (ppmx-lines '(lengthy-incf a))))
  (is (equal '("Makroekspansjon:" "(SETQ A (+ A 1))") (ppmx-lines '(simple-incf a))))
  (is (equal '("Makroekspansjon:" "(SETQ B (+ B (* 3 A)))") (ppmx-lines '(simple-incf b (* 3 a))))))

(test built-in-macros-depend-on-the-lisp
  (let ((lines (ppmx-lines '(incf a))))
    (is (equal "Makroekspansjon:" (first lines)))
    (is (search "SETQ A" (second lines)) "SBCL expands INCF of a variable to SETQ: ~S" lines)))

(test ppmx-returns-nothing
  (is (null (multiple-value-list (let ((*standard-output* (make-broadcast-stream)))
                                   (eval '(clonsol-toolkit:ppmx (incf a))))))))
