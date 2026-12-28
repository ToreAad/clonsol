(in-package #:clonsol.editors)

;;; The sound effect editor (design.md, "Editors"): a bar view where the
;;; mouse draws each note's pitch, volume, waveform and effect, a tracker
;;; view where notes are rows of text, a piano on the computer keyboard,
;;; and fields for the speed and loop points. The sound effect loops while
;;; it is edited, and every change reaches the channel playing it at once.
;;; This file has the sound effects as the editor changes them, the editor
;;; and its widgets, changes, playing, the status line and the keys; the
;;; layout, the two views and drawing are in editor-sfx-draw.lisp.

;;; Sound effects as 32 note lists (pitch waveform volume effect), the form
;;; edits work on; a new sound effect is built from them each time.

(defparameter *rest-note* '(nil 2 5 0) "A note past a sound effect's end.")

(defun sfx-or-empty (id)
  (or (svref *sfx-bank* id) (make-sfx :id id)))

(defun note-data (note)
  (list (sfx-note-pitch note) (sfx-note-waveform note) (sfx-note-volume note) (sfx-note-effect note)))

(defun sfx-note-data (sfx)
  "SFX's notes as a vector of 32 lists (pitch waveform volume effect), rests after its end."
  (let ((notes (sfx-notes sfx))
        (data (make-array +sfx-notes+)))
    (dotimes (i +sfx-notes+ data)
      (setf (svref data i)
            (if (< i (length notes)) (note-data (svref notes i)) *rest-note*)))))

(defun used-length (data loop-end)
  "How many notes of DATA to keep: up to the last one that sounds, or the loop's end."
  (let ((last (position-if #'first data :from-end t)))
    (max loop-end (if last (1+ last) 0))))

(defun rebuild-sfx (sfx &key (data (sfx-note-data sfx)) (speed (sfx-speed sfx))
                          (loop-start (sfx-loop-start sfx)) (loop-end (sfx-loop-end sfx)))
  "A new sound effect like SFX with the changes given; trailing rests are dropped."
  (make-sfx :id (sfx-id sfx) :name (sfx-name sfx) :speed speed
            :loop (list loop-start loop-end)
            :notes (coerce (subseq data 0 (used-length data loop-end)) 'list)))

(defun change-note (sfx index function)
  "SFX with note INDEX replaced by what FUNCTION makes of its list (pitch waveform volume effect)."
  (let ((data (sfx-note-data sfx)))
    (setf (svref data index) (funcall function (svref data index)))
    (rebuild-sfx sfx :data data)))

(defun store-sfx (id sfx)
  "Make SFX (or nil for none) sound effect ID in the bank, the open cart and
any channel playing it."
  (setf (svref *sfx-bank* id) sfx)
  (when *cart*
    (setf (cart-sfx *cart*) (replace-cart-entry (cart-sfx *cart*) id (and sfx (sfx-to-data sfx)))))
  (audio-command :refresh id sfx)
  (request-redraw))

;;; Names shown for pitches, waveforms and effects.

(defun pitch-name (pitch)
  "\"c4\", \"cs4\" ... for PITCH, or \"...\" for a rest."
  (if pitch
      (multiple-value-bind (octave semitone) (floor pitch 12)
        (format nil "~A~D" (aref *note-names* semitone) (+ octave 2)))
      "..."))

(defun wave-name (wave) (nth wave (msg-list :wave-names)))
(defun effect-name (effect) (nth effect (msg-list :effect-names)))

;;; The editor.

(defparameter *sfx-channel* 3 "The channel the editor plays on.")

(defparameter *sfx-key-buttons*
  '((:sfx-button-delete :delete) (:sfx-button-backspace :backspace)
    (:sfx-button-copy (:ctrl :c) :icon :copy) (:sfx-button-paste (:ctrl :v) :icon :paste))
  "The buttons that do what a key does (item 091), for MAKE-KEY-BUTTONS.")

;;; The bars or the rows of notes (item 161): a widget the editor draws,
;;; where strokes of the pointer paint the bars (editor-sfx-draw.lisp).

(defstruct (note-view (:include content-area)))

(defstruct (wave-button (:include button))
  "A button that shows the shape of its waveform."
  (wave 0))

(defclass sfx-editor (editor)
  ((id :initform 0 :accessor sfx-editor-id)
   (cursor :initform 0 :accessor sfx-cursor)           ; the note
   (field :initform 0 :accessor sfx-field)             ; tracker column: pitch, wave, volume, effect
   (view :initform :bars :accessor sfx-view)
   (wave :initform 2 :accessor brush-wave)
   (effect :initform 0 :accessor brush-effect)
   (playing :initform nil :accessor sfx-playing)
   (playing-shown :initform nil :accessor sfx-playing-shown) ; PLAYING-NOTE when last drawn (item 144)
   (stroke :initform nil :accessor sfx-stroke)         ; (part held last-column)
   (clipboard :initform nil :accessor sfx-clipboard)
   (hover :initform nil :accessor sfx-hover)           ; the note under the pointer, or nil
   (notes :initform (make-note-view) :reader sfx-note-view) ; the bars or rows
   (id-field :reader id-field
             :initform (make-number-field :label (msg :sfx-label) :maximum 63))
   (list :reader sfx-list :initform (make-sound-list))
   (list-heading :reader sfx-list-heading :initform (make-heading :label (msg :tab-sfx)))
   (new-button :reader new-sound-button
               :initform (make-key-button :label (msg :new-sound) :tooltip (msg :new-sound-tooltip)
                                          :active #'first-free-sound))
   (overview :reader sfx-editor-overview :initform (make-sfx-overview))
   (overview-shown :initform nil :accessor overview-shown)
   (overview-button :reader overview-button
                    :initform (make-button :label (msg :overview-button) :tooltip (msg :overview-tooltip)))
   (speed-field :reader speed-field
                :initform (make-number-field :label (msg :speed-label) :minimum 1 :maximum 255
                                             :tooltip (msg :speed-tooltip)))
   (loop-start-field :reader loop-start-field
                     :initform (make-number-field :label (msg :loop-start-label) :maximum 32
                                                  :tooltip (msg :loop-tooltip)))
   (loop-end-field :reader loop-end-field
                   :initform (make-number-field :label (msg :loop-end-label) :maximum 32
                                                :tooltip (msg :loop-tooltip)))
   (octave-field :reader octave-field
                 :initform (make-number-field :label (msg :octave-label) :value 4 :minimum 2 :maximum 6
                                              :tooltip (msg :octave-tooltip)))
   (volume-field :reader volume-field
                 :initform (make-number-field :label (msg :volume-label) :value 5 :maximum 7))
   (play-button :reader play-button :initform (make-button :tooltip (msg :play-tooltip)))
   (view-button :reader view-button :initform (make-button :tooltip (msg :view-tooltip)))
   (wave-buttons :accessor wave-buttons :initform '())
   (headings :reader sfx-headings
             :initform (list (make-heading :label (msg :wave-label)) (make-heading :label (msg :effect-label))))
   (effect-buttons :accessor effect-buttons :initform '())
   (piano :reader sfx-piano :initform (make-piano))
   (key-buttons :reader sfx-key-buttons :initform (make-key-buttons *sfx-key-buttons*))))

(defmethod editor-areas ((editor sfx-editor))
  (list (sfx-note-view editor)))

(defmethod editor-overlay ((editor sfx-editor))
  (and (overview-shown editor) (sfx-editor-overview editor)))

(defun sfx-area (editor)
  "The rectangle of the bars or rows: left, top, width and height."
  (widget-rect (sfx-note-view editor)))

(defun (setf sfx-area) (rect editor)
  (apply #'place (sfx-note-view editor) rect)
  rect)

(defun edited-sfx (editor) (sfx-or-empty (sfx-editor-id editor)))
(defun brush-volume (editor) (field-value (volume-field editor)))

(defmethod initialize-instance :after ((editor sfx-editor) &key)
  ;; The widgets read the editor and the sound effect edited, and change
  ;; them, through a getter and a setter (item 164).
  (let ((editor editor))
    (flet ((bind-setting (field reader label key)
             (bind-widget field (lambda () (funcall reader (edited-sfx editor)))
                          (lambda (value)
                            (edit-sfx editor (msg label) (lambda (sfx) (rebuild-sfx sfx key value)))))))
      (bind-setting (speed-field editor) #'sfx-speed :change-speed :speed)
      (bind-setting (loop-start-field editor) #'sfx-loop-start :change-loop :loop-start)
      (bind-setting (loop-end-field editor) #'sfx-loop-end :change-loop :loop-end))
    (bind-widget (id-field editor) (lambda () (sfx-editor-id editor)) (lambda (id) (show-sfx editor id)))
    (setf (button-label (play-button editor)) (lambda () (msg (if (sfx-playing editor) :stop-button :play-button)))
          (button-action (play-button editor)) (lambda () (toggle-playing editor))
          (button-chosen (play-button editor)) (lambda () (sfx-playing editor))
          (sound-list-selected (sfx-list editor)) (lambda () (sfx-editor-id editor))
          (sound-list-on-choose (sfx-list editor)) (lambda (id) (show-sfx editor id))
          (button-action (new-sound-button editor)) (lambda () (show-sfx editor (first-free-sound)))
          (button-label (view-button editor))
          (lambda () (msg (if (eq (sfx-view editor) :bars) :view-tracker :view-bars)))
          (button-action (view-button editor)) (lambda () (toggle-view editor))
          (button-action (overview-button editor)) (lambda () (show-overview editor (not (overview-shown editor))))
          (sfx-overview-on-choose (sfx-editor-overview editor)) (lambda (id) (choose-from-overview editor id))
          (wave-buttons editor)
          (make-choice-buttons :wave-names (lambda () (brush-wave editor)) (lambda (n) (setf (brush-wave editor) n))
                               (lambda (n &rest initargs) (apply #'make-wave-button :wave n initargs)))
          (effect-buttons editor)
          (make-choice-buttons :effect-names (lambda () (brush-effect editor))
                               (lambda (n) (setf (brush-effect editor) n)))
          (piano-octave (sfx-piano editor)) (lambda () (field-value (octave-field editor)))
          (piano-on-press (sfx-piano editor)) (lambda (offset) (play-piano editor offset))
          (piano-on-pass (sfx-piano editor)) (lambda (offset) (preview-piano editor offset)))
    (connect-key-buttons editor (sfx-key-buttons editor))
    (mark-active (sfx-key-buttons editor) '(:ctrl :v) (lambda () (sfx-clipboard editor)))))

(defun make-choice-buttons (names-key chosen choose
                            &optional (make (lambda (n &rest initargs) (declare (ignore n)) (apply #'make-button initargs))))
  "A button for each name in the message NAMES-KEY, the one chosen while
CHOSEN returns its number; pressing one calls CHOOSE with its number. MAKE
makes one, from its number and the arguments of MAKE-BUTTON."
  (loop for name in (msg-list names-key)
        for n from 0
        collect (let ((n n))
                  (funcall make n :label name :chosen (lambda () (eql n (funcall chosen)))
                                  :action (lambda () (funcall choose n))))))

(defun show-sfx (editor id)
  "Edit sound effect ID, from its first note; if one was playing, play this one instead."
  (unless (eql id (sfx-editor-id editor))
    (setf (sfx-cursor editor) 0))
  (setf (sfx-editor-id editor) id)
  (when (sfx-playing editor) (play-edited editor))
  (request-redraw))

(defun first-sfx-id ()
  "The lowest sound effect that has notes, or 0 when there is none."
  (or (position-if (lambda (sfx) (and sfx (not (sfx-empty-p sfx)))) *sfx-bank*) 0))

(defmethod editor-cart-opened ((editor sfx-editor))
  "Begin at the first sound effect the cart has, at its first note (items 173 and 191)."
  (show-overview editor nil)
  (setf (sfx-editor-id editor) (first-sfx-id)
        (sfx-cursor editor) 0
        (sfx-field editor) 0))

;;; The overview of the 64 sound effects (item 141), from the button by the
;;; "Lyd" field: a press on one opens it here.

(defun show-overview (editor shown)
  "Open (SHOWN true) or close the overview, which marks the sound effect
edited; the next layout puts it over the editor's widgets."
  (let ((overview (sfx-editor-overview editor)))
    (setf (overview-shown editor) shown
          (sfx-overview-selected overview) (sfx-editor-id editor)
          (sfx-hover editor) nil
          (editor-widgets editor) (remove overview (editor-widgets editor))))
  (request-redraw))

(defun choose-from-overview (editor id)
  (show-overview editor nil)
  (show-sfx editor id))

(defmethod editor-cancel ((editor sfx-editor))
  (when (overview-shown editor)
    (show-overview editor nil)
    t))

;;; Changes, each undoable; undoing one shows the sound effect it changed.

(defun edit-sfx (editor label function)
  "Replace the edited sound effect with what FUNCTION makes of it, as one undoable change."
  (let* ((id (sfx-editor-id editor))
         (before (svref *sfx-bank* id))
         (after (funcall function (sfx-or-empty id))))
    (commit-sfx-change editor label id before after)))

(defun sfx-storer (editor id)
  "A function of a sound effect that stores it as number ID and shows it."
  (lambda (sfx)
    (store-sfx id sfx)
    (setf (sfx-editor-id editor) id)))

(defun commit-sfx-change (editor label id before after)
  (unless (equalp before after)
    (let ((store (sfx-storer editor id)))
      (perform (editor-undo editor) label
               (lambda () (funcall store after)) (lambda () (funcall store before))))))

(defun set-note (editor index function &optional (label (msg :change-note)))
  (edit-sfx editor label (lambda (sfx) (change-note sfx index function))))

(defun enter-pitch (editor pitch)
  "Put PITCH, with the chosen waveform, volume and effect, at the cursor and move on."
  (let ((index (sfx-cursor editor))
        (note (list pitch (brush-wave editor) (brush-volume editor) (brush-effect editor))))
    (set-note editor index (constantly note))
    (preview-note editor note)
    (setf (sfx-cursor editor) (min (1- +sfx-notes+) (1+ index)))))

(defun piano-pitch (editor offset)
  "The pitch of the piano key OFFSET semitones above C in the chosen octave."
  (let ((octave (field-value (octave-field editor))))
    (min (1- +pitches+) (+ (* 12 (- octave 2)) offset))))

(defun play-piano (editor offset)
  "Piano key OFFSET, from the keyboard or the screen: enter its note at the cursor and move on."
  (enter-pitch editor (piano-pitch editor offset)))

(defun preview-piano (editor offset)
  "Let piano key OFFSET be heard, with the brush, without entering it."
  (preview-note editor (list (piano-pitch editor offset) (brush-wave editor) (brush-volume editor)
                             (brush-effect editor))))

(defun clear-note (editor index)
  (set-note editor index (constantly *rest-note*) (msg :change-delete)))

(defun copy-edited-sfx (editor)
  (setf (sfx-clipboard editor) (edited-sfx editor)))

(defun paste-copied-sfx (editor)
  (let ((copied (sfx-clipboard editor)))
    (when copied
      (edit-sfx editor (msg :change-paste) (lambda (sfx) (copy-into sfx copied))))))

(defun copy-into (sfx copied)
  "COPIED's notes, speed and loop under SFX's id and name."
  (let ((notes (map 'list #'note-data (sfx-notes copied)))
        (loop (list (sfx-loop-start copied) (sfx-loop-end copied))))
    (make-sfx :id (sfx-id sfx) :name (sfx-name sfx) :speed (sfx-speed copied) :loop loop :notes notes)))

;;; Playing while editing.

(defun play-edited (editor)
  "Loop the edited sound effect on the editor's channel."
  (let ((sfx (svref *sfx-bank* (sfx-editor-id editor))))
    (if sfx
        (audio-command :sfx sfx *sfx-channel* :all)
        (audio-command :stop *sfx-channel*))))

(defun toggle-playing (editor)
  "Start or stop looping the edited sound effect. While music holds the
editor's channel it does not start, and stopping leaves the song's sound
there alone (item 066)."
  (let ((music (music-holds-channel-p *sfx-channel*)))
    (setf (sfx-playing editor) (and (not (sfx-playing editor)) (not music)))
    (cond ((sfx-playing editor) (play-edited editor))
          ((not music) (audio-command :stop *sfx-channel*))))
  (request-redraw))

(defun preview-note (editor note)
  "Play NOTE once, unless the whole sound effect is playing or music holds
the editor's channel, as the sheet-music editor does (item 066)."
  (when (and (first note) (not (sfx-playing editor)) (not (music-holds-channel-p *sfx-channel*)))
    (audio-command :sfx (make-sfx :id (sfx-editor-id editor) :speed (sfx-speed (edited-sfx editor))
                                  :notes (list note) :preview t)
                   *sfx-channel* nil)))

(defun playing-note (editor)
  "The note the editor's channel is playing, if it plays the edited sound effect."
  (multiple-value-bind (id note) (playing-position *sfx-channel*)
    (and (sfx-playing editor) (eql id (sfx-editor-id editor)) note)))

(defmethod editor-update ((editor sfx-editor))
  "A redraw when the note playing changes (item 144), not every frame; and
the list of sounds keeps the one edited in view."
  (follow-selected-sound (sfx-list editor))
  (let ((note (playing-note editor)))
    (unless (eql note (sfx-playing-shown editor))
      (setf (sfx-playing-shown editor) note)
      (request-redraw))))

(defun toggle-view (editor)
  (setf (sfx-view editor) (if (eq (sfx-view editor) :bars) :tracker :bars))
  (request-redraw))

;;; The status line: the sound effect, the cursor, and the note under the pointer.

(defun note-hover-text (index note)
  "What the status line says of note INDEX, a list (pitch waveform volume effect), under the pointer."
  (destructuring-bind (pitch wave volume effect) note
    (if pitch
        (msg :sfx-hover index (pitch-name pitch) (wave-name wave) volume (effect-name effect))
        (msg :sfx-hover-rest index))))

(defun hovered-note-text (editor)
  (let ((index (sfx-hover editor)))
    (and index (note-hover-text index (svref (sfx-note-data (edited-sfx editor)) index)))))

(defmethod editor-status ((editor sfx-editor))
  (if (overview-shown editor)
      (msg :sfx-overview-status)
      (sfx-status-text editor)))

(defmethod editor-status-sizing ((editor sfx-editor))
  ;; Room for the longest note under the pointer, so the editor does not move with it.
  (sfx-status-text editor (note-hover-text (1- +sfx-notes+)
                                           (list (1- +pitches+) (longest-name-index :wave-names) 7
                                                 (longest-name-index :effect-names)))))

(defun sfx-status-text (editor &optional (hover (hovered-note-text editor)))
  (let* ((sfx (edited-sfx editor))
         (name (sfx-name sfx)))
    (msg :sfx-status (sfx-editor-id editor) (and name (string-downcase (string name)))
         (sfx-cursor editor) (length (sfx-notes sfx)) hover)))

;;; Keys.

(defun move-note-cursor (editor delta)
  (setf (sfx-cursor editor) (max 0 (min (1- +sfx-notes+) (+ (sfx-cursor editor) delta))))
  (request-redraw))

(defun note-cursor-home (editor)
  "To the first note."
  (move-note-cursor editor (- +sfx-notes+)))

(defun note-cursor-end (editor)
  "To the note after the last one written, where the sound effect goes on."
  (setf (sfx-cursor editor) 0)
  (move-note-cursor editor (length (sfx-notes (edited-sfx editor)))))

(defun bump-pitch (editor delta)
  "Move the note at the cursor DELTA semitones, if it sounds."
  (set-note editor (sfx-cursor editor)
            (lambda (note) (transpose-data note delta))))

(defun transpose-data (note delta)
  "NOTE, a list (pitch waveform volume effect), DELTA semitones higher; a rest stays one."
  (let ((pitch (first note)))
    (if pitch
        (cons (max 0 (min (1- +pitches+) (+ pitch delta))) (rest note))
        note)))

(defun set-field-digit (editor digit)
  "A digit in the tracker's waveform, volume or effect column sets it for the note at the cursor."
  (let ((field (sfx-field editor)))
    (when (and (plusp field) (<= digit (if (= field 1) 6 7)))
      (set-note editor (sfx-cursor editor)
                (lambda (note)
                  (let ((note (copy-list note)))
                    (setf (nth field note) digit)
                    note))
                (msg :change-sound))
      t)))

(defun sfx-command-key (editor event)
  "Keys that work in both views; true if EVENT was one."
  (let ((key (key-event-key event)))
    (cond ((chord-p event '(:ctrl :c)) (copy-edited-sfx editor) t)
          ((chord-p event '(:ctrl :v)) (paste-copied-sfx editor) t)
          ((chord-p event '(:ctrl :left)) (bump-number (id-field editor) -1) t)
          ((chord-p event '(:ctrl :right)) (bump-number (id-field editor) 1) t)
          ((key-event-modifiers event) nil)
          ((eq key :space) (toggle-playing editor) t)
          ((eq key :tab) (toggle-view editor) t)
          ((eq key :pageup) (bump-number (octave-field editor) 1) t)
          ((eq key :pagedown) (bump-number (octave-field editor) -1) t)
          ((eq key :home) (note-cursor-home editor) t)
          ((eq key :end) (note-cursor-end editor) t)
          ((eq key :delete) (clear-note editor (sfx-cursor editor)) t)
          ((eq key :backspace) (move-note-cursor editor -1) (clear-note editor (sfx-cursor editor)) t))))

(defun bars-key (editor key)
  (case key
    (:left (move-note-cursor editor -1) t)
    (:right (move-note-cursor editor 1) t)
    (:up (bump-pitch editor 1) t)
    (:down (bump-pitch editor -1) t)))

(defun tracker-key (editor key)
  (case key
    (:up (move-note-cursor editor -1) t)
    (:down (move-note-cursor editor 1) t)
    (:left (setf (sfx-field editor) (max 0 (1- (sfx-field editor)))) (request-redraw) t)
    (:right (setf (sfx-field editor) (min 3 (1+ (sfx-field editor)))) (request-redraw) t)
    (t (let ((digit (and (plusp (sfx-field editor)) (digit-key key))))
         (and digit (set-field-digit editor digit))))))

(defun piano-key (editor key)
  "A piano key enters a note, in the bar view or the tracker's pitch column."
  (let ((offset (piano-offset key)))
    (when (and offset (or (eq (sfx-view editor) :bars) (zerop (sfx-field editor))))
      (play-piano editor offset)
      t)))

(defmethod editor-key ((editor sfx-editor) event)
  (let ((key (key-event-key event)))
    (or (and (overview-shown editor)
             (or (widget-key (sfx-editor-overview editor) event) t))
        (sfx-command-key editor event)
        (and (null (key-event-modifiers event))
             (if (eq (sfx-view editor) :bars)
                 (or (bars-key editor key) (piano-key editor key))
                 (or (tracker-key editor key) (piano-key editor key))))
        (call-next-method))))

(defmethod editor-help ((editor sfx-editor)) :sfx-help)

(register-editor :sfx (lambda () (make-instance 'sfx-editor)))
