(in-package #:clonsol.runtime)

;;; Music (design.md, "Audio model"): 64 patterns, each with a sound effect
;;; (or nothing) for each of the four channels and flags :loop-start,
;;; :loop-end and :stop. A song is the patterns played in order from the
;;; one it starts at. Patterns are immutable, like sound effects.

(defconstant +pattern-count+ 64)

(defstruct (pattern (:constructor %make-pattern))
  (id 0 :read-only t)
  (slots #(nil nil nil nil) :read-only t)     ; sound effect ids per channel
  (flags '() :read-only t))

(defvar *pattern-bank* (make-array +pattern-count+ :initial-element nil)
  "The music patterns by number; replaced whole, never changed.")

(defun make-pattern (&key (id 0) channels flags)
  "A pattern playing CHANNELS, a list of four sound effect ids or nils."
  (let ((slots (subseq (append channels (list nil nil nil nil)) 0 +channels+)))
    (%make-pattern :id id
                   :slots (coerce slots 'simple-vector)
                   :flags (intersection flags '(:loop-start :loop-end :stop)))))

(defun pattern-from-data (plist)
  (destructuring-bind (&key (id 0) channels flags &allow-other-keys) plist
    (make-pattern :id id :channels channels :flags flags)))

(defun pattern-to-data (pattern)
  (list :id (pattern-id pattern) :channels (coerce (pattern-slots pattern) 'list)
        :flags (pattern-flags pattern)))

(defun install-pattern (pattern)
  (setf (svref *pattern-bank* (pattern-id pattern)) pattern))

(defun install-cart-music (data)
  (fill *pattern-bank* nil)
  (dolist (plist data)
    (install-pattern (pattern-from-data plist))))

(defun pattern-empty-p (pattern)
  (or (null pattern) (every #'null (pattern-slots pattern))))

;;; Playing music: which pattern, how far into it, and the fade.

(defstruct (song-state (:conc-name song-))
  (pattern nil)                   ; the pattern playing, or nil
  (channels '())                  ; the channels music may use
  (elapsed 0 :type fixnum)        ; samples into the pattern
  (length 0 :type fixnum)         ; samples the pattern lasts
  (gain 1.0 :type single-float)
  (fade-step 0.0 :type single-float)
  (stop-when-silent nil)
  (lent (make-array +channels+ :initial-element nil) :type simple-vector)) ; true: borrowed by a sound effect

(defun slot-sfx (pattern channel)
  "The sound effect PATTERN plays on CHANNEL; nil for none or one with no notes."
  (let* ((id (svref (pattern-slots pattern) channel))
         (sfx (and id (< -1 id +sfx-count+) (svref *sfx-bank* id))))
    (and sfx (not (sfx-empty-p sfx)) sfx)))

(defun sfx-length (sfx)
  (* (length (sfx-notes sfx)) (samples-per-note sfx)))

(defun pattern-length (pattern channels)
  "How long PATTERN lasts on CHANNELS: until its first non-looping sound
effect ends, or, if all loop, until the longest has played through once."
  (let* ((sfxs (remove nil (mapcar (lambda (channel) (slot-sfx pattern channel)) channels)))
         (straight (remove-if #'loops-p sfxs)))
    (cond (straight (reduce #'min straight :key #'sfx-length))
          (sfxs (reduce #'max sfxs :key #'sfx-length))
          (t 0))))

;;; Borrowed channels. A game's sound effect that finds every channel held
;;; by the song borrows one of the song's (CHANNEL-TO-BORROW in
;;; audio-mix.lisp) for as long as it lasts. The song goes on counting, and
;;; when the sound effect has ended the channel plays its part again, from
;;; where the pattern then is.

(defun lent-p (song mixer channel)
  "True while a sound effect that borrowed CHANNEL from SONG still plays;
when it has ended, the channel is the song's again."
  (let ((lent (song-lent song)))
    (and (svref lent channel)
         (or (sfx-player-playing-p (mixer-player mixer channel))
             (setf (svref lent channel) nil)))))

(defun start-slot (song mixer channel)
  "Start what the song's pattern plays on CHANNEL (nothing, for an empty
slot) from where the pattern is."
  (let ((sfx (slot-sfx (song-pattern song) channel))
        (player (mixer-player mixer channel))
        (into (song-elapsed song)))
    (cond ((null sfx) (stop-player player))
          (t (start-player player sfx :loop t)
             (when (plusp into) (advance-player player into))))))

(defun take-back-channels (song mixer)
  "Give each channel whose borrower has ended back to the song."
  (let ((lent (song-lent song)))
    (dolist (channel (song-channels song))
      (when (and (svref lent channel) (not (lent-p song mixer channel)))
        (start-slot song mixer channel)))))

(defun start-pattern (song mixer pattern)
  "Start PATTERN on the song's channels; a channel a sound effect has
borrowed joins when that has ended."
  (setf (song-pattern song) pattern
        (song-elapsed song) 0
        (song-length song) (pattern-length pattern (song-channels song)))
  (dolist (channel (song-channels song))
    (unless (lent-p song mixer channel)
      (start-slot song mixer channel))))

(defun loop-start-before (id)
  "The nearest pattern at or before ID marked :loop-start, else ID itself."
  (loop for i from id downto 0
        for pattern = (svref *pattern-bank* i)
        when (and pattern (member :loop-start (pattern-flags pattern)))
          return pattern
        finally (return (svref *pattern-bank* id))))

(defun next-pattern (pattern)
  "The pattern after PATTERN in its song, or nil when the song ends."
  (let ((flags (pattern-flags pattern))
        (id (pattern-id pattern)))
    (cond ((member :loop-end flags) (loop-start-before id))
          ((member :stop flags) nil)
          ((< (1+ id) +pattern-count+)
           (let ((next (svref *pattern-bank* (1+ id))))
             (unless (pattern-empty-p next) next)))
          (t nil))))

(defun stop-song (song mixer)
  "Stop the song and let go of its channels; a sound effect on a channel it
borrowed plays on."
  (dolist (channel (song-channels song))
    (unless (lent-p song mixer channel)
      (stop-player (mixer-player mixer channel))))
  (fill (song-lent song) nil)
  (setf (song-pattern song) nil
        (song-channels song) '()
        (song-stop-when-silent song) nil))

(defun fade-song (song samples mixer)
  "Move the fade on by SAMPLES; a finished fade-out stops the song."
  (let ((gain (+ (song-gain song) (* samples (song-fade-step song)))))
    (setf (song-gain song) (max 0.0 (min 1.0 gain)))
    (when (and (song-stop-when-silent song) (<= gain 0.0))
      (stop-song song mixer))))

(defun step-song (song mixer samples)
  "Move the song on by SAMPLES, starting the next pattern when one ends."
  (when (song-pattern song)
    (fade-song song samples mixer)
    (when (song-pattern song)
      (incf (song-elapsed song) samples)
      (if (>= (song-elapsed song) (song-length song))
          (let ((next (next-pattern (song-pattern song))))
            (if next
                (start-pattern song mixer next)
                (stop-song song mixer)))
          (take-back-channels song mixer)))))

(defun fade-step-for (milliseconds)
  "The gain change per sample for a fade over MILLISECONDS (instant for 0)."
  (if (plusp milliseconds)
      (/ 1.0 (* milliseconds (/ +sample-rate+ 1000.0)))
      1.0))

(defun play-song (song mixer pattern channels fade &optional (into 0))
  "Play the song from PATTERN on CHANNELS, fading in over FADE milliseconds,
starting INTO samples into the pattern (the sheet music editor plays from a
bar in the middle of one)."
  (stop-song song mixer)
  (setf (song-channels song) (copy-list channels)
        (song-gain song) (if (plusp fade) 0.0 1.0)
        (song-fade-step song) (fade-step-for fade))
  (start-pattern song mixer pattern)
  (when (< 0 into (song-length song))
    (setf (song-elapsed song) into)
    (dolist (channel channels)
      (let ((player (mixer-player mixer channel)))
        (when (sfx-player-playing-p player)
          (advance-player player into))))))

(defun fade-out-song (song mixer fade)
  (if (plusp fade)
      (setf (song-fade-step song) (- (fade-step-for fade))
            (song-stop-when-silent song) t)
      (stop-song song mixer)))

;;; Music as Lisp data (item 019): melodies are lists of note symbols, made
;;; and changed with ordinary list functions, and turned into sound effects
;;; and songs by SOUND and SONG (or DEFSFX and DEFSONG for literal ones).

(defvar *songs* '() "Songs by name: (name first-pattern count).")

;;; Sound effects and patterns made by code are remembered, so running the
;;; cart, which fills the banks from the cart's data files, can put them back.

(defvar *code-sfx* '() "Sound effects made by SOUND or DEFSFX since the cart was opened.")
(defvar *code-patterns* '() "Patterns made by SONG or DEFSONG since the cart was opened.")

(defun remember-code-sfx (sfx)
  (let ((others (remove (sfx-id sfx) *code-sfx* :key #'sfx-id)))
    (setf *code-sfx* (cons sfx others))))

(defun remember-code-pattern (pattern)
  (let ((others (remove (pattern-id pattern) *code-patterns* :key #'pattern-id)))
    (setf *code-patterns* (cons pattern others))))

(defun forget-code-music ()
  "Forget the music code made: another cart, or the same one afresh, is being loaded."
  (setf *code-sfx* '() *code-patterns* '() *songs* '()))

(defun reinstall-code-music ()
  "Put the sound effects and patterns made by code back in the banks."
  (dolist (sfx (reverse *code-sfx*)) (install-sfx sfx))
  (dolist (pattern (reverse *code-patterns*)) (install-pattern pattern)))

(defun named-id (bank name key)
  "The id of the entry in BANK whose name (by KEY) is NAME, or nil."
  (position-if (lambda (entry) (and entry (same-name-p name (funcall key entry)))) bank))

(defun free-sfx-id (name)
  "The id NAME already has, else the highest free one (low ids are left for the editor)."
  (or (named-id *sfx-bank* name #'sfx-name)
      (position nil *sfx-bank* :from-end t)
      (error (msg :sfx-bank-full))))

(defun note-spec (note wave volume effect)
  "A note spec from NOTE, a note symbol, number or - , or a list (note . settings)."
  (if (consp note)
      (destructuring-bind (pitch &key (wave wave) (volume volume) (effect effect))
          (note-with-options note)
        (list pitch wave volume effect))
      (list note wave volume effect)))

(defun note-with-options (note)
  "NOTE, a list (note . options), if its options are :wave, :volume and :effect with values."
  (let ((options (rest note)))
    (unless (and (true-list-p options) (evenp (length options))
                 (loop for key in options by #'cddr always (member key '(:wave :volume :effect))))
      (error (msg :bad-note-options note)))
    note))


(defun sound (name notes &key id (speed 8) loop (wave :square) (volume 5) (effect :none))
  "Make NOTES (a list of notes like c4, eb4 or - for a rest, or (c4 :wave :sine
:volume 7 :effect :slide)) the sound effect NAME and return its id. Defining
NAME again replaces it; a playing loop changes at its next round. LOOP t
loops the whole sound effect, or give (start end)."
  (let* ((id (or id (free-sfx-id name)))
         (specs (mapcar (lambda (note) (note-spec note wave volume effect)) notes))
         (loop (if (eq loop t) (list 0 (min +sfx-notes+ (length specs))) loop)))
    (remember-code-sfx (install-sfx (make-sfx :id id :name name :speed speed :loop loop :notes specs)))
    id))

(defun quoted-options (options)
  "OPTIONS, a plist written out in a definition, with each value quoted."
  (loop for (key value) on options by #'cddr
        append (list key `',value)))

(defmacro defsfx (name (&rest options) &rest notes)
  "Define the sound effect NAME from the notes written out, with OPTIONS as for SOUND."
  `(sound ',name ',notes ,@(quoted-options options)))

(defun free-pattern-block (name count)
  "The first of COUNT free pattern ids in a row, from the top; a song's own ids count as free."
  (let* ((own (cdr (assoc name *songs* :test #'same-name-p)))
         (own-start (if own (first own) 0))
         (own-end (if own (+ own-start (second own)) 0)))
    (flet ((free-p (id)
             (or (null (svref *pattern-bank* id))
                 (<= own-start id (1- own-end)))))
      (or (loop for start from (- +pattern-count+ count) downto 0
                when (loop for id from start below (+ start count) always (free-p id))
                  return start)
          (error (msg :pattern-bank-full))))))

(defun pattern-flags-at (index count loop)
  (append (and loop (= index 0) '(:loop-start))
          (and (= index (1- count)) (list (if loop :loop-end :stop)))))

(defun channel-ids (channels)
  "Sound effect names or ids for the channels of one pattern, as ids."
  (mapcar (lambda (sfx) (and sfx (sfx-id (resolve-sfx sfx)))) channels))

(defun song (name patterns &key (loop t))
  "Make PATTERNS, a list of lists of up to four sound effect names (one per
channel, nil for none), the song NAME; with LOOP it starts over at the end.
Returns the first pattern's id; play it with (music 'name)."
  (let* ((count (length patterns))
         (start (free-pattern-block name count))
         (resolved (mapcar #'channel-ids patterns)))  ; every pattern, before any is installed
    (loop for channels in resolved
          for index from 0
          do (let ((pattern (make-pattern :id (+ start index)
                                          :channels channels
                                          :flags (pattern-flags-at index count loop))))
               (remember-code-pattern (install-pattern pattern))))
    (setf *songs* (cons (list name start count) (remove name *songs* :key #'first :test #'same-name-p)))
    start))

(defmacro defsong (name (&rest options) &rest patterns)
  "Define the song NAME from the patterns written out, with OPTIONS as for SONG."
  `(song ',name ',patterns ,@(quoted-options options)))

(defvar *score-songs* '()
  "Songs the open cart's sheet music makes (item 048): (name first-pattern count).")

(defun song-start (name)
  "The first pattern of the song called NAME, made by code or by sheet music, or nil."
  (second (or (assoc name *songs* :test #'same-name-p)
              (assoc name *score-songs* :test #'same-name-p))))

;;; List helpers: ordinary functions on lists of notes.

(defparameter *note-names* #("c" "cs" "d" "ds" "e" "f" "fs" "g" "gs" "a" "as" "b"))

(defun pitch-note (pitch)
  "The note symbol for PITCH, such as C4 or CS4."
  (multiple-value-bind (octave semitone) (floor pitch 12)
    (intern (string-upcase (format nil "~A~D" (aref *note-names* semitone) (+ octave 2))))))

(defun transpose-note (note semitones)
  (cond ((consp note) (cons (transpose-note (first note) semitones) (rest note)))
        ((member note '(nil -)) note)
        (t (let ((pitch (if (integerp note) note (note-pitch note))))
             (pitch-note (max 0 (min (1- +pitches+) (+ pitch semitones))))))))

(defun transpose (notes semitones)
  "NOTES moved SEMITONES up (or down, if negative)."
  (mapcar (lambda (note) (transpose-note note semitones)) notes))

(defun repeat-notes (notes times)
  "NOTES played TIMES times in a row."
  (loop repeat times append notes))

;;; Printing a sound effect as code.

(defun note-code (note)
  "NOTE as it would be written in DEFSFX."
  (let ((pitch (sfx-note-pitch note)))
    (if pitch (pitch-note pitch) '-)))

(defun sfx-code (designator)
  "The DEFSFX form that makes sound effect DESIGNATOR, as data."
  (let* ((sfx (resolve-sfx designator))
         (notes (coerce (sfx-notes sfx) 'list))
         (first (first notes)))
    `(defsfx ,(or (sfx-name sfx) (intern (format nil "LYD-~D" (sfx-id sfx))))
         (:id ,(sfx-id sfx) :speed ,(sfx-speed sfx)
          ,@(and (loops-p sfx) `(:loop (,(sfx-loop-start sfx) ,(sfx-loop-end sfx))))
          ,@(and first (sfx-note-settings first)))
       ,@(mapcar (lambda (note) (note-code-with-settings note first)) notes))))

(defun sfx-note-settings (note)
  (list :wave (aref *waveforms* (min 6 (sfx-note-waveform note)))
        :volume (sfx-note-volume note)
        :effect (aref *effects* (sfx-note-effect note))))

(defun note-code-with-settings (note first)
  "NOTE as code, with its settings written out where they differ from FIRST's."
  (let ((settings (sfx-note-settings note)))
    (if (equal settings (sfx-note-settings first))
        (note-code note)
        (list* (note-code note) settings))))
