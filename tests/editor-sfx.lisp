(in-package #:clonsol-tests)

;;; The sound effect editor.

(def-suite editor-sfx-suite :in clonsol-suite)
(in-suite editor-sfx-suite)

(defmacro with-sfx-editor ((editor &optional (id 10)) &body body)
  "Run BODY with EDITOR showing sound effect ID, laid out on a test surface."
  `(with-surface-ui (:width 640 :height 400)
     (with-test-audio
       (let ((clonsol::*cart* nil))
         (let ((,editor (make-instance 'clonsol::sfx-editor)))
           (clonsol::layout-editor ,editor 0 30 640 370)
           (clonsol::show-sfx ,editor ,id)
           ,@body)))))

(defun bank-notes (id)
  "Sound effect ID's notes as (pitch waveform volume effect) lists."
  (let ((sfx (clonsol::find-sfx id)))
    (and sfx (map 'list #'clonsol::note-data (clonsol::sfx-notes sfx)))))

(defun part-point (editor part column &optional (where :middle))
  "A window point in COLUMN of PART (:pitch, :volume, :wave, :effect): its top, middle or bottom."
  (destructuring-bind (name top height) (assoc part (clonsol::bar-parts editor))
    (declare (ignore name))
    (values (+ (clonsol::bars-left editor) (* column (clonsol::column-width editor)) 1)
            (ecase where (:top (1+ top)) (:middle (+ top (floor height 2))) (:bottom (+ top height -1))))))

(defun stroke (editor part from to &optional (where :middle))
  "Drag the mouse in PART from column FROM to column TO."
  (multiple-value-call #'clonsol::editor-press editor (part-point editor part from where))
  (multiple-value-call #'clonsol::editor-drag editor (part-point editor part to where))
  (multiple-value-call #'clonsol::editor-release editor (part-point editor part to where)))

(defun sfx-keys (editor &rest keys)
  (dolist (key keys)
    (clonsol::editor-event editor (if (listp key)
                                   (clonsol::make-key-event (car (last key)) (butlast key))
                                   (clonsol::make-key-event key)))))

(test every-change-can-be-undone
  (with-sfx-editor (editor)
    (stroke editor :pitch 0 3 :top)
    (clonsol::set-number (clonsol::speed-field editor) 12)
    (clonsol::set-number (clonsol::loop-end-field editor) 4)
    (sfx-keys editor :delete)
    (is (= 12 (clonsol::sfx-speed (clonsol::find-sfx 10))))
    (is (= 4 (clonsol::sfx-loop-end (clonsol::find-sfx 10))))
    (sfx-keys editor '(:ctrl :z))
    (is (= 4 (length (bank-notes 10))) "the cleared note is back")
    (sfx-keys editor '(:ctrl :z))
    (is (= 0 (clonsol::sfx-loop-end (clonsol::find-sfx 10))))
    (is (= 0 (clonsol::field-value (clonsol::loop-end-field editor))) "the field shows it")
    (sfx-keys editor '(:ctrl :z))
    (is (= 8 (clonsol::sfx-speed (clonsol::find-sfx 10))))
    (sfx-keys editor '(:ctrl :z))
    (is (null (clonsol::find-sfx 10)) "a whole stroke is one change")
    (clonsol::show-sfx editor 20)
    (sfx-keys editor '(:ctrl :y))
    (is (= 10 (clonsol::sfx-editor-id editor)) "redo shows the sound effect it changes")
    (is (= 4 (length (bank-notes 10))))))

(test changes-are-heard-at-once-while-it-loops
  (with-sfx-editor (editor 2)
    (sfx-keys editor :space)
    (is (equal '(nil nil nil 2) (channel-sfx-ids)))
    (clonsol::render-audio-block clonsol::*audio-state*)
    (let ((player (aref (clonsol::mixer-players (clonsol::audio-mixer clonsol::*audio-state*)) 3)))
      (is (= 26 (clonsol::sfx-note-pitch (clonsol::current-note player))))
      (sfx-keys editor :z)
      (is (= 24 (clonsol::sfx-note-pitch (clonsol::current-note player))) "the new note plays now")
      (sfx-keys editor '(:ctrl :z))
      (is (= 26 (clonsol::sfx-note-pitch (clonsol::current-note player))) "and so does undo")
      (sfx-keys editor :space)
      (is (equal '(nil nil nil nil) (channel-sfx-ids)) "space stops it"))))

(test the-preview-leaves-the-playing-songs-channel-alone
  ;; Item 066: music plays sound effect 5 on every channel, with channel 4 (3) muted.
  (with-sfx-editor (editor 2)
    (let ((clonsol::*pattern-bank* (make-array 64 :initial-element nil))
          (pattern (clonsol::make-pattern :id 0 :channels '(5 5 5 5) :flags '(:loop-end))))
      (clonsol::install-pattern pattern)
      (clonsol::audio-command :music pattern '(0 1 2 3) 0)
      (clonsol::audio-command :mute '(3))
      (is (clonsol::music-holds-channel-p 3))
      (sfx-keys editor :z)
      (is (equal '(5 5 5 5) (channel-sfx-ids)) "a piano key does not take the song's channel")
      (is (equal '(24) (mapcar #'first (remove nil (bank-notes 2) :key #'first)))
          "but the note is still entered")
      (sfx-keys editor :space)
      (is (not (clonsol::sfx-playing editor)) "Space does not start over the song")
      (is (equal '(5 5 5 5) (channel-sfx-ids)))
      (setf (clonsol::sfx-playing editor) t)
      (sfx-keys editor :space)
      (is (equal '(5 5 5 5) (channel-sfx-ids)) "and stopping leaves the song's channel playing")
      (is (clonsol::sfx-player-playing-p
           (aref (clonsol::mixer-players (clonsol::audio-mixer clonsol::*audio-state*)) 3)))
      (clonsol::audio-command :music-stop 0)
      (clonsol::render-audio-block clonsol::*audio-state*)
      (is (not (clonsol::music-holds-channel-p 3)))
      (sfx-keys editor :x)
      (is (equal '(nil nil nil 2) (channel-sfx-ids)) "without music the preview plays again"))))

(test the-tracker-and-the-piano
  (with-sfx-editor (editor)
    (sfx-keys editor :tab)
    (is (eq :tracker (clonsol::sfx-view editor)))
    (sfx-keys editor :z :x :c)
    (is (equal '(24 26 28) (mapcar #'first (bank-notes 10))) "Z X C are C D E")
    (sfx-keys editor :up :right :|5| :right :|7|)
    (is (equal '(28 5 7 0) (third (bank-notes 10))) "digits set the waveform and volume")
    (sfx-keys editor :pageup :left :left :q)
    (is (= 48 (first (third (bank-notes 10)))) "Q is C an octave up; Page Up adds another")
    (sfx-keys editor :up :backspace)
    (is (equal '(24 nil 48) (mapcar #'first (bank-notes 10))) "Backspace clears the note before the cursor")))

(test an-edited-sound-effect-prints-back-as-code
  (with-sfx-editor (editor)
    (sfx-keys editor :z :s :x :space)
    (funcall (clonsol::button-action (nth 6 (clonsol::wave-buttons editor))))
    (sfx-keys editor :delete :right :v)
    (clonsol::set-number (clonsol::speed-field editor) 5)
    (clonsol::set-number (clonsol::loop-end-field editor) 6)
    (let* ((edited (clonsol::find-sfx 10))
           (code (clonsol:sfx-code 10)))
      (is (eq 'clonsol:defsfx (first code)))
      (clonsol::store-sfx 10 nil)
      (eval code)
      (let ((again (clonsol::find-sfx 10)))
        (is (equalp (clonsol::sfx-notes edited) (clonsol::sfx-notes again)) "~S" code)
        (is (= 5 (clonsol::sfx-speed again)))
        (is (= 6 (clonsol::sfx-loop-end again)))))))

(test edits-go-into-the-cart
  (with-cart-home
    (with-sfx-editor (editor 7)
      (clonsol:new-cart "test-a")
      (sfx-keys editor :z :x)
      (is (equal '((24 2 5 0) (26 2 5 0))
                 (mapcar (lambda (note) (list (first note) (clonsol::waveform-number (second note))
                                              (third note) (clonsol::effect-number (fourth note))))
                         (getf (find 7 (clonsol::cart-sfx clonsol::*cart*) :key (lambda (p) (getf p :id)))
                               :notes))))
      (clonsol:save-cart)
      (clonsol:load-cart "test-a")
      (is (equal '((24 2 5 0) (26 2 5 0)) (bank-notes 7))))))

(test editor-sfx-undo-never-reaches-another-cart
  ;; item 072
  (with-cart-home
    (with-sfx-editor (editor 7)
      (clonsol:new-cart "test-a")
      (sfx-keys editor :z :x)
      (clonsol::undo (clonsol::editor-undo editor))
      (clonsol:new-cart "test-b")
      (is (undo-and-redo-do-nothing-p editor))
      (is (null (clonsol::cart-sfx clonsol::*cart*))))))

(test a-preview-stays-one-note-when-the-sound-effect-changes
  ;; Item 073: an edit while a piano key's note sounds used to swap the
  ;; whole sound effect into the preview's channel.
  (with-sfx-editor (editor 10)
    (clonsol::install-sfx (clonsol::make-sfx :id 10 :speed 60
                                             :notes (loop for i below 8 collect (list (+ 20 i) :square 5))))
    (clonsol::show-sfx editor 10)
    (setf (clonsol::sfx-cursor editor) 5)
    (clonsol::enter-pitch editor 40)
    (setf (clonsol::sfx-cursor editor) 2)
    (sfx-keys editor :up)
    (let ((player (clonsol::mixer-player (clonsol::audio-mixer clonsol::*audio-state*) 3)))
      (is (= 1 (length (clonsol::sfx-notes (clonsol::sfx-player-sfx player)))))
      (dotimes (i 100) (clonsol::render-audio-block clonsol::*audio-state*))
      (is (not (clonsol::sfx-player-playing-p player)) "the preview ended after its note"))))

(test an-empty-sound-effect-plays-nothing-in-the-editor
  (with-sfx-editor (editor 10)
    (clonsol::install-sfx (clonsol::make-sfx :id 0 :notes '((30 :square 5)) :loop '(0 1)))
    (clonsol:sfx 0 :channel 0 :loop t)
    (clonsol::set-number (clonsol::speed-field editor) 12)
    (clonsol::toggle-playing editor)
    (clonsol::render-safely clonsol::*audio-state*)
    (is (= 0 (clonsol::audio-errors clonsol::*audio-state*)))
    (is (equal '(0 nil nil nil) (channel-sfx-ids)))))

;;; The piano on screen and the buttons (item 091).

(defmacro with-tall-sfx-editor ((editor &key (width 960) (height 700)) &body body)
  "Like WITH-SFX-EDITOR in a window tall enough for the piano."
  `(with-surface-ui (:width ,width :height ,height :size 17)
     (with-test-audio
       (let ((clonsol::*cart* nil))
         (let ((,editor (make-instance 'clonsol::sfx-editor)))
           (clonsol::layout-editor ,editor 0 30 ,width (- ,height 30))
           (clonsol::show-sfx ,editor 10)
           ,@body)))))

(defun piano-point (editor offset)
  "A window point on the screen piano's key OFFSET semitones above its C."
  (piano-key-point (clonsol::sfx-piano editor) offset))

(defun press-piano (editor offset)
  (destructuring-bind (x y) (piano-point editor offset)
    (clonsol::editor-press editor x y)
    (clonsol::editor-release editor x y)))

(test the-screen-piano-enters-what-the-piano-keys-enter
  (let ((offsets '(0 1 4 6 12 13 24)))
    (flet ((entered (enter)
             (with-tall-sfx-editor (editor)
               (is (member (clonsol::sfx-piano editor) (clonsol::editor-widgets editor)) "the piano is shown")
               (dolist (offset offsets) (funcall enter editor offset))
               (list (bank-notes 10) (clonsol::sfx-cursor editor)))))
      (let ((by-keys (entered (lambda (editor offset) (sfx-keys editor (nth offset clonsol::*piano-keys*)))))
            (by-screen (entered #'press-piano)))
        (is (equal '(24 25 28 30 36 37 48) (mapcar #'first (first by-keys))))
        (is (equal by-keys by-screen) "the screen piano enters the same notes and moves on the same")))))

(test the-screen-piano-enters-in-the-tracker-whatever-the-column
  (with-tall-sfx-editor (editor)
    (sfx-keys editor :tab :right :right)
    (press-piano editor 2)
    (is (equal '((26 2 5 0)) (bank-notes 10)) "not a volume of 2, as the key 2 would give there")))

(test a-drag-along-the-piano-plays-without-entering
  (with-tall-sfx-editor (editor)
    (destructuring-bind (x0 y0) (piano-point editor 0)
      (destructuring-bind (x1 y1) (piano-point editor 4)
        (destructuring-bind (x2 y2) (piano-point editor 7)
          (clonsol::editor-press editor x0 y0)
          (is (equal '(nil nil nil 10) (channel-sfx-ids)) "the press is heard")
          (clonsol::editor-drag editor x1 y1)
          (clonsol::editor-drag editor (1+ x1) y1)
          (clonsol::editor-drag editor x2 y2)
          (clonsol::render-audio-block clonsol::*audio-state*)
          (let ((player (aref (clonsol::mixer-players (clonsol::audio-mixer clonsol::*audio-state*)) 3)))
            (is (= 31 (clonsol::sfx-note-pitch (clonsol::current-note player))) "the last key passed is heard"))
          (clonsol::editor-release editor x2 y2))))
    (is (equal '((24 2 5 0)) (bank-notes 10)) "only the pressed key is entered")
    (is (= 1 (clonsol::sfx-cursor editor)))
    (is (= 1 (length (undo-steps editor))) "one change to undo")))

(test the-screen-piano-leaves-the-songs-channel-alone
  (with-tall-sfx-editor (editor)
    (let ((clonsol::*pattern-bank* (make-array 64 :initial-element nil))
          (pattern (clonsol::make-pattern :id 0 :channels '(5 5 5 5) :flags '(:loop-end))))
      (clonsol::install-pattern pattern)
      (clonsol::audio-command :music pattern '(0 1 2 3) 0)
      (press-piano editor 0)
      (destructuring-bind (x y) (piano-point editor 4)
        (clonsol::editor-press editor x y)
        (clonsol::editor-drag editor (first (piano-point editor 7)) y)
        (clonsol::editor-release editor x y))
      (is (equal '(5 5 5 5) (channel-sfx-ids)) "neither a press nor a drag takes the song's channel")
      (is (equal '(24 28) (mapcar #'first (bank-notes 10))) "the notes are still entered"))))

(test the-sfx-buttons-do-what-their-keys-do
  (flet ((result (inputs)
           (with-tall-sfx-editor (editor)
             (sfx-keys editor :z :x :c :v)
             (dolist (input inputs)
               (if (and (consp input) (eq (first input) :button))
                   (let ((button (find (second input) (clonsol::sfx-key-buttons editor)
                                       :key #'clonsol::key-button-key :test #'equal)))
                     (clonsol::editor-press editor (1+ (clonsol::widget-x button)) (1+ (clonsol::widget-y button)))
                     (clonsol::editor-release editor (1+ (clonsol::widget-x button)) (1+ (clonsol::widget-y button))))
                   (sfx-keys editor input)))
             (list (bank-notes 10) (bank-notes 11)))))
    (let ((keys (result '(:left :delete :backspace (:ctrl :c) (:ctrl :right) (:ctrl :v))))
          (buttons (result '(:left (:button :delete) (:button :backspace) (:button (:ctrl :c))
                             (:ctrl :right) (:button (:ctrl :v))))))
      (is (equal '((24 2 5 0) (26 2 5 0)) (first keys)) "f cleared, then e before it; trailing rests dropped")
      (is (equal (first keys) (second keys)) "pasted into the next sound effect")
      (is (equal keys buttons)))))

;;; A playing sound redraws when its note changes (item 144).

(test a-playing-sound-redraws-when-its-note-changes
  (with-sfx-editor (editor 2)
    (sfx-keys editor :right :z :space)
    (is (equal (clonsol::msg :stop-button) (clonsol::button-text (clonsol::play-button editor)))
        "the play button shows it plays")
    (clonsol::render-audio-block clonsol::*audio-state*)
    (clonsol::editor-update editor)
    (let ((count clonsol::*redraw-count*)
          (note (clonsol::playing-note editor)))
      (is (integerp note))
      (clonsol::draw-editor editor 0 30 640 370)
      (is (= count clonsol::*redraw-count*) "drawing asks for nothing")
      (clonsol::render-audio-block clonsol::*audio-state*)
      (when (eql note (clonsol::playing-note editor))
        (clonsol::editor-update editor)
        (is (= count clonsol::*redraw-count*) "nor a frame where the same note plays"))
      (loop repeat 100
            while (eql note (clonsol::playing-note editor))
            do (clonsol::render-audio-block clonsol::*audio-state*))
      (is (not (eql note (clonsol::playing-note editor))) "the next note plays")
      (clonsol::editor-update editor)
      (is (< count clonsol::*redraw-count*) "a frame where the next note plays asks for one"))
    (sfx-keys editor :space)
    (clonsol::editor-update editor)
    (is (null (clonsol::sfx-playing-shown editor)) "stopped, no note is shown playing")))

;;; The overview of the 64 sound effects (item 141).

(defun press-release-at (editor x y)
  (clonsol::editor-press editor x y)
  (clonsol::editor-release editor x y))

(defun press-middle-of (editor widget)
  (press-release-at editor (+ (clonsol::widget-x widget) (floor (clonsol::widget-width widget) 2))
            (+ (clonsol::widget-y widget) (floor (clonsol::widget-height widget) 2))))

(defun press-overview-cell (editor overview id)
  (destructuring-bind (x y width height) (clonsol::overview-cell-rect overview id)
    (press-release-at editor (+ x (floor width 2)) (+ y (floor height 2)))))

(test the-lyd-overview-opens-a-sound
  (with-tall-sfx-editor (editor)
    (let ((overview (clonsol::sfx-editor-overview editor)))
      (press-middle-of editor (clonsol::overview-button editor))
      (is (clonsol::overview-shown editor) "the button by «Lyd» opens it")
      (is (= 10 (clonsol::sfx-overview-selected overview)) "with the sound edited marked")
      (clonsol::layout-editor editor 0 30 960 670)
      (is (eq overview (first (clonsol::editor-widgets editor))) "over the editor's widgets")
      (is (equal (clonsol::msg :sfx-overview-status) (clonsol::editor-status editor)))
      (finishes (clonsol::draw-editor editor 0 30 960 670))
      (sfx-keys editor :z)
      (is (null (bank-notes 10)) "the piano keys do nothing while it is open")
      (press-overview-cell editor overview 4)
      (is (= 4 (clonsol::sfx-editor-id editor)) "a press on a cell opens that sound")
      (is (not (clonsol::overview-shown editor)) "and closes it")
      (press-middle-of editor (clonsol::overview-button editor))
      (press-release-at editor (+ (clonsol::widget-x overview) 2) (- (clonsol::widget-y overview) 4))
      (is (not (clonsol::overview-shown editor)) "a press outside closes it")
      (is (= 4 (clonsol::sfx-editor-id editor)))
      (press-middle-of editor (clonsol::overview-button editor))
      (is (clonsol::editor-cancel editor))
      (is (not (clonsol::overview-shown editor)) "so does Esc")
      (press-middle-of editor (clonsol::overview-button editor))
      (sfx-keys editor :right :down :return)
      (is (= 13 (clonsol::sfx-editor-id editor)) "the arrows and Enter choose too")
      (is (null (undo-steps editor)) "choosing changes nothing"))))

(defmacro with-finger-shell ((width height) &body body)
  `(with-surface-ui (:width ,width :height ,height :size 17)
     (with-test-loop
       (with-test-audio
         (let ((clonsol::*console* (clonsol::make-console))
               (clonsol::*tab* :console)
               (clonsol::*editors* '())
               (clonsol::*cart* nil)
               (clonsol::*seat* (clonsol::make-seat)))
           ,@body)))))

(defun tap-on (widget-or-rect)
  "A finger's tap in the middle of a widget or a rectangle (x y width height), and a frame drawn."
  (destructuring-bind (x y width height)
      (if (listp widget-or-rect)
          widget-or-rect
          (list (clonsol::widget-x widget-or-rect) (clonsol::widget-y widget-or-rect)
                (clonsol::widget-width widget-or-rect) (clonsol::widget-height widget-or-rect)))
    (finger (+ x (floor width 2)) (+ y (floor height 2)) t)
    (finger (+ x (floor width 2)) (+ y (floor height 2)) nil)
    (clonsol::draw-shell)))

(test the-overview-is-usable-with-a-finger
  ;; Item 136's sizes: a phone's window in its two heights.
  (dolist (size '((1500 700) (2000 900)))
    (destructuring-bind (width height) size
      (with-finger-shell (width height)
        (clonsol::show-tab :sfx)
        (clonsol::draw-shell)
        (let* ((editor (clonsol::tab-editor :sfx))
               (overview (clonsol::sfx-editor-overview editor)))
          (tap-on (clonsol::overview-button editor))
          (is (clonsol::overview-shown editor) "~D by ~D: a tap opens it" width height)
          (multiple-value-bind (cell-width cell-height) (clonsol::overview-cell-size overview)
            (is (>= cell-height (* 2 (clonsol::ui-line-height clonsol::*ui*))) "cells two lines high at least")
            (is (>= cell-width (* 6 (clonsol::ui-cell-width clonsol::*ui*)))))
          (is (<= (+ (clonsol::widget-y overview) (clonsol::widget-height overview))
                  (clonsol::seat-status-top clonsol::*seat*))
              "above the status row")
          (tap-on (clonsol::overview-cell-rect overview 5))
          (is (= 5 (clonsol::sfx-editor-id editor)) "a tap on a cell chooses it")
          (is (not (clonsol::overview-shown editor))))))))


;;; Item 192: another sound effect is shown from its first note; Home and End.

(test another-sound-effect-starts-at-its-first-note
  (with-sfx-editor (editor 10)
    (sfx-keys editor :z :x :c)
    (is (= 3 (clonsol::sfx-cursor editor)))
    (sfx-keys editor '(:ctrl :right))
    (is (= 11 (clonsol::sfx-editor-id editor)))
    (is (= 0 (clonsol::sfx-cursor editor)) "the cursor does not stay where it was in the other one")
    (sfx-keys editor :z)
    (is (equal '((24 2 5 0)) (bank-notes 11)) "so the first key is the first note")
    (sfx-keys editor '(:ctrl :left))
    (is (= 0 (clonsol::sfx-cursor editor)))
    (sfx-keys editor :end)
    (is (= 3 (clonsol::sfx-cursor editor)) "End: after the last note written")
    (sfx-keys editor :home)
    (is (= 0 (clonsol::sfx-cursor editor)) "Home: the first note")
    (sfx-keys editor :tab :end)
    (is (= 3 (clonsol::sfx-cursor editor)) "in the tracker too")
    (clonsol::show-sfx editor 10)
    (is (= 3 (clonsol::sfx-cursor editor)) "showing the same one again moves nothing")
    (clonsol::edit-sfx editor "full"
                       (lambda (sfx) (clonsol::rebuild-sfx sfx :data (make-array 32 :initial-element '(24 2 5 0)))))
    (sfx-keys editor :end)
    (is (= 31 (clonsol::sfx-cursor editor)) "a full sound effect: its last note")))
