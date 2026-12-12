(in-package #:clonsol-tests)

(def-suite input-suite :in clonsol-suite)
(in-suite input-suite)

(defmacro with-input ((&rest options) &body body)
  "Run BODY with a fresh input state as clonsol::*input*, bound to INPUT."
  `(let* ((clonsol::*input* (clonsol::make-input ,@options))
          (input clonsol::*input*))
     (declare (ignorable input))
     ,@body))

(defun frames (n)
  (dotimes (i n) (clonsol::step-input clonsol::*input*)))

(defun btnp-pattern (n &optional (button :a))
  "Over N frames, the frames (from 1) on which BTNP was true."
  (loop for frame from 1 to n
        do (frames 1)
        when (clonsol:btnp button) collect frame))

(test btn-follows-held-keys
  (with-input ()
    (frames 1)
    (is (not (clonsol:btn :left)))
    (clonsol::input-key-down input :left)
    (frames 1)
    (is (clonsol:btn :left))
    (is (not (clonsol:btn :left 1)))
    (frames 5)
    (is (clonsol:btn :left))
    (clonsol::input-key-up input :left)
    (frames 1)
    (is (not (clonsol:btn :left)))))

(test default-keys-for-both-players
  (with-input ()
    (dolist (key '(:z :x :up :e :s :d :f :q :w))
      (clonsol::input-key-down input key))
    (frames 1)
    (is (clonsol:btn :a 0))
    (is (clonsol:btn :b 0))
    (is (clonsol:btn :up 0))
    (is (not (clonsol:btn :down 0)))
    (dolist (button clonsol::*buttons*)
      (is (clonsol:btn button 1)))))

(test a-tap-within-one-frame-is-not-lost
  (with-input ()
    (clonsol::input-key-down input :x)
    (clonsol::input-key-up input :x)
    (frames 1)
    (is (clonsol:btn :b))
    (is (clonsol:btnp :b))
    (frames 1)
    (is (not (clonsol:btn :b)))))

(test btnp-repeats-after-a-delay
  ;; At 30 fps: pressed on frame 1, then after 15 frames every 4 frames.
  (with-input ()
    (clonsol::input-key-down input :z)
    (is (equal '(1 16 20 24 28) (btnp-pattern 30)))))

(test btnp-repeat-follows-the-frame-rate
  (with-input (:fps 60)
    (clonsol::input-key-down input :z)
    (is (equal '(1 31 39 47 55) (btnp-pattern 60)))))

(test btnp-again-after-release
  (with-input ()
    (clonsol::input-key-down input :z)
    (is (equal '(1) (btnp-pattern 3)))
    (clonsol::input-key-up input :z)
    (is (null (btnp-pattern 2)))
    (clonsol::input-key-down input :z)
    (is (equal '(1) (btnp-pattern 2)))))

(test key-repeat-events-do-not-press-buttons
  (with-input ()
    (clonsol::input-key-down input :z :repeat t)
    (frames 1)
    (is (not (clonsol:btn :a)))))

(test game-controller-buttons
  (with-input ()
    (clonsol::input-pad-button input 1 :dpad-left t)
    (clonsol::input-pad-button input 0 :a t)
    (frames 1)
    (is (clonsol:btn :left 1))
    (is (clonsol:btn :a 0))
    (clonsol::input-pad-button input 1 :dpad-left nil)
    (frames 1)
    (is (not (clonsol:btn :left 1)))
    (finishes (clonsol::input-pad-button input 5 :a t))
    (finishes (clonsol::input-pad-button input 0 :guide t))))

(test bad-buttons-and-players-are-errors
  (with-input ()
    (signals error (clonsol:btn :jump))
    (signals error (clonsol:btnp :a 2))))

(test releasing-all-forgets-held-buttons
  (with-input ()
    (clonsol::input-key-down input :left)
    (clonsol::input-mouse-button input 1 t)
    (clonsol::input-release-all input)
    (frames 1)
    (is (not (clonsol:btn :left)))
    (is (not (clonsol:mouse-button 1)))))

(test a-mouse-press-within-one-frame-counts
  ;; Item 059: down and up between two frames, as a touchpad tap sends them.
  (with-input ()
    (clonsol::input-mouse-button input 1 t)
    (clonsol::input-mouse-button input 1 nil)
    (frames 1)
    (is (clonsol:mouse-buttonp 1))
    (is (clonsol:mouse-button 1) "held for the one frame")
    (is (not (clonsol:mouse-buttonp 3)))
    (frames 1)
    (is (not (clonsol:mouse-buttonp 1)))
    (is (not (clonsol:mouse-button 1)))))

(test mouse-buttonp-is-true-once-per-press
  (with-input ()
    (clonsol::input-mouse-button input 3 t)
    (frames 1)
    (is (clonsol:mouse-buttonp 3))
    (frames 1)
    (is (not (clonsol:mouse-buttonp 3)) "not while it is held")
    (is (clonsol:mouse-button 3))
    (clonsol::input-mouse-button input 3 nil)
    (clonsol::input-mouse-button input 3 t)
    (frames 1)
    (is (clonsol:mouse-buttonp 3) "released and pressed again between frames")
    (is (not (clonsol:mouse-buttonp 9)))))

(test mouse-in-game-coordinates
  (with-input ()
    (clonsol::set-game-view input 128 16 6)
    (clonsol::input-mouse-motion input 140 22)
    (is (= 2 (clonsol:mouse-x)))
    (is (= 1 (clonsol:mouse-y)))
    (clonsol::input-mouse-motion input 100 10)
    (is (= -5 (clonsol:mouse-x)) "outside the screen is allowed")
    (is (= -1 (clonsol:mouse-y)))))

(test mouse-buttons-and-wheel
  (with-input ()
    (clonsol::input-mouse-button input 1 t)
    (clonsol::input-mouse-button input 3 t)
    (is (clonsol:mouse-button))
    (is (not (clonsol:mouse-button 2)))
    (is (clonsol:mouse-button 3))
    (clonsol::input-mouse-button input 1 nil)
    (is (not (clonsol:mouse-button 1)))
    (clonsol::input-mouse-wheel input 1)
    (clonsol::input-mouse-wheel input 2)
    (frames 1)
    (is (= 3 (clonsol::mouse-wheel)))
    (frames 1)
    (is (= 0 (clonsol::mouse-wheel)))))

(test typed-text-keeps-norwegian-letters
  (with-input ()
    (clonsol::input-text input "bl")
    (clonsol::input-text input "å")
    (clonsol::input-text input "bærsyltetøy")
    (is (string= "blåbærsyltetøy" (clonsol::take-text)))
    (is (equal '("bl" "å" "bærsyltetøy")
               (mapcar #'clonsol::key-event-text (clonsol::take-key-events)))
        "typed text is also in the event queue, in order")
    (is (string= "" (clonsol::take-text)))))

(test key-events-and-chords
  (with-input ()
    (clonsol::input-key-down input :s :modifiers '(:ctrl))
    (clonsol::input-key-down input :z :modifiers '(:shift :ctrl))
    (clonsol::input-key-down input :left :repeat t)
    (let ((events (clonsol::take-key-events)))
      (is (= 3 (length events)))
      (is (clonsol::chord-p (first events) '(:ctrl :s)))
      (is (not (clonsol::chord-p (first events) '(:s))))
      (is (clonsol::chord-p (second events) '(:ctrl :shift :z)))
      (is (not (clonsol::chord-p (second events) '(:ctrl :z))))
      (is (clonsol::key-event-repeat (third events))))
    (is (null (clonsol::take-key-events)))
    (is (clonsol::key-held-p :s))))

(test taking-escape-keeps-the-other-keys
  (let ((input (clonsol::make-input)))
    (dolist (key '(:a :escape :b))
      (push (clonsol::make-key-event key) (clonsol::in-events input)))
    (is (clonsol::take-escape input))
    (is (equal '(:a :b) (mapcar #'clonsol::key-event-key (clonsol::take-key-events input))))
    (is (not (clonsol::take-escape input)) "no Esc left")))
