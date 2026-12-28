(in-package #:cart.sheet-music)

;;; Sheet music: three pieces written with notes in the score editor (F7).
;;;
;;; Choose a piece with up and down, play it with Z and stop with X.
;;;
;;; WHY SHEET MUSIC?
;;; These pieces are music you could have played from a music book: they have
;;; a key, a time signature, notes of different lengths, and several
;;; instruments that play together. That is easiest to write and read as
;;; notes, with the instruments below each other as in a full score. Sounds
;;; that slide, drop or are noise are better made in the sound editor (F5):
;;; see the game "arcade".
;;;
;;; THE PIECES (open the score editor with F7, and choose a piece at the top
;;; left)
;;;
;;; 1. frere-jacques: "Frère Jacques" as a canon for four instruments.
;;;    F major (one ♭, on the B line), 4/4. The flute begins; the clarinet
;;;    begins the same melody two bars later, the violin an octave higher
;;;    two bars after that, and the bass an octave lower at the end. See how
;;;    the same bars come back further down the score, two bars to the right
;;;    for each staff.
;;;
;;; 2. ode-to-joy: Beethoven's "Ode to Joy" (from the 9th symphony).
;;;    D major (two ♯: F sharp and C sharp), 4/4. The trumpet plays the
;;;    melody, with a dotted quarter note and an eighth note at the end of
;;;    each line. The bass plays half notes in the bass clef, and the drum
;;;    beats low (bass drum) and high (snare drum) in turn. The piece
;;;    repeats.
;;;
;;; 3. little-waltz: a little waltz in 3/4, E flat major (three ♭). The
;;;    violin plays the melody, and the bass plays root, third and fifth in
;;;    each bar, as a waltz should. In bar 4 there is an A with ♮ (a
;;;    natural sign): it steps outside the key, and the sign counts only to
;;;    the end of the bar.
;;;
;;; HOW THE NOTES BECOME SOUND
;;; clonsol turns the notes into sounds and patterns each time you change
;;; them. A pattern is two bars (in 4/4 and 3/4), and each staff becomes one
;;; sound in the pattern, on a channel of its own: the first staff on channel
;;; 0, the second on channel 1 and so on. Bars that are alike share a sound,
;;; so the canon uses fewer sounds than you might think. The sounds and the
;;; patterns have the highest numbers in the sound editor (F5) and the music
;;; editor (F6), with names such as "frere-jacques-1". There you can see how
;;; a quarter note becomes four equal notes, and how the tempo becomes the
;;; speed of the sound. But changes made there are written over the next
;;; time you change the notes, so it is the notes you should change.
;;;
;;; The game needs only the name of the piece: (music 'frere-jacques).
;;;
;;; TRY IT YOURSELF
;;; - Change the instrument of a staff in the score editor and play the piece
;;;   again.
;;; - Choose another key for "ode-to-joy": the notes keep their pitch, but
;;;   new notes you write get the ♯ and ♭ of the new key.
;;; - Press "New piece", write a melody, and add it to *pieces* below with
;;;   the name at the bottom of the score editor, for example piece-4.

(defparameter *pieces*
  '((frere-jacques "Frere Jacques" "canon, F major, 4/4")
    (ode-to-joy "Ode to Joy" "Beethoven, D major, 4/4")
    (little-waltz "Little waltz" "waltz, E flat major, 3/4"))
  "The pieces you can choose: the name in the score editor, the title and a description.")

(defvar *chosen* 0 "The piece that is chosen in the list.")
(defvar *playing* nil "The piece that is playing, or NIL.")

(defun init ()
  (setf *chosen* 0 *playing* nil))

(defun update ()
  (when (btnp :up) (setf *chosen* (mod (- *chosen* 1) (length *pieces*))))
  (when (btnp :down) (setf *chosen* (mod (+ *chosen* 1) (length *pieces*))))
  (when (btnp :a)
    (music (first (nth *chosen* *pieces*)))
    (setf *playing* *chosen*))
  (when (btnp :b)
    (music-stop :fade 300)
    (setf *playing* nil)))

(defun draw-staff ()
  "Five staff lines, with a note that hops while the music plays."
  (dotimes (i 5)
    (line 8 (+ 84 (* i 4)) 120 (+ 84 (* i 4)) 6))
  (when *playing*
    (let* ((beat (floor (frame-count) 8))
           (x (+ 12 (* 12 (mod beat 9))))
           (y (+ 82 (* 2 (mod (* beat 5) 7)))))
      (circfill x y 2 0)
      (line (+ x 2) y (+ x 2) (- y 9) 0))))

(defun draw-piece (piece number)
  (let ((y (+ 22 (* number 18))))
    (when (= number *chosen*) (rectfill 4 (- y 2) 123 (+ y 13) 2))
    (text (second piece) 8 y (if (eql number *playing*) 10 7))
    (text (third piece) 8 (+ y 7) 6)))

(defun draw ()
  (cls 1)
  (text "Sheet music" 42 6 10)
  (let ((number 0))
    (dolist (piece *pieces*)
      (draw-piece piece number)
      (incf number)))
  (rectfill 4 78 123 104 7)
  (draw-staff)
  (text "Up and down: choose a piece" 2 112 6)
  (text "Z: play   X: stop" 2 120 6))
