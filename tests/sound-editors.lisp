(in-package #:clonsol-tests)

;;; What the sound effect, music and sheet music editors share (item 164).

(def-suite sound-editors-suite :in clonsol-suite)
(in-suite sound-editors-suite)

(test names-come-from-a-message-list
  (let ((names (clonsol::msg-list :wave-names)))
    (is (= 7 (length names)))
    (is (equal (clonsol::msg :wave-names) (format nil "~{~A~^/~}" names)))
    (is (= (reduce #'max names :key #'length)
           (length (nth (clonsol::longest-name-index :wave-names) names))))))

(test a-cart-entry-is-replaced-in-order
  (flet ((data () (list (list :id 1 :a 1) (list :id 5 :a 5))))
    (is (equal '((:id 1 :a 1) (:id 3 :a 3) (:id 5 :a 5)) (clonsol::replace-cart-entry (data) 3 '(:id 3 :a 3))))
    (is (equal '((:id 1 :a 1) (:id 5 :b 5)) (clonsol::replace-cart-entry (data) 5 '(:id 5 :b 5))))
    (is (equal '((:id 5 :a 5)) (clonsol::replace-cart-entry (data) 1 nil)) "nil takes it out")))

(test a-playing-editor-redraws-when-what-it-shows-changes
  ;; Item 144: the music editor asks for a redraw when the pattern or a
  ;; note playing changes, not every frame.
  (with-music-editor (editor)
    (arrange editor)
    (sfx-keys editor :left :space)
    (is-true (clonsol::music-playing editor))
    (is (equal (clonsol::msg :stop-button) (clonsol::button-text (clonsol::music-play-button editor))))
    (clonsol::editor-update editor)
    (let ((count clonsol::*redraw-count*)
          (shown (clonsol::music-shown editor)))
      (is (eql 0 (first shown)) "the pattern playing")
      (clonsol::draw-editor editor 0 30 800 370)
      (is (= count clonsol::*redraw-count*) "drawing asks for nothing")
      (clonsol::editor-update editor)
      (is (= count clonsol::*redraw-count*) "nor a frame where the same notes play")
      (loop repeat 100
            while (equal shown (clonsol::music-shown editor))
            do (audio-samples 512))
      (is (not (equal shown (clonsol::music-shown editor))))
      (clonsol::editor-update editor)
      (is (< count clonsol::*redraw-count*) "a frame where the music moved on asks for one"))
    (sfx-keys editor :space)
    (clonsol::editor-update editor)
    (is (null (clonsol::music-shown-last editor)) "stopped, nothing is shown playing")
    (is (equal (clonsol::msg :play-button) (clonsol::button-text (clonsol::music-play-button editor))))))

(test a-playing-editor-notices-the-end-of-the-music
  (with-music-editor (editor)
    (arrange editor)
    (sfx-keys editor :left :space)
    (clonsol:music-stop)
    (audio-samples 512)
    (clonsol::editor-update editor)
    (is (null (clonsol::music-playing editor)) "the music ended, so the editor no longer plays")))
