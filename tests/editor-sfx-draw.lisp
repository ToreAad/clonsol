(in-package #:clonsol-tests)

;;; Laying out and drawing the sound effect editor: its rows and the piano,
;;; the bar view and strokes on it, the tracker view, the note under the
;;; pointer. The helpers are in editor-sfx.lisp.

(def-suite editor-sfx-draw-suite :in clonsol-suite)
(in-suite editor-sfx-draw-suite)

(test drawing-notes-with-the-mouse
  (with-sfx-editor (editor)
    (stroke editor :pitch 0 0 :bottom)
    (stroke editor :pitch 1 3 :top)
    (is (equal '((0 2 5 0) (63 2 5 0) (63 2 5 0) (63 2 5 0)) (bank-notes 10)))
    (funcall (clonsol::button-action (nth 5 (clonsol::wave-buttons editor))))
    (stroke editor :wave 1 2)
    (stroke editor :volume 3 3 :bottom)
    (funcall (clonsol::button-action (nth 2 (clonsol::effect-buttons editor))))
    (stroke editor :effect 0 0)
    (is (equal '((0 2 5 2) (63 5 5 0) (63 5 5 0) (63 2 0 0)) (bank-notes 10)))
    (is (= 0 (clonsol::sfx-cursor editor)) "the cursor follows the mouse")))

(test both-views-draw
  (with-sfx-editor (editor 1)
    (stroke editor :pitch 0 31 :top)
    (finishes (clonsol::draw-editor editor 0 30 640 370))
    (is (inked-box))
    (sfx-keys editor :tab)
    (finishes (clonsol::draw-editor editor 0 30 640 370))))

(test the-sfx-editor-with-the-piano-fits-the-narrowest-width
  (with-surface-ui (:width 2000 :height 700 :size 17)
    (let ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*))))
      (with-test-audio
        (let ((clonsol::*cart* nil)
              (editor (make-instance 'clonsol::sfx-editor)))
          (clonsol::layout-editor editor 0 30 width 670)
          (is (member (clonsol::sfx-piano editor) (clonsol::editor-widgets editor)))
          (dolist (button (clonsol::sfx-key-buttons editor))
            (is (<= (length (clonsol::button-label button)) (clonsol::label-columns button)))
            (is (<= (+ (clonsol::widget-x button) (clonsol::widget-width button)) width)))
          (destructuring-bind (left top area-width area-height) (clonsol::sfx-area editor)
            (declare (ignore left area-width))
            (is (<= (+ top area-height) (clonsol::widget-y (clonsol::sfx-piano editor))) "the bars end above the piano"))
          (finishes (clonsol::draw-editor editor 0 30 width 670)))))))

;;; What the bar view's bands, colours and numbers mean (item 141).

(defun check-band-labels (editor)
  "Check the words and C names at the left of EDITOR's bands; return the names of the Cs shown."
  (let* ((line (clonsol::ui-line-height clonsol::*ui*))
         (cell (clonsol::ui-cell-width clonsol::*ui*))
         (parts (clonsol::bar-parts editor))
         (pitch (assoc :pitch parts))
         (labels (clonsol::band-labels editor))
         (lines (clonsol::octave-lines editor)))
    (loop for (part top height) in parts
          for word in '("Tone" "Styrke" "Bølge" "Effekt")
          do (let ((label (find word labels :key #'first :test #'string=)))
               (is (and label (<= top (third label) (+ top height (- line))))
                   "~A's word ~A is in its band" part word)))
    (dolist (label labels)
      (is (<= (first (clonsol::sfx-area editor)) (second label)
              (+ (second label) (* cell (length (first label)))) (clonsol::bars-left editor))
          "~A is left of the bars" (first label)))
    (loop for (a . others) on labels
          do (dolist (b others)
               (is (>= (abs (- (third a) (third b))) line) "~A and ~A overlap" (first a) (first b))))
    (is (equal '("C2" "C3" "C4" "C5" "C6" "C7") (mapcar #'first lines)))
    (is (apply #'> (mapcar #'second lines)) "each C above the one before")
    (is (every (lambda (line) (< (second pitch) (second line) (+ (second pitch) (third pitch)))) lines)
        "the lines are inside the pitch band")
    (loop for (name y) in lines
          for label = (find name labels :key #'first :test #'string=)
          when label
            do (is (<= (third label) y (+ (third label) line)) "~A is named at its line" name)
            and collect name)))

(test the-bands-are-labelled-at-the-default-and-the-narrowest-size
  (with-tall-sfx-editor (editor :width 1280 :height 800)
    (is (equal '("C2" "C3" "C4" "C5" "C6") (check-band-labels editor))
        "every C but the top one, which the word above it leaves without")
    (clonsol::install-sfx (clonsol::make-sfx :id 10 :notes '((24 :square 5))))
    (clonsol::draw-editor editor 0 30 1280 770)
    (let* ((pixels (clonsol::read-ui-pixels))
           (x (1+ (clonsol::bars-left editor)))
           (y (second (find "C4" (clonsol::octave-lines editor) :key #'first :test #'string=)))
           (square (clonsol::color-rgb (clonsol::wave-colour 2))))
      (is (= square (ui-pixel pixels x y)) "a bar of C4 reaches C4's line")
      (is (/= square (ui-pixel pixels x (1- y))))
      (is (= (clonsol::color-rgb 5) (ui-pixel pixels (+ x (clonsol::column-width editor)) y))
          "the line goes on, faint, past it")))
  (with-surface-ui (:width 2000 :height 700 :size 17)
    (let ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*))))
      (with-tall-sfx-editor (editor :width width :height 700)
        (is (<= 3 (length (check-band-labels editor))) "at least three Cs named")
        (is (<= (+ (clonsol::bars-left editor) (* 32 (clonsol::column-width editor)))
                (+ (first (clonsol::sfx-area editor)) (third (clonsol::sfx-area editor))))
            "the bars still fit beside the words")))))

(test the-effect-row-names-effects-where-it-has-room
  (with-surface-ui (:width 200 :height 100 :size 17)
    (let ((cell (clonsol::ui-cell-width clonsol::*ui*)))
      (is (equal "vibrato" (clonsol::effect-label 2 (* 8 cell))) "the whole name where every name fits")
      (is (equal "rask arp" (clonsol::effect-label 6 (* 8 cell))))
      (is (equal "vib" (clonsol::effect-label 2 (* 7 cell))) "else a short form where every one fits")
      (is (equal "rask" (clonsol::effect-label 6 (* 4 cell))))
      (is (equal "gli" (clonsol::effect-label 1 (* 4 cell))))
      (is (equal "1" (clonsol::effect-label 1 (* 3 cell))) "else the number, so the row reads one way")
      (is (equal "6" (clonsol::effect-label 6 2)) "even where it does not fit"))))

(test the-waveform-buttons-carry-their-bars-colour
  (with-tall-sfx-editor (editor)
    (clonsol::draw-editor editor 0 30 960 670)
    (let ((pixels (clonsol::read-ui-pixels)))
      (loop for button in (clonsol::wave-buttons editor)
            for wave from 0
            do (is (= (clonsol::color-rgb (clonsol::wave-colour wave))
                      (ui-pixel pixels (+ (clonsol::widget-x button) (floor (clonsol::widget-width button) 2))
                                (+ (clonsol::widget-y button) (clonsol::widget-height button) -3)))
                   "waveform ~D's button" wave)))))

(test the-status-line-says-the-note-under-the-pointer
  (with-tall-sfx-editor (editor)
    (sfx-keys editor :z :x)
    (funcall (clonsol::button-action (nth 1 (clonsol::effect-buttons editor))))
    (funcall (clonsol::button-action (nth 3 (clonsol::wave-buttons editor))))
    (sfx-keys editor :c)
    (multiple-value-call #'clonsol::editor-hover editor (part-point editor :volume 2))
    (is (search "musa: tone 2: e4, puls, styrke 5, effekt gli" (clonsol::editor-status editor))
        "its number, name, waveform, volume and effect: ~A" (clonsol::editor-status editor))
    (is (search "Lyd 10" (clonsol::editor-status editor)) "after the sound effect")
    (multiple-value-call #'clonsol::editor-hover editor (part-point editor :pitch 5 :top))
    (is (search "musa: tone 5: pause" (clonsol::editor-status editor)))
    (clonsol::editor-hover editor 1 1)
    (is (not (search "musa" (clonsol::editor-status editor))) "nothing away from the notes")
    (sfx-keys editor :tab)
    (destructuring-bind (left top width height) (clonsol::sfx-area editor)
      (declare (ignore width height))
      (clonsol::editor-hover editor (+ left 5) (+ top (clonsol::ui-line-height clonsol::*ui*) 2)))
    (is (search "musa: tone 1: d4, firkant" (clonsol::editor-status editor)) "a row in the tracker")
    (is (<= (length (clonsol::editor-status editor)) (length (clonsol::editor-status-sizing editor)))
        "the status row is sized for the longest"))
  (with-surface-ui (:width 2000 :height 700 :size 17)
    (let ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*))))
      (with-tall-sfx-editor (editor :width width :height 700)
        (is (<= (length (check-status-fits (clonsol::editor-status-sizing editor)
                                           (clonsol::status-width width)))
                2)
            "at most two lines at the narrowest width")))))

(defun ink-count (x y width height)
  "How many pixels of the rectangle are neither the panel's colour nor the border's."
  (let ((pixels (clonsol::read-ui-pixels))
        (plain (list (clonsol::color-rgb 0) (clonsol::color-rgb 5))))
    (loop for py from y below (+ y height)
          sum (loop for px from x below (+ x width)
                    count (not (member (ui-pixel pixels px py) plain))))))

(test an-empty-sound-says-how-to-begin
  (with-tall-sfx-editor (editor)
    (let ((text (format nil "~{~A~^ ~}" (clonsol::empty-hint-lines editor))))
      (is (search "pianoet" text))
      (is (search "▶ Spill" text))
      (is (search "«Alle ▾»" text) "and where to see the sounds there are"))
    (flet ((hint-ink ()
             (clonsol::draw-editor editor 0 30 960 670)
             (let ((line (clonsol::ui-line-height clonsol::*ui*))
                   (cell (clonsol::ui-cell-width clonsol::*ui*)))
               (ink-count (+ (clonsol::bars-left editor) (* 6 (clonsol::column-width editor)))
                          (+ (second (clonsol::sfx-area editor)) (floor line 2))
                          (* 20 cell) line))))
      (is (plusp (hint-ink)) "drawn in the empty bar view")
      (sfx-keys editor :right :right :z)
      (is (zerop (hint-ink)) "and gone with the first note"))))

;;; In a narrow window the choices keep six letters and take a second row (item 190).

(test the-waveform-and-effect-buttons-keep-their-labels-readable
  (with-surface-ui (:width 2000 :height 300 :size 17)
    (let ((cell (clonsol::ui-cell-width clonsol::*ui*)))
      (is (= 11 (clonsol::choice-width 8 (* 94 cell))) "at the narrowest width they are laid out for, as before")
      (is (= 8 (clonsol::choice-width 11 (* 94 cell))))
      (is (= 7 (clonsol::choice-width 8 (* 48 cell))) "never fewer than seven cells")
      (is (= 7 (clonsol::choice-width 11 (* 48 cell)))))))
