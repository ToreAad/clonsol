(in-package #:cart.musikkboks)

;;; En musikkboks: velg en sang med piltastene opp og ned, spill den med Z
;;; og stopp med X. Sangene er laget av lister med noter, så vi kan lage nye
;;; melodier med vanlige listefunksjoner: TRANSPOSE flytter en melodi opp
;;; eller ned, REPEAT-NOTES gjentar den, og APPEND og REVERSE fra boka
;;; virker som på alle lister.
;;;
;;; Fra boka: kapittel 1-7 (lister, LET, MAPCAR), rekursjon fra kapittel 8,
;;; INCF fra kapittel 10 og
;;; DOLIST fra kapittel 11, WHEN fra kapittel 10.
;;; Fra clonsol: SOUND, SONG, MUSIC, MUSIC-STOP, TRANSPOSE og REPEAT-NOTES.
;;;
;;; FLOOR og MOD er tallfunksjoner fra Common Lisp som boka ikke bruker:
;;; (floor 13 8) er 1, hvor mange hele åttere det er i 13, og (mod 13 8)
;;; er 5, det som blir til overs.

(defparameter *fader-jakob*
  '(c4 d4 e4 c4 c4 d4 e4 c4 e4 f4 g4 - e4 f4 g4 -)
  "Første halvdel av «Fader Jakob».")

(defparameter *fader-jakob-slutt*
  '(g4 a4 g4 f4 e4 - c4 - g4 a4 g4 f4 e4 - c4 - c4 g3 c4 - c4 g3 c4 -))

(defparameter *bass* '(c3 - g2 - c3 - g2 -))

(defun trapp (note trinn)
  "En melodi som går TRINN steg nedover fra NOTE, to halvtoner om gangen.
En rekursiv funksjon, som i kapittel 8: trappen fra NOTE er NOTE foran
trappen fra noten under."
  (if (= trinn 0)
      '()
      (cons note (trapp (first (transpose (list note) -2)) (- trinn 1)))))

(defun stille (note)
  "NOTE spilt svakt: en liste med noten og hvor sterkt den skal spilles."
  (list note :volume 2))

(defvar *valgt* 0)
(defvar *spiller* nil)

(defun lag-sanger ()
  "Lag lydene og sangene av notelistene."
  (sound 'jakob (append *fader-jakob* *fader-jakob-slutt*) :speed 14 :wave :triangle)
  (sound 'jakob-høyt (transpose (append *fader-jakob* *fader-jakob-slutt*) 12)
         :speed 14 :wave :pulse :volume 3)
  (sound 'bass (repeat-notes *bass* 5) :speed 14 :wave :square :volume 4)
  (sound 'baklengs (reverse *fader-jakob*) :speed 10 :wave :sine)
  (sound 'trapp (append (trapp 'c6 12) (reverse (trapp 'c6 12))) :speed 6 :wave :pulse)
  (sound 'stille (mapcar #'stille *fader-jakob*) :speed 14 :wave :sine)
  (song 'fader-jakob '((jakob bass)))
  (song 'kanon '((jakob jakob-høyt bass)))
  (song 'baklengs '((baklengs)))
  (song 'trapp '((trapp)))
  (song 'stille '((stille))))

(defparameter *sanger*
  '((fader-jakob "Fader Jakob")
    (kanon "Fader Jakob, to stemmer")
    (baklengs "Baklengs")
    (trapp "Trapp opp og ned")
    (stille "Fader Jakob, stille"))
  "Sangene du kan velge, med navnet som vises.")

(defun init ()
  (lag-sanger)
  (setf *valgt* 0 *spiller* nil))

(defun update ()
  (when (btnp :up) (setf *valgt* (mod (- *valgt* 1) (length *sanger*))))
  (when (btnp :down) (setf *valgt* (mod (+ *valgt* 1) (length *sanger*))))
  (when (btnp :a)
    (music (first (nth *valgt* *sanger*)))
    (setf *spiller* *valgt*))
  (when (btnp :b)
    (music-stop :fade 300)
    (setf *spiller* nil)))

(defun tegn-sang (sang nummer)
  (let ((y (+ 30 (* nummer 12))))
    (when (= nummer *valgt*) (rectfill 8 (- y 2) 120 (+ y 7) 2))
    (text (second sang) 14 y (if (eql nummer *spiller*) 10 7))))

(defun tegn-noter ()
  "Noter som danser mens musikken spiller."
  (when *spiller*
    (let ((t0 (floor (frame-count) 4)))
      (circfill (+ 30 (mod (* t0 7) 70)) (+ 100 (mod t0 3)) 2 10)
      (circfill (+ 50 (mod (* t0 11) 60)) (+ 106 (mod t0 5)) 2 14))))

(defun draw ()
  (cls 1)
  (text "Musikkboks" 40 6 10)
  (let ((nummer 0))
    (dolist (sang *sanger*)
      (tegn-sang sang nummer)
      (incf nummer)))
  (tegn-noter)
  (text "Opp og ned: velg sang" 2 114 6)
  (text "Z: spill   X: stopp" 2 121 6))
