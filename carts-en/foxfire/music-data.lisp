(in-package #:cart.foxfire)

;;; MUSIC: the sounds and the songs in the game, written as lists.
;;;
;;; A VOICE is a list of notes. After a note there can be a number saying
;;; how many steps it lasts (otherwise it lasts one). A step is a sixteenth
;;; note:
;;;
;;;   (a4 4 e5 6 d5 2 c5 4)     a for four steps, e for six, d for two, c for four
;;;   -                         rest
;;;   boom  tsh  tick           bass drum, snare drum and hi-hat
;;;   ((a3 c4 e4 a4) 2)         a chord: four notes played so quickly one
;;;                             after another that the ear hears them
;;;                             together. A chord always takes four steps;
;;;                             the number is how many of them are heard
;;;
;;; A SONG is several voices played together, each on its own channel.
;;; BUILD-SONG cuts the voices into pieces of 32 steps (two bars): one sound
;;; for each piece, and one pattern for each time the pieces are played.
;;; Pieces that are exactly alike share a sound; that is how everything fits
;;; in the 64 sounds clonsol has.
;;;
;;; The music uses channels 0, 1 and 2. Channel 3 is free for sound effects.
;;;
;;; The songs belong together: TITLE is in A minor. NORTHERN-LIGHTS, which
;;; plays when the sky is lit, has the same melody, but with chords in
;;; C major under it. The same melody, and yet brighter.

;;; From a voice to steps.

(defun drum-beat (sign)
  "The note that makes the drum SIGN, or NIL if SIGN is not a drum."
  (case sign
    (boom '(c3 :wave :triangle :volume 7 :effect :drop))
    (tsh '(c5 :wave :noise :volume 4 :effect :fade-out))
    (tick '(c7 :wave :noise :volume 2 :effect :fade-out))))

(defun note-steps (note length wave volume vibrato)
  "The steps of one note. The last step fades away, so the next note gets a
new start. Long notes get vibrato if VIBRATO is true."
  (let ((steps '()))
    (dotimes (i length)
      (push (list note :wave wave :volume volume
                  :effect (cond ((= i (- length 1)) :fade-out)
                                ((and vibrato (>= length 6) (>= i 2)) :vibrato)
                                (t :none)))
            steps))
    (nreverse steps)))

(defun chord-steps (notes length wave volume)
  "Four steps of a chord, where the first LENGTH are heard. The effect
:FAST-ARPEGGIO switches between the four notes of the group many times in
each step. The silent steps must be there too, because that is where the
effect finds out which notes the chord has."
  (let ((steps '()))
    (dotimes (i 4)
      (push (list (nth i notes) :wave wave :volume (if (< i length) volume 0)
                  :effect :fast-arpeggio)
            steps))
    (nreverse steps)))

(defun rest-steps (length)
  (let ((steps '()))
    (dotimes (i length) (push '- steps))
    steps))

(defun voice-steps (voice wave volume vibrato)
  "Turn a voice into a list with one element for each step."
  (let ((steps '()))
    (do ((left voice (rest left)))
        ((null left))
      (let* ((note (first left))
             (length (if (integerp (second left)) (second left) 1)))
        (when (integerp (second left)) (setf left (rest left)))
        (setf steps
              (append steps
                      (cond ((eq note '-) (rest-steps length))
                            ((drum-beat note) (list (drum-beat note)))
                            ((consp note) (chord-steps note length wave volume))
                            (t (note-steps note length wave volume vibrato)))))))
    steps))

;;; From steps to sounds and patterns.

(defvar *sound-pieces* '() "The pieces made so far, as lists (STEPS SPEED NAME): pieces that are alike share a sound.")

(defun cut-up (list length)
  "LIST cut into pieces of LENGTH elements."
  (if (null list)
      '()
      (cons (subseq list 0 (min length (length list)))
            (cut-up (nthcdr length list) length))))

(defun sound-for-piece (steps speed tune channel number)
  "The name of the sound that plays STEPS. If a piece just like it was made before, it is used again."
  (let ((known (find-if (lambda (piece) (and (equal steps (first piece)) (= speed (second piece))))
                        *sound-pieces*)))
    (cond (known (third known))
          (t (let ((name (intern (format nil "~A-~D-~D" tune channel number))))
               (sound name steps :speed speed)
               (push (list steps speed name) *sound-pieces*)
               name)))))

(defun voice-sounds (voice speed tune channel)
  "The sounds that together play VOICE: one for each piece of 32 steps."
  (let ((steps (voice-steps (first voice) (getf (rest voice) :wave :square)
                            (getf (rest voice) :volume 5) (getf (rest voice) :vibrato)))
        (number 0))
    (unless (= 0 (mod (length steps) 32))
      (error "Voice ~D in the song ~A is ~D steps. It must divide evenly by 32." channel tune (length steps)))
    (mapcar (lambda (piece) (sound-for-piece piece speed tune channel (incf number)))
            (cut-up steps 32))))

(defun build-song (name speed &rest voices)
  "Make the song NAME from VOICES, which play together. Each voice is a
list (NOTES :wave ... :volume ... :vibrato ...). SPEED is ticks per step."
  (let ((sounds '())
        (channel 0))
    (dolist (voice voices)
      (push (voice-sounds voice speed name channel) sounds)
      (incf channel))
    ;; SOUNDS is now one list per channel. MAPCAR with LIST turns it into
    ;; one list per pattern, which is how SONG wants it.
    (song name (apply #'mapcar #'list (reverse sounds)))))

;;; Building blocks.

(defun groove (root)
  "A bar of bass and drums on the same channel: drum, root, octave, fifth."
  (let ((octave (first (transpose (list root) 12)))
        (fifth-note (first (transpose (list root) 7))))
    (list 'boom root octave 2 'tsh root fifth-note 2
          'boom root octave 2 'tsh root fifth-note 2)))

(defun drive (root)
  "A bar of bass and drums that pushes on, for the mountain."
  (let ((octave (first (transpose (list root) 12))))
    (list 'boom root octave 2 'tsh root octave 2
          'boom root 'boom root 'tsh root octave 2)))

(defun offbeat (chord)
  "A bar where the chord is struck briefly on beats two and four."
  (list '- 4 chord 2 '- 4 chord 2))

(defun broken (notes)
  "A bar where the four NOTES are played one after another, again and again."
  (repeat-notes notes 4))

(defun harp (notes)
  "A bar of eighth notes up and down over the four NOTES."
  (let ((a (first notes)) (b (second notes)) (c (third notes)) (d (fourth notes)))
    (list a 2 b 2 c 2 d 2 c 2 b 2 c 2 b 2)))

(defun bars (&rest bars)
  "Put several bars together into one voice."
  (apply #'append bars))

;;; The songs.

(defparameter *theme*
  '(a4 4 e5 6 d5 2 c5 4          c5 2 d5 2 c5 4 a4 8
    g4 4 e5 6 d5 2 c5 4          d5 6 b4 2 g4 8
    a4 2 c5 2 e5 4 a5 6 g5 2     f5 4 e5 2 d5 2 c5 4 a4 4
    g5 6 e5 2 d5 4 b4 4)
  "The melody of the foxfire: the first seven bars. The last one differs in the two songs.")

(defun make-title ()
  (build-song 'title 16
              (list (append *theme* '(a4 12 - 4)) :wave :pulse :volume 4 :vibrato t)
              (list (bars (harp '(a3 c4 e4 a4)) (harp '(f3 a3 c4 f4))
                          (harp '(c4 e4 g4 c5)) (harp '(g3 b3 d4 g4))
                          (harp '(a3 c4 e4 a4)) (harp '(f3 a3 c4 f4))
                          (harp '(g3 b3 d4 g4)) (harp '(a3 c4 e4 a4)))
                    :wave :sine :volume 5)
              (list '(a2 6 a2 2 e3 4 a3 4    f2 6 f2 2 c3 4 f3 4
                      c3 6 c3 2 g3 4 e3 4    g2 6 g2 2 d3 4 g3 4
                      a2 6 a2 2 e3 4 a3 4    f2 6 f2 2 c3 4 f3 4
                      g2 6 g2 2 d3 4 g3 4    a2 6 a2 2 e3 4 a3 4)
                    :wave :triangle :volume 6)))

(defun make-northern-lights ()
  (build-song 'northern-lights 16
              (list (append *theme* '(c5 12 - 4)) :wave :pulse :volume 4 :vibrato t)
              (list (bars (harp '(c4 e4 g4 c5)) (harp '(f3 a3 c4 f4))
                          (harp '(c4 e4 g4 c5)) (harp '(g3 b3 d4 g4))
                          (harp '(a3 c4 e4 a4)) (harp '(f3 a3 c4 f4))
                          (harp '(g3 b3 d4 g4)) (harp '(c4 e4 g4 c5)))
                    :wave :sine :volume 5)
              (list (bars (groove 'c3) (groove 'f2) (groove 'c3) (groove 'g2)
                          (groove 'a2) (groove 'f2) (groove 'g2) (groove 'c3))
                    :wave :triangle :volume 6)))

(defun make-forest ()
  (build-song 'forest 14
              (list '(g4 2 b4 2 d5 3 e5 d5 2 b4 2 d5 4      e5 2 g5 2 e5 3 d5 c5 2 e5 2 c5 4
                      d5 2 b4 2 g4 3 a4 b4 2 d5 2 g5 4      fs5 2 e5 2 d5 4 a4 6 d5 2
                      g4 2 b4 2 d5 3 e5 d5 2 b4 2 d5 4      e5 2 g5 2 e5 3 d5 c5 2 e5 2 c5 4
                      g5 2 d5 2 b4 3 d5 g5 2 b5 2 a5 4      a5 2 fs5 2 d5 2 e5 2 d5 6 - 2
                      e5 6 g5 2 fs5 4 e5 4                  g5 6 e5 2 c5 4 e5 4
                      d5 6 b4 2 g4 4 b4 4                   a4 4 d5 4 fs5 4 a5 4
                      e5 6 g5 2 fs5 4 e5 4                  g5 6 e5 2 c5 4 e5 4
                      b5 4 a5 2 g5 2 d5 4 g5 4              fs5 2 e5 2 d5 4 a4 4 - 2 d5 2)
                    :wave :square :volume 4 :vibrato t)
              (list (bars (groove 'g2) (groove 'c3) (groove 'g2) (groove 'd2)
                          (groove 'g2) (groove 'c3) (groove 'g2) (groove 'd2)
                          (groove 'e2) (groove 'c3) (groove 'g2) (groove 'd2)
                          (groove 'e2) (groove 'c3) (groove 'g2) (groove 'd2))
                    :wave :triangle :volume 6)
              (list (bars (offbeat '(g3 b3 d4 g4)) (offbeat '(g3 c4 e4 g4))
                          (offbeat '(g3 b3 d4 g4)) (offbeat '(fs3 a3 d4 fs4))
                          (offbeat '(g3 b3 d4 g4)) (offbeat '(g3 c4 e4 g4))
                          (offbeat '(g3 b3 d4 g4)) (offbeat '(fs3 a3 d4 fs4))
                          (offbeat '(g3 b3 e4 g4)) (offbeat '(g3 c4 e4 g4))
                          (offbeat '(g3 b3 d4 g4)) (offbeat '(fs3 a3 d4 fs4))
                          (offbeat '(g3 b3 e4 g4)) (offbeat '(g3 c4 e4 g4))
                          (offbeat '(g3 b3 d4 g4)) (offbeat '(fs3 a3 d4 fs4)))
                    :wave :pulse :volume 3)))

(defun make-cave ()
  (build-song 'cave 22
              (list '(- 4 e5 6 fs5 2 g5 4       fs5 4 e5 4 b4 8
                      - 4 e5 6 fs5 2 g5 4       b5 6 a5 2 g5 4 fs5 4
                      g5 6 e5 2 c5 4 e5 4       ds5 6 fs5 2 b4 8
                      e5 8 g5 4 fs5 4           e5 12 - 4)
                    :wave :sine :volume 5 :vibrato t)
              (list '(e2 6 - 2 e2 2 fs2 2 g2 4  e2 6 - 2 g2 4 b2 4
                      e2 6 - 2 e2 2 fs2 2 g2 4  e2 6 - 2 g2 4 b2 4
                      c3 6 - 2 c3 2 e3 2 d3 4   b2 6 - 2 b2 2 ds3 2 b2 4
                      e2 6 - 2 e2 2 fs2 2 g2 4  e2 6 - 2 g2 4 b2 4)
                    :wave :triangle :volume 6)
              (list (repeat-notes '(boom - 9 b5 - 5 boom - 5 e6 - 5 b5 - 3) 4)
                    :wave :narrow-pulse :volume 3)))

(defun make-mountain ()
  (build-song 'mountain 13
              (list '(d5 4 a4 2 d5 2 f5 4 e5 2 d5 2     a5 6 g5 2 f5 2 e5 2 d5 4
                      d5 4 f5 4 bb5 6 a5 2              g5 4 e5 4 c5 4 e5 2 g5 2
                      d5 4 a4 2 d5 2 f5 4 e5 2 d5 2     a5 6 g5 2 f5 2 e5 2 d5 4
                      bb5 4 a5 2 g5 2 f5 4 d5 4         e5 4 g5 4 c6 6 - 2
                      a5 6 c6 2 a5 4 f5 4               g5 6 e5 2 c5 4 e5 4
                      f5 4 d5 2 f5 2 bb5 6 a5 2         g5 8 e5 4 g5 4
                      a5 6 c6 2 a5 4 f5 4               g5 6 e5 2 c5 4 e5 4
                      d6 4 bb5 4 f5 4 bb5 4             c6 4 bb5 2 a5 2 g5 4 e5 4)
                    :wave :pulse :volume 4 :vibrato t)
              (list (bars (drive 'd2) (drive 'd2) (drive 'as2) (drive 'c3)
                          (drive 'd2) (drive 'd2) (drive 'as2) (drive 'c3)
                          (drive 'f2) (drive 'c3) (drive 'as2) (drive 'c3)
                          (drive 'f2) (drive 'c3) (drive 'as2) (drive 'c3))
                    :wave :triangle :volume 6)
              (list (bars (broken '(d4 a4 f4 a4)) (broken '(d4 a4 f4 a4))
                          (broken '(d4 bb4 f4 bb4)) (broken '(e4 c5 g4 c5))
                          (broken '(d4 a4 f4 a4)) (broken '(d4 a4 f4 a4))
                          (broken '(d4 bb4 f4 bb4)) (broken '(e4 c5 g4 c5))
                          (broken '(c4 a4 f4 a4)) (broken '(e4 c5 g4 c5))
                          (broken '(d4 bb4 f4 bb4)) (broken '(e4 c5 g4 c5))
                          (broken '(c4 a4 f4 a4)) (broken '(e4 c5 g4 c5))
                          (broken '(d4 bb4 f4 bb4)) (broken '(e4 c5 g4 c5)))
                    :wave :triangle :volume 5)))

;;; The sound effects.

(defun make-sound-effects ()
  (defsfx jump (:speed 2 :wave :square :volume 4 :effect :slide) c4 g4 c5)
  (defsfx air-jump (:speed 2 :wave :triangle :volume 6 :effect :slide) e5 a5 e6 (e6 :effect :fade-out))
  (defsfx dash (:speed 2 :wave :noise :volume 5) c6 a5 f5 c5 (g4 :effect :fade-out))
  (defsfx crack (:speed 2 :wave :noise :volume 6) c7 g6 c7 (e6 :effect :fade-out))
  (defsfx ember-1 (:speed 3 :wave :pulse :volume 4) d5 (a5 :effect :fade-out))
  (defsfx ember-2 (:speed 3 :wave :pulse :volume 4) e5 (b5 :effect :fade-out))
  (defsfx ember-3 (:speed 3 :wave :pulse :volume 4) g5 (d6 :effect :fade-out))
  (defsfx cairn (:speed 5 :wave :triangle :volume 6) c4 e4 g4 c5 (e5 :effect :vibrato) (e5 :effect :fade-out))
  (defsfx spring (:speed 2 :wave :triangle :volume 6 :effect :slide) c3 c4 c5 c6 (c6 :effect :fade-out))
  (defsfx ouch (:speed 4 :wave :sawtooth :volume 5 :effect :slide) e5 c5 g4 (c4 :effect :drop))
  (defsfx fanfare (:speed 6 :wave :pulse :volume 5)
    g4 c5 e5 g5 c6 c6 (c6 :effect :vibrato) (c6 :effect :fade-out)
    (e5 :effect :fast-arpeggio) (g5 :effect :fast-arpeggio)
    (c6 :effect :fast-arpeggio) (e6 :effect :fast-arpeggio)
    (e5 :effect :fast-arpeggio) (g5 :effect :fast-arpeggio)
    (c6 :effect :fast-arpeggio) (e6 :effect :fast-arpeggio)
    (e6 :effect :vibrato) (e6 :effect :vibrato) (e6 :effect :vibrato) (e6 :effect :fade-out))
  (defsfx voice (:speed 2 :wave :square :volume 2) (a4 :effect :fade-out))
  (defsfx deep-voice (:speed 3 :wave :triangle :volume 6) (c3 :effect :fade-out)))

(defun make-sounds ()
  "Make all the sounds and songs. Done in INIT."
  (setf *sound-pieces* '())
  (make-sound-effects)
  (make-title)
  (make-northern-lights)
  (make-forest)
  (make-cave)
  (make-mountain))

(defun play-song (name)
  "Play the song NAME on the first three channels."
  (music name :fade 300 :channels '(0 1 2)))