(in-package #:clonsol-tests)

;;; The synthesizer, checked on rendered samples.

(def-suite synth-suite :in clonsol-suite)
(in-suite synth-suite)

(defun render-tone (waveform frequency &key (volume 1.0) (seconds 1))
  "SECONDS of one voice playing WAVEFORM, after its fade-in."
  (let* ((voices (clonsol::make-voices))
         (voice (aref voices 0))
         (buffer (clonsol::make-sample-buffer (round (* seconds clonsol::+sample-rate+)))))
    (clonsol::set-voice voice (clonsol::waveform-number waveform) frequency volume)
    (clonsol::render-voices voices (clonsol::make-sample-buffer 1000))
    (clonsol::render-voices voices buffer)))

(defun zero-crossings (buffer)
  (loop for i from 1 below (length buffer)
        count (and (minusp (aref buffer (1- i))) (not (minusp (aref buffer i))))))

(defun peak (buffer)
  (reduce #'max buffer :key #'abs))

(defun biggest-jump (buffer)
  (loop for i from 1 below (length buffer)
        maximize (abs (- (aref buffer i) (aref buffer (1- i))))))

(defmacro signals-message ((key &rest arguments) &body body)
  "Check that BODY signals an error whose text is the Norwegian message KEY with ARGUMENTS."
  `(is (equal (clonsol::msg ,key ,@arguments)
              (handler-case (progn ,@body :no-error)
                (error (condition) (princ-to-string condition))))))

(test pitches-and-note-names
  (is (< (abs (- 65.406 (clonsol::pitch-frequency 0))) 0.01))
  (is (< (abs (- 440.0 (clonsol::pitch-frequency (clonsol::note-pitch 'a4)))) 0.05))
  (is (= 24 (clonsol::note-pitch "c4")))
  (is (= 25 (clonsol::note-pitch 'cs4)))
  (is (= 25 (clonsol::note-pitch "c#4")))
  (is (= 27 (clonsol::note-pitch 'eb4)))
  (is (= 63 (clonsol::note-pitch 'ds7)))
  (is (null (clonsol::note-pitch '-)))
  (signals error (clonsol::note-pitch 'h4)))

(test every-waveform-has-its-frequency-and-amplitude
  (dolist (waveform '(:triangle :sawtooth :square :pulse :narrow-pulse :sine))
    (let ((buffer (render-tone waveform 440)))
      (is (<= 438 (zero-crossings buffer) 442) "~A: ~D periods" waveform (zero-crossings buffer))
      (is (< (abs (- (peak buffer) clonsol::*mix-headroom*)) 0.01) "~A peak ~F" waveform (peak buffer)))))

(test volume-scales-the-amplitude
  (let ((loud (peak (render-tone :square 440 :volume 1.0)))
        (soft (peak (render-tone :square 440 :volume (clonsol::volume-level 2)))))
    (is (< (abs (- (* loud 2/7) soft)) 0.01))))

(test pulse-widths
  (flet ((high-fraction (waveform)
           (let ((buffer (render-tone waveform 441)))
             (/ (count-if #'plusp buffer) (length buffer)))))
    (is (< (abs (- 0.5 (high-fraction :square))) 0.02))
    (is (< (abs (- 0.25 (high-fraction :pulse))) 0.02))
    (is (< (abs (- 0.125 (high-fraction :narrow-pulse))) 0.02))))

(test noise-is-noisy
  (let ((buffer (render-tone :noise 2000)))
    (is (> (peak buffer) 0.2))
    (is (> (zero-crossings buffer) 200))))

(test no-clicks-at-note-boundaries
  ;; A sequence that changes pitch, waveform and volume, and starts and
  ;; stops notes, never jumps more than a smooth wave can.
  (let* ((voices (clonsol::make-voices))
         (voice (aref voices 0))
         (buffer (clonsol::make-sample-buffer (* 12 1000)))
         (steps '((:square 440 1.0) (:square 660 1.0) (:sawtooth 330 0.6)
                  (:triangle 220 1.0) (nil 0 0) (:square 880 0.3)
                  (:sine 523 1.0) (:pulse 262 1.0) (nil 0 0) (:triangle 110 1.0)
                  (:sawtooth 990 1.0) (:sine 300 1.0))))
    (loop for (waveform frequency volume) in steps
          for start from 0 by 1000
          do (if waveform
                 (clonsol::set-voice voice (clonsol::waveform-number waveform) frequency volume)
                 (clonsol::silence-voice voice))
             (clonsol::render-voices voices buffer :start start :end (+ start 1000)))
    ;; A square wave at full volume jumps 2 x headroom inside a note; the
    ;; ramps keep boundaries to that or less, never more.
    (is (<= (biggest-jump buffer) (+ 0.001 (* 2 clonsol::*mix-headroom*))))
    ;; With smooth waves only, boundaries are smooth too.
    (let ((smooth (clonsol::make-sample-buffer 4000))
          (voices (clonsol::make-voices)))
      (loop for (waveform frequency) in '((:sine 440) (:triangle 300) (:sine 600) (:triangle 200))
            for start from 0 by 1000
            do (clonsol::set-voice (aref voices 0) (clonsol::waveform-number waveform) frequency 1.0)
               (clonsol::render-voices voices smooth :start start :end (+ start 1000)))
      (is (< (biggest-jump smooth) 0.1) "jump ~F" (biggest-jump smooth)))))

(test four-voices-mix-and-convert-without-clipping-surprises
  (let ((voices (clonsol::make-voices))
        (buffer (clonsol::make-sample-buffer 22050))
        (output (make-array 22050 :element-type '(signed-byte 16))))
    (loop for voice across voices
          for frequency in '(220 330 440 550)
          do (clonsol::set-voice voice 2 frequency 1.0))
    (clonsol::render-voices voices buffer)
    (clonsol::float->s16 buffer output)
    (is (<= (reduce #'max output :key #'abs) 32767))
    (is (> (reduce #'max output) 20000) "four loud voices are loud")))

(test rendering-is-much-faster-than-real-time
  (let ((voices (clonsol::make-voices))
        (buffer (clonsol::make-sample-buffer 512))
        (start (get-internal-real-time)))
    (loop for voice across voices
          for waveform in '(0 2 5 6)
          do (clonsol::set-voice voice waveform 300 1.0))
    (dotimes (block (ceiling 22050 512))
      (clonsol::render-voices voices buffer))
    (let ((seconds (/ (- (get-internal-real-time) start) internal-time-units-per-second)))
      (format t "~&  one second of four voices rendered in ~,1F ms~%" (* 1000 seconds))
      (is-in-time (< seconds 0.1)))))

;;; Item 167: RENDER-VOICE keeps the voice in locals and CLIP-SAMPLE rounds
;;; without ROUND, for ECL; the samples must be what the plain model gives.

(defun model-voice-samples (voice count)
  "COUNT samples of a copy of VOICE, worked out a sample at a time on the
voice's slots as RENDER-VOICE did before item 167, scaled by the headroom."
  (let ((voice (copy-structure voice))
        (samples (clonsol::make-sample-buffer count))
        (ramp (/ 1.0 clonsol::*ramp-samples*))
        (headroom (coerce clonsol::*mix-headroom* 'single-float)))
    (dotimes (i count samples)
      (setf (clonsol::voice-amplitude voice)
            (if (< (clonsol::voice-amplitude voice) (clonsol::voice-target voice))
                (min (clonsol::voice-target voice) (+ (clonsol::voice-amplitude voice) ramp))
                (max (clonsol::voice-target voice) (- (clonsol::voice-amplitude voice) ramp))))
      (when (and (clonsol::voice-pending voice) (<= (clonsol::voice-amplitude voice) 0.0))
        (clonsol::apply-pending voice))
      (setf (aref samples i)
            (* headroom (clonsol::voice-amplitude voice)
               (if (= (clonsol::voice-waveform voice) 6)
                   (clonsol::voice-noise-value voice)
                   (clonsol::wave-value (clonsol::voice-waveform voice) (clonsol::voice-phase voice)))))
      (incf (clonsol::voice-phase voice) (clonsol::voice-step voice))
      (loop while (>= (clonsol::voice-phase voice) 1.0)
            do (decf (clonsol::voice-phase voice) 1.0)
               (when (= (clonsol::voice-waveform voice) 6)
                 (let* ((state (clonsol::voice-noise voice))
                        (bit (logand 1 (logxor state (ash state -2) (ash state -3) (ash state -5))))
                        (next (logior (ash state -1) (ash bit 15))))
                   (setf (clonsol::voice-noise voice) next
                         (clonsol::voice-noise-value voice) (- (/ (float next) 32767.5) 1.0))))))))

(test voices-render-as-the-sample-by-sample-model
  (let ((state (sb-ext:seed-random-state 167))
        (voice (clonsol::make-voice))
        (buffer (clonsol::make-sample-buffer 300))
        (differences 0))
    (dotimes (block 400)
      (case (random 4 state)
        (0 (clonsol::set-voice voice (random 7 state) (+ 20 (random 9000.0 state)) (random 1.0 state)))
        (1 (clonsol::set-voice voice (random 7 state) (+ 20 (random 30000.0 state)) 1.0))
        (2 (clonsol::silence-voice voice)))
      (let ((expected (model-voice-samples voice 300)))
        (fill buffer 0.0)
        (clonsol::render-voice voice buffer 0 300)
        (unless (every #'= expected buffer)
          (incf differences))))
    (is (zerop differences) "~D blocks differ from the model" differences)))

(test samples-round-as-round-does
  (let ((state (sb-ext:seed-random-state 167))
        (values (list 0.0 -0.0 1.0 -1.0 1.5 -1.5 1e30 -1e30 (/ 0.5 32767.0) (/ -2.5 32767.0))))
    (dotimes (i 100000) (push (- (random 2.4 state) 1.2) values))
    (loop for n from -32767 to 32766 by 7 do (push (/ (+ n 0.5) 32767.0) values))
    (is (every (lambda (value)
                 (= (clonsol::clip-sample value) (round (* 32767.0 (max -1.0 (min 1.0 value))))))
               values))))

(test notes-and-waveforms-outside-the-range-are-explained
  ;; Item 073: names outside c2 to ds7 and waveforms outside 0-6 used to be
  ;; stored as written and change, or fail on the audio thread.
  (is (= 0 (clonsol::note-pitch 'c2)))
  (is (= 63 (clonsol::note-pitch 'ds7)))
  (dolist (note '(c1 b1 e7 c9 b7 "cb2"))
    (signals-message (:note-out-of-range note) (clonsol::note-pitch note)))
  (dolist (note '(c "c#" c4x "c-1" eb))
    (signals-message (:note-without-octave note) (clonsol::note-pitch note)))
  (is (= 6 (clonsol::waveform-number 6)))
  (dolist (waveform '(7 9 20 -1))
    (signals-message (:waveform-out-of-range waveform) (clonsol::waveform-number waveform))))
