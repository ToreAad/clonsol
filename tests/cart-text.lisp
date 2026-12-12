(in-package #:clonsol-tests)

;;; src/cart-text.lisp (item 165 split cart.lisp; the shared helpers are in tests/cart.lisp).

(def-suite cart-text-suite :in clonsol-suite)
(in-suite cart-text-suite)

(test saved-files-are-readable-text
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((sprites (clonsol::file-text (cart-file "test-a" "sprites.lisp")))
          (map (clonsol::file-text (cart-file "test-a" "map.lisp"))))
      (is (= (+ 128 2 15) (count #\Newline sprites)) "one line per row, flags 16 to a line")
      (is (eql 0 (search "(:sprites" sprites)))
      (is (= (+ 64 1) (count #\Newline map))))))

(test data-files-are-read-safely
  (with-cart-home
    (clonsol:new-cart "test-a")
    (dolist (evil '("(:sfx (#.(error \"evaluated\")))"
                    "(:sfx (#p\"/etc/passwd\"))"
                    "(:sfx (#\\a))"
                    "(:sfx #1=(1 . #1#))"))
      (write-text (cart-file "test-a" "sfx.lisp") evil)
      (signals clonsol::cart-error (clonsol:load-cart "test-a") "~A" evil))
    (write-text (cart-file "test-a" "sfx.lisp") "(:sfx ((:id 1 :name zap :notes ((1 2 3)) :extra #(1 2 3))))")
    (finishes (clonsol:load-cart "test-a"))
    (is (not (find-symbol "ZAP" :clonsol)) "data symbols stay out of clonsol")))

(test cart-names-are-norwegian-letters
  (is (clonsol::valid-cart-name-p "blåbær-2"))
  (is (not (clonsol::valid-cart-name-p "ǆ")) "other Unicode letters are not allowed")
  (is (not (clonsol::valid-cart-name-p "ñu")))
  (with-cart-home
    (signals clonsol::cart-error (clonsol:new-cart "ǆ"))
    (is (null (uiop:subdirectories (clonsol::carts-directory))) "nothing is half made")
    (dolist (name '("åker" "ørn" "ære" "zebra" "abc"))
      (clonsol:new-cart name))
    (is (equal '("abc" "zebra" "ære" "ørn" "åker") (clonsol:list-carts)) "Norwegian order")
    (dolist (name '("åker" "ørn" "ære" "zebra" "abc"))
      (delete-package (format nil "CART.~:@(~A~)" name)))))
