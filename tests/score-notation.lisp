(in-package #:clonsol-tests)

;;; Notation for the sheet music editor (src/score-notation.lisp; item 165 moved it out of score.lisp).

(def-suite score-notation-suite :in clonsol-suite)
(in-suite score-notation-suite)

(test notes-letters-and-keys
  (is (equal '(3 1 4) (multiple-value-list (clonsol::note-parts 'fs4))))
  (is (equal '(6 -1 3) (multiple-value-list (clonsol::note-parts 'bb3))))
  (is (equal '(6 0 4) (multiple-value-list (clonsol::note-parts 'b4))))
  (is (equal '(0 0 0 1 0 0 0) (loop for letter below 7 collect (clonsol::key-accidental 1 letter))) "G major: f sharp")
  (is (equal '(0 -1 -1 0 0 -1 -1) (loop for letter below 7 collect (clonsol::key-accidental -4 letter))) "A flat major")
  (is (equal '("G-dur" "Ess-dur") (list (clonsol::key-name 1) (clonsol::key-name -3))))
  (is (equal '("h4" "b4" "fiss4" "ess4" "ass3" "dess5" "c4")
             (mapcar #'clonsol::norwegian-note-name '(b4 bb4 fs4 eb4 ab3 db5 c4)))))

(test the-nearest-octave-and-the-key
  (is (equal '("fs4") (names (list (clonsol::nearest-note 3 1 (clonsol::note-step 'e4))))))
  (is (equal '("b3") (names (list (clonsol::nearest-note 6 0 (clonsol::note-step 'c4))))) "h just below c")
  (is (equal '("c5") (names (list (clonsol::nearest-note 0 0 (clonsol::note-step 'g4))))) "c up from g")
  (is (equal '("c2") (names (list (clonsol::nearest-note 0 0 0)))) "kept inside the 64 pitches")
  (is (equal '("f4" "fs4" "fs4" "g4" "c5" "b4" "cs5")
             (names (list (clonsol::moved-note 'e4 0 :up) (clonsol::moved-note 'e4 1 :up)
                          (clonsol::moved-note 'f4 0 :sharper) (clonsol::moved-note 'fs4 0 :sharper)
                          (clonsol::moved-note 'b4 0 :sharper) (clonsol::moved-note 'bb4 0 :sharper)
                          (clonsol::moved-note 'c5 0 :sharper)))))
  (is (equal '("b4" "bb4" "eb4" "d4" "c5" "c3")
             (names (list (clonsol::moved-note 'c5 0 :flatter) (clonsol::moved-note 'b4 0 :flatter)
                          (clonsol::moved-note 'e4 0 :flatter) (clonsol::moved-note 'eb4 0 :flatter)
                          (clonsol::moved-note 'c4 0 :octave-up) (clonsol::moved-note 'c4 0 :octave-down)))))
  (is (null (clonsol::moved-note 'ds7 0 :sharper)) "nothing above d sharp 7")
  (is (null (clonsol::moved-note 'c2 0 :down)) "nothing below c2"))

(test accidentals-last-to-the-end-of-the-bar
  (is (equal '(:sharp nil :natural nil)
             (clonsol::bar-accidentals (bar "fs4" 4 "fs4" 4 "f4" 4 "-" 4) 0)))
  (is (equal '(nil :natural nil :sharp)
             (clonsol::bar-accidentals (bar "fs4" 4 "f4" 4 "f4" 4 "fs4" 4) 1)) "in G major")
  (is (equal '(:flat :flat) (clonsol::bar-accidentals (bar "bb4" 8 "bb3" 8) 0))
      "another octave is another staff position"))

(test piano-keys-are-spelled-by-the-key
  (flet ((spelled (key &rest pitches)
           (names (mapcar (lambda (pitch) (clonsol::pitch-in-key pitch key)) pitches))))
    (is (equal '("c2" "d4" "b4" "c5") (spelled 0 0 26 35 36)) "white keys are plain")
    (is (equal '("cs4" "fs4" "as4") (spelled 0 25 30 34)) "black keys are sharps in C major")
    (is (equal '("cs4" "fs4") (spelled 3 25 30)) "and in keys with sharps")
    (is (equal '("db4" "gb4" "bb4") (spelled -2 25 30 34)) "flats in keys with flats")
    (is (equal '("f4") (spelled 2 29)) "a white key is plain whatever the key, so it gets a natural sign")))
