(in-package #:clonsol-tests)

;;; Scanning and colouring Lisp text (src/lisp-text.lisp), for the console's
;;; input and the code editor alike.

(def-suite lisp-text-suite :in clonsol-suite)
(in-suite lisp-text-suite)

(test balanced-input
  (is (clonsol::input-complete-p "(+ 1 2)"))
  (is (clonsol::input-complete-p "42"))
  (is (clonsol::input-complete-p "'kirk"))
  (is (not (clonsol::input-complete-p "(+ 1")))
  (is (not (clonsol::input-complete-p "")))
  (is (clonsol::input-complete-p "(list \"(\" #\\( #\\) \")\")"))
  (is (not (clonsol::input-complete-p "(print \"open")))
  (is (clonsol::input-complete-p (format nil "(list 1 ; a comment (~% 2)")))
  (is (clonsol::input-complete-p "(car '(a b)))") "extra closing parens give the reader's error")
  (is (clonsol::input-complete-p "(list #\\Space #\\a)")))

(test block-comments-in-the-input
  (is (clonsol::input-complete-p "#| x | y |# (+ 1 2)"))
  (is (clonsol::input-complete-p "#| x #| y |# z |# (+ 1 2)") "they nest")
  (is (not (clonsol::input-complete-p "#| x #| y |# z (+ 1 2)")))
  (is (not (clonsol::input-complete-p (format nil "#| gammel~%(+ 1 2)"))))
  (destructuring-bind (first second)
      (clonsol::lisp-lines-runs (list "(print \"to" "linjer\") (+ 1 2)"))
    (is (eq :string (second (car (last first)))))
    (is (equal '("linjer\"" :string) (first second)) "the string goes on in the next line")
    (is (eq (clonsol::paren-role 0) (second (find "(" second :key #'first :test #'string=))))))

(test rainbow-parentheses-and-matching
  (let ((runs (clonsol::lisp-runs "(a (b) \"(\")")))
    (is (equal "(a (b) \"(\")" (apply #'concatenate 'string (mapcar #'first runs))))
    (is (member :string (mapcar #'second runs)))
    (is (/= (second (first runs)) (second (third runs))) "depth 0 and 1 differ"))
  (is (equal '(0 6) (multiple-value-list (clonsol::matching-paren "(a (b))" 7))))
  (is (equal '(3 5) (multiple-value-list (clonsol::matching-paren "(a (b))" 6))))
  (is (equal '(6 0) (multiple-value-list (clonsol::matching-paren "(a (b))" 0))))
  (is (null (clonsol::matching-paren "(a (b))" 2))))

(test parentheses-stand-apart-from-the-code-between-them
  ;; Item 186: bold, and at the two outermost levels in colours no other
  ;; code is written in.
  (let* ((runs (clonsol::lisp-runs "(defun hopp (x) (list :fort 42 \"tekst\"))"))
         (parens (remove-if-not (lambda (run) (find (char (first run) 0) "()")) runs))
         (others (set-difference runs parens)))
    (is (= 6 (length parens)) "each parenthesis its own run here: ~S" parens)
    (is (every (lambda (run) (eq :bold (third run))) parens))
    (is (notany #'third others) "nothing else is bold")
    (let ((code-colours (mapcar (lambda (role) (getf clonsol::*default-theme* role))
                                '(:text :string :number :keyword :definition :accent :comment))))
      (dolist (depth '(0 1))
        (is (not (member (clonsol::paren-role depth) code-colours))
            "the colour of depth ~D is no other code's" depth)))
    (is (= 6 (length (remove-duplicates (loop for depth below 6 collect (clonsol::paren-role depth)))))
        "six depths, six colours")))

(test syntax-colours
  (let ((runs (clonsol::lisp-runs "(defun hopp (x) :fort 42 \"tekst\" 'ok) ; slutt")))
    (flet ((role (text) (second (find text runs :key #'first :test #'string=))))
      (is (eq :keyword (role "defun")))
      (is (eq :definition (role "hopp")))
      (is (eq :accent (role ":fort")))
      (is (eq :number (role "42")))
      (is (eq :string (role "\"tekst\"")))
      (is (eq :comment (role "; slutt")))
      (is (eq :text (second (find-if (lambda (run) (search "ok" (first run))) runs)))))))
