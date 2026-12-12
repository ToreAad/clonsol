(in-package #:clonsol-tests)

;;; The music tracker.

(def-suite editor-music-suite :in clonsol-suite)
(in-suite editor-music-suite)

(defmacro with-music-editor ((editor) &body body)
  "Run BODY with EDITOR laid out on a test surface, test sound effects 0-5 and no patterns."
  `(with-surface-ui (:width 800 :height 400)
     (with-test-audio
       (let ((clonsol::*cart* nil)
             (clonsol::*pattern-bank* (make-array 64 :initial-element nil)))
         (let ((,editor (make-instance 'clonsol::music-editor)))
           (clonsol::layout-editor ,editor 0 30 800 370)
           ,@body)))))

(defun pattern-data (id)
  (let ((pattern (svref clonsol::*pattern-bank* id)))
    (and pattern (list (clonsol::pattern-channels pattern) (clonsol::pattern-flags pattern)))))

(defun arrange (editor)
  "Pattern 0: sound effects 1 and 2, loop start; pattern 1: 3 and nothing, loop end."
  (sfx-keys editor :pageup :pageup :right :pageup :pageup :pageup :l
            :down :left :pageup :pageup :pageup :pageup :e))

(test arranging-patterns-from-the-keyboard
  (with-music-editor (editor)
    (arrange editor)
    (is (equal '((1 2 nil nil) (:loop-start)) (pattern-data 0)))
    (is (equal '((3 nil nil nil) (:loop-end)) (pattern-data 1)))
    (sfx-keys editor :pagedown :pagedown :pagedown :pagedown)
    (is (equal '((nil nil nil nil) (:loop-end)) (pattern-data 1)) "below 0 is nothing")
    (sfx-keys editor :x :e)
    (is (equal '((nil nil nil nil) (:stop)) (pattern-data 1)))))

(test fields-and-toggles-change-the-pattern
  (with-music-editor (editor)
    (clonsol::set-number (nth 2 (clonsol::slot-fields editor)) 4)
    (clonsol::flip (nth 2 (clonsol::flag-toggles editor)))
    (is (equal '((nil nil 4 nil) (:stop)) (pattern-data 0)))
    (clonsol::set-number (clonsol::pattern-field editor) 9)
    (is (= 9 (clonsol::music-pattern editor)))
    (is (= -1 (clonsol::field-value (nth 2 (clonsol::slot-fields editor)))) "the field shows pattern 9")))

(test every-change-can-be-undone-in-the-tracker
  (with-music-editor (editor)
    (arrange editor)
    (dotimes (i 9) (sfx-keys editor '(:ctrl :z)))
    (is (equal '((1 nil nil nil) nil) (pattern-data 0)))
    (is (null (pattern-data 1)))
    (is (= 0 (clonsol::music-pattern editor)) "undo shows the pattern it changed")
    (sfx-keys editor '(:ctrl :z) '(:ctrl :z))
    (is (null (pattern-data 0)) "an emptied pattern is gone")
    (dotimes (i 11) (sfx-keys editor '(:ctrl :y)))
    (is (equal '((3 nil nil nil) (:loop-end)) (pattern-data 1)))))

(defun audio-samples (count)
  "Render COUNT samples of the test audio state."
  (dotimes (i (ceiling count 512))
    (clonsol::render-audio-block clonsol::*audio-state*)))

(test a-song-arranged-here-plays-the-same-through-music
  (with-cart-home
    (with-music-editor (editor)
      (let ((sounds (loop for id below 6 collect (clonsol::sfx-to-data (clonsol::find-sfx id)))))
        (clonsol:new-cart "test-a")
        (setf (clonsol::cart-sfx clonsol::*cart*) sounds)
        (clonsol::install-cart-sfx sounds))
      (arrange editor)
      (clonsol:save-cart)
      (fill clonsol::*pattern-bank* nil)
      (clonsol:load-cart "test-a")
      (is (equal '((3 nil nil nil) (:loop-end)) (pattern-data 1)) "the patterns were saved with the cart")
      (flet ((heard ()
               (list (clonsol::playing-pattern) (channel-sfx-ids))))
        (clonsol:music 0)
        (let ((in-game (list (heard) (progn (audio-samples 1600) (heard)) (progn (audio-samples 1600) (heard)))))
          (is (equal '((0 (1 2 nil nil)) (1 (3 nil nil nil)) (0 (1 2 nil nil))) in-game) "~S" in-game)
          (clonsol:music-stop)
          (sfx-keys editor :up :space)
          (is (eq t (clonsol::music-playing editor)))
          (let ((in-editor (list (heard) (progn (audio-samples 1600) (heard)) (progn (audio-samples 1600) (heard)))))
            (is (equal in-game in-editor) "the editor plays it the same way")))))))

(test mute-solo-and-follow
  (with-music-editor (editor)
    (arrange editor)
    (sfx-keys editor :up :space)
    (audio-samples 512)
    (let ((gains (clonsol::audio-gains clonsol::*audio-state*)))
      (is (every (lambda (g) (= g 1.0)) gains))
      (sfx-keys editor :m)
      (audio-samples 512)
      (is (equal '(0.0 1.0 1.0 1.0) (coerce gains 'list)) "m mutes the channel")
      (sfx-keys editor :right :o)
      (audio-samples 512)
      (is (equal '(0.0 1.0 0.0 0.0) (coerce gains 'list)) "o plays only that channel"))
    (audio-samples 1000)
    (clonsol::keep-up-with-music editor)
    (is (= 1 (clonsol::music-pattern editor)) "the selection follows the song")
    (sfx-keys editor :space)
    (audio-samples 512)
    (is (null (clonsol::playing-pattern)))
    (clonsol:music 0)
    (audio-samples 512)
    (is (every (lambda (g) (= g 1.0)) (clonsol::audio-gains clonsol::*audio-state*))
        "the game's music is never muted")))

(test an-empty-pattern-does-not-play
  (with-music-editor (editor)
    (sfx-keys editor :space)
    (is (null (clonsol::music-playing editor)))
    (is (search "tomt" (clonsol::music-status editor)))))

(test enter-opens-the-sound-effect
  (with-music-editor (editor)
    (let ((clonsol::*editors* '())
          (clonsol::*tab* :music))
      (sfx-keys editor :pageup :pageup :pageup :return)
      (is (eq :sfx clonsol::*tab*))
      (is (= 2 (clonsol::sfx-editor-id (clonsol::tab-editor :sfx))))
      (setf clonsol::*tab* :music)
      (sfx-keys editor :pageup :keypad-enter)
      (is (eq :sfx clonsol::*tab*) "Keypad Enter too")
      (is (= 3 (clonsol::sfx-editor-id (clonsol::tab-editor :sfx)))))))

(test the-tracker-draws
  (with-music-editor (editor)
    (arrange editor)
    (sfx-keys editor :up :space)
    (finishes (clonsol::draw-editor editor 0 30 800 370))
    (is (inked-box))))

(test editor-music-undo-never-reaches-another-cart
  ;; item 072
  (with-cart-home
    (with-music-editor (editor)
      (clonsol:new-cart "test-a")
      (arrange editor)
      (clonsol::undo (clonsol::editor-undo editor))
      (clonsol:new-cart "test-b")
      (is (undo-and-redo-do-nothing-p editor))
      (is (null (clonsol::cart-music clonsol::*cart*))))))

;;; Buttons for a pointer alone (item 091).

(defun press-music-button (editor key)
  (let ((button (find key (clonsol::music-key-buttons editor) :key #'clonsol::key-button-key :test #'equal)))
    (clonsol::editor-press editor (1+ (clonsol::widget-x button)) (1+ (clonsol::widget-y button)))
    (clonsol::editor-release editor (1+ (clonsol::widget-x button)) (1+ (clonsol::widget-y button)))))

(test the-music-buttons-do-what-their-keys-do
  (flet ((result (press)
           (with-music-editor (editor)
             (let ((clonsol::*tab* :music)
                   (clonsol::*editors* (list (cons :sfx (make-instance 'clonsol::sfx-editor)))))
               (arrange editor)
               (sfx-keys editor :up)
               (funcall press editor '(:ctrl :c))
               (sfx-keys editor :down :down)
               (funcall press editor '(:ctrl :v))
               (sfx-keys editor :right)
               (funcall press editor :delete)
               (sfx-keys editor :left)
               (funcall press editor :return)
               (list (pattern-data 2) clonsol::*tab*
                     (clonsol::sfx-editor-id (clonsol::tab-editor :sfx)))))))
    (let ((keys (result (lambda (editor key) (sfx-keys editor key))))
          (buttons (result #'press-music-button)))
      (is (equal '(((1 nil nil nil) (:loop-start)) :sfx 1) keys))
      (is (equal keys buttons)))))

(test music-buttons-are-dim-with-nothing-to-act-on
  (with-music-editor (editor)
    (flet ((active (key) (clonsol::key-button-active-p
                          (find key (clonsol::music-key-buttons editor) :key #'clonsol::key-button-key :test #'equal))))
      (is (not (active :return)) "an empty channel has nothing to open")
      (is (not (active :delete)))
      (is (not (active '(:ctrl :v))))
      (sfx-keys editor :pageup)
      (is (active :return))
      (is (active :delete))
      (finishes (clonsol::draw-editor editor 0 30 800 370)))))

;;; The overview of the 64 sound effects from each channel's field (item 141).

(test the-overview-puts-a-sound-in-a-channel-and-plays-it
  (with-music-editor (editor)
    (let ((overview (clonsol::music-overview editor)))
      (press-middle-of editor (nth 2 (clonsol::overview-buttons editor)))
      (is (eql 2 (clonsol::overview-channel editor)) "each channel's button opens it")
      (is (= 2 (clonsol::music-channel editor)) "for that channel")
      (is (search "kanal 2" (clonsol::editor-status editor)))
      (clonsol::layout-editor editor 0 30 800 370)
      (finishes (clonsol::draw-editor editor 0 30 800 370))
      (press-overview-cell editor overview 4)
      (is (equal '((nil nil 4 nil) nil) (pattern-data 0)) "a press on a cell puts that sound in the channel")
      (is (equal '(nil nil 4 nil) (channel-sfx-ids)) "and plays it once, on that channel")
      (is (null (clonsol::overview-channel editor)) "and closes it")
      (is (= 1 (length (undo-steps editor))) "as one change")
      (sfx-keys editor '(:ctrl :z))
      (is (null (pattern-data 0)) "which undo takes back")
      (press-middle-of editor (nth 1 (clonsol::overview-buttons editor)))
      (is (null (clonsol::sfx-overview-selected overview)) "an empty channel marks none")
      (press-release-at editor 2 (- (clonsol::widget-y overview) 4))
      (is (null (clonsol::overview-channel editor)) "a press outside closes it")
      (is (null (pattern-data 0))))))

(test the-overview-buttons-fit-in-the-channels
  (dolist (columns (list 140 clonsol::*narrowest-columns*))
    (with-surface-ui (:width 2000 :height 700 :size 17)
      (let ((width (* columns (clonsol::ui-cell-width clonsol::*ui*))))
        (with-test-audio
          (let ((clonsol::*cart* nil)
                (editor (make-instance 'clonsol::music-editor)))
            (clonsol::layout-editor editor 0 30 width 670)
            (loop for field in (clonsol::slot-fields editor)
                  for button in (clonsol::overview-buttons editor)
                  for mute in (clonsol::mute-toggles editor)
                  for rect in (clonsol::channel-rects editor)
                  do (is (<= (length (clonsol::button-label button)) (clonsol::label-columns button))
                         "~D columns: the button's label is whole" columns)
                     (is (not (clonsol::inside-p field (clonsol::widget-x button) (clonsol::widget-y button)))
                         "it is beside or under the field")
                     (is (<= (clonsol::widget-x field) (clonsol::widget-x button)
                             (+ (clonsol::widget-x button) (clonsol::widget-width button))
                             (+ (first rect) (third rect)))
                         "in the channel's column")
                     (is (< (+ (clonsol::widget-y button) (clonsol::widget-height button)) (clonsol::widget-y mute))
                         "above the toggles")
                     (is (<= (+ (clonsol::widget-y mute) (clonsol::widget-height mute)) (second rect))
                         "and the picture")
                     (is (<= (+ (second rect) (fourth rect)) 700) "which ends inside the editor"))))))))

