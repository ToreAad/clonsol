(in-package #:clonsol-tests)

;;; The piano widget (items 091 and 164), which the sound effect and the
;;; sheet music editors show.

(def-suite piano-suite :in clonsol-suite)
(in-suite piano-suite)

(defun piano-key-point (piano offset)
  "A window point on PIANO's key OFFSET semitones above its C."
  (let ((black (find offset (clonsol::piano-black-offsets) :key #'car)))
    (if black
        (destructuring-bind (x y width height) (clonsol::black-key-rect piano (cdr black))
          (list (+ x (floor width 2)) (+ y (floor height 2))))
        (let ((index (position offset (loop for i below (clonsol::piano-white-count)
                                            collect (clonsol::piano-white-offset i))))
              (white (clonsol::piano-white-width piano)))
          (list (+ (clonsol::widget-x piano) (* index white) (floor white 2))
                (+ (clonsol::widget-y piano) (clonsol::widget-height piano) -3))))))

(test a-piano-names-and-marks-its-keys
  (with-surface-ui (:width 700 :height 200 :size 17)
    (let ((piano (clonsol::place (clonsol::make-piano :names "cdefgah" :marked 4) 10 10 600 80)))
      (is (equal "e" (clonsol::piano-key-label piano 2 4)) "each white key has its letter")
      (is (equal "c" (clonsol::piano-key-label piano 7 12)) "the same in the next octave")
      (clonsol::draw-widget piano)
      (destructuring-bind (x y) (piano-key-point piano 4)
        (is (= (clonsol::color-rgb clonsol::*piano-marked*) (ui-pixel (clonsol::read-ui-pixels) (+ x 12) (- y 20)))
            "the marked key is coloured"))
      (setf (clonsol::widget-width piano) 100)
      (is (equal "C4" (clonsol::piano-key-label piano 0 0)) "keys too narrow for letters name each C")
      (is (null (clonsol::piano-key-label piano 2 4)))
      (setf (clonsol::piano-names piano) nil
            (clonsol::widget-width piano) 600)
      (is (equal "C5" (clonsol::piano-key-label piano 7 12)) "as a piano without names does"))))

(test a-piano-reads-its-octave-and-marked-key-from-its-owner
  (with-surface-ui (:width 700 :height 200 :size 17)
    (let* ((octave 3) (marked nil)
           (piano (clonsol::place (clonsol::make-piano :octave (lambda () octave) :marked (lambda () marked))
                                  10 10 600 80)))
      (is (equal "C3" (clonsol::piano-key-label piano 0 0)))
      (setf octave 5)
      (is (equal "C6" (clonsol::piano-key-label piano 7 12)) "the octave as it is now")
      (setf marked 2)
      (is (eql clonsol::*piano-marked* (clonsol::piano-key-colour piano 2 7)) "and the key marked"))))

(test the-keyboard-piano-is-two-rows-of-keys
  (is (= 0 (clonsol::piano-offset :z)))
  (is (= 12 (clonsol::piano-offset :q)))
  (is (= 24 (clonsol::piano-offset :i)))
  (is (null (clonsol::piano-offset :a))))
