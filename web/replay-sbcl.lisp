;;; replay-sbcl.lisp — the reference for the wasm player (backlog item 099).
;;; For every example cart: its bundle as OUT/NAME.cart, and in
;;; OUT/expected.json the screen's checksum after 300 frames with the same
;;; key script web/player-node.mjs plays.
;;;
;;; CLONSOL_REPLAY_OUT=OUT sbcl --load web/replay-sbcl.lisp

(require :asdf)
(asdf:load-system "clonsol")
(in-package #:clonsol)

(defun screen-checksum ()
  (let ((h 0))
    (loop for b across (player-pixels) for i from 1
          do (setf h (mod (+ (* h 31) b i) 1000000007)))
    h))

(let ((out (uiop:ensure-directory-pathname (uiop:getenv "CLONSOL_REPLAY_OUT")))
      (sums '()))
  (ensure-directories-exist out)
  (dolist (dir (directory (merge-pathnames (make-pathname :directory (list :relative :wild))
                                           (asdf:system-relative-pathname "clonsol" "carts/"))))
    (let* ((name (car (last (pathname-directory dir))))
           (text (bundle-text (read-cart name dir))))
      (with-open-file (o (merge-pathnames (format nil "~A.cart" name) out) :direction :output
                         :if-exists :supersede :external-format :utf-8)
        (write-string text o))
      (player-load text)
      (dotimes (f 300)
        (case f (30 (player-key :right t)) (60 (player-key :z t)) (70 (player-key :z nil)))
        (player-frame))
      (push (format nil "~S: ~D" name (screen-checksum)) sums)))
  (with-open-file (o (merge-pathnames "expected.json" out) :direction :output :if-exists :supersede)
    (format o "{~{~A~^, ~}}~%" (reverse sums))))
(uiop:quit 0)
