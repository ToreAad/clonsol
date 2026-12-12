(in-package #:clonsol-tests)

;;; DTRACE: the book's examples from chapters 7 and 14.

(def-suite dtrace-suite :in clonsol-suite)
(in-suite dtrace-suite)

(defmacro with-book-functions (definitions &body body)
  "Define DEFINITIONS (evaluated, so they are compiled as the console would), run BODY, untrace all."
  `(unwind-protect
        (progn (dolist (definition ',definitions) (eval definition))
               ,@body)
     (clonsol-toolkit:duntrace)))

(defun traced-output (form)
  "What evaluating FORM prints, and its value."
  (let ((value nil))
    (values (with-output-to-string (*trace-output*)
              (let ((*standard-output* *trace-output*))
                (setf value (eval form))))
            value)))

(test average-and-half
  (with-book-functions ((defun half (n) (* n 0.5))
                        (defun average (x y) (+ (half x) (half y))))
    (is (equal '(half average) (clonsol-toolkit:dtrace half average)))
    (multiple-value-bind (output value) (traced-output '(average 3 7))
      (is (= 5.0 value))
      (is (equal (lines "----Enter AVERAGE"
                        "| X = 3"
                        "| Y = 7"
                        "| ----Enter HALF"
                        "| | N = 3"
                        "| \\--HALF returnerte 1.5"
                        "| ----Enter HALF"
                        "| | N = 7"
                        "| \\--HALF returnerte 3.5"
                        "\\--AVERAGE returnerte 5.0")
                 output)))
    (is (equal '(half) (clonsol-toolkit:duntrace half)))
    (is (equal (lines "----Enter AVERAGE" "| X = 1" "| Y = 1" "\\--AVERAGE returnerte 1.0")
               (traced-output '(average 1 1)))
        "only AVERAGE is still traced")))

(test long-values-go-on-the-next-line
  (with-book-functions ((defun add-to-end (x y) (append x (list y)))
                        (defun repeat-first (phrase) (add-to-end phrase (first phrase))))
    (is (equal '(add-to-end repeat-first) (clonsol-toolkit:dtrace add-to-end repeat-first)))
    (is (equal (lines "----Enter REPEAT-FIRST"
                      "| PHRASE = (FOR WHOM THE BELL TOLLS)"
                      "| ----Enter ADD-TO-END"
                      "| | X = (FOR WHOM THE BELL TOLLS)"
                      "| | Y = FOR"
                      "| \\--ADD-TO-END returnerte"
                      "| (FOR WHOM THE BELL TOLLS FOR)"
                      "\\--REPEAT-FIRST returnerte"
                      "       (FOR WHOM THE BELL TOLLS FOR)")
               (traced-output '(repeat-first '(for whom the bell tolls)))))))

(test built-in-functions-can-be-traced
  (with-book-functions ((defun find-first-odd (x) (find-if #'oddp x)))
    (is (equal '(find-first-odd oddp) (clonsol-toolkit:dtrace find-first-odd oddp)))
    (multiple-value-bind (output value) (traced-output '(find-first-odd '(2 4 6 7 8)))
      (is (= 7 value))
      (is (equal (lines "----Enter FIND-FIRST-ODD"
                        "| X = (2 4 6 7 8)"
                        "| ----Enter ODDP"
                        "| | NUMBER = 2"
                        "| \\--ODDP returnerte NIL"
                        "| ----Enter ODDP"
                        "| | NUMBER = 4"
                        "| \\--ODDP returnerte NIL"
                        "| ----Enter ODDP"
                        "| | NUMBER = 6"
                        "| \\--ODDP returnerte NIL"
                        "| ----Enter ODDP"
                        "| | NUMBER = 7"
                        "| \\--ODDP returnerte T"
                        "\\--FIND-FIRST-ODD returnerte 7")
                 output)))))

(test recursion-nests
  (with-book-functions ((defun count-up (n) (count-up-recursively 1 n))
                        (defun count-up-recursively (cnt n)
                          (cond ((> cnt n) nil)
                                (t (cons cnt (count-up-recursively (+ cnt 1) n))))))
    (clonsol-toolkit:dtrace count-up count-up-recursively)
    (is (equal (lines "----Enter COUNT-UP"
                      "| N = 3"
                      "| ----Enter COUNT-UP-RECURSIVELY"
                      "| | CNT = 1"
                      "| | N = 3"
                      "| | ----Enter COUNT-UP-RECURSIVELY"
                      "| | | CNT = 2"
                      "| | | N = 3"
                      "| | | ----Enter COUNT-UP-RECURSIVELY"
                      "| | | | CNT = 3"
                      "| | | | N = 3"
                      "| | | | ----Enter COUNT-UP-RECURSIVELY"
                      "| | | | | CNT = 4"
                      "| | | | | N = 3"
                      "| | | | \\--COUNT-UP-RECURSIVELY returnerte NIL"
                      "| | | \\--COUNT-UP-RECURSIVELY returnerte (3)"
                      "| | \\--COUNT-UP-RECURSIVELY returnerte (2 3)"
                      "| \\--COUNT-UP-RECURSIVELY returnerte (1 2 3)"
                      "\\--COUNT-UP returnerte (1 2 3)")
               (traced-output '(count-up 3))))))

(test rest-parameters-as-in-chapter-11
  (with-book-functions ((defun faulty-square-all (&rest args)
                          (if (null args) nil
                              (cons (* (first args) (first args))
                                    (faulty-square-all (cdr args))))))
    (clonsol-toolkit:dtrace faulty-square-all)
    (let ((output (with-output-to-string (*trace-output*)
                    (ignore-errors (eval '(faulty-square-all 1 2 3 4 5))))))
      (is (equal (lines "----Enter FAULTY-SQUARE-ALL"
                        "| ARGS = (1 2 3 4 5)"
                        "| ----Enter FAULTY-SQUARE-ALL"
                        "| | ARGS = ((2 3 4 5))")
                 output)))))

(test macros-show-their-expansion
  (with-book-functions ((defvar a 5)
                        (defmacro simple-incf (var) (list 'setq var (list '+ var 1))))
    (clonsol-toolkit:dtrace simple-incf)
    (multiple-value-bind (output value) (traced-output '(simple-incf a))
      (is (= 6 value))
      (is (equal (lines "----Enter SIMPLE-INCF-makro"
                        "| Form = (SIMPLE-INCF A)"
                        "\\--SIMPLE-INCF utvidet til (SETQ A (+ A 1))")
                 output)))
    (clonsol-toolkit:duntrace)
    (is (equal "" (traced-output '(simple-incf a))) "DUNTRACE ends it")))

(test optional-rest-and-key-parameters
  (with-book-functions ((defun mix (a &rest more &key c &allow-other-keys) (list a more c))
                        (defun maybe (a &optional (b 2) c) (list a b c)))
    (clonsol-toolkit:dtrace mix maybe)
    (is (search (lines "| A = 1" "| MORE = (:C 3)" "| C = 3") (traced-output '(mix 1 :c 3))))
    (is (search (lines "| A = 1" "| B = 5" "\\--MAYBE returnerte (1 5 NIL)") (traced-output '(maybe 1 5)))
        "optional parameters not given are not shown")))

(test what-cannot-be-traced
  (is (null (clonsol-toolkit:dtrace no-such-function-anywhere)))
  (is (null (clonsol-toolkit:dtrace if))))
