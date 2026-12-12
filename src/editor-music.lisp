(in-package #:clonsol.editors)

;;; The music tracker (design.md, "Editors"): the 64 patterns as a song
;;; list, and the selected pattern's four channels, each a sound effect or
;;; nothing, with mute and solo while it plays. Patterns are played from the
;;; selected one with the same command the game's MUSIC sends.

;;; Patterns as data the editor changes.

(defun pattern-or-empty (id)
  (or (svref *pattern-bank* id) (make-pattern :id id)))

(defun pattern-channels (pattern)
  (coerce (pattern-slots pattern) 'list))

(defun rebuild-pattern (pattern &key (channels (pattern-channels pattern)) (flags (pattern-flags pattern)))
  "A new pattern like PATTERN with the changes given; nil if it is left with nothing in it."
  (unless (and (every #'null channels) (null flags))
    (make-pattern :id (pattern-id pattern) :channels channels :flags flags)))

(defun with-slot (pattern channel id)
  "PATTERN with sound effect ID (or nil) on CHANNEL."
  (let ((channels (pattern-channels pattern)))
    (setf (nth channel channels) id)
    (rebuild-pattern pattern :channels channels)))

(defun with-flag (pattern flag on)
  "PATTERN with FLAG set or cleared."
  (let ((flags (remove flag (pattern-flags pattern))))
    (rebuild-pattern pattern :flags (if on (cons flag flags) flags))))

(defun store-pattern (id pattern)
  "Make PATTERN (or nil) music pattern ID in the bank and the open cart."
  (setf (svref *pattern-bank* id) pattern)
  (when *cart*
    (setf (cart-music *cart*)
          (replace-cart-entry (cart-music *cart*) id (and pattern (pattern-to-data pattern)))))
  (request-redraw))

;;; Widgets: a number field that shows "nothing" below 0.

(defstruct (slot-field (:include number-field)))

(defmethod field-text ((field slot-field))
  "The channel and its sound effect, or that it has none."
  (let ((value (field-value field)))
    (format nil "~A ~A" (number-field-label field)
            (if (minusp value) (msg :no-sfx) (msg :slot-sfx value)))))

;;; The editor.

(defparameter *pattern-flags* '(:loop-start :loop-end :stop))

(defparameter *music-key-buttons*
  '((:music-button-open :return) (:music-button-empty :delete)
    (:music-button-copy (:ctrl :c)) (:music-button-paste (:ctrl :v)))
  "The buttons that do what a key does (item 091), for MAKE-KEY-BUTTONS.")

;;; The song list and the channels' pictures (item 161): widgets the editor
;;; draws, where a press chooses a pattern or a channel.

(defstruct (song-view (:include content-area)))
(defstruct (channel-view (:include content-area))
  (channel 0))

(defclass music-editor (plays-music editor)
  ((pattern :initform 0 :accessor music-pattern)
   (channel :initform 0 :accessor music-channel)
   (muted :initform '() :accessor music-muted)
   (soloed :initform '() :accessor music-soloed)
   (clipboard :initform nil :accessor music-clipboard)
   (message :initform nil :accessor music-message)
   (song-view :initform (make-song-view) :reader music-song-view) ; the song list
   (list-top :initform 0 :accessor list-top)                   ; first pattern shown
   (channel-views :reader channel-views                        ; each channel's preview
                  :initform (make-per-channel (lambda (channel) (make-channel-view :channel channel))))
   (pattern-field :reader pattern-field
                  :initform (make-number-field :label (msg :pattern-label) :maximum 63))
   (music-play-button :reader music-play-button :initform (make-button :tooltip (msg :music-play-tooltip)))
   (follow-toggle :reader follow-toggle
                  :initform (make-toggle :label (msg :follow-label) :value t :tooltip (msg :follow-tooltip)))
   (flag-toggles :reader flag-toggles :initform (mapcar #'make-flag-toggle *pattern-flags*))
   (slot-fields :reader slot-fields :initform (make-per-channel #'make-channel-field))
   (overview-buttons :reader overview-buttons :initform (make-per-channel #'make-overview-button))
   (overview :reader music-overview :initform (make-sfx-overview))
   (overview-channel :initform nil :accessor overview-channel)  ; the channel the overview chooses for
   (mute-toggles :reader mute-toggles :initform (make-per-channel (labelled-toggle :mute-label)))
   (solo-toggles :reader solo-toggles :initform (make-per-channel (labelled-toggle :solo-label)))
   (key-buttons :reader music-key-buttons :initform (make-key-buttons *music-key-buttons*))))

(defun make-flag-toggle (flag)
  (let ((label (msg (flag-message flag))))
    (make-toggle :label label :tooltip (msg :pattern-flag-tooltip))))

(defun make-channel-field (channel)
  (let ((label (msg :channel-label channel)))
    (make-slot-field :label label :minimum -1 :maximum 63 :value -1)))

(defun make-overview-button (channel)
  (declare (ignore channel))
  (make-button :label (msg :overview-button) :tooltip (msg :overview-tooltip)))

(defun labelled-toggle (key)
  "A function of a channel that makes a toggle labelled with message KEY."
  (lambda (channel)
    (declare (ignore channel))
    (make-toggle :label (msg key))))

(defun make-per-channel (function)
  (loop for channel below +channels+ collect (funcall function channel)))

(defun flag-message (flag)
  (intern (format nil "FLAG-~A" flag) :keyword))

(defun edited-pattern (editor) (pattern-or-empty (music-pattern editor)))

(defmethod editor-areas ((editor music-editor))
  (cons (music-song-view editor) (channel-views editor)))

(defmethod editor-overlay ((editor music-editor))
  (and (overview-channel editor) (music-overview editor)))

(defun list-rect (editor)
  "The song list's rectangle: left, top, width and height."
  (widget-rect (music-song-view editor)))

(defun (setf list-rect) (rect editor)
  (apply #'place (music-song-view editor) rect)
  rect)

(defun channel-rects (editor)
  "The rectangle of each channel's preview."
  (mapcar #'widget-rect (channel-views editor)))

(defun (setf channel-rects) (rects editor)
  (loop for rect in rects
        for view in (channel-views editor)
        do (apply #'place view rect))
  rects)

(defmethod initialize-instance :after ((editor music-editor) &key)
  ;; The widgets read the editor and the selected pattern, and change them,
  ;; through a getter and a setter (item 164).
  (let ((editor editor))
    (bind-widget (pattern-field editor) (lambda () (music-pattern editor)) (lambda (id) (select-pattern editor id)))
    (bind-widget (follow-toggle editor) (lambda () (music-follow editor)) (lambda (on) (setf (music-follow editor) on)))
    (setf (button-label (music-play-button editor)) (lambda () (msg (if (music-playing editor) :stop-button :play-button)))
          (button-action (music-play-button editor)) (lambda () (toggle-music editor)))
    (loop for toggle in (flag-toggles editor)
          for flag in *pattern-flags*
          do (let ((flag flag))
               (bind-widget toggle (lambda () (and (member flag (pattern-flags (edited-pattern editor))) t))
                            (lambda (on) (set-pattern-flag editor flag on)))))
    (dotimes (channel +channels+)
      (let ((channel channel))
        (bind-widget (nth channel (slot-fields editor)) (lambda () (or (selected-slot editor channel) -1))
                     (lambda (value) (set-slot editor channel (field-slot value))))
        (bind-widget (nth channel (mute-toggles editor)) (lambda () (and (member channel (music-muted editor)) t))
                     (lambda (on) (set-channel-list editor 'muted channel on)))
        (bind-widget (nth channel (solo-toggles editor)) (lambda () (and (member channel (music-soloed editor)) t))
                     (lambda (on) (set-channel-list editor 'soloed channel on)))
        (setf (button-action (nth channel (overview-buttons editor)))
              (lambda () (show-channel-overview editor channel)))))
    (setf (sfx-overview-on-choose (music-overview editor))
          (lambda (id) (choose-channel-sfx editor (overview-channel editor) id)))
    (connect-key-buttons editor (music-key-buttons editor))
    (let ((buttons (music-key-buttons editor)))
      (mark-active buttons :return (lambda () (selected-slot editor)))
      (mark-active buttons :delete (lambda () (selected-slot editor)))
      (mark-active buttons '(:ctrl :v) (lambda () (music-clipboard editor))))))

(defun field-slot (value)
  "The sound effect a slot field's VALUE stands for: nil below 0."
  (and (>= value 0) value))

(defun select-pattern (editor id)
  (setf (music-pattern editor) (max 0 (min (1- +pattern-count+) id))
        (music-message editor) nil)
  (request-redraw))

(defun select-channel (editor channel)
  (setf (music-channel editor) (max 0 (min (1- +channels+) channel)))
  (request-redraw))

(defun first-pattern-id ()
  "The lowest pattern that plays a sound effect, or 0 when there is none."
  (or (position-if-not #'pattern-empty-p *pattern-bank*) 0))

(defmethod editor-cart-opened ((editor music-editor))
  "Begin at the first pattern the cart has, on its first channel, with no
channel muted (items 173 and 191). The song list scrolls to it at the next
EDITOR-UPDATE."
  (show-channel-overview editor nil)
  (setf (music-muted editor) '()
        (music-soloed editor) '())
  (select-channel editor 0)
  (select-pattern editor (first-pattern-id)))

;;; Changes, each undoable; undoing one shows the pattern it changed.

(defun edit-pattern (editor label function)
  "Replace the selected pattern with what FUNCTION makes of it, as one undoable change."
  (let* ((id (music-pattern editor))
         (before (svref *pattern-bank* id))
         (after (funcall function (pattern-or-empty id))))
    (unless (equalp before after)
      (flet ((store (pattern)
               (store-pattern id pattern)
               (setf (music-pattern editor) id)))
        (perform (editor-undo editor) label
                 (lambda () (store after)) (lambda () (store before)))))))

(defun set-slot (editor channel id)
  (edit-pattern editor (msg :change-slot) (lambda (pattern) (with-slot pattern channel id))))

(defun set-pattern-flag (editor flag on)
  (edit-pattern editor (msg :change-pattern-flag) (lambda (pattern) (with-flag pattern flag on))))

(defun toggle-pattern-flag (editor flag)
  (let ((flags (pattern-flags (edited-pattern editor))))
    (set-pattern-flag editor flag (not (member flag flags)))))

(defun step-slot (editor delta)
  "Change the sound effect on the selected channel by DELTA; below 0 is nothing."
  (let* ((channel (music-channel editor))
         (id (selected-slot editor channel))
         (next (+ (or id -1) delta)))
    (set-slot editor channel (and (>= next 0) (min 63 next)))))

(defun selected-slot (editor &optional (channel (music-channel editor)))
  "The sound effect on CHANNEL of the selected pattern, or nil."
  (let ((channels (pattern-channels (edited-pattern editor))))
    (nth channel channels)))

(defun copy-pattern-to-clipboard (editor)
  (setf (music-clipboard editor) (edited-pattern editor)))

(defun paste-pattern (editor)
  (let ((copied (music-clipboard editor)))
    (when copied
      (edit-pattern editor (msg :change-paste)
                    (lambda (pattern)
                      (rebuild-pattern pattern :channels (pattern-channels copied)
                                               :flags (pattern-flags copied)))))))

;;; Playing, mute and solo.

(defun silent-channels (editor)
  "The channels kept silent: all but the soloed ones if any are, else the muted ones."
  (let ((soloed (music-soloed editor)))
    (if soloed
        (loop for channel below +channels+ unless (member channel soloed) collect channel)
        (music-muted editor))))

(defun set-channel-list (editor list channel on)
  "Add CHANNEL to or take it from the editor's LIST, MUTED or SOLOED, and tell the audio thread."
  (let ((channels (remove channel (slot-value editor list))))
    (setf (slot-value editor list) (if on (cons channel channels) channels)))
  (when (music-playing editor)
    (audio-command :mute (silent-channels editor)))
  (request-redraw))

(defun toggle-channel-list (editor list channel)
  (let ((on (member channel (slot-value editor list))))
    (set-channel-list editor list channel (not on))))

(defun play-music-from (editor id)
  "Play the song from pattern ID on all four channels, as (music ID) does in the game."
  (let ((pattern (svref *pattern-bank* id)))
    (cond ((pattern-empty-p pattern)
           (setf (music-message editor) (msg :empty-pattern id))
           nil)
          (t (audio-command :music pattern '(0 1 2 3) 0)
             (audio-command :mute (silent-channels editor))
             t))))

(defmethod start-music ((editor music-editor))
  (play-music-from editor (music-pattern editor)))

(defmethod follow-music ((editor music-editor))
  "Select the pattern playing."
  (let ((id (playing-pattern)))
    (when (and id (/= id (music-pattern editor)))
      (select-pattern editor id))))

(defmethod music-shown ((editor music-editor))
  "The pattern playing and the note each channel plays (DRAW-SONG-LIST and DRAW-PLAYING-NOTE)."
  (cons (playing-pattern)
        (loop for channel below +channels+ collect (nth-value 1 (playing-position channel)))))

;;; The overview of the 64 sound effects (item 141), from the button by each
;;; channel's field: a press on one puts it in the channel and plays it once.

(defun show-channel-overview (editor channel)
  "Open the overview for CHANNEL, marking its sound effect, or close it
(CHANNEL nil); the next layout puts it over the editor's widgets."
  (setf (overview-channel editor) channel
        (editor-widgets editor) (remove (music-overview editor) (editor-widgets editor)))
  (when channel
    (select-channel editor channel)
    (setf (sfx-overview-selected (music-overview editor)) (selected-slot editor channel)))
  (request-redraw))

(defun choose-channel-sfx (editor channel id)
  "Put sound effect ID on CHANNEL, as one undoable change, and let it be heard once."
  (show-channel-overview editor nil)
  (set-slot editor channel id)
  (let ((sfx (svref *sfx-bank* id)))
    (when (and sfx (not (music-holds-channel-p channel)))
      (audio-command :sfx sfx channel nil))))

(defmethod editor-cancel ((editor music-editor))
  (when (overview-channel editor)
    (show-channel-overview editor nil)
    t))

(defun open-slot-sfx (editor)
  "Show the selected channel's sound effect in the sound effect editor."
  (let ((id (selected-slot editor)))
    (when id
      (show-tab :sfx)
      (show-sfx (tab-editor :sfx) id)
      t)))

;;; Layout: a row of widgets, the song list on the left and the four channels.

(defmethod layout-editor ((editor music-editor) x y width height)
  (let* ((cell (ui-cell-width *ui*))
         (left (+ x cell))
         (below (place-groups (list (append (with-cells (append (list (pattern-field editor) (music-play-button editor)
                                                                      (follow-toggle editor))
                                                                (flag-toggles editor))
                                                        '(14 10 9 14 14 10))
                                            (key-button-group (music-key-buttons editor))))
                              left (+ y cell) (- (+ x width) cell) (row-height)))
         (top (+ below cell))
         (list-width (* 24 cell))
         (columns-left (+ left list-width cell))
         (columns-width (- (+ x width) columns-left cell))
         (column-width (floor columns-width +channels+)))
    (place (music-overview editor) left top (- (+ x width) left cell) (- (+ y height) top cell))
    (setf (list-rect editor) (list left top list-width (- (+ y height) top cell))
          (channel-rects editor)
          (loop for channel below +channels+
                collect (layout-channel editor channel (+ columns-left (* channel column-width)) top
                                        (- column-width cell) (- (+ y height) top cell)))
          (editor-widgets editor)
          (append (and (overview-channel editor) (list (music-overview editor)))
                  (list (pattern-field editor) (music-play-button editor) (follow-toggle editor))
                  (flag-toggles editor) (music-key-buttons editor)
                  (slot-fields editor) (overview-buttons editor) (mute-toggles editor) (solo-toggles editor)))))

(defun toggle-columns (toggle)
  "Characters TOGGLE needs: its label with the \"[ ] \" before it."
  (+ 4 (length (toggle-label toggle))))

(defun toggles-side-by-side-p (mute solo half)
  "True if MUTE and SOLO keep their whole labels in HALF pixels each (see LABEL-COLUMNS)."
  (let ((columns (floor (- half 8) (ui-cell-width *ui*))))
    (<= (max (toggle-columns mute) (toggle-columns solo)) columns)))

(defun place-slot-field (editor channel x y width)
  "Place CHANNEL's field and the button that opens the overview in its
column, side by side where the field keeps room for its longest text and
else the button under it; return the y below them."
  (let* ((field (nth channel (slot-fields editor)))
         (button (nth channel (overview-buttons editor)))
         (opener-width (* (ui-cell-width *ui*) (key-button-cells button)))
         (field-width (- width opener-width 2))
         (row (+ 2 (row-height))))
    (if (<= (length (format nil "~A ~A" (number-field-label field) (msg :slot-sfx 63)))
            (floor (- field-width 8) (ui-cell-width *ui*)))
        (progn (place field x y field-width (row-height))
               (place button (+ x field-width 2) y opener-width (row-height))
               (+ y row))
        (progn (place field x y width (row-height))
               (place button x (+ y row) width (row-height))
               (+ y row row)))))

(defun layout-channel (editor channel x y width height)
  "Place CHANNEL's field, its overview button and its toggles in its column,
the toggles side by side if their labels fit and else one under the other;
return the rectangle left for its preview."
  (let* ((half (floor (- width 2) 2))
         (row (+ 2 (row-height)))
         (mute (nth channel (mute-toggles editor)))
         (solo (nth channel (solo-toggles editor)))
         (toggles-top (place-slot-field editor channel x y width))
         (preview-top (+ toggles-top row)))
    (cond ((toggles-side-by-side-p mute solo half)
           (place mute x toggles-top half (row-height))
           (place solo (+ x half 2) toggles-top half (row-height)))
          (t (place mute x toggles-top width (row-height))
             (place solo x (+ toggles-top row) width (row-height))
             (incf preview-top row)))
    (list x preview-top width (- (+ y height) preview-top))))

;;; Drawing.

(defun pattern-row-text (id pattern)
  "The song list's row for pattern ID: its sound effects and its flags."
  (let ((channels (if pattern (pattern-channels pattern) '(nil nil nil nil)))
        (flags (and pattern (pattern-flags pattern))))
    (format nil "~2,'0D  ~{~:[--~;~:*~2,'0D~]~^ ~}  ~:[  ~;|:~]~:[  ~;:|~]~:[ ~;■~]"
            id channels (member :loop-start flags) (member :loop-end flags) (member :stop flags))))

(defun keep-pattern-visible (editor rows)
  "Scroll the song list so the selected pattern is one of the ROWS shown."
  (let* ((id (music-pattern editor))
         (top (list-top editor))
         (wanted (cond ((< id top) id)
                       ((>= id (+ top rows)) (- id rows -1))
                       (t top))))
    (setf (list-top editor) (max 0 (min (- +pattern-count+ rows) wanted)))))

(defun draw-song-list (editor)
  (destructuring-bind (left top width height) (list-rect editor)
    (let* ((line (ui-line-height *ui*))
           (rows (max 1 (floor height line)))
           (playing (and (music-playing editor) (playing-pattern))))
      (ui-fill-rect left top width height :panel)
      (loop for id from (list-top editor) below (min +pattern-count+ (+ (list-top editor) rows))
            for y from top by line
            do (when (= id (music-pattern editor))
                 (ui-fill-rect left y width line :selection))
               (ui-text (pattern-row-text id (svref *pattern-bank* id)) (+ left 4) y
                        :color (cond ((eql id playing) :ok)
                                     ((svref *pattern-bank* id) :text)
                                     (t :dim)))))))

(defun draw-channel (editor channel rect)
  "A channel's sound effect as small pitch bars, with the note playing marked."
  (destructuring-bind (x y width height) rect
    (let* ((id (selected-slot editor channel))
           (sfx (and id (svref *sfx-bank* id)))
           (column (max 1 (floor width +sfx-notes+))))
      (ui-fill-rect x y width height :panel)
      (when (= channel (music-channel editor))
        (ui-rect (1- x) (1- y) (+ 2 width) (+ 2 height) :cursor))
      (when sfx
        (draw-preview-bars sfx x y column height)
        (draw-playing-note channel x y column)))))

(defun draw-playing-note (channel x y column)
  (let ((index (nth-value 1 (playing-position channel))))
    (when index
      (ui-fill-rect (+ x (* index column)) y column 3 :ok))))

(defmethod editor-status ((editor music-editor))
  (music-status editor))

(defun music-status (editor)
  (cond ((overview-channel editor) (msg :music-overview-status (overview-channel editor)))
        ((music-message editor))
        (t (msg :music-status (music-pattern editor) (music-channel editor)))))

(defmethod draw-editor ((editor music-editor) x y width height)
  (declare (ignorable x y width height))
  (mapc #'draw-widget (remove (music-overview editor) (editor-widgets editor)))
  (draw-song-list editor)
  (loop for rect in (channel-rects editor)
        for channel from 0
        do (draw-channel editor channel rect))
  (when (overview-channel editor)
    (draw-widget (music-overview editor))))

;;; The mouse: the song list selects a pattern, a preview a channel.

(defmethod widget-press ((view song-view) x y)
  (declare (ignore x))
  (let ((editor (content-area-editor view))
        (row (floor (- y (widget-y view)) (ui-line-height *ui*))))
    (select-pattern editor (+ (list-top editor) row))))

(defmethod widget-wheel ((view song-view) steps)
  (let ((editor (content-area-editor view)))
    (select-pattern editor (- (music-pattern editor) steps))))

(defmethod widget-press ((view channel-view) x y)
  (declare (ignore x y))
  (select-channel (content-area-editor view) (channel-view-channel view)))

;;; Keys.

(defun music-command-key (editor event)
  (cond ((chord-p event '(:ctrl :c)) (copy-pattern-to-clipboard editor) t)
        ((chord-p event '(:ctrl :v)) (paste-pattern editor) t)
        ((key-event-modifiers event) nil)
        (t (music-plain-key editor (key-event-key event)))))

(defun music-plain-key (editor key)
  (let ((channel (music-channel editor))
        (pattern (music-pattern editor)))
    (case key
      (:up (select-pattern editor (1- pattern)) t)
      (:down (select-pattern editor (1+ pattern)) t)
      (:left (select-channel editor (1- channel)) t)
      (:right (select-channel editor (1+ channel)) t)
      (:pageup (step-slot editor 1) t)
      (:pagedown (step-slot editor -1) t)
      (:delete (set-slot editor channel nil) t)
      (:space (toggle-music editor) t)
      ((:return :keypad-enter) (open-slot-sfx editor))
      (:m (toggle-channel-list editor 'muted channel) t)
      (:o (toggle-channel-list editor 'soloed channel) t)
      (:f (flip (follow-toggle editor)) t)
      (:l (toggle-pattern-flag editor :loop-start) t)
      (:e (toggle-pattern-flag editor :loop-end) t)
      (:x (toggle-pattern-flag editor :stop) t))))

(defmethod editor-key ((editor music-editor) event)
  (or (and (overview-channel editor)
           (or (widget-key (music-overview editor) event) t))
      (music-command-key editor event)
      (call-next-method)))

(defmethod editor-help ((editor music-editor)) :music-help)

(register-editor :music (lambda () (make-instance 'music-editor)))

(defmethod editor-update :after ((editor music-editor))
  "Keep the selected pattern in the song list's view, once a frame and not
while drawing (item 160)."
  (let ((rows (max 1 (floor (fourth (list-rect editor)) (ui-line-height *ui*))))
        (top (list-top editor)))
    (keep-pattern-visible editor rows)
    (unless (= top (list-top editor))
      (request-redraw))))
