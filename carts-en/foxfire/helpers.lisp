(in-package #:cart.foxfire)

;;; HELPERS: small functions that the rest of the game uses.
;;;
;;; The game only counts with whole numbers. Then it plays exactly the same
;;; every time and on every machine, also when it has been made into a web
;;; page with (export-web). That is why it has its own dice (ROLL) and its
;;; own sine (WAVE) instead of RANDOM and SIN from Common Lisp.

(defun clamp (low x high)
  "X, but never lower than LOW and never higher than HIGH."
  (max low (min x high)))

(defun closer (x goal step)
  "X moved STEP closer to GOAL, without going past it."
  (if (< x goal)
      (min goal (+ x step))
      (max goal (- x step))))

;;; The dice: each number is made from the one before. If they start with
;;; the same seed, the same numbers come again.

(defvar *seed* 1 "The last number the dice gave.")

(defun roll (n)
  "A random whole number from 0 to N - 1."
  (setf *seed* (mod (+ (* *seed* 75) 74) 65537))
  (mod *seed* n))

(defun roll-between (low high)
  "A random whole number from LOW to HIGH."
  (+ low (roll (+ 1 (- high low)))))

;;; The wave: a sine with whole numbers. A full turn is 256 steps, and the
;;; answer goes from -127 to 127. The table is the first quarter of the
;;; turn; the rest is the same curve mirrored.

(defparameter *sine*
  #(0 3 6 9 12 16 19 22 25 28 31 34 37 40 43 46 49 51 54 57 60 63 65 68 71 73 76 78 81 83 85 88 90
    92 94 96 98 100 102 104 106 107 109 111 112 113 115 116 117 118 120 121 122 122 123 124 125
    125 126 126 126 127 127 127 127)
  "The sine of the angles 0 to 64 (a quarter turn), times 127.")

(defun wave (angle)
  "The sine of ANGLE, where 256 is a full turn. The answer goes from -127 to 127."
  (let* ((a (mod angle 256))
         (half (mod a 128))
         (value (aref *sine* (if (> half 64) (- 128 half) half))))
    (if (< a 128) value (- value))))

(defun sway (angle size)
  "A wave that goes from -SIZE to SIZE."
  (round (* size (wave angle)) 127))

;;; Text.

(defun centred (string y colour)
  "Write STRING in the middle of the screen at the height Y."
  (text string (- 64 (floor (text-width string) 2)) y colour))

(defun shadow-text (string x y colour &optional (shadow 1))
  "Write STRING with a dark shadow behind it, so it shows against anything."
  (text string (+ x 1) (+ y 1) shadow)
  (text string x y colour))

(defun centred-shadow (string y colour &optional (shadow 1))
  (shadow-text string (- 64 (floor (text-width string) 2)) y colour shadow))

(defun two-digits (n)
  "N as text with at least two digits: 7 becomes \"07\"."
  (format nil "~2,'0D" n))

(defun clock (frames)
  "The time FRAMES take, as minutes and seconds: \"3:07\"."
  (let ((secs (floor frames 30)))
    (format nil "~D:~A" (floor secs 60) (two-digits (mod secs 60)))))

;;; The buttons. BTNP repeats when a button is held down; a jump should only
;;; happen at the moment the button is pressed. So we remember how the
;;; buttons were in the frame before.

(defvar *z-held* nil "True while Z is held down.")
(defvar *x-held* nil "True while X is held down.")
(defvar *up-held* nil "True while up is held down.")
(defvar *z-pressed* nil "True only in the frame when Z is pressed.")
(defvar *x-pressed* nil "True only in the frame when X is pressed.")
(defvar *up-pressed* nil "True only in the frame when up is pressed.")

(defun read-buttons ()
  (let ((z (btn :a)) (x (btn :b)) (up (btn :up)))
    (setf *z-pressed* (and z (not *z-held*))
          *x-pressed* (and x (not *x-held*))
          *up-pressed* (and up (not *up-held*))
          *z-held* z
          *x-held* x
          *up-held* up)))

(defun direction-x ()
  "-1 when left is held, 1 when right is held, otherwise 0."
  (- (if (btn :right) 1 0) (if (btn :left) 1 0)))

;;; Messages. The files of the game talk to each other with little notes:
;;; the fox says (tell 'died), the owl says (tell 'talk 'owl), and UPDATE in
;;; main.lisp reads them and decides what happens. Then no file has to know
;;; all the others.

(defvar *messages* '() "The notes sent in this frame, the newest first.")

(defun tell (&rest message)
  "Send a note, for example (tell 'shake 4)."
  (push message *messages*))

;;; Fading. PAL can draw one colour as another. If we swap every colour for
;;; a darker one, the whole picture gets darker: that is how the game fades
;;; out and in. Level 0 is the normal colours, level 4 is all black.

(defparameter *darker* #(0 0 1 1 2 1 5 6 2 4 9 3 5 5 13 9)
  "For each colour: the colour that is one notch darker.")

(defvar *fade* 0 "How many notches darker everything is drawn right now.")

(defun dimmed (colour &optional (level *fade*))
  "COLOUR made LEVEL notches darker."
  (dotimes (i level colour)
    (setf colour (aref *darker* colour))))

(defun set-fade (level)
  "Draw everything LEVEL notches darker from now on."
  (setf *fade* level)
  (dotimes (colour 16)
    (pal colour (dimmed colour level))))

(defun paint-as (from to)
  "Draw the colour FROM as the colour TO, with the fading there is now."
  (pal from (dimmed to)))
