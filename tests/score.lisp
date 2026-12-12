(in-package #:clonsol-tests)

;;; Sheet music as data: bars, keys, accidentals, and turning a piece into
;;; sound effects and patterns (item 048).

(def-suite score-suite :in clonsol-suite)
(in-suite score-suite)

(defun notes (&rest names)
  "Note symbols as the cart data has them."
  (mapcar #'clonsol::data-symbol names))

(defun bar (&rest names-and-lengths)
  "A bar from note names (- for a rest), each followed by its length."
  (loop for (name length) on names-and-lengths by #'cddr
        collect (list (clonsol::data-symbol name) length)))

(defun bar-names (bar)
  "BAR as (name length) pairs, for comparing."
  (mapcar (lambda (event) (list (string-downcase (string (first event))) (second event))) bar))

(defun names (notes)
  (mapcar (lambda (note) (and note (string-downcase (string note)))) notes))

(test writing-in-a-bar
  (let ((whole (bar "c4" 16)))
    (is (equal '(("c4" 4) ("e4" 4) ("-" 8)) (bar-names (clonsol::put-in-bar whole 16 4 'e4 4)))
        "the part of the long note after the new one becomes rest")
    (is (equal '(("d4" 2) ("-" 14)) (bar-names (clonsol::put-in-bar whole 16 0 'd4 2))))
    (is (equal '(("c4" 12) ("g4" 4)) (bar-names (clonsol::put-in-bar whole 16 12 'g4 8))) "cut at the bar line")
    (is (equal '(("c4" 8) ("-" 8)) (bar-names (clonsol::put-in-bar (bar "c4" 8 "e4" 8) 16 8 '- 8))))
    (is (equal '(("-" 16)) (bar-names (clonsol::normal-bar '() 16))))
    (is (equal '(("c4" 12)) (bar-names (clonsol::normal-bar whole 12))) "cut short")
    (is (equal '(("c4" 4) ("-" 12)) (bar-names (clonsol::normal-bar (bar "c4" 4) 16))) "filled with rest"))
  (multiple-value-bind (note start length) (clonsol::event-at (bar "c4" 4 "-" 4 "d4" 8) 6)
    (is (clonsol::rest-p note))
    (is (equal '(4 4) (list start length))))
  (is (equal '((16) (12) (4 1) (6 1) (12 1) (8 2)) (mapcar #'clonsol::written-lengths '(16 12 5 7 13 10)))))

(test pieces-are-made-whole
  (let ((score (clonsol::normal-score
                (list :name "stykke-1" :time '(3 4) :key 9 :tempo 1000
                      :parts (list (list :instrument :tuba :volume 12 :bars (list (bar "c4" 16)))
                                   (list :clef :bass :bars (list (bar "c3" 4) (bar "d3" 4))))))))
    (is (= 7 (clonsol::score-key score)))
    (is (= 240 (clonsol::score-tempo score)))
    (is (= 2 (clonsol::score-bar-count score)) "every staff as long as the longest")
    (destructuring-bind (one two) (clonsol::score-parts score)
      (is (eq :flute (clonsol::part-instrument one)))
      (is (= 7 (clonsol::part-volume one)))
      (is (equal '((("c4" 12)) (("-" 12))) (mapcar #'bar-names (clonsol::part-bars one))))
      (is (eq :bass (clonsol::part-clef two)))))
  (let ((score (clonsol::set-time-signature (clonsol::new-score "x" :bars 1 :parts 1) '(2 4))))
    (is (equal '((("-" 8))) (mapcar #'bar-names (clonsol::part-bars (first (clonsol::score-parts score))))))))

(test bars-and-staves-change-together
  (let* ((score (clonsol::new-score "x" :bars 2 :parts 2))
         (score (clonsol::put-note score 1 1 0 'c3 4)))
    (is (= 3 (clonsol::score-bar-count (clonsol::insert-bar score 1))))
    (is (equal '(("c3" 4) ("-" 12)) (bar-names (clonsol::score-bar (clonsol::insert-bar score 1) 1 2)))
        "the bar moved on")
    (is (= 1 (clonsol::score-bar-count (clonsol::delete-bar score 0))))
    (is (= 1 (clonsol::score-bar-count (clonsol::delete-bar (clonsol::delete-bar score 0) 0)))
        "the last bar stays")
    (is (= 4 (length (clonsol::score-parts (clonsol::set-part-count score 9)))))
    (is (= 2 (clonsol::score-bar-count (clonsol::set-part-count score 4))) "new staves are as long")
    (is (equal '("stykke-1" "stykke-3")
               (list (clonsol::score-new-name '())
                     (clonsol::score-new-name (list (clonsol::new-score "stykke-1") (clonsol::new-score "stykke-2"))))))))

(defun melody-score (&key (name "stykke-1") (time '(4 4)) loop)
  "Bar 1: c4 quarter, d4 eighth, e4 eighth, the same e4 again, rest. Bar 2: g4 half, rest."
  (let ((score (clonsol::normal-score
                (list :name name :time time :tempo 120 :loop loop
                      :parts (list (list :instrument :flute
                                         :bars (list (bar "c4" 4 "d4" 2 "e4" 2 "e4" 4 "-" 4)
                                                     (bar "g4" 8 "-" 8))))))))
    score))

(defun spec-pitches (notes)
  (mapcar #'first notes))

(test a-piece-becomes-sound-effects-and-patterns
  (multiple-value-bind (scores sfx music) (clonsol::compile-scores (list (melody-score)) '() '())
    (let ((score (first scores)))
      (is (equal '(63) (getf score :sfx)) "two bars of 4/4 in one sound effect")
      (is (equal '(63 1) (getf score :patterns)))
      (is (equal '((:id 63 :channels (63) :flags (:stop))) music))
      (let* ((plist (first sfx))
             (notes (getf plist :notes)))
        (is (= 15 (getf plist :speed)) "120 quarter notes a minute: 15 ticks a sixteenth")
        (is (equal "stykke-1-1" (getf plist :name)))
        (is (= 32 (length notes)) "trailing rests are kept, so the pattern lasts its bars")
        (is (equal '(24 24 24 24 26 26 28 28 28 28 28 28 nil nil nil nil 31 31 31 31 31 31 31 31)
                   (subseq (spec-pitches notes) 0 24)))
        (is (eq :fade-out (fourth (nth 7 notes))) "the same note again is heard again")
        (is (eq :none (fourth (nth 3 notes))))
        (is (every (lambda (note) (eq :sine (second note))) notes) "the flute's waveform")))))

(test repeated-bars-share-sound-effects
  (let* ((score (clonsol::normal-score
                 (list :name "rundt" :time '(4 4) :loop t
                       :parts (list (list :bars (loop repeat 4 collect (bar "c4" 16)))
                                    (list :instrument :bass :clef :bass
                                          :bars (list (bar "c3" 16) (bar "-" 16) (bar "c3" 16) (bar "-" 16))))))))
    (multiple-value-bind (scores sfx music) (clonsol::compile-scores (list score) '() '())
      (is (equal '(63 62) (getf (first scores) :sfx)) "one for the melody, one for the bass")
      (is (= 2 (length sfx)))
      (is (equal '((:id 62 :channels (63 62) :flags (:loop-start)) (:id 63 :channels (63 62) :flags (:loop-end)))
                 music)))))

(test a-piece-in-three-four
  (multiple-value-bind (scores sfx music)
      (clonsol::compile-scores (list (clonsol::insert-bar (melody-score :time '(3 4)) 2)) '() '())
    (is (equal '(62 2) (getf (first scores) :patterns)) "two bars of 3/4 to a pattern")
    (is (equal '((62 12) (63 24)) (mapcar (lambda (plist) (list (clonsol::data-id plist) (length (getf plist :notes)))) sfx)))
    (is (equal '((63) (62)) (mapcar (lambda (plist) (getf plist :channels)) music))
        "the last pattern rests on every staff but still lasts its bar")))

(test pieces-take-free-ids-and-keep-them
  (let ((others (list (list :id 63 :speed 8 :notes '((24 :square 5 :none)))))
        (patterns (list (list :id 63 :channels '(63) :flags '()))))
    (multiple-value-bind (scores sfx music)
        (clonsol::compile-scores (list (melody-score) (melody-score :name "stykke-2")) others patterns)
      (is (equal '(62) (getf (first scores) :sfx)) "63 was taken")
      (is (equal '(61) (getf (second scores) :sfx)))
      (is (equal '((62 1) (61 1)) (mapcar (lambda (score) (getf score :patterns)) scores)))
      (is (equal '(61 62 63) (mapcar #'clonsol::data-id sfx)))
      (is (equal '(61 62 63) (mapcar #'clonsol::data-id music)))
      (multiple-value-bind (again sfx-again music-again)
          (clonsol::compile-scores (list (clonsol::with-key (first scores) :tempo 60) (second scores)) sfx music
                                   :previous scores)
        (is (equal (mapcar (lambda (score) (getf score :patterns)) scores)
                   (mapcar (lambda (score) (getf score :patterns)) again)) "the same ids again")
        (is (= 3 (length sfx-again)))
        (is (= 3 (length music-again)))
        (is (= 30 (getf (find 62 sfx-again :key #'clonsol::data-id) :speed)))))))

(test a-full-bank-is-said
  (let ((full (loop for id below 64 collect (list :id id :speed 8 :notes '((24 :square 5 :none))))))
    (signals clonsol::score-full (clonsol::compile-scores (list (melody-score)) full '()))
    (handler-case (clonsol::compile-scores (list (melody-score)) full '())
      (clonsol::score-full (condition)
        (is (search "64" (princ-to-string condition)) "explained in Norwegian"))))
  (let ((full (loop for id below 64 collect (list :id id :channels '(0) :flags '()))))
    (signals clonsol::score-full (clonsol::compile-scores (list (melody-score)) '() full))))

(test instruments-play-their-way
  (let* ((cells (clonsol::bar-cells (bar "c4" 4 "-" 12) 16))
         (violin (loop for i below 4 collect (clonsol::step-spec cells i :violin 5)))
         (drum (loop for i below 4 collect (clonsol::step-spec cells i :drum 6))))
    (is (equal '(:none :none :vibrato :vibrato) (mapcar #'fourth violin)))
    (is (equal '(:sawtooth :sawtooth :sawtooth :sawtooth) (mapcar #'second violin)))
    (is (equal '(24 nil nil nil) (mapcar #'first drum)) "a drum is a short hit")
    (is (equal '(:noise :fade-out 6) (list (second (first drum)) (fourth (first drum)) (third (first drum)))))))

(test music-plays-a-piece-by-name
  (with-test-audio
    (let ((clonsol::*pattern-bank* (make-array 64 :initial-element nil))
          (clonsol::*songs* '())
          (clonsol::*score-songs* '()))
      (multiple-value-bind (scores sfx music) (clonsol::compile-scores (list (melody-score)) '() '())
        (clonsol::install-cart-sfx sfx)
        (clonsol::install-cart-music music)
        (setf clonsol::*score-songs* (clonsol::score-songs scores))
        (clonsol:music 'stykke-1)
        (is (equal '(63 nil nil nil) (channel-sfx-ids)))
        (is (eql 63 (clonsol::playing-pattern)))))))

;;; Ties (item 051).

(test ties-are-kept-through-edits
  (let ((bar (list (list (clonsol::data-symbol "c4") 4 :tie) (list (clonsol::data-symbol "c4") 4)
                   (list (clonsol::rest-symbol) 8))))
    (is (equal '((0 . 4)) (clonsol::bar-ties bar)))
    (is (equal '((0 . 4)) (clonsol::bar-ties (clonsol::normal-bar bar 16))) "kept when the bar is made whole")
    (is (equal '((0 . 4)) (clonsol::bar-ties (clonsol::put-in-bar bar 16 8 'e4 4))) "kept by a change elsewhere")
    (is (null (clonsol::bar-ties (clonsol::put-in-bar bar 16 0 'd4 4))) "gone when the note is written over")
    (is (null (clonsol::bar-ties (clonsol::normal-bar bar 2))) "gone when the note is cut short")
    (is (equal '((0 . 4) (8 . 12)) (clonsol::bar-ties (clonsol::put-in-bar bar 16 8 'e4 4 t))))))

(defun tied-score ()
  "c4 a half note from beat 4 of bar 1, tied over the bar line, then c4 again, not tied."
  (clonsol::put-long-note (clonsol::put-long-note (clonsol::new-score "x" :bars 2 :parts 1) 0 12 'c4 8) 0 20 'c4 4))

(test long-notes-go-on-tied
  (let ((score (tied-score)))
    (is (equal '(("-" 12) ("c4" 4)) (bar-names (clonsol::score-bar score 0 0))))
    (is (equal '((12 . 16)) (clonsol::bar-ties (clonsol::score-bar score 0 0))))
    (is (equal '(("c4" 4) ("c4" 4) ("-" 8)) (bar-names (clonsol::score-bar score 0 1))))
    (is (equal '(12 16) (mapcar #'first (clonsol::tie-chain score 0 12))) "the tied notes are one")
    (is (equal '(20) (mapcar #'first (clonsol::tie-chain score 0 20))))
    (is (= 3 (clonsol::score-bar-count (clonsol::put-long-note score 0 28 'g4 16))) "bars are added as needed")
    (is (equal '(("c4" 8) ("c4" 4)) (bar-names (clonsol::span-events score 0 12 24))) "a span sees tied notes as one")
    (is (equal '(nil nil) (clonsol::bar-accidentals (bar "cs4" 4 "-" 12) 0 t)) "no accidental where a tie comes in")))

(test tied-notes-sound-as-one
  (let* ((score (tied-score))
         (notes (second (first (clonsol::score-chunks score)))))
    (is (eq :none (fourth (nth 15 notes))) "no break where the tie goes over the bar line")
    (is (eq :fade-out (fourth (nth 19 notes))) "but the next c4, not tied, is heard again"))
  (let* ((score (clonsol::put-long-note (clonsol::new-score "x" :bars 2 :parts 1) 0 12 'c4 8))
         (score (clonsol::change-part score 0 (lambda (part) (clonsol::with-key part :instrument :violin))))
         (notes (second (first (clonsol::score-chunks score)))))
    (is (eq :vibrato (fourth (nth 17 notes))) "vibrato goes on through the tie")))


;;; Staves added and taken away one at a time (item 170).

(test a-staff-is-added-below-and-any-staff-is-removed
  (let* ((score (clonsol::new-score "stykke-1" :bars 2))
         (three (clonsol::add-part score))
         (four (clonsol::add-part three)))
    (is (equal '(:flute :bass :clarinet :violin) (mapcar #'clonsol::part-instrument (clonsol::score-parts four))))
    (is (= 2 (clonsol::score-bar-count four)) "new staves are as long as the others")
    (is (eq four (clonsol::add-part four)) "a piece has at most four")
    (let ((without (clonsol::remove-part four 1)))
      (is (equal '(:flute :clarinet :violin) (mapcar #'clonsol::part-instrument (clonsol::score-parts without))))
      (is (equal '(:flute :clarinet :violin :bass)
                 (mapcar #'clonsol::part-instrument (clonsol::score-parts (clonsol::add-part without))))
          "the next staff gets an instrument the piece does not have"))
    (let ((one (clonsol::remove-part score 0)))
      (is (eq one (clonsol::remove-part one 0)) "and keeps at least one"))))

(test an-empty-staff-takes-its-instruments-clef
  (let* ((score (clonsol::new-score "stykke-1" :bars 1))
         (bass (clonsol::set-part-instrument score 0 :bass)))
    (is (equal '(:bass :bass) (list (clonsol::part-instrument (first (clonsol::score-parts bass)))
                                    (clonsol::part-clef (first (clonsol::score-parts bass))))))
    (is (eq :treble (clonsol::part-clef (first (clonsol::score-parts (clonsol::set-part-instrument bass 0 :flute))))))))
