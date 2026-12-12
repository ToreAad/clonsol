(in-package #:clonsol-tests)

;;; The shared text helpers (src/text.lisp).

(def-suite text-suite :in clonsol-suite)
(in-suite text-suite)

(test split-at-splits-as-uiop-does
  (dolist (case '("" "a" "a b" "a  b" " a" "a " "a
b
"))
    (is (equal (uiop:split-string case :separator '(#\Space))
               (clonsol::split-at case #\Space)))
    (is (equal (uiop:split-string case :separator '(#\Newline))
               (clonsol::split-lines case)))))

(test word-breaks-break-at-spaces
  (is (equal '((0 3)) (mapcar (lambda (b) (list (car b) (cdr b))) (clonsol::word-breaks "abc" 10))))
  (is (equal '((0 3) (4 7)) (mapcar (lambda (b) (list (car b) (cdr b))) (clonsol::word-breaks "abc def" 5)))
      "the space at the break belongs to neither line")
  (is (equal '((0 4) (4 8)) (mapcar (lambda (b) (list (car b) (cdr b))) (clonsol::word-breaks "abcdefgh" 4)))
      "a word longer than a line is cut"))

(test truncate-text-cuts-to-a-width
  (is (equal "abc" (clonsol::truncate-text "abcdef" 3)))
  (is (equal "ab" (clonsol::truncate-text "ab" 3)))
  (is (equal "" (clonsol::truncate-text "ab" -1))))

(test digit-keys
  (is (= 7 (clonsol::digit-key :|7|)))
  (is (null (clonsol::digit-key :a)))
  (is (null (clonsol::digit-key :f1))))
