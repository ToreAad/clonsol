(in-package #:clonsol-tests)

;;; The example carts in carts/: each runs headless for a while, with the
;;; buttons pressed now and then, without an error (item 030).

(def-suite examples-suite :in clonsol-suite)
(in-suite examples-suite)

(defparameter *example-carts* '("hei" "figur" "pong" "plattform" "romskyting" "musikkboks"
                                 "arkade" "notestykker" "reveild"
                                 "fang-1" "fang-2" "fang-3" "fang-4" "fang-5")
  "Every example cart shipped in carts/.")

(defparameter *english-example-carts* '("hello" "walker" "pong" "platformer" "space-shooter" "music-box"
                                         "arcade" "sheet-music" "foxfire"
                                         "catch-1" "catch-2" "catch-3" "catch-4" "catch-5")
  "The same carts in English, shipped in carts-en/, in the same order.")

(defvar *examples* "carts/" "The directory of the example carts under test.")

(defun example-directory ()
  (namestring (asdf:system-relative-pathname "clonsol" *examples*)))

(defmacro in-english (&body body)
  "Run BODY with clonsol in English and the English example carts."
  `(let ((*examples* "carts-en/"))
     (in-language (:en) ,@body)))

(defun shipped-carts ()
  (mapcar (lambda (dir) (car (last (pathname-directory dir))))
          (uiop:subdirectories (example-directory))))

(test every-example-cart-is-in-both-languages
  (is (null (set-exclusive-or *example-carts* (shipped-carts) :test #'string=)))
  (in-english
    (is (null (set-exclusive-or *english-example-carts* (shipped-carts) :test #'string=))))
  (is (= (length *example-carts*) (length *english-example-carts*))))

(defparameter *smoke-presses*
  '((:right 0 80) (:z 20 22) (:up 40 90) (:z 60 62) (:left 90 160) (:down 100 150)
    (:z 120 122) (:x 170 172) (:right 160 400) (:z 200 202) (:z 230 232) (:up 240 250)
    (:z 260 262) (:down 300 320) (:z 330 332) (:x 380 382))
  "Keys held from one frame to another, as (key from to).")

(defun smoke-keys (frame)
  (loop for (key from to) in *smoke-presses*
        do (cond ((= frame from) (clonsol::input-key-down clonsol::*input* key))
                 ((= frame to) (clonsol::input-key-up clonsol::*input* key)))))

(defun screen-colours ()
  (remove-duplicates (loop for colour across clonsol::*screen* collect colour)))

(defun run-example (name frames)
  "Load and run the example cart NAME for FRAMES frames; the condition that
stopped it, if any, and how many colours the screen showed."
  (let* ((problem nil)
         (clonsol::*panel-chooser* (lambda (panel)
                                     (setf problem (clonsol::panel-condition panel))
                                     (funcall (choose-named 'clonsol::stop-cart) panel))))
    (clonsol:load-cart name)
    (clonsol:run-cart)
    (dotimes (frame frames)
      (smoke-keys frame)
      (steps 1))
    (values problem (length (screen-colours)))))

(defmacro with-example-carts (&body body)
  `(with-cart-home
     (setf (uiop:getenv "CLONSOL_EXAMPLES_DIR")
           (example-directory))
     (with-test-loop
       (with-test-audio
         (let ((clonsol::*pattern-bank* (make-array 64 :initial-element nil))
               (clonsol::*score-songs* '()))
           ,@body)))))

(defun check-examples-run (names)
  (dolist (name names)
    (with-example-carts
      (multiple-value-bind (problem colours) (run-example name 400)
        (is (null problem) "~A stopped: ~A" name problem)
        (is (eq :game clonsol::*mode*) "~A is still running" name)
        (is (> colours 1) "~A draws something (~D colours)" name colours)))))

(test every-example-cart-runs
  (check-examples-run *example-carts*)
  (in-english (check-examples-run *english-example-carts*)))

(test the-tutorial-ends-in-a-complete-game
  ;; fang-5 is played through: start, catch an apple, catch a bomb, see the
  ;; record, start again. The game drops apples and bombs at random; a
  ;; fixed seed keeps one from landing in the basket while the test runs.
  (let ((*random-state* (sb-ext:seed-random-state 1)))
    (with-cart-home
      (setf (uiop:getenv "CLONSOL_EXAMPLES_DIR")
            (namestring (asdf:system-relative-pathname "clonsol" "carts/")))
      (with-test-loop
        (with-test-audio
          (let ((*smoke-presses* '((:z 2 4))))
            (run-example "fang-5" 6))
          (flet ((var (name) (symbol-value (find-symbol name "CART.FANG-5")))
                 (put (name value) (setf (symbol-value (find-symbol name "CART.FANG-5")) value))
                 (thing (kind x y) (list (intern kind "CART.FANG-5") x y)))
            (is (eq t (var "*I-GANG*")) "Z starts the game")
            ;; *REKORD* is a DEFVAR, so it keeps what an earlier run of
            ;; fang-5 in this image (the smoke test's) left in it.
            (put "*REKORD*" 0)
            (put "*TING*" (list (thing "EPLE" (var "*KURV-X*") 100)))
            (steps 10)
            (is (= 1 (var "*POENG*")) "an apple caught is a point")
            (put "*TING*" (list (thing "BOMBE" (var "*KURV-X*") 100)))
            (steps 10)
            (is (null (var "*I-GANG*")) "a bomb caught ends the game")
            (is (= 1 (var "*REKORD*")) "and the record is kept")
            (clonsol::input-key-down clonsol::*input* :z)
            (steps 2)
            (is (eq t (var "*I-GANG*")) "Z plays again")
            (is (= 0 (var "*POENG*")))))))))

(test the-music-box-builds-tunes-with-list-functions
  ;; Item 019: a tune made with MAPCAR, REVERSE and a recursive function plays.
  (with-cart-home
    (setf (uiop:getenv "CLONSOL_EXAMPLES_DIR")
          (namestring (asdf:system-relative-pathname "clonsol" "carts/")))
    (with-test-loop
      (with-test-audio
        (let ((clonsol::*pattern-bank* (make-array 64 :initial-element nil)))
          (run-example "musikkboks" 2)
          (flet ((name (string) (find-symbol string "CART.MUSIKKBOKS")))
            (is (equal '("C6" "AS5" "GS5")
                       (mapcar #'symbol-name (funcall (name "TRAPP") (name "C6") 3)))
                "the recursive function makes a scale downwards")
            (let ((trapp (clonsol::find-sfx (name "TRAPP")))
                  (stille (clonsol::find-sfx (name "STILLE"))))
              (is (= 24 (length (clonsol::sfx-notes trapp))) "down and, reversed, up again")
              (is (every (lambda (note) (= 2 (clonsol::sfx-note-volume note)))
                         (clonsol::sfx-notes stille))
                  "MAPCAR made every note soft")
              (clonsol:music (name "TRAPP"))
              (is (member (clonsol::sfx-id trapp) (channel-sfx-ids)) "the song plays"))))))))

(test the-arcade-plays-music-on-three-channels-and-effects-on-the-fourth
  (with-example-carts
    (let ((*smoke-presses* '((:z 2 4))))
      (run-example "arkade" 3))
    (destructuring-bind (drums bass chords effect) (channel-sfx-ids)
      (is (equal '(8 10 11) (list drums bass chords)) "pattern 0: drums, bass, chords")
      (is (eql 0 effect) "Z jumps, on channel 3"))
    (is (equal '(:loop-end) (clonsol::pattern-flags (svref clonsol::*pattern-bank* 3))))
    (is (every (lambda (note) (= 6 (clonsol::sfx-note-effect note)))
               (clonsol::sfx-notes (clonsol::find-sfx 'akkorder)))
        "the chords are fast arpeggios")))

(defun check-scores-are-compiled (cart)
  "Check that CART's stored sounds and patterns are the ones its scores make."
  (let ((scores (clonsol::cart-scores cart)))
    (multiple-value-bind (again sfx music)
        (clonsol::compile-scores scores (clonsol::cart-sfx cart) (clonsol::cart-music cart) :previous scores)
      (is (equal scores again) "the editor would give them the same ids")
      (is (equal (clonsol::cart-sfx cart) sfx) "and the same sound effects")
      (is (equal (clonsol::cart-music cart) music) "and the same patterns"))))

(test the-sheet-music-examples-are-what-their-notes-make
  (with-example-carts
    (run-example "notestykker" 2)
    (let* ((cart clonsol::*cart*)
           (scores (clonsol::cart-scores cart)))
      (is (equal '("fader-jakob" "ode-til-gleden" "liten-vals") (mapcar #'clonsol::score-name scores)))
      (check-scores-are-compiled cart)
      (let ((jakob (first scores))
            (vals (third scores)))
        (is (= 4 (count-if #'identity (clonsol::pattern-slots
                                       (svref clonsol::*pattern-bank* (clonsol::bar-pattern jakob 6)))))
            "every voice of the canon sings in bars 7 and 8")
        (is (member :natural (clonsol::bar-accidentals (clonsol::score-bar vals 0 3) (clonsol::score-key vals)))
            "the waltz has a natural in bar 4"))
      (clonsol:music 'ode-til-gleden)
      (is (equal '(t t t nil) (mapcar #'integerp (channel-sfx-ids))) "trumpet, bass and drum"))))

;;; Reveild, the story game (item 123), is played from its title screen to
;;; its last page with keys recorded from a search of the game's own UPDATE
;;; (tests/golden/reveild-keys.lisp): a list of runs, each a number of
;;; frames with no key held or (frames (key ...)).

(defun reveild-keys ()
  (with-open-file (in (asdf:system-relative-pathname "clonsol" "tests/golden/reveild-keys.lisp"))
    (read in)))

(defun play-keys (runs)
  "Hold each run's keys for its frames."
  (let ((held '()))
    (dolist (run runs)
      (let ((frames (if (consp run) (first run) run))
            (keys (if (consp run) (second run) '())))
        (dolist (key held) (unless (member key keys) (clonsol::input-key-up clonsol::*input* key)))
        (dolist (key keys) (unless (member key held) (clonsol::input-key-down clonsol::*input* key)))
        (setf held keys)
        (steps frames)))))

(defun reveild (name)
  (symbol-value (find-symbol name "CART.REVEILD")))

(test reveild-is-played-from-the-title-to-the-end
  (with-example-carts
    (let ((*smoke-presses* '()))
      (is (null (run-example "reveild" 2))))
    (is (string= "TITTEL" (symbol-name (reveild "*MODUS*"))))
    (is (equal '(t t t nil) (mapcar #'integerp (channel-sfx-ids)))
        "the music leaves the fourth channel to the sound effects")
    (play-keys (reveild-keys))
    (is (eq :game clonsol::*mode*) "no error stopped the game")
    (is (string= "RESULTAT" (symbol-name (reveild "*MODUS*"))) "the fox reached the last page")
    (is (= 0 (reveild "*FALL*")) "without a fall")
    (is (and (reveild "*KAN-ILDSPRANG*") (reveild "*KAN-LUFTSPRANG*") (reveild "*FRITT-ILDSPRANG*"))
        "with all three flames")
    (is (< 20 (reveild "*GNISTER*")) "and sparks from every area")
    (is (< 60 (reveild "*NORDLYS*") 100) "the northern lights are lit, as bright as her sparks make them")))

(test reveild-fits-its-text-and-its-sounds
  (with-example-carts
    (let ((*smoke-presses* '()))
      (run-example "reveild" 2))
    (dolist (talk (reveild "*SAMTALER*"))
      (dolist (page (rest talk))
        (is (<= (length (rest page)) 3) "~S has more than three lines" (first talk))
        (dolist (line (rest page))
          (is (<= (length line) 25) "~S is wider than the box" line))))
    (is (<= (count-if #'identity clonsol::*sfx-bank*) 61)
        "three sound effects stay free for the user's own")
    (let ((sparks (count "GNIST" (reveild "*MERKER*") :key (lambda (mark) (symbol-name (first mark)))
                         :test #'string=)))
      (is (= 61 sparks) "the map holds the sparks the last page counts (~D)" sparks))))

;;; The English carts are the Norwegian ones with other words, so the same
;;; keys play them.

(test the-english-sheet-music-is-what-its-notes-make
  (in-english
    (with-example-carts
      (run-example "sheet-music" 2)
      (is (equal '("frere-jacques" "ode-to-joy" "little-waltz")
                 (mapcar #'clonsol::score-name (clonsol::cart-scores clonsol::*cart*))))
      (check-scores-are-compiled clonsol::*cart*))))

(defun foxfire (name)
  (symbol-value (find-symbol name "CART.FOXFIRE")))

(test foxfire-is-played-from-the-title-to-the-end
  (in-english
    (with-example-carts
      (let ((*smoke-presses* '()))
        (is (null (run-example "foxfire" 2))))
      (is (string= "TITLE" (symbol-name (foxfire "*MODE*"))))
      (play-keys (reveild-keys))
      (is (eq :game clonsol::*mode*) "no error stopped the game")
      (is (string= "RESULT" (symbol-name (foxfire "*MODE*"))) "the fox reached the last page")
      (is (= 0 (foxfire "*FALLS*")) "without a fall")
      (is (and (foxfire "*CAN-FIRE-DASH*") (foxfire "*CAN-AIR-JUMP*") (foxfire "*ENDLESS-FIRE-DASH*"))
          "with all three flames")
      (is (< 20 (foxfire "*EMBERS*")) "and embers from every area"))))

(test foxfire-fits-its-text
  (in-english
    (with-example-carts
      (let ((*smoke-presses* '()))
        (run-example "foxfire" 2))
      (dolist (talk (foxfire "*TALKS*"))
        (dolist (page (rest talk))
          (is (<= (length (rest page)) 3) "~S has more than three lines" (first talk))
          (dolist (line (rest page))
            (is (<= (length line) 25) "~S is wider than the box" line)))))))
