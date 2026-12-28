(in-package #:clonsol-tests)

;;; Pictures of sound effects and the overview of the 64 (item 141).

(def-suite sfx-overview-suite :in clonsol-suite)
(in-suite sfx-overview-suite)

(defmacro with-overview-bank (&body body)
  "Run BODY with a bank holding a named sound effect (3, sine), an unnamed one (40, noise) and no others."
  `(let ((clonsol::*sfx-bank* (make-array 64 :initial-element nil)))
     (clonsol::install-sfx (clonsol::make-sfx :id 3 :name 'hopp :notes '((24 :sine 5) (36 :sine 5))))
     (clonsol::install-sfx (clonsol::make-sfx :id 40 :notes '((60 :noise 7))))
     ,@body))

(defun cell-of (overview id)
  (find id (clonsol::overview-cells overview) :key (lambda (cell) (getf cell :id))))

(test the-overview-shows-named-unnamed-and-empty-sounds
  (with-surface-ui (:width 900 :height 600 :size 17)
    (with-overview-bank
      (let* ((overview (clonsol::place (clonsol::make-sfx-overview) 10 20 800 560))
             (cells (clonsol::overview-cells overview)))
        (is (= 64 (length cells)))
        (is (equal '(:label "3 hopp" :empty nil) (list :label (getf (cell-of overview 3) :label)
                                                       :empty (getf (cell-of overview 3) :empty)))
            "a named sound shows its number and name")
        (is (equal "40" (getf (cell-of overview 40) :label)) "an unnamed one its number")
        (is (getf (cell-of overview 0) :empty) "an empty one is marked")
        (is (equal '(10 20 100 70) (getf (cell-of overview 0) :rect)))
        (is (equal '(710 510 100 70) (getf (cell-of overview 63) :rect)) "eight by eight")
        (is (equal '(310 20 100 70) (getf (cell-of overview 3) :rect)))
        (clonsol::draw-widget overview)
        (let ((pixels (clonsol::read-ui-pixels)))
          (flet ((has-colour-p (rect colour)
                   (destructuring-bind (x y width height) rect
                     (loop for py from y below (+ y height)
                             thereis (loop for px from x below (+ x width)
                                           thereis (= (ui-pixel pixels px py) (clonsol::color-rgb colour)))))))
            (is (has-colour-p (getf (cell-of overview 3) :rect) (clonsol::wave-colour 5))
                "a picture of its pitches in its waveform's colour")
            (is (has-colour-p (getf (cell-of overview 40) :rect) (clonsol::wave-colour 6)))
            (is (not (has-colour-p (getf (cell-of overview 0) :rect) (clonsol::wave-colour 2)))
                "no picture in an empty cell")))))))

(test a-press-or-enter-chooses-a-sound
  (with-surface-ui (:width 900 :height 600 :size 17)
    (with-overview-bank
      (let* ((chosen '())
             (overview (clonsol::place (clonsol::make-sfx-overview :on-choose (lambda (id) (push id chosen)))
                                       10 20 800 560)))
        (destructuring-bind (x y width height) (getf (cell-of overview 40) :rect)
          (clonsol::widget-press overview (+ x (floor width 2)) (+ y height -1)))
        (is (equal '(40) chosen) "a press anywhere in a cell")
        (is (= 40 (clonsol::sfx-overview-selected overview)))
        (is (null (clonsol::overview-id-at overview 5 5)) "outside it there is none")
        (dolist (key '(:right :down :return))
          (clonsol::widget-key overview (clonsol::make-key-event key)))
        (is (equal '(49 40) chosen) "the arrows move the mark and Enter chooses")))))

(test a-picture-of-pitches
  (with-surface-ui (:width 200 :height 100 :size 17)
    (with-overview-bank
      (clonsol::draw-preview-bars (clonsol::find-sfx 3) 10 10 4 64)
      (let ((pixels (clonsol::read-ui-pixels))
            (sine (clonsol::color-rgb (clonsol::wave-colour 5))))
        (is (= sine (ui-pixel pixels 10 73)) "the first note's bar stands on the bottom")
        (is (/= sine (ui-pixel pixels 10 (- 74 26))) "25 of 64 pitches high")
        (is (= sine (ui-pixel pixels 14 (- 74 37))) "the second is higher")))))

(test notes-fill-the-height-they-are-given
  (with-surface-ui (:width 200 :height 100 :size 17)
    (with-overview-bank
      (is (equal '(24 36) (multiple-value-list (clonsol::pitch-range (clonsol::find-sfx 3)))))
      (is (equal '(54 66) (multiple-value-list (clonsol::pitch-range (clonsol::find-sfx 40)))) "an octave at the least")
      (is (null (clonsol::pitch-range (clonsol::make-sfx :id 1))))
      (clonsol::draw-notes (clonsol::find-sfx 3) 10 10 64 60)
      (let ((pixels (clonsol::read-ui-pixels))
            (sine (clonsol::color-rgb (clonsol::wave-colour 5))))
        (is (= sine (ui-pixel pixels 10 69)) "the lowest at the bottom")
        (is (= sine (ui-pixel pixels 12 10)) "and the highest at the top")
        (is (/= sine (ui-pixel pixels 10 40)))))))

(test each-waveform-has-a-picture
  (dotimes (wave 7)
    (with-surface-ui (:width 200 :height 100 :size 17)
      (clonsol::draw-wave wave 50 20 100 40)
      (destructuring-bind (x0 y0 x1 y1) (inked-box)
        (is (and (<= 46 x0) (<= 16 y0) (<= x1 154) (<= y1 64)) "waveform ~D stays in its box" wave)
        (is (< 80 (- x1 x0)) "and fills it")))))
