(in-package #:cart.arcade)

;;; Arcade: game music and sounds made in the sound editor (F5) and the
;;; music editor (F6), the way the old game machines did it.
;;;
;;; Press Z to jump, X for a coin, left for a laser, right for an explosion
;;; and up for a power-up. Down turns the music off and on.
;;;
;;; WHY THE SOUND EDITOR AND NOT SHEET MUSIC?
;;; Everything here is sound that is not written in sheet music: a note that
;;; slides up (the jump), a note that drops to nothing (the laser), noise
;;; (the drums and the explosion), and chords that are really four notes
;;; played so fast one after another that the ear hears them as one chord.
;;; You make such things with the effects in the sound editor, note by note.
;;; Tunes with bars and a key are easier to write in the score editor (F7):
;;; see the game "sheet-music".
;;;
;;; THE SOUNDS (open the sound editor with F5 and browse with Ctrl-Left and
;;; Ctrl-Right)
;;;
;;;   Sound  Name       How it is made
;;;   0    jump        square; the notes c4 e4 g4 c5 e5 with the effect
;;;                    "slide", so each note slides up from the one before
;;;   1    coin        pulse; b5 and then e6, which dies away ("out") at
;;;                    the end
;;;   2    explosion   noise with "drop"; lower and softer for each note
;;;   3    laser       sawtooth with "drop": the note falls to nothing
;;;   4    power-up    triangle; a broken chord that goes quickly upwards
;;;
;;;   8    drums       noise: a low note with "drop" is a bass drum, a high
;;;                    note with "out" is a snare drum, a very high and soft
;;;                    note is a hi-hat
;;;   9    drum-roll   the same drums, with a roll at the end
;;;   10   bass        triangle; the root, the octave above, and a "slide"
;;;                    down to the fifth at the end of each chord
;;;   11   chords      pulse; notes in groups of four (a c e a, f a c f,
;;;                    c e g c, g b d g) with "fast arp": the four are played
;;;                    over and over so fast that they sound like the chords
;;;                    Am F C G
;;;   12   melody-a    square; the melody the first time, with vibrato on
;;;                    the long notes
;;;   13   melody-b    square; the melody the second time
;;;
;;; Sounds 8 to 13 have speed 8: each note lasts 8 ticks, 1/15 of a second.
;;; One sound is 32 notes, four chords of eight notes each.
;;;
;;; THE PATTERNS (open the music editor with F6)
;;;
;;;   Pattern  Channel 0  Channel 1  Channel 2  Flags
;;;   0        drums      bass       chords     |: start
;;;   1        drums      bass       melody-a
;;;   2        drums      bass       melody-b
;;;   3        drum-roll  bass       chords     :| end
;;;
;;; After pattern 3 the song goes back to pattern 0, over and over again.
;;; The bass and the drums are the same sounds in all the patterns: in the
;;; music editor one sound can be used as many times as you like.
;;;
;;; The music plays only on channels 0, 1 and 2. Channel 3 is free, so the
;;; sounds in the game do not steal a channel from the music. That is why it
;;; says :channels '(0 1 2) when the music starts, and :channel 3 when the
;;; sounds are played.
;;;
;;; TRY IT YOURSELF
;;; - Open sound 0 in the sound editor and give the notes another wave or
;;;   effect. Press Z in the game and hear the difference.
;;; - Change patterns 1 and 2 so that chords are played under the melody too
;;;   (then the melody must move to channel 3, and the sounds must share a
;;;   channel).
;;; - Make a new sound in the sound editor and play it with (sfx 5) in the
;;;   console.

(defvar *music-on* t "True when the music plays.")
(defvar *height* 0 "How high in the air the character is.")
(defvar *speed* 0 "How fast the character goes up (or down, when it is negative).")
(defvar *latest* "" "The name of the last sound that was played.")
(defvar *flash* 0 "How many frames until the flash from the last sound is gone.")

(defun start-music ()
  (music 0 :channels '(0 1 2)))

(defun init ()
  (setf *music-on* t *height* 0 *speed* 0 *latest* "" *flash* 0)
  (start-music))

(defun play (sound name)
  "Play the sound SOUND on channel 3 and show NAME."
  (sfx sound :channel 3)
  (setf *latest* name *flash* 15))

(defun jump ()
  (when (= *height* 0)
    (setf *speed* 4)
    (play 'jump "jump")))

(defun move-character ()
  "The character goes up as long as the speed is positive, and falls down again."
  (setf *height* (max 0 (+ *height* *speed*)))
  (setf *speed* (if (> *height* 0) (- *speed* 0.4) 0)))

(defun switch-music ()
  (if *music-on* (music-stop :fade 500) (start-music))
  (setf *music-on* (not *music-on*)))

(defun update ()
  (when (btnp :a) (jump))
  (when (btnp :b) (play 'coin "coin"))
  (when (btnp :left) (play 'laser "laser"))
  (when (btnp :right) (play 'explosion "explosion"))
  (when (btnp :up) (play 'power-up "power-up"))
  (when (btnp :down) (switch-music))
  (move-character)
  (when (> *flash* 0) (decf *flash*)))

(defun draw-character ()
  (let ((y (- 88 (round *height*))))
    (rectfill 58 y 69 (+ y 11) 12)
    (rectfill 61 (+ y 3) 62 (+ y 4) 7)
    (rectfill 65 (+ y 3) 66 (+ y 4) 7)))

(defun draw-beat ()
  "Four flashing squares, one for each chord in a pattern: they follow the music."
  (when *music-on*
    (let ((chord (mod (floor (frame-count) 16) 4)))
      (dotimes (i 4)
        (rectfill (+ 40 (* i 12)) 20 (+ 48 (* i 12)) 24 (if (= i chord) 10 5))))))

(defun draw ()
  (cls 1)
  (text "Arcade" 48 6 10)
  (draw-beat)
  (rectfill 0 100 127 127 3)
  (draw-character)
  (when (> *flash* 0) (text *latest* 50 36 9))
  (text "Z jump  X coin" 2 104 7)
  (text "left laser" 2 111 7)
  (text "right explosion" 2 118 7)
  (text (if *music-on* "down: music off" "down: music on") 67 104 6)
  (text "up: power-up" 67 111 6))
