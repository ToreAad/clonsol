(in-package #:clonsol.editors)

;;; Laying out and drawing the music tracker (design.md, "Editors"): the
;;; list of sounds at the left of a wide window, the song as a row of cards,
;;; one a pattern, and under it the selected pattern's four channels, each
;;; with its widgets and its notes. The editor, the changes, playing and the
;;; keys are in editor-music.lisp.

(defun song-rows (editor cells)
  "The rows of the selected pattern's widgets, for PLACE-ROW: one where they have room in CELLS, else two."
  (let ((pattern (with-cells (cons (pattern-field editor) (flag-toggles editor)) '(14 11 11 9)))
        (keys (with-cells (music-key-buttons editor) '(10 6 4 4))))
    (if (<= (row-cells (append pattern keys)) cells)
        (list (append pattern keys))
        (list pattern keys))))

(defun card-height (height)
  "The height of a pattern's card in an editor HEIGHT pixels high: room for
its four channels, or in a low window for its number alone."
  (let ((line (ui-line-height *ui*)))
    (if (< height (* 28 line)) (max (row-height) (round (* 3/2 line))) (* 5 line))))

(defun cards-shown (editor)
  "How many patterns the song has room to show."
  (max 1 (round (third (list-rect editor)) (* 13 (ui-cell-width *ui*)))))

(defun card-width (editor)
  "The width of a pattern's card, with the room after it: they fill the row."
  (max 1 (floor (+ 4 (third (list-rect editor))) (cards-shown editor))))

(defun lay-out-channel (editor channel x y width height)
  "Place CHANNEL's widgets in the WIDTH by HEIGHT pixels at X, Y; return the
rectangle left for its notes. The widgets are at the left of the notes in two
rows, or in one where the channel is low, or over them where it is narrow."
  (let* ((cell (ui-cell-width *ui*)) (row (+ 2 (row-height)))
         (field (with-cells (list (nth channel (slot-fields editor))) 18))
         (others (with-cells (list (nth channel (overview-buttons editor)) (nth channel (mute-toggles editor))
                                   (nth channel (solo-toggles editor)))
                   '(8 9 8)))
         (all (append field others))
         (gap (editor-gap)))
    (flet ((beside (side)
             (list (+ x side gap) y (max 1 (- width side gap)) height)))
      (cond ((< width (* 70 cell))
             (place-row all x y width :most nil)
             (if (>= height (* 2 row))
                 (list x (+ y row) width (- height row))
                 (progn (place-row all x y (floor width 2) :most nil)
                        (beside (floor width 2)))))
            ((>= height (* 2 row))
             (place-row field x y (* 26 cell) :most nil)
             (place-row others x (+ y row) (* 26 cell) :most nil)
             (beside (* 26 cell)))
            (t (place-row all x y (* 45 cell) :most nil)
               (beside (* 45 cell)))))))

(defun lay-out-song (editor x y width height)
  "The song's panel and the pattern's in the WIDTH by HEIGHT pixels at X, Y."
  (let* ((gap (editor-gap))
         (left (+ x gap)) (room (max 1 (- width gap gap)))
         (cells (floor room (ui-cell-width *ui*)))
         (below (place-row (with-cells (list (second (music-headings editor)) (music-play-button editor)
                                             (follow-toggle editor))
                             '(8 10 10))
                           left (+ y gap) room))
         (cards (card-height height))
         (pattern-top (+ below cards gap gap))
         (channels-top (+ pattern-top gap)))
    (add-panel editor x y width (- pattern-top gap y))
    (add-panel editor x pattern-top width (- (+ y height) pattern-top))
    (setf (list-rect editor) (list left below room cards))
    (dolist (row (song-rows editor cells))
      (setf channels-top (place-row row left channels-top room :most (if (< cells 60) nil 1))))
    (let* ((top (+ channels-top (floor gap 2)))
           (each (max 1 (floor (- (+ y height) top) +channels+))))
      (setf (channel-rects editor)
            (loop for channel below +channels+
                  collect (lay-out-channel editor channel left (+ top (* channel each)) room (max 1 (- each gap))))))
    (place (music-overview editor) left below room (max 1 (- (+ y height) gap below)))))

(defmethod layout-editor ((editor music-editor) x y width height)
  (forget-panels editor)
  (let* ((gap (editor-gap))
         (list-width (sounds-width width))
         (listed (plusp list-width))
         (top (+ y gap)) (tall (max 1 (- height gap gap)))
         (left (+ x gap (if listed (+ list-width gap) 0))))
    (lay-out-song editor left top (max 1 (- (+ x width) left gap)) tall)
    (when listed
      (lay-out-sound-list editor (first (music-headings editor)) (music-list editor) '() (+ x gap) top list-width tall))
    (setf (editor-widgets editor)
          (append (and (overview-channel editor) (list (music-overview editor)))
                  (and listed (list (first (music-headings editor)) (music-list editor)))
                  (list (second (music-headings editor)) (music-play-button editor) (follow-toggle editor)
                        (pattern-field editor))
                  (flag-toggles editor) (music-key-buttons editor)
                  (slot-fields editor) (overview-buttons editor) (mute-toggles editor) (solo-toggles editor)))))

;;; The song: a card for each pattern.

(defun keep-pattern-visible (editor count)
  "Scroll the song so the selected pattern is one of the COUNT cards shown,
with the one after it where there is room."
  (let* ((id (music-pattern editor))
         (top (list-top editor))
         (last (+ top (if (> count 2) (- count 2) (1- count))))
         (wanted (cond ((< id top) id)
                       ((> id last) (+ top (- id last)))
                       (t top))))
    (setf (list-top editor) (max 0 (min (- +pattern-count+ count) wanted)))))

(defun card-marks (pattern)
  "What stands on PATTERN's card after its number: the song's loop, and where it stops."
  (let ((flags (and pattern (pattern-flags pattern))))
    (format nil "~:[~;|:~]~:[~; :|~]~:[~; ■~]"
            (member :loop-start flags) (member :loop-end flags) (member :stop flags))))

(defun draw-card (editor id x y width height)
  "Pattern ID: its number and marks, and its channels' notes under each other."
  (let* ((line (ui-line-height *ui*))
         (pattern (svref *pattern-bank* id))
         (selected (= id (music-pattern editor)))
         (playing (and (music-playing editor) (eql id (playing-pattern))))
         (inner (- width 12))
         (each (floor (- height line 10) +channels+)))
    (ui-round-rect x y width height :color (if selected :selection (if pattern :control :well)))
    (when (or selected playing)
      (ui-round-rect x y width height :color (if playing :ok :accent) :outline 2))
    (ui-label (princ-to-string id) (+ x 6) (+ y 3) :color (cond (playing :ok) (pattern :text) (t :dim)))
    (let ((marks (card-marks pattern)))
      (ui-label marks (- (+ x width) 6 (label-pixels marks)) (+ y 3) :color :cursor))
    (when (and pattern (>= each 6))
      (loop for slot in (pattern-channels pattern)
            for top from (+ y line 5) by each
            when (and slot (svref *sfx-bank* slot))
              do (draw-notes (svref *sfx-bank* slot) (+ x 6) top inner (- each 3))))))

(defun draw-song (editor)
  (destructuring-bind (left top width height) (list-rect editor)
    (declare (ignore width))
    (loop for id from (list-top editor) below +pattern-count+
          repeat (cards-shown editor)
          for x from left by (card-width editor)
          do (draw-card editor id x top (- (card-width editor) 4) height))))

;;; The channels.

(defun silent-p (editor channel)
  (member channel (silent-channels editor)))

(defun draw-channel (editor channel rect)
  "A channel's sound effect as its notes, with its name and the note playing marked."
  (destructuring-bind (x y width height) rect
    (let* ((id (selected-slot editor channel))
           (sfx (and id (svref *sfx-bank* id)))
           (line (ui-line-height *ui*))
           (named (>= height (* 3 line))))
      (ui-fill-rect x y width height :well)
      (when sfx
        (loop for note from 4 below +sfx-notes+ by 4
              do (ui-fill-rect (+ x (floor (* note width) +sfx-notes+)) y 1 height (mixed-color :border :well 2/3)))
        (draw-notes sfx x (+ y 3 (if named line 0)) width (- height 6 (if named line 0))
                    :part (if (silent-p editor channel) 1/3 1))
        (when named
          (ui-label (sound-title id) (+ x 6) (+ y 2) :color :dim))
        (draw-playing-note channel x y width height))
      (unless sfx
        (draw-empty-channel editor x y width height))
      (when (= channel (music-channel editor))
        (ui-rect (1- x) (1- y) (+ 2 width) (+ 2 height) :cursor)))))

(defun draw-empty-channel (editor x y width height)
  "What to do with a channel that has no sound."
  (let ((text (msg (if (member (music-list editor) (editor-widgets editor)) :drop-sound-here :no-sound-here)))
        (line (ui-line-height *ui*)))
    (when (>= height line)
      (ui-label text (+ x (floor (max 0 (- width (label-pixels text))) 2)) (+ y (floor (- height line) 2)) :color :off))))

(defun draw-playing-note (channel x y width height)
  (let ((index (nth-value 1 (playing-position channel))))
    (when index
      (ui-fill-rect (+ x (floor (* index width) +sfx-notes+)) y 2 height :ok))))

(defun draw-drop-place (editor)
  "A frame around the channel a sound carried from the list would go to, and the sound itself."
  (let ((carried (sound-list-carried (music-list editor))))
    (when carried
      (let ((channel (channel-at editor (second carried) (third carried))))
        (when channel
          (destructuring-bind (x y width height) (nth channel (channel-rects editor))
            (ui-round-rect x y width height :color :accent :outline 3))))
      (draw-carried-sound (music-list editor)))))

(defmethod draw-editor ((editor music-editor) x y width height)
  (declare (ignorable x y width height))
  (draw-panels editor)
  (mapc #'draw-widget (remove (music-overview editor) (editor-widgets editor)))
  (draw-song editor)
  (loop for rect in (channel-rects editor)
        for channel from 0
        do (draw-channel editor channel rect))
  (draw-drop-place editor)
  (when (overview-channel editor)
    (draw-widget (music-overview editor))))

;;; The mouse: a card selects its pattern, a channel's notes the channel.

(defmethod widget-press ((view song-view) x y)
  (declare (ignore y))
  (let* ((editor (content-area-editor view))
         (place (floor (- x (widget-x view)) (card-width editor))))
    (when (< place (cards-shown editor))
      (select-pattern editor (+ (list-top editor) place)))))

(defmethod widget-wheel ((view song-view) steps)
  (let ((editor (content-area-editor view)))
    (select-pattern editor (- (music-pattern editor) steps))))

(defmethod widget-press ((view channel-view) x y)
  (declare (ignore x y))
  (select-channel (content-area-editor view) (channel-view-channel view)))

(defmethod editor-update :after ((editor music-editor))
  "Keep the selected pattern in the song's view and the sound of its channel
in the list's, once a frame and not while drawing (item 160)."
  (follow-selected-sound (music-list editor))
  (let ((top (list-top editor)))
    (keep-pattern-visible editor (cards-shown editor))
    (unless (= top (list-top editor))
      (request-redraw))))
