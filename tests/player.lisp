(in-package #:clonsol-tests)

;;; The player (src/player.lisp, backlog item 098): a cart from its .cart
;;; bundle, run one frame at a time from outside as a browser page does.

(def-suite player-suite :in clonsol-suite)
(in-suite player-suite)

(defun example-bundle (name)
  "The bundle text of example cart NAME, as EXPORT-CART writes it."
  (clonsol::bundle-text
   (clonsol::read-cart name (asdf:system-relative-pathname "clonsol" (format nil "carts/~A/" name)))))

(defun code-bundle (name code &key (fps 30))
  "A bundle of cart NAME with CODE as its main.lisp and empty data."
  (clonsol::bundle-text
   (clonsol::make-cart :name name
                       :metadata (list :format 1 :name name :fps fps :code '("main.lisp"))
                       :code (list (cons "main.lisp" (format nil "(in-package #:cart.~A)~%~%~A" name code))))))

(defmacro with-player (() &body body)
  "Run BODY with the player's state, the input and the audio of its own."
  `(let ((clonsol::*cart* nil)
         (clonsol::*cart-package* nil)
         (clonsol::*cart-frames* 0)
         (clonsol::*mode* :idle)
         (clonsol::*frame-rate* 30)
         (clonsol::*input* (clonsol::make-input))
         (clonsol::*audio-state* (clonsol::make-audio-state))
         (clonsol::*audio-send* nil)
         (clonsol::*player-error* nil)
         (clonsol::*player-running* nil)
         (clonsol::*player-sample-debt* 0)
         (*standard-output* (make-broadcast-stream))
         (*error-output* (make-broadcast-stream)))
     ,@body))

(test every-example-cart-plays-in-the-player
  (dolist (name *example-carts*)
    (with-player ()
      (is-true (clonsol::player-load (example-bundle name)) "~A did not start: ~A" name (clonsol::player-error))
      (dotimes (frame 300)
        (loop for (key from to) in *smoke-presses*
              do (cond ((= frame from) (clonsol::player-key key t))
                       ((= frame to) (clonsol::player-key key nil))))
        (clonsol::player-frame))
      (is (null (clonsol::player-error)) "~A stopped: ~A" name (clonsol::player-error))
      (is (= 300 (clonsol:frame-count)) "~A ran ~D frames" name (clonsol:frame-count)))))

(test a-frame-without-drawing-moves-the-game-on-and-sounds
  ;; Item 125: a page that has fallen behind catches up with frames that are
  ;; not drawn.
  (with-player ()
    (is-true (clonsol::player-load
              (code-bundle "hopp" "(defvar *n* 0) (defun update () (incf *n*)) (defun draw () (cls *n*))")))
    (clonsol::player-frame)
    (is (= 1 (aref clonsol::*screen* 0)))
    (is (= 735 (clonsol::player-frame nil)) "it gives its samples")
    (is (= 1 (aref clonsol::*screen* 0)) "the screen is as it was")
    (is (= 2 (symbol-value (find-symbol "*N*" "CART.HOPP"))) "UPDATE ran")
    (is (= 2 (clonsol:frame-count)))
    (clonsol::player-frame)
    (is (= 3 (aref clonsol::*screen* 0)) "the next drawn frame shows where the game is")))

(test a-second-gives-exactly-22050-samples
  (dolist (fps '(30 60))
    (with-player ()
      (is-true (clonsol::player-load (code-bundle "lyd" "(defun draw () (cls 1))" :fps fps)))
      (is (= 22050 (loop repeat fps sum (clonsol::player-frame))) "at ~D fps" fps)
      ;; At 60 fps a frame is 367.5 samples: frames give 367 and 368 in turn.
      (is (<= (floor 22050 fps) (length (clonsol::player-samples)) (ceiling 22050 fps))))))

(test the-samples-are-the-sound-the-console-plays
  ;; One second of a looping sound: the player's frames, end to end, are the
  ;; blocks the audio thread would render from the same state.
  (with-player ()
    (clonsol::player-load (example-bundle "musikkboks"))
    (clonsol::player-frame)
    (let ((played (copy-seq (clonsol::player-samples))))
      (is (= 735 (length played)))
      (is (every (lambda (sample) (typep sample '(signed-byte 16))) played)))))

(test an-error-in-update-stops-the-game-and-says-why
  (with-player ()
    (is-true (clonsol::player-load (code-bundle "feil" "(defun update () (car 1))
(defun draw () (cls 3))")))
    (is (zerop (clonsol::player-frame)))
    (let ((text (clonsol::player-error)))
      (is (stringp text))
      (is (search "Feil i update:" text) "~S" text))
    (is (= 0 (clonsol::player-frame)) "a stopped game gives no sound")
    (is (= 8 (aref clonsol::*screen* (+ 3 (* 4 128)))) "the heading is drawn in red")))

(test a-cart-that-cannot-load-says-why
  (with-player ()
    (is (null (clonsol::player-load "not a cart")))
    (is (search "Spillet kunne ikke startes:" (clonsol::player-error))))
  (with-player ()
    (is (null (clonsol::player-load (code-bundle "uleselig" "(defun update ("))))
    (is (stringp (clonsol::player-error)))))

(test the-screen-comes-out-as-rgba
  (with-player ()
    (clonsol::player-load (code-bundle "farge" "(defun draw () (cls 8))"))
    (clonsol::player-frame)
    (let ((pixels (clonsol::player-pixels)))
      (is (= (* 4 128 128) (length pixels)))
      (is (equalp #(#xe2 #x3c #x3c 255) (subseq pixels 0 4))))))

(test long-data-lists-are-read-without-deep-recursion
  (is-true (clonsol::plain-data-p (make-list 50000 :initial-element 1)))
  (let ((cycle (list 1 2 3)))
    (setf (cdr (last cycle)) cycle)
    (is (null (clonsol::plain-data-p cycle))))
  (is (null (clonsol::plain-data-p (list 1 (make-hash-table))))))

(test a-new-cart-starts-with-no-key-held
  (with-player ()
    (clonsol::player-load (code-bundle "en" ""))
    (clonsol::player-key :right t)
    (clonsol::player-frame)
    (is-true (clonsol:btn :right))
    (clonsol::player-load (code-bundle "to" ""))
    (clonsol::player-frame)
    (is-false (clonsol:btn :right))))

(test the-player-times-the-parts-of-a-frame
  ;; Item 152: the page switches timing on through player_eval and reads it back.
  (with-player ()
    (clonsol::player-load (code-bundle "tid" "(defun draw () (cls 1))"))
    (is (null (clonsol::player-timing)) "off at first")
    (clonsol::player-timing t)
    (dotimes (i 3) (clonsol::player-frame) (clonsol::player-pixels))
    (let ((timing (clonsol::player-timing)))
      (is (= 3 (getf timing :frames)))
      (is (every (lambda (part) (realp (getf timing part))) '(:update :draw :sound :pixels))))
    (clonsol::player-timing nil)
    (is (null (clonsol::player-timing)))))
