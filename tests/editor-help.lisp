(in-package #:clonsol-tests)

;;; Help from the live image in the code editor.

(def-suite editor-help-suite :in clonsol-suite)
(in-suite editor-help-suite)

(test typing-spr-shows-its-argument-list
  (with-code-editor (editor)
    (type-like-a-person editor "(spr ")
    (is (eql 0 (search "(spr n x y &key (w 1) (h 1) flip-x flip-y)"
                       (clonsol::code-status editor (clonsol::current-buffer editor))))
        "~A" (clonsol::code-status editor (clonsol::current-buffer editor)))
    (type-like-a-person editor "1 (text-width ")
    (is (eql 0 (search "(text-width " (clonsol::code-status editor (clonsol::current-buffer editor))))
        "the innermost form counts")))

(test completion-finds-what-was-just-defined-in-the-repl
  (with-code-editor (editor)
    (with-quiet-console
      (eval-in-console "(defun tegn-romskip (x y) (spr 1 x y))")
      (eval-in-console "(defun tegn-romvesen (x y) (spr 2 x y))"))
    (type-like-a-person editor "(tegn-ro")
    (press editor '(:ctrl :space))
    (is (equal "(tegn-rom)" (text-of editor)) "the common part is filled in")
    (is (search "tegn-romskip" (clonsol::code-message editor)))
    (is (search "tegn-romvesen" (clonsol::code-message editor)))
    (press editor "s" '(:ctrl :space))
    (is (equal "(tegn-romskip)" (text-of editor)) "one choice is completed")
    (press editor :end :return)
    (type-like-a-person editor "(qqqzz")
    (press editor '(:ctrl :space))
    (is (search "qqqzz" (clonsol::code-message editor)) "nothing to complete is said")))

(test documentation-on-a-key
  (with-code-editor (editor "(mapcar #'1+ '(1 2))")
    (clonsol::move editor #'clonsol::set-cursor 0 3)
    (press editor '(:ctrl :h))
    (is (search "Apply FUNCTION" (clonsol::code-message editor)) "~A" (clonsol::code-message editor))
    (clonsol::move editor #'clonsol::set-cursor 0 15)
    (press editor '(:ctrl :h))
    (is (search "Markøren" (clonsol::code-message editor)) "a number is not a name")))

(test documentation-of-clonsols-own-functions-is-norwegian
  (with-code-editor (editor "(cls 1) (retry) (sdraw nil)")
    (dolist (place '((1 . "(cls &optional (color 0))  Visker ut")
                     (10 . "«Prøv igjen»")
                     (18 . "bokser og piler")))
      (clonsol::move editor #'clonsol::set-cursor 0 (car place))
      (press editor '(:ctrl :h))
      (is (search (cdr place) (clonsol::code-message editor)) "~A" (clonsol::code-message editor)))
    (press editor :end)
    (type-like-a-person editor " (btn ")
    (is (search "Sant så lenge" (clonsol::code-status editor (clonsol::current-buffer editor)))
        "the argument hint is Norwegian too")))

(test going-to-a-definition-in-the-carts-code
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((editor (make-instance 'clonsol::code-editor)))
      (clonsol::sync-with-cart editor)
      (clonsol::set-input-text editor (format nil "(defun init ()~%  (hopp))~%~%(defun hopp ()~%  1)"))
      (clonsol::move editor #'clonsol::set-cursor 1 4)
      (press editor '(:ctrl :d))
      (is (equal '(3 . 0) (cursor-of editor)))
      (clonsol::move editor #'clonsol::set-cursor 0 2)
      (clonsol::set-input-text editor "(car 1)")
      (press editor '(:ctrl :d))
      (is (search "Fant ikke" (clonsol::code-message editor)) "car is not defined in the cart"))))
