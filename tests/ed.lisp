(in-package #:clonsol-tests)

;;; ED: the code editor from the console (the book, chapter 3).

(def-suite ed-suite :in clonsol-suite)
(in-suite ed-suite)

(defmacro with-ed ((&key cart) &body body)
  "Run BODY with fresh editors on the console tab, in a cart called CART if given."
  `(with-cart-home
     (let ((clonsol::*editors* '())
           (clonsol::*tab* :console))
       ,@(when cart `((clonsol:new-cart ,cart)))
       ,@body)))

(test ed-shows-the-code-editor
  (with-ed ()
    (ed)
    (is (eq :code clonsol::*tab*))))

(test ed-finds-a-definition-in-the-carts-code
  (with-ed (:cart "test-a")
    (clonsol::set-input-text (clonsol::tab-editor :code)
                             (format nil "(defun init ()~%  nil)~%~%(defun hopp (x)~%  (* x 2))"))
    (ed (intern "HOPP" (clonsol::ensure-cart-package "test-a")))
    (is (eq :code clonsol::*tab*))
    (is (equal '(3 . 0) (cursor-of (clonsol::tab-editor :code))))))

(test ed-brings-a-console-definition-into-the-editor
  (with-ed ()
    (with-quiet-console
      (eval-in-console (format nil "(defun dobbel (x)~%  (* x 2))")))
    (ed (find-symbol "DOBBEL" '#:clonsol-user))
    (let ((editor (clonsol::tab-editor :code)))
      (is (search (format nil "(defun dobbel (x)~%  (* x 2))") (text-of editor)) "~S" (text-of editor))
      (is (equal "(defun dobbel (x)" (clonsol::current-line-text (clonsol::current-buffer editor)))
          "the cursor is on it"))))

(test ed-says-what-it-cannot-find
  (with-ed (:cart "test-a")
    (is (search "ikke en av spillets kodefiler"
                (with-output-to-string (*standard-output*) (ed "annen.lisp"))))
    (is (search "Fant ikke definisjonen av ukjent-navn"
                (with-output-to-string (*standard-output*) (ed 'ukjent-navn))))))
