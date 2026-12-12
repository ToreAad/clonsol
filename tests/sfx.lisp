(in-package #:clonsol-tests)

;;; Sound effects and their note effects, checked on rendered samples.

(def-suite sfx-suite :in clonsol-suite)
(in-suite sfx-suite)

(defun render-sfx (sfx seconds &key (loop t))
  (let ((mixer (clonsol::make-mixer))
        (buffer (clonsol::make-sample-buffer (round (* seconds clonsol::+sample-rate+)))))
    (clonsol::start-player (clonsol::mixer-player mixer 0) sfx :loop loop)
    (values (clonsol::render-mixer mixer buffer) mixer)))

(defun window-frequency (buffer start length)
  "The frequency in Hz in LENGTH samples from START, by upward zero crossings."
  (/ (loop for i from (1+ start) below (+ start length)
           count (and (minusp (aref buffer (1- i))) (not (minusp (aref buffer i)))))
     (/ length clonsol::+sample-rate+)))

(defun window-peak (buffer start length)
  (loop for i from start below (+ start length) maximize (abs (aref buffer i))))

(defun note-samples (sfx) (clonsol::samples-per-note sfx))

(defun one-note (effect &key (pitch 'c5) (before nil) (speed 30) (waveform :sine))
  "A sound effect of BEFORE (if given) then PITCH with EFFECT."
  (clonsol::make-sfx :speed speed
                     :notes (append (and before (list (list before waveform 7 :none)))
                                    (list (list pitch waveform 7 effect)))))

(defun frequencies-over-note (buffer sfx note windows)
  "The frequency in WINDOWS equal parts of note number NOTE."
  (let* ((length (note-samples sfx))
         (size (floor length windows)))
    (loop for w below windows
          collect (window-frequency buffer (+ (* note length) (* w size)) size))))

(test a-plain-note-has-its-pitch
  (let* ((sfx (one-note :none :pitch 'a4))
         (buffer (render-sfx sfx 0.25)))
    (is (< (abs (- 440 (window-frequency buffer 2000 (- (note-samples sfx) 2000)))) 10))))

(test slide-changes-pitch-steadily-to-the-note
  (let* ((sfx (one-note :slide :before 'c3 :pitch 'c5 :speed 60))
         (buffer (render-sfx sfx 1.1))
         (steps (frequencies-over-note buffer sfx 1 6)))
    (is (every #'< steps (rest steps)) "rising: ~S" steps)
    (is (< 120 (first steps) 300))
    (is (< 450 (car (last steps)) 560))))

(test drop-falls-towards-silence
  (let* ((sfx (one-note :drop :pitch 'c6 :speed 60))
         (buffer (render-sfx sfx 0.6))
         (steps (frequencies-over-note buffer sfx 0 5)))
    (is (every #'> steps (rest steps)) "falling: ~S" steps)))

(test vibrato-wobbles-around-the-note
  (let* ((sfx (one-note :vibrato :pitch 'a5 :speed 120))
         (buffer (render-sfx sfx 1.1))
         (steps (frequencies-over-note buffer sfx 0 28)))
    (is (> (reduce #'max steps) 890))
    (is (< (reduce #'min steps) 870))
    (is (< (abs (- 880 (/ (reduce #'+ steps) (length steps)))) 15))))

(test fades
  (let* ((in (one-note :fade-in :speed 60))
         (out (one-note :fade-out :speed 60))
         (buffer-in (render-sfx in 0.6))
         (buffer-out (render-sfx out 0.6))
         (size (floor (note-samples in) 4)))
    (flet ((peaks (buffer) (loop for w below 4 collect (window-peak buffer (* w size) size))))
      (is (every #'< (peaks buffer-in) (rest (peaks buffer-in))) "rising ~S" (peaks buffer-in))
      (is (every #'> (rest (peaks buffer-out)) (rest (rest (peaks buffer-out))))
          "falling ~S" (peaks buffer-out)))))

(test arpeggios-step-through-their-group-of-four
  (dolist (case '((:fast-arpeggio 4) (:slow-arpeggio 8)))
    (destructuring-bind (effect ticks) case
      (let* ((sfx (clonsol::make-sfx :speed 64
                                     :notes (list (list 'c4 :sine 7 effect) (list 'e4 :sine 7 effect)
                                                  (list 'g4 :sine 7 effect) (list 'c5 :sine 7 effect))))
             (buffer (render-sfx sfx 0.5))
             (step (round (* ticks clonsol::+sample-rate+) 120))
             (frequencies (loop for k below 4
                                collect (window-frequency buffer (+ 400 (* k step)) (- step 400)))))
        (is (every #'< frequencies (rest frequencies)) "~A: ~S" effect frequencies)
        (is (< (abs (- 262 (first frequencies))) 30))))))

(test rests-are-silent
  (let* ((sfx (clonsol::make-sfx :speed 30 :notes '((c4 :square 7) (-) (c4 :square 7))))
         (buffer (render-sfx sfx 0.75))
         (length (note-samples sfx)))
    (is (< (window-peak buffer (+ length 200) (- length 200)) 0.001))
    (is (> (window-peak buffer (+ (* 2 length) 200) 1000) 0.3))))

(test a-sound-effect-ends
  (multiple-value-bind (buffer mixer) (render-sfx (one-note :none :speed 10) 0.5)
    (is (not (clonsol::sfx-player-playing-p (clonsol::mixer-player mixer 0))))
    (is (< (window-peak buffer 8000 2000) 0.001))))

(test looping-at-the-loop-points
  (let* ((sfx (clonsol::make-sfx :speed 12 :loop '(1 3)
                                 :notes '((c4 :sine 7) (e4 :sine 7) (g4 :sine 7) (c5 :sine 7))))
         (mixer (clonsol::make-mixer))
         (player (clonsol::mixer-player mixer 0))
         (indices '()))
    (clonsol::start-player player sfx)
    (dotimes (i 8)
      (push (clonsol::sfx-player-index player) indices)
      (clonsol::render-mixer mixer (clonsol::make-sample-buffer (note-samples sfx))))
    (is (equal '(0 1 2 1 2 1 2 1) (reverse indices)))
    (is (clonsol::sfx-player-playing-p player))
    (clonsol::start-player player sfx :loop nil)
    (clonsol::render-mixer mixer (clonsol::make-sample-buffer (* 5 (note-samples sfx))))
    (is (not (clonsol::sfx-player-playing-p player)) "without looping it ends")))

(test sound-effects-as-cart-data
  (let* ((data '(:id 3 :name hopp :speed 6 :loop (0 2) :notes ((24 :square 5 :slide) (- :sine 0 :none)
                                                                  (c5 :noise 7 :fade-out))))
         (sfx (clonsol::sfx-from-data data)))
    (is (= 3 (clonsol::sfx-id sfx)))
    (is (= 36 (clonsol::sfx-note-pitch (aref (clonsol::sfx-notes sfx) 2))))
    (is (equal '(:id 3 :name hopp :speed 6 :loop (0 2)
                 :notes ((24 :square 5 :slide) (nil :sine 0 :none) (36 :noise 7 :fade-out)))
               (clonsol::sfx-to-data sfx)))
    (let ((clonsol::*sfx-bank* (make-array 64 :initial-element nil)))
      (clonsol::install-cart-sfx (list data))
      (is (eq (clonsol::find-sfx 3) (clonsol::find-sfx 'hopp)))
      (is (null (clonsol::find-sfx 4))))
    (signals error (clonsol::sfx-from-data '(:notes ((c4 :kazoo 5)))))))

(test cart-sound-effects-reach-the-bank
  (with-cart-home
    (clonsol:new-cart "test-a")
    (setf (clonsol::cart-sfx clonsol::*cart*) '((:id 1 :name pling :notes ((c5 :sine 5)))))
    (let ((clonsol::*sfx-bank* (make-array 64 :initial-element nil)))
      (clonsol:run-cart)
      (is (clonsol::find-sfx 'pling))
      (setf (clonsol::cart-sfx clonsol::*cart*) '((:id 1 :notes ((c5 :kazoo 5)))))
      (signals clonsol::cart-error (clonsol:run-cart)))))

(test an-edit-reaches-the-player-at-once
  (let* ((four (clonsol::make-sfx :id 3 :notes '(c4 d4 e4 f4)))
         (two (clonsol::make-sfx :id 3 :notes '(g4 a4)))
         (player (clonsol::make-sfx-player)))
    (clonsol::start-player player four :loop :all)
    (setf (clonsol::sfx-player-index player) 1)
    (clonsol::refresh-player player 3 two)
    (is (eq two (clonsol::sfx-player-sfx player)) "the same note of the new version")
    (is (= 1 (clonsol::sfx-player-index player)))
    (clonsol::start-player player four :loop :all)
    (setf (clonsol::sfx-player-index player) 3)
    (clonsol::refresh-player player 3 two)
    (is (= 0 (clonsol::sfx-player-index player)) "past the new end it goes round")
    (clonsol::refresh-player player 4 nil)
    (is (clonsol::sfx-player-playing-p player) "another sound effect leaves it alone")
    (clonsol::refresh-player player 3 nil)
    (is (not (clonsol::sfx-player-playing-p player)) "a removed sound effect stops")))

;;; Item 073: bad sound data gives a Norwegian error or plays as written.

(test an-empty-sound-effect-plays-nothing
  (let ((player (clonsol::make-sfx-player))
        (empty (clonsol::make-sfx :id 3)))
    (clonsol::start-player player (clonsol::make-sfx :id 4 :notes '(c4)))
    (clonsol::start-player player empty :loop :all)
    (is (not (clonsol::sfx-player-playing-p player)))
    (multiple-value-bind (buffer mixer) (render-sfx empty 0.1)
      (is (< (window-peak buffer 0 (length buffer)) 0.001))
      (is (not (clonsol::sfx-player-playing-p (clonsol::mixer-player mixer 0)))))))

(test settings-are-rounded-and-saved-as-played
  (let* ((sfx (clonsol::make-sfx :id 3 :speed 2.6 :notes '((c4 :sine 3.5 1.2))))
         (note (aref (clonsol::sfx-notes sfx) 0)))
    (is (= 3 (clonsol::sfx-speed sfx)))
    (is (= 4 (clonsol::sfx-note-volume note)))
    (is (= 1 (clonsol::sfx-note-effect note)))
    (is (equal (clonsol::sfx-to-data sfx)
               (clonsol::sfx-to-data (clonsol::sfx-from-data (clonsol::sfx-to-data sfx))))))
  (signals-message (:sound-setting-not-number :volume :loud)
    (clonsol::make-sfx :notes '((c4 :sine :loud))))
  (signals-message (:sound-setting-not-number :speed "fort") (clonsol::make-sfx :speed "fort"))
  (signals-message (:bad-sfx-loop 5) (clonsol::make-sfx :loop 5))
  (signals-message (:bad-sfx-notes 'c4) (clonsol::make-sfx :notes 'c4)))

(test a-loop-past-the-last-note-loops
  ;; Rests fill up to the loop end, as in the editor.
  (let* ((sfx (clonsol::make-sfx :speed 4 :loop '(0 6) :notes '(c4 d4 e4)))
         (mixer (clonsol::make-mixer))
         (player (clonsol::mixer-player mixer 0)))
    (is (= 6 (length (clonsol::sfx-notes sfx))))
    (is (null (clonsol::sfx-note-pitch (aref (clonsol::sfx-notes sfx) 5))))
    (is (equal '(0 32) (getf (clonsol::sfx-to-data (clonsol::make-sfx :loop '(-3 40))) :loop))
        "loop points are kept to 0-32")
    (clonsol::start-player player sfx)
    (clonsol::render-mixer mixer (clonsol::make-sample-buffer (* 7 (note-samples sfx))))
    (is (clonsol::sfx-player-playing-p player))
    (is (= 1 (clonsol::sfx-player-index player)) "it went round")))

(test a-preview-is-left-alone-by-edits
  (let ((player (clonsol::make-sfx-player))
        (whole (clonsol::make-sfx :id 3 :notes '(c4 d4 e4 f4))))
    (clonsol::start-player player (clonsol::make-sfx :id 3 :notes '(g4) :preview t) :loop nil)
    (clonsol::refresh-player player 3 whole)
    (is (= 1 (length (clonsol::sfx-notes (clonsol::sfx-player-sfx player)))))))
