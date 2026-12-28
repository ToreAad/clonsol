(in-package #:clonsol-tests)

;;; Drawing the sheet music editor (src/editor-score-draw.lisp), with the
;;; helpers of tests/editor-score.lisp; backlog items 112 and 125.

(def-suite editor-score-draw-suite :in clonsol-suite)
(in-suite editor-score-draw-suite)

(test the-score-draws
  (with-score-editor (editor)
    (set-staves editor 3)
    (set-field editor (clonsol::key-field editor) -3)
    (type-score editor :|1| :c :|2| "." :e :|8| :g :|6| :a :a :|0| :|4| :c :pagedown :c "+" :|8| :d :e)
    (set-field editor (clonsol::key-field editor) 4)
    (clonsol::flip (clonsol::score-loop-toggle editor))
    (dotimes (i 8) (type-score editor :|1| :c))
    (type-score editor :space)
    (clonsol::layout-editor editor 0 30 960 670)
    (is (< 1 (length (clonsol::system-ranges (clonsol::shown-score editor) 940))) "the bars wrap onto more systems")
    (finishes (clonsol::draw-editor editor 0 30 960 670))
    (destructuring-bind (left top width height) (clonsol::notes-area editor)
      (let ((pixels (clonsol::read-ui-pixels))
            (ink (clonsol::color-rgb clonsol::*ink*))
            (paper (clonsol::color-rgb clonsol::*paper*)))
        (is (= paper (ui-pixel pixels (+ left width -2) (+ top height -2))) "on paper")
        (is (< 1000 (loop for y from top below (+ top height)
                          sum (loop for x from left below (+ left width)
                                    count (= ink (ui-pixel pixels x y)))))
            "notes and staves in ink")))))

(test ties-and-beams-draw
  (with-score-editor (editor)
    (type-score editor :|8| :c :d :e :f :|6| :g :a :h :c :|8| :d :|2| :c :|1| :g)
    (type-score editor :|2| "." :e :|1| :e :t)
    (finishes (clonsol::draw-editor editor 0 30 960 670))))

(test the-mouse-shows-the-note-it-would-write
  (with-score-editor (editor)
    (let ((clonsol::*input* (clonsol::make-input)))
      (destructuring-bind (x y) (staff-point editor 0 0 4 6)
        (setf (clonsol::in-window-x clonsol::*input*) x
              (clonsol::in-window-y clonsol::*input*) y)
        (clonsol::editor-hover editor x y)
        (is (equal '(0 0 4 32) (clonsol::mouse-place editor)) "g4 at the second beat")
        (flet ((ghost-pixels ()
                 (clonsol::draw-editor editor 0 30 960 670)
                 (let ((pixels (clonsol::read-ui-pixels))
                       (ghost (clonsol::color-rgb clonsol::*score-ghost*)))
                   (loop for dy from -20 to 20
                         sum (loop for dx from -10 to 40
                                   count (= ghost (ui-pixel pixels (+ x dx) (+ y dy))))))))
          (is (< 10 (ghost-pixels)) "a pale note and its name there")
          (clonsol::choose-tool editor :erase)
          (is (zerop (ghost-pixels)) "none with the eraser")
          (clonsol::choose-tool editor :write)
          (clonsol::move-score-cursor editor :time 4)
          (type-score editor :g)
          (is (zerop (ghost-pixels)) "none on a note's own head, where a press takes hold of it"))))))

(test the-eraser-marks-the-note-it-would-take
  (with-score-editor (editor)
    (type-score editor :c :d)
    (clonsol::choose-tool editor :erase)
    (let ((clonsol::*input* (clonsol::make-input)))
      (destructuring-bind (x y) (staff-point editor 0 0 5 0)
        (setf (clonsol::in-window-x clonsol::*input*) x
              (clonsol::in-window-y clonsol::*input*) y)
        (clonsol::editor-hover editor x y)
        (is (equal '(0 0 4) (clonsol::eraser-place editor)) "the note at that time, whatever the height")
        (clonsol::draw-editor editor 0 30 960 670)
        (destructuring-bind (hx hy) (staff-point editor 0 0 4 9)
          (let ((pixels (clonsol::read-ui-pixels))
                (red (clonsol::color-rgb clonsol::*score-playing*)))
            (is (< 10 (loop for dy from -8 to 8
                            sum (loop for dx from -4 to 20
                                      count (= red (ui-pixel pixels (+ hx dx) (+ hy dy))))))
                "d4 is drawn in red")))))))

;;; Redrawing only when what is shown changes (item 144).

(test a-move-within-one-place-asks-for-no-redraw
  (with-score-editor (editor)
    (destructuring-bind (x y) (staff-point editor 0 0 4 6)
      (clonsol::editor-hover editor x y)
      (let ((count clonsol::*redraw-count*))
        (clonsol::editor-hover editor (1+ x) y)
        (is (= count clonsol::*redraw-count*) "the same place: no redraw")
        (destructuring-bind (x2 y2) (staff-point editor 0 1 4 6)
          (clonsol::editor-hover editor x2 y2))
        (is (< count clonsol::*redraw-count*) "another place: a redraw")))))

(test playing-asks-for-a-redraw-when-the-sixteenth-moves-on
  (with-score-editor (editor)
    (type-score editor :c :d :e :f)
    (clonsol::toggle-music editor)
    (is-true (clonsol::music-playing editor))
    (clonsol::editor-update editor)
    (let ((count clonsol::*redraw-count*))
      (clonsol::draw-editor editor 0 30 960 670)
      (is (= count clonsol::*redraw-count*) "drawing asks for nothing")
      (clonsol::editor-update editor)
      (is (= count clonsol::*redraw-count*) "nor a frame where the place playing is the same"))
    (setf (clonsol::music-shown-last editor) '(0 15))
    (let ((count clonsol::*redraw-count*))
      (clonsol::editor-update editor)
      (is (< count clonsol::*redraw-count*) "a frame where it moved on asks for one"))))

(test the-widgets-fill-the-width-of-a-tall-window
  (with-score-editor (editor)
    (clonsol::layout-editor editor 0 30 500 900)
    (let ((widgets (clonsol::score-widgets editor)))
      (is (= 4 (length (remove-duplicates (mapcar #'clonsol::widget-y widgets)))) "four rows")
      (is (every (lambda (widget)
                   (and (<= 0 (clonsol::widget-x widget))
                        (<= (+ (clonsol::widget-x widget) (clonsol::widget-width widget)) 500)))
                 widgets)))
    (destructuring-bind (left top width height) (clonsol::notes-area editor)
      (declare (ignore left height))
      (is (> width 480))
      (is (< top 300) "most of the window is for the staves"))))

(test a-row-that-nearly-fits-stays-one-row
  (with-score-editor (editor)
    (flet ((rows (width)
             (clonsol::layout-editor editor 0 30 width 600)
             (let ((widgets (clonsol::score-widgets editor)))
               (is (every (lambda (widget) (<= (+ (clonsol::widget-x widget) (clonsol::widget-width widget)) width))
                          widgets))
               (length (remove-duplicates (mapcar #'clonsol::widget-y widgets))))))
      (let ((cell (clonsol::ui-cell-width clonsol::*ui*)))
        (is (= 2 (rows (* 100 cell))))
        (is (= 2 (rows (* 82 cell))) "narrower widgets")
        (is (< 2 (rows (* 60 cell))) "far too narrow: broken in two")))))

(test the-piano-shows-where-two-systems-fit-with-it
  (with-score-editor (editor)
    (let* ((system (clonsol::system-height (clonsol::shown-score editor)))
           (piano (* 2 (clonsol::ui-line-height clonsol::*ui*)))
           (room (+ system system piano (clonsol::ui-cell-width clonsol::*ui*))))
      (is (= piano (clonsol::score-piano-height room system))
          "the gap below the last system is not needed")
      (is (zerop (clonsol::score-piano-height (1- room) system)))
      (is (= 2 (clonsol::whole-systems (* 2 system) system))))))
