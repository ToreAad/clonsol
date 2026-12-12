(in-package #:clonsol-tests)

;;; The audio state, its commands and the game's sound API
;;; (src/audio-mix.lisp); without an audio thread, commands change the state
;;; at once. Backlog item 115.

(def-suite audio-mix-suite :in clonsol-suite)
(in-suite audio-mix-suite)

(defun playing-channels ()
  (loop for channel below clonsol::+channels+
        when (clonsol::sfx-player-playing-p
              (clonsol::mixer-player (clonsol::audio-mixer clonsol::*audio-state*) channel))
          collect channel))

(test sfx-takes-the-first-free-channel
  (with-test-audio
    (let ((clonsol::*audio-send* nil))
      (clonsol:sfx 0)
      (clonsol:sfx 1)
      (is (equal '(0 1) (playing-channels)))
      (clonsol:sfx 2 :channel 3)
      (is (equal '(0 1 3) (playing-channels)) "or the one asked for")
      (clonsol:sfx-stop 1)
      (is (equal '(0 3) (playing-channels)))
      (clonsol:sfx-stop)
      (is (null (playing-channels)) "no channel stops them all"))))

(test sound-mistakes-are-explained
  (with-test-audio
    (signals error (clonsol:sfx 40) "no sound effect 40")
    (signals error (clonsol:sfx 0 :channel 7) "no channel 7")))

(test commands-go-to-the-audio-thread-when-there-is-one
  (with-test-audio
    (let* ((sent '())
           (clonsol::*audio-send* (lambda (command) (push command sent))))
      (clonsol::pause-audio)
      (clonsol:sfx-stop)
      (is (equal '((:stop nil) (:pause)) sent))
      (is (not (clonsol::audio-paused clonsol::*audio-state*)) "the state is the thread's to change"))))

(test pause-and-resume
  (with-test-audio
    (let ((clonsol::*audio-send* nil))
      (clonsol::pause-audio)
      (is (clonsol::audio-paused clonsol::*audio-state*))
      (clonsol::resume-audio)
      (is (not (clonsol::audio-paused clonsol::*audio-state*))))))
