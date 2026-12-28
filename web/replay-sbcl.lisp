;;; replay-sbcl.lisp — the reference for the browser's player (backlog item 099).
;;; For every example cart: its page as (export-web) writes it, OUT/NAME.html
;;; with the player's files beside it, and in OUT/expected.json the screen's
;;; checksum after 300 frames with the key script web/browser-check.mjs plays.
;;; One cart is written as a single file too, OUT/single/NAME.html.
;;;
;;; CLONSOL_REPLAY_OUT=OUT CLONSOL_WEB_PLAYER_DIR=PLAYER sbcl --load web/replay-sbcl.lisp

(require :asdf)
(asdf:load-system "clonsol")
(in-package #:clonsol)

(defun screen-checksum ()
  (let ((h 0))
    (loop for b across (player-pixels) for i from 1
          do (setf h (mod (+ (* h 31) b i) 1000000007)))
    h))

(defun write-page (cart template notices path)
  (ensure-directories-exist path)
  (with-open-file (o path :direction :output :if-exists :supersede :external-format :utf-8)
    (write-string (game-page cart template notices) o)))

(let* ((out (uiop:ensure-directory-pathname (uiop:getenv "CLONSOL_REPLAY_OUT")))
       (player (web-player-directory))
       (template (file-text (merge-pathnames "index.html" player)))
       (notices (file-text (merge-pathnames "LISENSER.txt" player)))
       (sums '()))
  (ensure-directories-exist out)
  (dolist (file *web-player-files*)
    (copy-binary (merge-pathnames file player) (merge-pathnames file out)))
  ;; Every Norwegian cart, and one of the English, from an English clonsol.
  (dolist (dir (append (directory (merge-pathnames (make-pathname :directory (list :relative :wild))
                                                   (asdf:system-relative-pathname "clonsol" "carts/")))
                       (list (asdf:system-relative-pathname "clonsol" "carts-en/platformer/"))))
    (set-language (if (find "carts-en" (pathname-directory dir) :test #'equal) :en :no))
    (let* ((name (car (last (pathname-directory dir))))
           (cart (read-cart name dir)))
      (write-page cart template notices (merge-pathnames (format nil "~A.html" name) out))
      (when (equal name "plattform")
        (write-page cart (file-text (merge-pathnames "single/index.html" player)) notices
                    (merge-pathnames "single/plattform.html" out)))
      (player-load (bundle-text cart))
      (dotimes (f 300)
        (case f (30 (player-key :right t)) (60 (player-key :z t)) (70 (player-key :z nil)))
        (player-frame))
      (push (format nil "~S: ~D" name (screen-checksum)) sums)))
  (with-open-file (o (merge-pathnames "expected.json" out) :direction :output :if-exists :supersede)
    (format o "{~{~A~^, ~}}~%" (reverse sums))))
(uiop:quit 0)
