(in-package #:clonsol.runtime)

;;; The synthesizer (design.md, "Audio model"): four voices rendered as
;;; single-floats into a buffer at 22050 Hz and mixed to signed 16-bit
;;; samples. Pure Lisp: tests render into arrays without a sound card.

(defconstant +sample-rate+ 22050)
(defconstant +channels+ 4)
(defconstant +pitches+ 64)

(defparameter *waveforms*
  #(:triangle :sawtooth :square :pulse :narrow-pulse :sine :noise)
  "Waveform names by number; 8-15 are reserved for custom wavetables.")

(defparameter *mix-headroom* 0.35
  "Each voice is scaled by this, so four loud voices stay below full scale.")

(defparameter *ramp-samples* 64
  "Samples for a voice's amplitude to go from silence to full volume, or back.")

(deftype sample-buffer () '(simple-array single-float (*)))

(defun make-sample-buffer (length)
  (make-array length :element-type 'single-float :initial-element 0.0))

;;; Pitches: 0 is C2 (65.41 Hz), 63 is D#7, in equal temperament.

(defun pitch-frequency (pitch)
  "The frequency in Hz of PITCH, a number (fractions allowed)."
  (* 65.40639 (expt 2.0 (/ pitch 12.0))))

(defparameter *note-letters* '((#\c . 0) (#\d . 2) (#\e . 4) (#\f . 5) (#\g . 7) (#\a . 9) (#\b . 11)))

(defun note-pitch (note)
  "The pitch number of NOTE, a symbol or string such as c4, cs4, c#4 or eb4;
nil for a rest (-). Signals an error for anything else."
  (let* ((name (and (or (symbolp note) (stringp note)) (string-downcase (string note))))
         (letter (and (plusp (length name)) (char name 0)))
         (base (cdr (assoc letter *note-letters*))))
    (cond ((equal name "-") nil)
          ((null base) (not-a-note note))
          (t (multiple-value-bind (accidental rest) (note-accidental name)
               (named-pitch note (+ base accidental) (note-octave note name rest)))))))

(defun note-octave (note name start)
  "The octave written in NAME from START, for NOTE; a Norwegian error if there is none."
  (let ((digits (subseq name start)))
    (unless (and (plusp (length digits)) (every #'digit-char-p digits))
      (error (msg :note-without-octave note)))
    (parse-integer digits)))

(defun named-pitch (note semitone octave)
  "The pitch of SEMITONE in OCTAVE, for NOTE; a Norwegian error outside the 64 pitches."
  (let ((pitch (+ semitone (* 12 (- octave 2)))))
    (unless (< -1 pitch +pitches+)
      (error (msg :note-out-of-range note)))
    pitch))

(defun not-a-note (note)
  "Signal that NOTE is not a note name; H, the Norwegian name of B, gets a hint."
  (let ((name (string-downcase (princ-to-string note))))
    (error "~A~@[ ~A~]" (msg :not-a-note name)
           (and (plusp (length name)) (char= #\h (char name 0))
                (msg :note-h-is-b (substitute #\b #\h name :count 1) name)))))

(defun note-accidental (name)
  "The semitone shift after the letter of NAME and where the octave starts."
  (case (and (> (length name) 2) (char name 1))
    ((#\s #\#) (values 1 2))
    (#\b (values -1 2))
    (t (values 0 1))))

(defun waveform-number (waveform)
  "The number of WAVEFORM, given as a number or a name such as :square."
  (if (integerp waveform)
      (if (< -1 waveform (length *waveforms*))
          waveform
          (error (msg :waveform-out-of-range waveform)))
      (or (position waveform *waveforms*) (error (msg :not-a-waveform waveform (coerce *waveforms* 'list))))))

;;; Voices.

(defstruct (voice (:constructor make-voice ()))
  (phase 0.0 :type single-float)
  (step 0.0 :type single-float)            ; frequency / sample rate
  (waveform 0 :type (integer 0 15))
  (target 0.0 :type single-float)          ; volume the amplitude moves towards
  (amplitude 0.0 :type single-float)
  (pending nil)                            ; (waveform step target) waiting for silence
  (noise 1 :type (unsigned-byte 16))       ; noise generator state
  (noise-value 0.0 :type single-float))

(defun volume-level (volume)
  "Volume 0-7 as an amplitude 0.0-1.0."
  (let ((clamped (max 0 (min 7 volume))))
    (/ (float clamped) 7.0)))

(defun set-voice (voice waveform frequency volume)
  "Make VOICE play WAVEFORM (a number) at FREQUENCY Hz and VOLUME (0.0-1.0).
A new waveform waits until the voice has faded to silence, so it never clicks."
  (let ((step (coerce (/ frequency +sample-rate+) 'single-float))
        (target (coerce volume 'single-float)))
    (if (and (/= waveform (voice-waveform voice)) (> (voice-amplitude voice) 0.001))
        (setf (voice-pending voice) (list waveform step target)
              (voice-target voice) 0.0)
        (setf (voice-pending voice) nil
              (voice-waveform voice) waveform
              (voice-step voice) step
              (voice-target voice) target))
    voice))

(defun silence-voice (voice)
  (setf (voice-pending voice) nil
        (voice-target voice) 0.0)
  voice)

(declaim (inline next-noise-state noise-sample triangle-value wave-value clip-sample))

(defun next-noise-state (state)
  "The 16-bit noise generator's state after STATE."
  (declare (type (unsigned-byte 16) state) (optimize (speed 3) (safety 0)))
  (let ((bit (logand 1 (logxor (logxor state (the fixnum (ash state -2)))
                                (logxor (the fixnum (ash state -3)) (the fixnum (ash state -5)))))))
    (declare (type bit bit))
    (logior (the fixnum (ash state -1)) (the fixnum (ash bit 15)))))

(defun noise-sample (state)
  "The noise generator's STATE as a value from -1 to 1."
  (declare (type (unsigned-byte 16) state) (optimize (speed 3) (safety 0)))
  (- (the single-float (/ (float state 1.0) 32767.5)) 1.0))

(defun triangle-value (phase)
  (declare (type single-float phase) (optimize (speed 3) (safety 0)))
  (let* ((offset (- phase 0.5))
         (distance (if (minusp offset) (- offset) offset)))
    (declare (type single-float offset distance))
    (- 1.0 (* 4.0 distance))))

(defun clip-sample (value)
  "VALUE (about -1 to 1) as a signed 16-bit sample, clipped."
  (declare (type single-float value) (optimize (speed 3) (safety 0)))
  (let* ((clipped (cond ((> value 1.0) 1.0) ((< value -1.0) -1.0) (t value)))
         (scaled (* 32767.0 clipped))
         (whole (truncate-single-float scaled))
         (rest (- scaled (float whole 1.0))))
    (declare (type single-float clipped scaled rest) (type (signed-byte 16) whole))
    ;; ROUND, to the even integer from a half, without a float object.
    (the (signed-byte 16)
         (cond ((or (> rest 0.5) (and (= rest 0.5) (logbitp 0 whole))) (1+ whole))
               ((or (< rest -0.5) (and (= rest -0.5) (logbitp 0 whole))) (1- whole))
               (t whole)))))

(defun wave-value (waveform phase)
  "The value from -1 to 1 of WAVEFORM at PHASE (0 to 1). Noise is handled elsewhere."
  (declare (type (integer 0 15) waveform) (type single-float phase)
           (optimize (speed 3) (safety 0)))
  (the single-float
       (case waveform
         (0 (triangle-value phase))
         (1 (- (* 2.0 phase) 1.0))
         (2 (if (< phase 0.5) 1.0 -1.0))
         (3 (if (< phase 0.25) 1.0 -1.0))
         (4 (if (< phase 0.125) 1.0 -1.0))
         (5 (sin (* phase 6.2831855)))
         (t 0.0))))

(defun apply-pending (voice)
  "Once the voice is silent, start the waveform that was waiting."
  (destructuring-bind (waveform step target) (voice-pending voice)
    (setf (voice-waveform voice) waveform
          (voice-step voice) step
          (voice-target voice) target
          (voice-pending voice) nil)))

;;; RENDER-VOICE reads the voice into locals, renders, and writes it back
;;; once. In the browser's player ECL calls a function for each read of a
;;; structure's slot and makes a float object for each single float stored
;;; in one, which a loop over the slots did several times a sample; locals
;;; declared single-float it keeps as C floats (item 167). The arithmetic
;;; is the same, in the same order, so the samples are too.

(defun render-voice (voice buffer start end)
  "Add VOICE's samples from START to END into BUFFER, scaled by the headroom.
The amplitude moves towards the target by a ramp step a sample; a waveform
waiting for silence starts once the amplitude is down to 0; noise takes a
new value each period."
  (declare (type sample-buffer buffer) (type fixnum start end)
           (optimize (speed 3) (safety 0)))
  (let ((ramp (/ 1.0 (float *ramp-samples* 1.0)))
        (headroom (coerce *mix-headroom* 'single-float))
        (phase (voice-phase voice))
        (step (voice-step voice))
        (waveform (voice-waveform voice))
        (target (voice-target voice))
        (amplitude (voice-amplitude voice))
        (noise (voice-noise voice))
        (noise-value (voice-noise-value voice)))
    (declare (type single-float ramp headroom phase step target amplitude noise-value)
             (type (integer 0 15) waveform) (type (unsigned-byte 16) noise))
    (loop for i of-type fixnum from start below end
          do (setf amplitude (if (< amplitude target)
                                 (let ((up (+ amplitude ramp)))
                                   (declare (type single-float up))
                                   (if (< up target) up target))
                                 (let ((down (- amplitude ramp)))
                                   (declare (type single-float down))
                                   (if (> down target) down target))))
             (when (and (<= amplitude 0.0) (voice-pending voice))
               (apply-pending voice)
               (setf waveform (voice-waveform voice)
                     step (voice-step voice)
                     target (voice-target voice)))
             (let ((value (if (= waveform 6) noise-value (wave-value waveform phase)))
                   (sum (aref buffer i)))
               (declare (type single-float value sum))
               (setf (aref buffer i) (+ sum (* (* headroom amplitude) value))))
             (setf phase (+ phase step))
             (loop while (>= phase 1.0)
                   do (setf phase (- phase 1.0))
                      (when (= waveform 6)
                        (setf noise (next-noise-state noise)
                              noise-value (noise-sample noise)))))
    (setf (voice-phase voice) phase
          (voice-amplitude voice) amplitude
          (voice-noise voice) noise
          (voice-noise-value voice) noise-value)
    voice))

;;; Mixing and output.

(defun float->s16 (buffer output &key (start 0) (end (length buffer)))
  "Convert BUFFER's floats to signed 16-bit samples in OUTPUT, clipping."
  (declare (type sample-buffer buffer)
           (type (simple-array (signed-byte 16) (*)) output)
           (optimize (speed 3) (safety 0)))
  (loop for i of-type fixnum from start below end
        do (let ((value (aref buffer i)))
             (declare (type single-float value))
             (setf (aref output i) (clip-sample value))))
  output)

(defun render-voices (voices buffer &key (start 0) (end (length buffer)))
  "Clear BUFFER from START to END and mix every voice of VOICES into it."
  (fill buffer 0.0 :start start :end end)
  (loop for voice across voices
        do (render-voice voice buffer start end))
  buffer)

(defun make-voices ()
  (let ((voices (make-array +channels+)))
    (dotimes (i +channels+ voices)
      (setf (aref voices i) (make-voice)))))
