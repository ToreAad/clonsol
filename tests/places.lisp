(in-package #:clonsol-tests)

;;; Where clonsol keeps its files (src/places.lisp); backlog item 115.

(def-suite places-suite :in clonsol-suite)
(in-suite places-suite)

(test carts-live-in-the-data-directory
  (with-cart-home
    (is (equal (clonsol::data-directory "carts/") (clonsol::carts-directory)))
    (is (equal "pong" (car (last (pathname-directory (clonsol::cart-home "pong"))))))
    (is (equal '("backups" "pong") (last (pathname-directory (clonsol::backups-directory "pong")) 2)))))

(test the-users-files-go-to-files-in-the-open-cart
  (with-cart-home
    (let ((clonsol::*cart* nil))
      (is (equal (clonsol::data-directory "files/") (clonsol::user-directory)) "with no cart, clonsol's own")
      (clonsol:new-cart "test-a")
      (is (equal (uiop:subpathname (clonsol::cart-home "test-a") "files/") (clonsol::user-directory)))
      (is (probe-file (clonsol::user-directory)) "made when asked for"))))
