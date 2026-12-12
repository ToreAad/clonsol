(in-package #:clonsol.console)

;;; The audio thread (design.md, "Audio model", "Output"). It keeps SDL's
;;; audio queue between 2048 and 4096 samples, rendering blocks of 512 from
;;; the sound effect bank. It reads data only and never calls user code;
;;; the main thread sends it commands through a mailbox.

(defparameter *audio-low-water* 2048 "Render more when fewer samples than this are queued.")
(defparameter *audio-high-water* 4096 "Render up to this many queued samples.")
(defparameter *audio-wake* 1/100 "Seconds the audio thread sleeps between checks.")

(defvar *audio-thread* nil)
(defvar *audio-running* nil "True while the audio thread should keep going.")
(defvar *audio-mailbox* (sb-concurrency:make-mailbox :name "clonsol audio"))

(defun send-to-audio-thread (command)
  (sb-concurrency:send-message *audio-mailbox* command))

(defvar *audio-tap* nil
  "A function the audio thread gives a copy of each block it renders, or nil:
the browser's second output (item 094). It must return at once.")
(defvar *audio-local* t
  "True if the computer plays the sound; false while only the browser does.")
(defvar *audio-silence* (make-array *audio-block* :element-type '(signed-byte 16) :initial-element 0))

(defun output-block (state)
  "Render the next block, give a copy to the tap, and return what the
computer plays: the block, or silence while only the browser plays."
  (let ((samples (render-safely state))
        (tap *audio-tap*))
    (when tap
      (ignore-errors (funcall tap (copy-seq samples))))
    (if *audio-local* samples *audio-silence*)))

(defun top-up-audio (state platform)
  "Queue blocks until the device holds at least the high-water mark, but no
more blocks than that mark holds: a lost device that reports nothing queued
must not keep the thread rendering (item 067)."
  (when (< (queued-audio-samples platform) *audio-low-water*)
    (loop repeat (ceiling *audio-high-water* *audio-block*)
          while (< (queued-audio-samples platform) *audio-high-water*)
          do (queue-audio (output-block state) :platform platform))))

(defun drain-audio-mailbox (state)
  (loop for command = (sb-concurrency:receive-message-no-hang *audio-mailbox*)
        while command
        do (ignore-errors (apply-audio-command state command))))

(defun audio-loop (state platform)
  (loop while *audio-running*
        do (drain-audio-mailbox state)
           (unless (audio-paused state)
             (top-up-audio state platform))
           (sleep *audio-wake*)))

(defun start-audio (&optional (platform *platform*))
  "Start the audio thread for PLATFORM's audio device, if it has one."
  (when (and platform (platform-audio-device platform) (null *audio-thread*))
    (let ((state *audio-state*))
      (setf *audio-running* t
            *audio-send* #'send-to-audio-thread
            *audio-thread* (sb-thread:make-thread (lambda () (with-sdl (audio-loop state platform)))
                                                  :name "clonsol audio")))))

(defun stop-audio ()
  "Stop the audio thread and empty the device's queue."
  (let ((thread *audio-thread*))
    (when thread
      (setf *audio-running* nil)
      (sb-thread:join-thread thread :default nil)
      (setf *audio-thread* nil
            *audio-send* nil)
      (when *platform* (clear-queued-audio)))))

(defun restart-audio (&optional (platform *platform*))
  "Reopen PLATFORM's audio device and restart the audio thread on it. What
plays carries on, since the audio state is kept."
  (stop-audio)
  (reopen-audio-device platform)
  (start-audio platform))

(defun restart-audio-if-needed (&optional (platform *platform*))
  "Restart the audio when an audio device came or went (item 067)."
  (when (and platform (platform-audio-stale platform))
    (restart-audio platform)))
