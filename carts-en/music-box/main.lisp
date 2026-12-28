(in-package #:cart.music-box)

;;; A music box: choose a song with the up and down arrow keys, play it with
;;; Z and stop with X. The songs are made from lists of notes, so we can make
;;; new tunes with ordinary list functions: TRANSPOSE moves a tune up or
;;; down, REPEAT-NOTES repeats it, and APPEND and REVERSE from the book work
;;; as they do on all lists.
;;;
;;; From the book: chapters 1-7 (lists, LET, MAPCAR), recursion from chapter
;;; 8, INCF and WHEN from chapter 10 and DOLIST from chapter 11.
;;; From clonsol: SOUND, SONG, MUSIC, MUSIC-STOP, TRANSPOSE and REPEAT-NOTES.
;;;
;;; FLOOR and MOD are number functions from Common Lisp that the book does
;;; not use: (floor 13 8) is 1, how many whole eights there are in 13, and
;;; (mod 13 8) is 5, what is left over.

(defparameter *frere-jacques*
  '(c4 d4 e4 c4 c4 d4 e4 c4 e4 f4 g4 - e4 f4 g4 -)
  "The first half of \"Frère Jacques\".")

(defparameter *frere-jacques-end*
  '(g4 a4 g4 f4 e4 - c4 - g4 a4 g4 f4 e4 - c4 - c4 g3 c4 - c4 g3 c4 -))

(defparameter *bass* '(c3 - g2 - c3 - g2 -))

(defun stairs (note steps)
  "A tune that goes STEPS steps down from NOTE, two semitones at a time.
A recursive function, as in chapter 8: the stairs from NOTE are NOTE in
front of the stairs from the note below."
  (if (= steps 0)
      '()
      (cons note (stairs (first (transpose (list note) -2)) (- steps 1)))))

(defun quiet (note)
  "NOTE played softly: a list of the note and how loud it is to be played."
  (list note :volume 2))

(defvar *chosen* 0)
(defvar *playing* nil)

(defun make-songs ()
  "Make the sounds and the songs from the lists of notes."
  (sound 'jacques (append *frere-jacques* *frere-jacques-end*) :speed 14 :wave :triangle)
  (sound 'jacques-high (transpose (append *frere-jacques* *frere-jacques-end*) 12)
         :speed 14 :wave :pulse :volume 3)
  (sound 'bass (repeat-notes *bass* 5) :speed 14 :wave :square :volume 4)
  (sound 'backwards (reverse *frere-jacques*) :speed 10 :wave :sine)
  (sound 'stairs (append (stairs 'c6 12) (reverse (stairs 'c6 12))) :speed 6 :wave :pulse)
  (sound 'quiet (mapcar #'quiet *frere-jacques*) :speed 14 :wave :sine)
  (song 'frere-jacques '((jacques bass)))
  (song 'canon '((jacques jacques-high bass)))
  (song 'backwards '((backwards)))
  (song 'stairs '((stairs)))
  (song 'quiet '((quiet))))

(defparameter *songs*
  '((frere-jacques "Frere Jacques")
    (canon "Frere Jacques, two voices")
    (backwards "Backwards")
    (stairs "Down and up the stairs")
    (quiet "Frere Jacques, quietly"))
  "The songs you can choose, with the name that is shown.")

(defun init ()
  (make-songs)
  (setf *chosen* 0 *playing* nil))

(defun update ()
  (when (btnp :up) (setf *chosen* (mod (- *chosen* 1) (length *songs*))))
  (when (btnp :down) (setf *chosen* (mod (+ *chosen* 1) (length *songs*))))
  (when (btnp :a)
    (music (first (nth *chosen* *songs*)))
    (setf *playing* *chosen*))
  (when (btnp :b)
    (music-stop :fade 300)
    (setf *playing* nil)))

(defun draw-song (song number)
  (let ((y (+ 30 (* number 12))))
    (when (= number *chosen*) (rectfill 8 (- y 2) 120 (+ y 7) 2))
    (text (second song) 14 y (if (eql number *playing*) 10 7))))

(defun draw-notes ()
  "Notes that dance while the music plays."
  (when *playing*
    (let ((t0 (floor (frame-count) 4)))
      (circfill (+ 30 (mod (* t0 7) 70)) (+ 100 (mod t0 3)) 2 10)
      (circfill (+ 50 (mod (* t0 11) 60)) (+ 106 (mod t0 5)) 2 14))))

(defun draw ()
  (cls 1)
  (text "Music box" 46 6 10)
  (let ((number 0))
    (dolist (song *songs*)
      (draw-song song number)
      (incf number)))
  (draw-notes)
  (text "Up and down: choose a song" 2 114 6)
  (text "Z: play   X: stop" 2 121 6))
