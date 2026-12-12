(in-package #:clonsol-tests)

;;; What a cart holds, read from text (src/cart-data.lisp): the browser's
;;; player reads carts with this alone; backlog item 115.

(def-suite cart-data-suite :in clonsol-suite)
(in-suite cart-data-suite)

(test a-cart-has-its-own-package
  (let ((package (clonsol::ensure-cart-package "test-data-pakke")))
    (unwind-protect
         (progn
           (is (equal "CART.TEST-DATA-PAKKE" (package-name package)))
           (is (eq package (clonsol::ensure-cart-package "test-data-pakke")) "made once")
           (is (eq :inherited (nth-value 1 (find-symbol "SPR" package))) "it uses clonsol"))
      (delete-package package))))

(test a-bundle-holds-its-files
  (let ((files (clonsol::parse-bundle (format nil ";;; clonsol cart x, format 1~%;;; ---- cart.lisp ----~%(:a 1)~%;;; ---- main.lisp ----~%(cls 1)~%~%(text \"hei\" 0 0)~%"))))
    (is (equal '("cart.lisp" "main.lisp") (mapcar #'car files)))
    (is (equal (format nil "(cls 1)~%~%(text \"hei\" 0 0)~%") (cdr (assoc "main.lisp" files :test #'string=)))))
  (signals clonsol::cart-error
    (clonsol::parse-bundle (format nil ";;; ---- ../evil.lisp ----~%x~%")) "no file outside the cart"))

(test data-is-read-without-evaluation
  (is (equal '(:sprites 1) (clonsol::read-data-string "(:sprites 1)" "cart.lisp")))
  (signals error (clonsol::read-data-string "#.(error \"no\")" "cart.lisp")))

(test a-change-marks-the-cart
  (let ((clonsol::*cart* (clonsol::make-cart :name "x")))
    (is (not (clonsol::cart-dirty clonsol::*cart*)))
    (clonsol::note-cart-change)
    (is (clonsol::cart-dirty clonsol::*cart*))
    (is (clonsol::cart-open-p)))
  (let ((clonsol::*cart* nil))
    (finishes (clonsol::note-cart-change))
    (is (not (clonsol::cart-open-p)))))
