(in-package #:clonsol-tests)

;;; What sheet music looks like (src/editor-score-shapes.lisp); backlog
;;; items 051 and 125.

(def-suite editor-score-shapes-suite :in clonsol-suite)
(in-suite editor-score-shapes-suite)

(test eighths-are-beamed-by-the-beat
  (with-surface-ui (:width 400 :height 200)
    (flet ((groups (time &rest events)
             (let* ((bar (loop for (name length) on events by #'cddr
                               collect (list (clonsol::data-symbol name) length)))
                    (glyphs (clonsol::bar-glyphs bar 0 10 :treble 0 (clonsol::bar-steps time)
                                                 (constantly 0) nil)))
               (mapcar (lambda (group) (mapcar #'clonsol::mark-time group))
                       (clonsol::beam-groups glyphs (clonsol::beat-length time))))))
      (is (equal '((0 2) (4 6) (8 10) (12 14))
                 (groups '(4 4) "c4" 2 "d4" 2 "e4" 2 "f4" 2 "g4" 2 "a4" 2 "b4" 2 "c5" 2)))
      (is (equal '((0 2 4) (6 8 10)) (groups '(6 8) "c4" 2 "d4" 2 "e4" 2 "f4" 2 "g4" 2 "a4" 2)) "by dotted quarters in 6/8")
      (is (equal '((0 1 2 3) (4 6)) (groups '(2 4) "c4" 1 "d4" 1 "e4" 1 "f4" 1 "g4" 2 "a4" 2)) "sixteenths and eighths")
      (is (equal '((4 7)) (groups '(2 4) "c4" 4 "d4" 3 "e4" 1)) "a dotted eighth and a sixteenth")
      (is (null (groups '(2 4) "c4" 2 "-" 2 "d4" 2 "e4" 4 "-" 2 "f4" 2)) "a rest or a quarter breaks a beam"))))

(defun text-pixels (x y width height)
  "How many pixels of the rectangle are in the text colour."
  (let ((pixels (clonsol::read-ui-pixels))
        (text (clonsol::ui-color-rgb :text)))
    (loop for py from y below (+ y height)
          sum (loop for px from x below (+ x width)
                    count (= text (ui-pixel pixels px py))))))

(test the-staff-space-follows-the-font
  (with-surface-ui (:width 400 :height 200 :size 16)
    (let ((line (clonsol::ui-line-height clonsol::*ui*)))
      (is (= (round (* 2 line) 3) (clonsol::staff-space)) "two thirds of a line of text")
      (is (= (* 8 (clonsol::staff-space)) (clonsol::staff-slot)) "a staff and two spaces above and below it")
      (let ((clonsol::*staff-space* 5))
        (is (= 5 (clonsol::staff-space)) "or the size a small picture is drawn with")))))

(test pictures-of-notes-rests-and-accidentals
  (with-surface-ui (:width 400 :height 100)
    (let ((counts (loop for picture in '(16 8 4 2 1 :dot :rest :sharp :flat)
                        for x from 20 by 40
                        do (clonsol::draw-picture picture x 10 48 :text)
                        collect (text-pixels (- x 20) 10 40 48))))
      (is (every (lambda (count) (< 10 count)) counts) "each is drawn: ~S" counts)
      (destructuring-bind (whole half quarter eighth sixteenth dot &rest signs) counts
        (declare (ignore signs))
        (is (< whole half) "a half note has a stem")
        (is (< half quarter) "a quarter's head is filled")
        (is (< quarter eighth sixteenth) "a flag for an eighth, two for a sixteenth")
        (is (< quarter dot) "and a dot beside a dotted note"))
      (is (zerop (text-pixels 0 60 400 40)) "nothing below the 48 pixels they were given")
      (is (null clonsol::*staff-space*) "the staves keep their own size"))))

(test a-curve-goes-through-its-points
  (let* ((points '((0 0) (1 2) (3 1) (4 4)))
         (curve (clonsol::curve-through points 4)))
    (is (= 13 (length curve)) "three between each two points")
    (loop for (x y) in points
          for (cx cy) in (loop for rest on curve by (lambda (list) (nthcdr 4 list)) collect (first rest))
          do (is (and (< (abs (- x cx)) 0.001) (< (abs (- y cy)) 0.001))))))

(test the-g-clef-turns-the-right-way
  (let* ((clef clonsol::*treble-clef*)
         (top (reduce #'min clef :key #'second))
         (loop-points (remove-if-not (lambda (point) (< (second point) (+ top 1.5))) clef))
         (left (reduce #'min clef :key #'first)))
    (is (< top -3) "it reaches over the top line, three spaces above the G line")
    (is (> (reduce #'max clef :key #'second) 1) "and under the bottom line, one space below it")
    (is (> (reduce #'max loop-points :key #'first) (- (reduce #'min loop-points :key #'first)))
        "the loop at the top is on the right")
    (is (< -1.5 (second (find left clef :key #'first)) 1) "the bowl is widest on the left, by the G line")
    (is (> (- left) (reduce #'max clef :key #'first)) "and reaches further left than anything does to the right")))
