(in-package #:clonsol.runtime)

;;; The audio state and its commands, rendering, and the game's sound API
;;; (design.md, "Audio model"). Pure Lisp: the console's audio thread
;;; (audio.lisp) renders from it into the audio device's queue, and the browser's player
;;; renders one frame's samples at a time from it.

(defparameter *audio-block* 512 "Samples rendered at a time; the audio state's buffers have this length.")

(defstruct (audio-state (:conc-name audio-))
  (mixer (make-mixer))
  (paused nil)
  (started (make-array +channels+ :initial-element 0))   ; when each channel's sound began
  (clock 0)                                              ; commands handled so far
  (song (make-song-state))                               ; the music playing
  (gains (make-array +channels+ :element-type 'single-float :initial-element 1.0))
  (buffer (make-sample-buffer *audio-block*) :type sample-buffer)
  (samples (make-array *audio-block* :element-type '(signed-byte 16)))
  (errors 0)
  (music-stepper nil)                                    ; STEP-MUSIC for this state, made once
  (muted '())                                            ; music channels kept silent (editor)
  (music-sent 0 :type fixnum)                            ; :music commands sent (main thread)
  (music-handled 0 :type fixnum))                        ; :music commands applied (audio thread)

(defvar *audio-state* (make-audio-state)
  "The state the audio thread renders from. Without an audio thread, commands
change it directly, so it can be rendered and inspected in tests.")
(defvar *audio-send* nil
  "A function that hands a command to the audio thread, while there is one
(audio.lisp); nil applies commands at once, as the browser's player does.")

;;; Commands: lists like (:sfx sfx channel loop), applied by the audio thread.

(defun audio-reserved (state)
  "The channels music holds."
  (song-channels (audio-song state)))

(defun music-holds-channel-p (channel &optional (state *audio-state*))
  "True while music plays and holds CHANNEL: the editors then leave the
channel alone rather than cut the song (item 066)."
  (let ((song (audio-song state)))
    (and (song-pattern song) (member channel (song-channels song)) t)))

(defun free-channel (state)
  "The first channel that is free and not held by music, else the one of
those whose sound began longest ago; when music holds them all, one to
borrow from it (CHANNEL-TO-BORROW). Runs on the audio thread, so it makes
no garbage."
  (let ((players (mixer-players (audio-mixer state)))
        (started (audio-started state))
        (reserved (audio-reserved state))
        (oldest nil))
    (dotimes (channel +channels+ (or oldest (channel-to-borrow state)))
      (unless (member channel reserved)
        (unless (sfx-player-playing-p (aref players channel))
          (return channel))
        (when (or (null oldest) (< (aref started channel) (aref started oldest)))
          (setf oldest channel))))))

(defun channel-to-borrow (state)
  "The channel a sound effect takes from the song when the song holds every
channel, so that it is heard (item 193): one the pattern playing leaves
silent or that is lent already (the first of those that plays nothing, else
the one whose sound began longest ago), else the song's highest channel.
The song takes the channel back when the sound effect has ended (music.lisp)."
  (let* ((song (audio-song state))
         (pattern (song-pattern song))
         (lent (song-lent song))
         (players (mixer-players (audio-mixer state)))
         (started (audio-started state))
         (spare nil)
         (highest nil))
    (dolist (channel (song-channels song) (or spare highest))
      (when (or (null highest) (> channel highest))
        (setf highest channel))
      (when (or (svref lent channel) (null pattern) (null (slot-sfx pattern channel)))
        (unless (sfx-player-playing-p (aref players channel))
          (return channel))
        (when (or (null spare) (< (aref started channel) (aref started spare)))
          (setf spare channel))))))

(defun play-command (state sfx channel loop)
  "Play SFX on CHANNEL, or a free one; a sound effect with no notes is
nothing to play. On a channel music holds it is a borrower: the song has
the channel back when it has ended."
  (let ((channel (and (not (sfx-empty-p sfx)) (or channel (free-channel state)))))
    (when channel
      (when (music-holds-channel-p channel state)
        (setf (svref (song-lent (audio-song state)) channel) t))
      (start-player (mixer-player (audio-mixer state) channel) sfx :loop loop)
      (setf (aref (audio-started state) channel) (incf (audio-clock state))))))

(defun stop-command (state channel)
  (let ((players (mixer-players (audio-mixer state))))
    (if channel
        (stop-player (aref players channel))
        (map nil #'stop-player players))))

(defun apply-audio-command (state command)
  "Change STATE as COMMAND says."
  (destructuring-bind (kind &rest arguments) command
    (ecase kind
      (:sfx (destructuring-bind (sfx channel loop) arguments
              (play-command state sfx channel loop)))
      (:stop (stop-command state (first arguments)))
      (:refresh (destructuring-bind (id sfx) arguments
                  (map nil (lambda (player) (refresh-player player id sfx))
                       (mixer-players (audio-mixer state)))))
      (:music (destructuring-bind (pattern channels fade &optional (into 0)) arguments
                (setf (audio-muted state) '())
                (play-song (audio-song state) (audio-mixer state) pattern channels fade into)
                (incf (audio-music-handled state))))
      (:mute (setf (audio-muted state) (copy-list (first arguments))))
      (:music-stop (fade-out-song (audio-song state) (audio-mixer state) (first arguments)))
      (:pause (setf (audio-paused state) t))
      (:resume (setf (audio-paused state) nil)))))

(defun pause-audio () (audio-command :pause))
(defun resume-audio () (audio-command :resume))

(defun audio-command (&rest command)
  "Send COMMAND to the audio thread, or apply it at once when there is none."
  (critical-section
    (when (eq (first command) :music)
      (incf (audio-music-sent *audio-state*)))
    (let ((send *audio-send*))
      (if send
          (funcall send command)
          (apply-audio-command *audio-state* command))))
  nil)

;;; Whether music has ended. Between sending :music and the audio thread
;;; applying it (up to *audio-wake* later), and while PLAY-SONG swaps one
;;; song for the next, the song has no pattern: an editor that took that
;;; for the end would stop showing where the music plays while it plays on.

(defun music-pending-p (&optional (state *audio-state*))
  "True while a :music command sent has not been applied yet."
  (/= (audio-music-sent state) (audio-music-handled state)))

(defun music-ended-p (&optional (state *audio-state*))
  "True when no music plays and none is on its way to the audio thread."
  (and (null (song-pattern (audio-song state))) (not (music-pending-p state))))

;;; Where the sound is, for the editors (item 164): they ask here, and do
;;; not read the mixer's players or the song themselves. Read on the main
;;; thread while the audio thread changes them, so a value may be a block
;;; old; the editors only show it.

(defun playing-position (channel &optional (state *audio-state*))
  "What CHANNEL plays: the id of its sound effect, the note playing and how
far into that note (from 0 to 1); nil while it plays nothing."
  (let* ((player (aref (mixer-players (audio-mixer state)) channel))
         (sfx (sfx-player-sfx player)))
    (when sfx
      (values (sfx-id sfx) (sfx-player-index player)
              (min 1 (/ (sfx-player-elapsed player) (max 1 (samples-per-note sfx))))))))

(defun playing-pattern (&optional (state *audio-state*))
  "The id of the pattern the music plays and how many samples into it the
music is; nil while none plays."
  (let* ((song (audio-song state))
         (pattern (song-pattern song)))
    (and pattern (values (pattern-id pattern) (song-elapsed song)))))

;;; Rendering.

(defun render-audio-block (state)
  "Render the next block of STATE's channels as signed 16-bit samples."
  (let ((buffer (audio-buffer state)))
    (if (audio-paused state)
        (fill buffer 0.0)
        (render-mixer (audio-mixer state) buffer
                      :gains (audio-gains state)
                      :before-chunk (or (audio-music-stepper state)
                                        (setf (audio-music-stepper state)
                                              (lambda (samples) (step-music state samples))))))
    (float->s16 buffer (audio-samples state))))

(defun step-music (state samples)
  "Move the song on and set the music channels' gain to its fade; a channel
a sound effect has borrowed plays at full gain, muted or not."
  (let ((song (audio-song state))
        (gains (audio-gains state)))
    (step-song song (audio-mixer state) samples)
    (fill gains 1.0)
    (dolist (channel (song-channels song))
      (unless (svref (song-lent song) channel)
        (setf (aref gains channel)
              (if (member channel (audio-muted state)) 0.0 (song-gain song)))))))

(defun render-safely (state)
  "Render a block; if the data is broken, silence everything rather than stop the thread."
  (handler-case (render-audio-block state)
    (error ()
      (incf (audio-errors state))
      (stop-command state nil)
      (fill (audio-samples state) 0)
      (audio-samples state))))

;;; The game API.

(defun sfx (id &key channel loop)
  "Play sound effect ID (a number 0-63 or the name it was given) on CHANNEL
(0-3), or on the first free channel; if music plays on all four, it borrows
one from the music while it lasts. With LOOP, it repeats between its loop points."
  (safe-point)
  (let ((sfx (resolve-sfx id)))
    (when (and channel (not (and (integerp channel) (< -1 channel +channels+))))
      (error (msg :no-such-channel channel)))
    (audio-command :sfx sfx channel (if loop :all t))))

(defun sfx-stop (&optional channel)
  "Stop the sound effect on CHANNEL, or on every channel."
  (when (and channel (not (channel-number-p channel)))
    (error (msg :no-such-channel channel)))
  (audio-command :stop channel))

(defun channel-number-p (channel)
  (and (integerp channel) (< -1 channel +channels+)))

(defun check-channels (channels)
  (unless (and (listp channels) (every #'channel-number-p channels))
    (error (msg :no-such-channel channels)))
  channels)

(defun music (id &key (fade 0) (channels '(0 1 2 3)))
  "Play the song starting at pattern ID (or the song called ID) on CHANNELS,
fading in over FADE milliseconds. Sound effects use the other channels
while it plays, or borrow one of the music's when it has them all."
  (safe-point)
  (let* ((start (if (integerp id) id (song-start id)))
         (pattern (and start (< -1 start +pattern-count+) (svref *pattern-bank* start))))
    (when (pattern-empty-p pattern)
      (error (msg :no-such-pattern id)))
    (audio-command :music pattern (check-channels channels) (max 0 fade))))

(defun music-stop (&key (fade 0))
  "Stop the music, fading out over FADE milliseconds."
  (audio-command :music-stop (max 0 fade)))
