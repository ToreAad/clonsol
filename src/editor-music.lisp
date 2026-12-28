(in-package #:clonsol.editors)

;;; The music tracker (design.md, "Editors"): the 64 patterns as cards in a
;;; row, the song, and the selected pattern's four channels under each other,
;;; each a sound effect or nothing, with mute and solo while it plays.
;;; Patterns are played from the selected one with the same command the
;;; game's MUSIC sends. The layout and drawing are in editor-music-draw.lisp.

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
    (:music-button-copy (:ctrl :c) :icon :copy) (:music-button-paste (:ctrl :v) :icon :paste))
  "The buttons that do what a key does (item 091), for MAKE-KEY-BUTTONS.")

;;; The song and the channels' notes (item 161): widgets the editor draws,
;;; where a press chooses a pattern or a channel.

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
   (list :reader music-list
         :initform (make-sound-list :tooltip (msg :music-list-tooltip)))
   (headings :reader music-headings             ; over the list of sounds, and the song
             :initform (list (make-heading :label (msg :tab-sfx)) (make-heading :label (msg :song-label))))
   (song-view :initform (make-song-view) :reader music-song-view) ; the song
   (list-top :initform 0 :accessor list-top)                   ; first pattern shown
   (channel-views :reader channel-views                        ; each channel's notes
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
  "The song's rectangle: left, top, width and height."
  (widget-rect (music-song-view editor)))

(defun (setf list-rect) (rect editor)
  (apply #'place (music-song-view editor) rect)
  rect)

(defun channel-rects (editor)
  "The rectangle of each channel's notes."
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
    (let ((list (music-list editor)))
      (setf (sound-list-selected list) (lambda () (selected-slot editor))
            (sound-list-on-choose list) (lambda (id) (hear-sfx id (music-channel editor)))
            (sound-list-on-drop list) (lambda (id x y) (drop-sfx editor id x y))
            (button-chosen (music-play-button editor)) (lambda () (music-playing editor))))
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
channel muted (items 173 and 191). The song's cards scroll to it at the next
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

(defun hear-sfx (id channel)
  "Play sound effect ID once on CHANNEL, unless the song holds it."
  (let ((sfx (svref *sfx-bank* id)))
    (when (and sfx (not (music-holds-channel-p channel)))
      (audio-command :sfx sfx channel nil))))

(defun choose-channel-sfx (editor channel id)
  "Put sound effect ID on CHANNEL, as one undoable change, and let it be heard once."
  (show-channel-overview editor nil)
  (set-slot editor channel id)
  (hear-sfx id channel))

(defun channel-at (editor x y)
  "The channel whose widgets or notes are at window pixel X, Y, or nil."
  (loop for view in (channel-views editor)
        for field in (slot-fields editor)
        when (and (<= (widget-x field) x (+ (widget-x view) (widget-width view) -1))
                  (<= (widget-y field) y (+ (widget-y view) (widget-height view) -1)))
          return (channel-view-channel view)))

(defun drop-sfx (editor id x y)
  "Sound effect ID, carried from the list, was let go at X, Y: put it on the channel there, if one is."
  (let ((channel (channel-at editor x y)))
    (when channel
      (select-channel editor channel)
      (choose-channel-sfx editor channel id))))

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

;;; The status line.

(defmethod editor-status ((editor music-editor))
  (music-status editor))

(defun music-status (editor)
  (cond ((overview-channel editor) (msg :music-overview-status (overview-channel editor)))
        ((music-message editor))
        (t (msg :music-status (music-pattern editor) (music-channel editor)))))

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
      (:left (select-pattern editor (1- pattern)) t)
      (:right (select-pattern editor (1+ pattern)) t)
      (:up (select-channel editor (1- channel)) t)
      (:down (select-channel editor (1+ channel)) t)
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
