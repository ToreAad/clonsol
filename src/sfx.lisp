(in-package #:clonsol.runtime)

;;; Sound effects (design.md, "Audio model"): up to 32 notes, each a pitch,
;;; waveform, volume and effect, played at a speed in ticks per note (one
;;; tick is 1/120 s), with optional loop points. Sound effects are immutable;
;;; changing one means making a new one and storing it in the bank. A player
;;; steps a channel through a sound effect and sets its voice.

(defconstant +sfx-count+ 64)
(defconstant +sfx-notes+ 32)
(defconstant +ticks-per-second+ 120)

(defparameter *effects*
  #(:none :slide :vibrato :drop :fade-in :fade-out :fast-arpeggio :slow-arpeggio)
  "Note effects by number.")

(defparameter *control-samples* 32
  "Samples between updates of the voices from the players: effects change this often.")

(defstruct (sfx-note (:constructor make-sfx-note (pitch waveform volume effect)))
  "One note of a sound effect; PITCH is nil for a rest."
  (pitch nil :read-only t)
  (waveform 2 :read-only t)
  (volume 5 :read-only t)
  (effect 0 :read-only t))

(defstruct (sfx (:constructor %make-sfx))
  (id 0 :read-only t)
  (name nil :read-only t)
  (speed 8 :read-only t)                 ; ticks per note
  (loop-start 0 :read-only t)
  (loop-end 0 :read-only t)              ; no loop when not after loop-start
  (notes #() :read-only t)
  (samples-per-note 0 :type fixnum :read-only t) ; worked out once, for the audio thread (item 166)
  (preview nil :read-only t))            ; an editor's preview, left alone by refreshes

(defvar *sfx-bank* (make-array +sfx-count+ :initial-element nil)
  "The sound effects by number. The audio thread reads it; the main thread
replaces whole entries, never changes one.")

;;; Building sound effects from data.

(defun sound-setting (value name low high)
  "VALUE, a number, rounded to an integer from LOW to HIGH; NAME says which setting it is."
  (unless (realp value)
    (error (msg :sound-setting-not-number name value)))
  (max low (min high (round value))))

(defun effect-number (effect)
  (cond ((realp effect) (sound-setting effect :effect 0 7))
        ((null effect) 0)
        (t (or (position effect *effects*) (error (msg :not-an-effect effect (coerce *effects* 'list)))))))

(defun note-from-data (spec)
  "A note from (pitch waveform volume effect); pitch is a number, a note name or - for a rest."
  (destructuring-bind (pitch &optional (waveform 2) (volume 5) (effect 0)) (if (listp spec) spec (list spec))
    (make-sfx-note (cond ((integerp pitch) (max 0 (min (1- +pitches+) pitch)))
                     ((member pitch '(nil -)) nil)
                     (t (note-pitch pitch)))
               (waveform-number waveform)
               (sound-setting volume :volume 0 7)
               (effect-number effect))))

(defun make-sfx (&key (id 0) name (speed 8) loop notes preview)
  "A sound effect from note specs (see NOTE-FROM-DATA); LOOP is (start end).
Rests are added up to a loop end past the last note, as the editor does."
  (multiple-value-bind (start end) (loop-points loop)
    (%make-sfx :id id :name name :preview preview
               :speed (sound-setting speed :speed 1 255)
               :samples-per-note (round (* (sound-setting speed :speed 1 255) +sample-rate+)
                                        +ticks-per-second+)
               :loop-start start
               :loop-end end
               :notes (pad-with-rests (notes-from-data notes) end))))

(defun true-list-p (object)
  "True if OBJECT is a proper list."
  (and (listp object) (handler-case (list-length object) (type-error () nil)) t))

(defun loop-points (loop)
  "The loop start and end LOOP, a list (start end), gives, each 0 to 32."
  (unless (and (true-list-p loop) (<= (length loop) 2))
    (error (msg :bad-sfx-loop loop)))
  (values (sound-setting (or (first loop) 0) :loop 0 +sfx-notes+)
          (sound-setting (or (second loop) 0) :loop 0 +sfx-notes+)))

(defun pad-with-rests (notes length)
  "NOTES, a simple-vector, with rests added to make it at least LENGTH long."
  (if (>= (length notes) length)
      notes
      (let ((padded (make-array length :initial-element (make-sfx-note nil 2 5 0))))
        (replace padded notes))))

(defun notes-from-data (specs)
  "At most 32 notes from SPECS, as a simple-vector."
  (unless (true-list-p specs)
    (error (msg :bad-sfx-notes specs)))
  (let ((kept (subseq specs 0 (min +sfx-notes+ (length specs)))))
    (coerce (mapcar #'note-from-data kept) 'simple-vector)))

(defun sfx-from-data (plist)
  "A sound effect from the plist a cart stores."
  (destructuring-bind (&key (id 0) name (speed 8) loop notes &allow-other-keys) plist
    (make-sfx :id id :name name :speed speed :loop loop :notes notes)))

(defun note-to-data (note)
  (list (sfx-note-pitch note) (aref *waveforms* (min 6 (sfx-note-waveform note)))
        (sfx-note-volume note) (aref *effects* (sfx-note-effect note))))

(defun sfx-to-data (sfx)
  "The plist a cart stores for SFX."
  (list :id (sfx-id sfx) :name (sfx-name sfx) :speed (sfx-speed sfx)
        :loop (list (sfx-loop-start sfx) (sfx-loop-end sfx))
        :notes (map 'list #'note-to-data (sfx-notes sfx))))

(defun install-sfx (sfx)
  "Store SFX in the bank under its id, replacing the one there (an atomic store)."
  (setf (svref *sfx-bank* (sfx-id sfx)) sfx))

(defun find-sfx (designator)
  "The sound effect DESIGNATOR names: a number, or the name it was given."
  (if (integerp designator)
      (and (< -1 designator +sfx-count+) (svref *sfx-bank* designator))
      (find designator *sfx-bank*
            :key (lambda (sfx) (and sfx (sfx-name sfx)))
            :test #'same-name-p)))

(defun resolve-sfx (id)
  (or (find-sfx id)
      (error (msg :no-such-sfx id))))

(defun same-name-p (a b)
  (and b (string-equal (string a) (string b))))

(defun install-cart-sfx (data)
  "Fill the bank from a cart's list of sound effect plists."
  (fill *sfx-bank* nil)
  (dolist (plist data)
    (install-sfx (sfx-from-data plist))))

;;; Playing: a player steps through one sound effect on one channel.

(defstruct sfx-player
  (sfx nil)
  (index 0 :type fixnum)                  ; the note playing
  (elapsed 0 :type fixnum)                ; samples into it
  (loop t)                                ; follow the sound effect's loop points
  (previous-pitch nil))

(declaim (inline samples-per-note))
(defun samples-per-note (sfx)
  "Samples each note of SFX lasts, kept in the sound effect, which never changes."
  (sfx-samples-per-note sfx))

(defun sfx-empty-p (sfx)
  "True if SFX has no notes, so playing it plays nothing."
  (zerop (length (sfx-notes sfx))))

(defun start-player (player sfx &key (loop t))
  "Start PLAYER on SFX from its first note; a sound effect with no notes stops it."
  (when (sfx-empty-p sfx)
    (return-from start-player (stop-player player)))
  (setf (sfx-player-sfx player) sfx
        (sfx-player-index player) 0
        (sfx-player-elapsed player) 0
        (sfx-player-loop player) loop
        (sfx-player-previous-pitch player) nil)
  player)

(defun stop-player (player)
  (setf (sfx-player-sfx player) nil)
  player)

(defun sfx-player-playing-p (player)
  (not (null (sfx-player-sfx player))))

(defun loops-p (sfx)
  (> (sfx-loop-end sfx) (sfx-loop-start sfx)))

(defun next-note-index (player)
  "The note after the current one, following the loop; nil at the end. LOOP
is t to follow the loop points, :all to also repeat a sound effect without
them, nil to play straight through."
  (let* ((sfx (sfx-player-sfx player))
         (mode (sfx-player-loop player))
         (next (1+ (sfx-player-index player))))
    (cond ((and mode (loops-p sfx) (>= next (sfx-loop-end sfx)))
           (loop-back player (sfx-loop-start sfx)))
          ((< next (length (sfx-notes sfx))) next)
          ((eq mode :all) (loop-back player 0))
          (t nil))))

(defun loop-back (player index)
  "Go back to INDEX for another time round, taking up the sound effect's
newest version from the bank; nil if it no longer has that note."
  (let* ((old (sfx-player-sfx player))
         (new (or (svref *sfx-bank* (sfx-id old)) old)))
    (setf (sfx-player-sfx player) new)
    (and (< index (length (sfx-notes new))) index)))

(defun advance-player (player samples)
  "Move PLAYER on by SAMPLES, to the following notes when they end."
  (incf (sfx-player-elapsed player) samples)
  (loop while (and (sfx-player-sfx player)
                   (>= (sfx-player-elapsed player) (samples-per-note (sfx-player-sfx player))))
        do (let ((note (current-note player)))
             (decf (sfx-player-elapsed player) (samples-per-note (sfx-player-sfx player)))
             (when (sfx-note-pitch note)
               (setf (sfx-player-previous-pitch player) (sfx-note-pitch note)))
             (let ((next (next-note-index player)))
               (if next
                   (setf (sfx-player-index player) next)
                   (stop-player player))))))

(defun current-note (player)
  (svref (sfx-notes (sfx-player-sfx player)) (sfx-player-index player)))

(defun refresh-player (player id sfx)
  "If PLAYER plays sound effect ID, let it go on with SFX, the new version
(nil if it is gone), from the same note: an edit is heard at once."
  (let ((old (sfx-player-sfx player)))
    (when (and old (not (sfx-preview old)) (= (sfx-id old) id))
      (let ((count (if sfx (length (sfx-notes sfx)) 0))
            (mode (sfx-player-loop player)))
        (cond ((zerop count) (stop-player player))
              ((< (sfx-player-index player) count) (setf (sfx-player-sfx player) sfx))
              ((or (eq mode :all) (and mode (loops-p sfx)))
               (setf (sfx-player-sfx player) sfx
                     (sfx-player-index player) (round-start sfx)
                     (sfx-player-elapsed player) 0))
              (t (stop-player player)))))))

(defun round-start (sfx)
  "Where another time round SFX starts: its loop start, or its first note."
  (let ((start (sfx-loop-start sfx)))
    (if (and (loops-p sfx) (< start (length (sfx-notes sfx)))) start 0)))

;;; Effects: the pitch and volume of a note at a point in it.

(defun note-progress (player)
  "How far into its note PLAYER is, from 0 to 1."
  (/ (float (sfx-player-elapsed player)) (samples-per-note (sfx-player-sfx player))))

(defun arpeggio-pitch (player ticks-per-step)
  "The pitch of the note in the group of four that an arpeggio has reached."
  (let* ((notes (sfx-notes (sfx-player-sfx player)))
         (index (sfx-player-index player))
         (group (- index (mod index 4)))
         (tick (elapsed-ticks player))
         (step (mod (floor tick ticks-per-step) 4))
         (reached (min (1- (length notes)) (+ group step))))
    (or (sfx-note-pitch (svref notes reached)) (sfx-note-pitch (current-note player)))))

(defun elapsed-ticks (player)
  "Whole ticks since PLAYER's note began."
  (floor (* (sfx-player-elapsed player) +ticks-per-second+) +sample-rate+))

(defconstant +single-pi+ (coerce pi 'single-float)
  "Pi as a single float, so the audio thread makes no double floats (item 166).")

(defun vibrato-offset (seconds)
  "Semitones of vibrato SECONDS into a note: 0.4 either way, 7 times a second."
  (let ((angle (* 2 +single-pi+ 7 (coerce seconds 'single-float))))
    (* 0.4 (sin angle))))

(defun effect-pitch (player note)
  "The pitch (fractional) NOTE has now, after its effect."
  (let ((pitch (sfx-note-pitch note))
        (progress (note-progress player)))
    (case (sfx-note-effect note)
      (1 (let ((from (or (sfx-player-previous-pitch player) pitch)))
           (+ from (* progress (- pitch from)))))
      (2 (let ((seconds (/ (float (sfx-player-elapsed player)) +sample-rate+)))
           (+ pitch (vibrato-offset seconds))))
      (6 (arpeggio-pitch player 4))
      (7 (arpeggio-pitch player 8))
      (t pitch))))

(defun effect-frequency (player note)
  (let ((frequency (pitch-frequency (effect-pitch player note))))
    (if (= (sfx-note-effect note) 3)
        (* frequency (- 1.0 (note-progress player)))
        frequency)))

(defun effect-volume (player note)
  "The volume (0.0-1.0) NOTE has now, after a fade."
  (let ((volume (volume-level (sfx-note-volume note))))
    (case (sfx-note-effect note)
      (4 (* volume (note-progress player)))
      (5 (* volume (- 1.0 (note-progress player))))
      (t volume))))

(defun update-voice (player voice &optional (gain 1.0))
  "Set VOICE to what PLAYER's current note sounds like now, scaled by GAIN."
  (if (sfx-player-playing-p player)
      (let ((note (current-note player)))
        (if (and (sfx-note-pitch note) (plusp (sfx-note-volume note)))
            (set-voice voice (sfx-note-waveform note) (effect-frequency player note)
                       (* gain (effect-volume player note)))
            (silence-voice voice)))
      (silence-voice voice)))

;;; Rendering a set of channels.

(defstruct (mixer (:constructor make-mixer ()))
  (voices (make-voices))
  (players (let ((players (make-array +channels+)))
             (dotimes (i +channels+ players) (setf (aref players i) (make-sfx-player))))))

(defun mixer-player (mixer channel)
  (aref (mixer-players mixer) channel))

(defun update-voices (mixer samples gains)
  "Set each voice from its player, then move the players on by SAMPLES."
  (loop for player across (mixer-players mixer)
        for voice across (mixer-voices mixer)
        for channel from 0
        do (update-voice player voice (if gains (aref gains channel) 1.0))
           (when (sfx-player-playing-p player)
             (advance-player player samples))))

(defun render-mixer (mixer buffer &key (start 0) (end (length buffer)) gains before-chunk)
  "Render the mixer's channels into BUFFER from START to END, updating the
voices from the players every *CONTROL-SAMPLES* samples. GAINS scales each
channel; BEFORE-CHUNK, if given, is called with each chunk's length first."
  (loop for from = start then to
        for to = (min end (+ from *control-samples*))
        while (< from end)
        do (when before-chunk (funcall before-chunk (- to from)))
           (update-voices mixer (- to from) gains)
           (render-voices (mixer-voices mixer) buffer :start from :end to))
  buffer)
