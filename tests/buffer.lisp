(in-package #:clonsol-tests)

;;; The code editor's buffer (src/buffer.lisp), pure Lisp; backlog item 115.

(def-suite buffer-suite :in clonsol-suite)
(in-suite buffer-suite)

(test a-buffer-holds-lines
  (let ((buffer (clonsol::make-buffer (format nil "(defun f ()~%	1)"))))
    (is (= 2 (clonsol::line-count buffer)))
    (is (equal "        1)" (clonsol::buffer-line-text buffer 1)) "tabs become spaces")
    (is (equal (format nil "(defun f ()~%        1)") (clonsol::buffer-text buffer)))))

(test inserting-and-deleting
  (let ((buffer (clonsol::make-buffer "abc")))
    (clonsol::set-cursor buffer 0 1)
    (clonsol::insert-string buffer (format nil "X~%Y"))
    (is (equal (format nil "aX~%Ybc") (clonsol::buffer-text buffer)))
    (is (equal '(1 . 1) (clonsol::cursor buffer)) "the cursor after what was inserted")
    (clonsol::buffer-delete-backward buffer)
    (clonsol::buffer-delete-backward buffer)
    (is (equal "aXbc" (clonsol::buffer-text buffer)) "deleting a newline joins the lines")))

(test a-selection-is-deleted-and-copied
  (let ((buffer (clonsol::make-buffer (format nil "en to~%tre"))))
    (clonsol::set-cursor buffer 0 3)
    (clonsol::set-cursor buffer 1 1 :select t)
    (is (equal (format nil "to~%t") (clonsol::region-text buffer)))
    (clonsol::delete-region buffer)
    (is (equal "en re" (clonsol::buffer-text buffer)))))

(test a-snapshot-brings-the-text-back
  (let* ((buffer (clonsol::make-buffer "før"))
         (snapshot (clonsol::buffer-snapshot buffer)))
    (clonsol::insert-string buffer "endret ")
    (clonsol::restore-buffer buffer snapshot)
    (is (equal "før" (clonsol::buffer-text buffer)))))

(test searching-from-the-cursor
  (let ((buffer (clonsol::make-buffer (format nil "a b~%b a"))))
    (is (clonsol::search-buffer buffer "b"))
    (is (equal '(0 . 3) (clonsol::cursor buffer)) "selected, the cursor after it")
    (is (equal "b" (clonsol::region-text buffer)))
    (is (clonsol::search-buffer buffer "b"))
    (is (equal '(1 . 1) (clonsol::cursor buffer)) "the next one")
    (is (null (clonsol::search-buffer buffer "zz")))))

(test a-newline-keeps-the-indentation
  (let ((buffer (clonsol::make-buffer "  (foo)")))
    (clonsol::move-line-edge buffer :end)
    (clonsol::newline buffer)
    (is (equal (format nil "  (foo)~%  ") (clonsol::buffer-text buffer)))))
