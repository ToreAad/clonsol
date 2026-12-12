(in-package #:clonsol-tests)

;;; The audio commands and thread. Without an audio thread, commands change
;;; *AUDIO-STATE* at once; with one, it renders to SDL's dummy device.

(def-suite audio-suite :in clonsol-suite)
(in-suite audio-suite)

(defmacro with-test-audio (&body body)
  "Run BODY with a fresh audio state and a bank holding test sound effects 0-5."
  `(let ((clonsol::*audio-state* (clonsol::make-audio-state))
         (clonsol::*audio-thread* nil)
         (clonsol::*sfx-bank* (make-array 64 :initial-element nil)))
     (dotimes (i 6)
       (clonsol::install-sfx (clonsol::make-sfx :id i :name (intern (format nil "LYD-~D" i))
                                                :speed 8 :notes (list (list (+ 24 i) :square 5)))))
     ,@body))

(defun channel-sfx-ids ()
  (map 'list (lambda (player)
               (let ((sfx (clonsol::sfx-player-sfx player))) (and sfx (clonsol::sfx-id sfx))))
       (clonsol::mixer-players (clonsol::audio-mixer clonsol::*audio-state*))))

(test sfx-takes-free-channels-then-the-oldest
  (with-test-audio
    (dotimes (i 4) (clonsol:sfx i))
    (is (equal '(0 1 2 3) (channel-sfx-ids)))
    (clonsol:sfx 4)
    (is (equal '(4 1 2 3) (channel-sfx-ids)) "the oldest sound gives way")
    (clonsol:sfx 5 :channel 2)
    (is (equal '(4 1 5 3) (channel-sfx-ids)))
    (clonsol:sfx-stop 1)
    (is (equal '(4 nil 5 3) (channel-sfx-ids)))
    (clonsol:sfx 'lyd-0)
    (is (equal '(4 0 5 3) (channel-sfx-ids)) "by name, on the free channel")
    (clonsol:sfx-stop)
    (is (equal '(nil nil nil nil) (channel-sfx-ids)))))

(test music-channels-are-left-alone
  (with-test-audio
    (setf (clonsol::song-channels (clonsol::audio-song clonsol::*audio-state*)) '(0 1))
    (dotimes (i 3) (clonsol:sfx i))
    (is (equal '(nil nil 2 1) (channel-sfx-ids)))))

(test bad-sound-effects-are-errors-in-the-callers-code
  (with-test-audio
    (signals error (clonsol:sfx 40))
    (signals error (clonsol:sfx 'finnes-ikke))
    (signals error (clonsol:sfx 0 :channel 7))))

(test rendering-blocks
  (with-test-audio
    (let ((silent (copy-seq (clonsol::render-audio-block clonsol::*audio-state*))))
      (is (every #'zerop silent)))
    (clonsol:sfx 0)
    (let ((sound (clonsol::render-audio-block clonsol::*audio-state*)))
      (is (> (reduce #'max sound) 1000)))
    (clonsol::pause-audio)
    (is (every #'zerop (clonsol::render-audio-block clonsol::*audio-state*)) "paused")
    (clonsol::resume-audio)
    (is (> (reduce #'max (clonsol::render-audio-block clonsol::*audio-state*)) 1000))))

(test a-looping-sound-takes-up-its-new-version-at-the-next-loop
  (with-test-audio
    (let ((old (clonsol::make-sfx :id 9 :speed 4 :loop '(0 2) :notes '((c4 :sine 5) (e4 :sine 5))))
          (new (clonsol::make-sfx :id 9 :speed 4 :loop '(0 2) :notes '((g4 :square 7) (c5 :square 7)))))
      (clonsol::install-sfx old)
      (clonsol:sfx 9 :channel 0)
      (let ((player (aref (clonsol::mixer-players (clonsol::audio-mixer clonsol::*audio-state*)) 0)))
        (clonsol::render-audio-block clonsol::*audio-state*)
        (clonsol::install-sfx new)
        (is (eq old (clonsol::sfx-player-sfx player)) "still the old one mid-loop")
        (dotimes (i 6) (clonsol::render-audio-block clonsol::*audio-state*))
        (is (eq new (clonsol::sfx-player-sfx player)) "the new one after the loop")
        (is (clonsol::sfx-player-playing-p player))))))

(test loop-the-whole-sound-effect
  (with-test-audio
    (clonsol:sfx 0 :channel 0 :loop t)
    (dotimes (i 20) (clonsol::render-audio-block clonsol::*audio-state*))
    (is (equal '(0 nil nil nil) (channel-sfx-ids)) "still playing")))

(test broken-data-silences-instead-of-stopping-the-thread
  (with-test-audio
    (let ((state clonsol::*audio-state*))
      (clonsol::start-player (clonsol::mixer-player (clonsol::audio-mixer state) 0)
                             (clonsol::%make-sfx :id 1 :notes (vector nil)))
      (finishes (clonsol::render-safely state))
      (is (= 1 (clonsol::audio-errors state)))
      (is (equal '(nil nil nil nil) (channel-sfx-ids))))))

(test the-audio-thread-keeps-the-device-fed-through-garbage-collection
  (with-headless-platform ()
    (with-test-audio
      (clonsol::start-audio)
      (unwind-protect
           (progn
             (clonsol::install-sfx (clonsol::make-sfx :id 7 :speed 4 :loop '(0 2)
                                                      :notes '((c4 :square 5) (g4 :square 5))))
             (clonsol:sfx 7)
             (sleep 0.2)
             (let ((lowest most-positive-fixnum))
               ;; Normal play makes garbage that young-generation collections
               ;; take care of; those must never empty the queue.
               (dotimes (i 20)
                 (make-list 200000)
                 (sb-ext:gc)
                 (setf lowest (min lowest (clonsol::queued-audio-samples)))
                 (sleep 0.02))
               (is (plusp lowest) "the queue never ran dry (lowest ~D)" lowest)
               (let ((start (get-internal-real-time)))
                 (sb-ext:gc :full t)
                 (format t "~&  a full collection took ~D ms; the queue holds ~D-~D ms~%"
                         (round (* 1000 (- (get-internal-real-time) start))
                                internal-time-units-per-second)
                         (round (* 1000 clonsol::*audio-low-water*) clonsol::+sample-rate+)
                         (round (* 1000 clonsol::*audio-high-water*) clonsol::+sample-rate+)))
               (is (<= (clonsol::queued-audio-samples) (+ clonsol::*audio-high-water* 512))))
             (is (sb-thread:thread-alive-p clonsol::*audio-thread*)))
        (clonsol::stop-audio))
      (is (null clonsol::*audio-thread*)))))

(test errors-in-user-code-stay-on-the-main-thread
  (with-headless-platform ()
    (with-test-audio
      (clonsol::start-audio)
      (unwind-protect
           (with-test-loop
             (let ((clonsol::*panel-chooser* (choose-named 'clonsol::stop-cart)))
               (define-test-cart-function update () (clonsol:sfx 0) (error "feil i spillet"))
               (clonsol::start-game '#:clonsol-test-cart)
               (steps 2)
               (is (eq :idle clonsol::*mode*))
               (is (sb-thread:thread-alive-p clonsol::*audio-thread*))
               (is (zerop (clonsol::audio-errors clonsol::*audio-state*)))))
        (clonsol::stop-audio)))))

;;; Audio devices that come and go (item 067).

(test top-up-returns-when-the-device-reports-nothing-queued
  ;; A platform without a device reports 0 samples queued, however many are
  ;; sent, as a lost device may.
  (with-test-audio
    (let ((result :timeout))
      (handler-case
          (sb-ext:with-timeout 10
            (clonsol::top-up-audio clonsol::*audio-state* (clonsol::make-platform))
            (setf result :returned))
        (sb-ext:timeout () nil))
      (is (eq :returned result)))))

(defun push-audio-device-event (type which &key (capture 0))
  "Put an SDL audio device added or removed event into SDL's event queue."
  (clonsol::with-sdl
    (sdl2:with-sdl-event (event type)
      (setf (plus-c:c-ref event sdl2-ffi:sdl-event :adevice :which) which
            (plus-c:c-ref event sdl2-ffi:sdl-event :adevice :iscapture) capture)
      (sdl2:push-event event))))

(defun audio-events-step ()
  "Read SDL's events and restart the audio if a device came or went, as a frame does."
  (clonsol::poll-events)
  (clonsol::restart-audio-if-needed))

(test sound-comes-back-when-the-audio-device-is-removed
  (with-headless-platform ()
    (with-test-audio
      (clonsol::start-audio)
      (unwind-protect
           (let ((device (clonsol::platform-audio-device clonsol::*platform*)))
             (push-audio-device-event :audiodeviceadded 0)
             (push-audio-device-event :audiodeviceremoved (1+ device))
             (push-audio-device-event :audiodeviceremoved device :capture 1)
             (clonsol::poll-events)
             (is (not (clonsol::platform-audio-stale clonsol::*platform*))
                 "another device, or a microphone, changes nothing")
             (push-audio-device-event :audiodeviceremoved device)
             (clonsol::poll-events)
             (is (clonsol::platform-audio-stale clonsol::*platform*) "the open device went")
             (clonsol::restart-audio-if-needed)
             (is (not (clonsol::platform-audio-stale clonsol::*platform*)))
             (is (clonsol::platform-audio-device clonsol::*platform*) "reopened")
             (is (sb-thread:thread-alive-p clonsol::*audio-thread*))
             (sleep 0.1)
             (is (plusp (clonsol::queued-audio-samples)) "the new device is fed"))
        (clonsol::stop-audio)))))

(test sound-starts-when-a-device-comes-after-start
  (with-headless-platform ()
    (with-test-audio
      ;; As if no device could be opened at start.
      (clonsol::close-audio-device clonsol::*platform*)
      (clonsol::start-audio)
      (is (null clonsol::*audio-thread*))
      (unwind-protect
           (progn
             (push-audio-device-event :audiodeviceadded 0)
             (audio-events-step)
             (is (clonsol::platform-audio-device clonsol::*platform*))
             (is (sb-thread:thread-alive-p clonsol::*audio-thread*)))
        (clonsol::stop-audio)))))

(test a-platform-without-sound-opens-no-device
  (with-headless-platform (:audio nil)
    (push-audio-device-event :audiodeviceadded 0)
    (audio-events-step)
    (is (null (clonsol::platform-audio-device clonsol::*platform*)))))

;;; Item 073: bad sound data never stops the other channels.

(test an-empty-sound-effect-leaves-the-other-channels-playing
  (with-test-audio
    (clonsol:sfx 0 :channel 0 :loop t)
    (clonsol:sound 'tom '())
    (clonsol:sfx 'tom)
    (clonsol:sfx 'tom :channel 0)
    (clonsol::render-safely clonsol::*audio-state*)
    (is (= 0 (clonsol::audio-errors clonsol::*audio-state*)))
    (is (equal '(0 nil nil nil) (channel-sfx-ids)))
    (dotimes (i 3) (clonsol:sfx (1+ i)))
    (clonsol:sfx 'tom)
    (is (equal '(0 1 2 3) (channel-sfx-ids)) "it takes no channel from another sound")))

(test music-with-an-empty-sound-effect-plays-the-rest
  (with-test-audio
    (let ((clonsol::*pattern-bank* (make-array 64 :initial-element nil)))
      (clonsol::install-sfx (clonsol::make-sfx :id 6))
      (clonsol::install-pattern (clonsol::make-pattern :id 0 :channels '(6 1) :flags '(:loop-end)))
      (clonsol:music 0)
      (dotimes (i 20) (clonsol::render-safely clonsol::*audio-state*))
      (is (= 0 (clonsol::audio-errors clonsol::*audio-state*)))
      (is (equal '(nil 1 nil nil) (channel-sfx-ids))))))

(test bad-waveforms-stay-in-the-callers-code
  (with-test-audio
    (clonsol:sfx 0 :channel 0 :loop t)
    (signals-message (:waveform-out-of-range 20) (clonsol:sound 'stor '(c4 e4) :wave 20))
    (is (null (clonsol::find-sfx 'stor)))
    (clonsol::render-safely clonsol::*audio-state*)
    (is (= 0 (clonsol::audio-errors clonsol::*audio-state*)))
    (is (equal '(0 nil nil nil) (channel-sfx-ids)))))

(test sfx-stop-checks-its-channel
  (with-test-audio
    (clonsol:sfx 0 :channel 2)
    (signals-message (:no-such-channel 9) (clonsol:sfx-stop 9))
    (signals-message (:no-such-channel :alle) (clonsol:sfx-stop :alle))
    (is (equal '(nil nil 0 nil) (channel-sfx-ids)))
    (clonsol:sfx-stop 2)
    (is (equal '(nil nil nil nil) (channel-sfx-ids)))))
