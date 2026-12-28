(in-package #:clonsol-tests)

;;; Laying out and drawing the music tracker: the channels' widgets and
;;; notes, the song's cards, and the list of sounds. The helpers are in
;;; editor-music.lisp.

(def-suite editor-music-draw-suite :in clonsol-suite)
(in-suite editor-music-draw-suite)

(defun rects-apart-p (rects)
  "True if no two of RECTS, (x y width height), overlap."
  (loop for ((ax ay aw ah) . others) on rects
        always (loop for (bx by bw bh) in others
                     never (and (< ax (+ bx bw)) (< bx (+ ax aw)) (< ay (+ by bh)) (< by (+ ay ah))))))

(test the-channels-widgets-and-notes-stand-apart
  ;; Beside the notes in two rows or in one, or over them (LAY-OUT-CHANNEL).
  (dolist (size (list '(140 800) (list clonsol::*narrowest-columns* 700) (list clonsol::*narrowest-columns* 400)
                      '(48 1100) '(64 400)))
    (with-surface-ui (:width 2000 :height 1100 :size 17)
      (let ((width (* (first size) (clonsol::ui-cell-width clonsol::*ui*)))
            (bottom (second size)))
        (with-test-audio
          (let ((clonsol::*cart* nil)
                (editor (make-instance 'clonsol::music-editor)))
            (clonsol::layout-editor editor 0 30 width (- bottom 30))
            (loop for field in (clonsol::slot-fields editor)
                  for button in (clonsol::overview-buttons editor)
                  for mute in (clonsol::mute-toggles editor)
                  for solo in (clonsol::solo-toggles editor)
                  for notes in (clonsol::channel-rects editor)
                  collect notes into rects
                  append (mapcar #'clonsol::widget-rect (list field button mute solo)) into rects
                  do (is (<= (clonsol::label-pixels (clonsol::button-label button)) (- (clonsol::widget-width button) 4))
                         "~A: the button's label is whole" size)
                  finally (is (rects-apart-p rects) "~A" size)
                          (is (every (lambda (rect)
                                       (and (<= (+ (first rect) (third rect)) width)
                                            (<= (+ (second rect) (fourth rect)) bottom)))
                                     rects)
                              "~A: inside the editor" size))))))))

;;; The song as cards, and the list of sounds (the redesign of the editors).

(defmacro with-wide-music-editor ((editor) &body body)
  "As WITH-MUSIC-EDITOR in a window with room for the list of sounds."
  `(with-surface-ui (:width 1280 :height 800 :size 17)
     (with-test-audio
       (let ((clonsol::*cart* nil)
             (clonsol::*pattern-bank* (make-array 64 :initial-element nil))
             (,editor (make-instance 'clonsol::music-editor)))
         (clonsol::layout-editor ,editor 0 30 1280 770)
         ,@body))))

(test a-press-on-a-card-selects-its-pattern
  (with-wide-music-editor (editor)
    (arrange editor)
    (destructuring-bind (x y width height) (clonsol::list-rect editor)
      (declare (ignore width))
      (press-release-at editor (+ x (* 3 (clonsol::card-width editor)) 5) (+ y (floor height 2)))
      (is (= 3 (clonsol::music-pattern editor)))
      (clonsol::select-pattern editor 40)
      (clonsol::editor-update editor)
      (is (<= (clonsol::list-top editor) 39 41 (+ (clonsol::list-top editor) (clonsol::cards-shown editor) -1))
          "the selected pattern and the one after it are in view")
      (press-release-at editor (+ x 5) (+ y 5))
      (is (= (clonsol::list-top editor) (clonsol::music-pattern editor)))
      (finishes (clonsol::draw-editor editor 0 30 1280 770)))))

(test the-cards-say-the-loop-and-the-stop
  (is (equal '("" "|:" " :| ■")
             (mapcar (lambda (flags)
                       (clonsol::card-marks (clonsol::make-pattern :id 0 :channels '(1 nil nil nil) :flags flags)))
                     '(() (:loop-start) (:loop-end :stop))))))

(test a-sound-dragged-from-the-list-goes-to-the-channel-it-is-let-go-on
  (with-wide-music-editor (editor)
    (let ((list (clonsol::music-list editor)))
      (destructuring-bind (x y width height) (clonsol::sound-row-rect list 4)
        (let ((x (+ x (floor width 2))) (y (+ y (floor height 2))))
          (press-release-at editor x y)
          (is (null (pattern-data 0)) "a press puts it nowhere")
          (is (equal '(4 nil nil nil) (channel-sfx-ids)) "but lets it be heard")
          (destructuring-bind (left top wide high) (third (clonsol::channel-rects editor))
            (let ((to-x (+ left (floor wide 2))) (to-y (+ top (floor high 2))))
              (clonsol::editor-press editor x y)
              (clonsol::editor-drag editor to-x to-y)
              (finishes (clonsol::draw-editor editor 0 30 1280 770))
              (clonsol::editor-release editor to-x to-y)))
          (is (equal '((nil nil 4 nil) nil) (pattern-data 0)))
          (is (= 2 (clonsol::music-channel editor)))
          (is (= 1 (length (undo-steps editor))) "one change to undo")
          (clonsol::editor-press editor x y)
          (clonsol::editor-drag editor (+ x 400) 40)
          (clonsol::editor-release editor (+ x 400) 40)
          (is (= 1 (length (undo-steps editor))) "let go outside the channels it is dropped"))))))
