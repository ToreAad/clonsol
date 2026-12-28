(in-package #:clonsol.editors)

;;; The sheet music editor (item 048, design.md "Editors"): a piece written
;;; as notes on staves, one staff per instrument stacked as an orchestral
;;; score, with the bars of every staff lined up and bar lines through them
;;; all. Every change turns the cart's pieces into sound effects and
;;; patterns (src/score.lisp), so the game plays them with MUSIC and the
;;; tracker shows what they became. The score is drawn as on paper: black
;;; notes on white. This file has the editor, its pieces, writing notes and
;;; the keys; the shapes are in editor-score-shapes.lisp, its own widgets
;;; in editor-score-widgets.lisp, layout and drawing in
;;; editor-score-draw.lisp and the pointer in editor-score-mouse.lisp.

;;; The editor.

;;; The staves (item 161): a widget the editor draws, where the pointer
;;; writes, erases and selects (editor-score-mouse.lisp).

(defstruct (staff-view (:include content-area)))

(defclass score-editor (plays-music editor)
  ((hover :initform nil :accessor notes-hover)        ; MOUSE-PLACE as the pointer last was (item 144)
   (index :initform 0 :accessor notes-index)          ; the piece shown
   (part :initform 0 :accessor notes-part)            ; the cursor: staff,
   (bar :initform 0 :accessor notes-bar)              ; bar
   (cursor-time :initform 0 :accessor notes-time)            ; and sixteenth in the bar
   (input-length :initform 4 :accessor notes-length)        ; the value notes are written with
   (dotted :initform nil :accessor notes-dotted)
   (message :initform nil :accessor notes-message)
   (top :initform 0 :accessor notes-top)              ; the first system shown
   (reveal :initform t :accessor notes-reveal)        ; scroll to the cursor at the next layout
   (systems :initform '() :accessor notes-systems)    ; the systems shown, laid out
   (staves :initform (make-staff-view) :reader score-staff-view)
   (clipboard :initform nil :accessor notes-clipboard)
   (tool :initform :write :accessor notes-tool)       ; one of *SCORE-TOOLS*
   (more :initform (and (setting :score-more) t) :accessor notes-more) ; the seldom used widgets are shown
   (gesture :initform nil :accessor notes-gesture)    ; while a press on the staves lasts: its token (*GESTURE*)
   (held :initform nil :accessor notes-held)          ; the note the pencil holds: (staff-top clef step-pressed step)
   (written :initform nil :accessor notes-written)    ; (part bar start) of the note just written
   (anchor :initform nil :accessor notes-anchor)      ; (part place) where a selection began
   (naming :initform nil :accessor notes-naming)      ; the new name being typed, or nil
   (scratch :initform '() :accessor notes-scratch)    ; the pieces when no cart is open
   (spare :initform nil :accessor notes-spare)        ; true: the cursor stands in a bar after the piece's last (item 194)
   (spare-score :initform nil :accessor notes-spare-score) ; (piece . piece with the spare bar), made once a piece
   (score-field :reader score-field :initform (make-number-field :label (msg :score-label) :minimum 1 :maximum 1 :value 1))
   (new-button :reader new-score-button :initform (make-button :label (msg :score-new) :tooltip (msg :score-new-tooltip)))
   (delete-button :reader delete-score-button
                  :initform (make-button :label (msg :score-delete) :tooltip (msg :score-delete-tooltip)))
   (rename-button :reader rename-score-button
                  :initform (make-button :label (msg :score-rename) :tooltip (msg :score-rename-tooltip)))
   (play-button :reader score-play-button :initform (make-button :color :ok :tooltip (msg :score-play-tooltip)))
   (more-toggle :reader more-toggle
                :initform (make-toggle :label (msg :score-more) :tooltip (msg :score-more-tooltip)))
   (tool-picks :reader tool-picks :initform (make-tool-picks))
   (piano :reader score-piano :initform (make-piano :names (msg :piano-letters)))
   (follow-toggle :reader score-follow-toggle
                  :initform (make-toggle :label (msg :follow-label) :value t :tooltip (msg :score-follow-tooltip)))
   (loop-toggle :reader score-loop-toggle :initform (make-toggle :label (msg :score-loop) :tooltip (msg :score-loop-tooltip)))
   (tempo-field :reader tempo-field
                :initform (make-number-field :label (msg :tempo-label) :minimum (first *tempo-range*)
                                             :maximum (second *tempo-range*) :step 5 :tooltip (msg :tempo-tooltip)))
   (key-field :reader key-field
              :initform (make-choice-field :label (msg :key-label) :minimum -7 :maximum 7 :tooltip (msg :key-tooltip)
                                           :namer #'key-name))
   (time-field :reader time-field
               :initform (make-choice-field :label (msg :time-label) :maximum (1- (length *time-signatures*))
                                            :tooltip (msg :time-tooltip)
                                            :namer (lambda (i) (format nil "~{~D/~D~}" (nth i *time-signatures*)))))
   (add-part-button :reader add-part-button
                    :initform (make-button :label (msg :score-add-part) :tooltip (msg :score-add-part-tooltip)))
   (staff-menu :reader staff-menu :initform (make-menu))  ; the instrument, clef and removal of one staff (item 170)
   (staff-menu-shown :initform nil :accessor staff-menu-shown)
   (staff-menu-due :initform nil :accessor staff-menu-due) ; the staff whose menu opens at the next layout
   (dynamic-field :reader dynamic-field
                  :initform (make-choice-field :label (msg :volume-label) :minimum 1 :maximum 7
                                               :tooltip (msg :dynamic-tooltip)
                                               :namer (lambda (volume) (aref *dynamics* volume))))
   (length-toggles :reader length-toggles :initform (make-length-picks))
   (dot-toggle :reader dot-toggle
               :initform (make-pick :picture :dot :hint "." :tooltip (msg :dot-tooltip)))
   (key-buttons :reader score-key-buttons :initform (make-score-key-buttons))
   (drag-from :initform nil :accessor notes-drag-from))) ; (part bar time) a selecting drag began at

(defmethod editor-areas ((editor score-editor))
  (list (score-staff-view editor)))

(defmethod editor-overlay ((editor score-editor))
  "A staff's menu, while it is open."
  (and (staff-menu-shown editor) (staff-menu editor)))

(defun notes-area (editor)
  "The staves' rectangle: left, top, width and height."
  (widget-rect (score-staff-view editor)))

(defun (setf notes-area) (rect editor)
  (apply #'place (score-staff-view editor) rect)
  rect)

;;; The pieces: the open cart's, or the editor's own when no cart is open.

(defun editor-scores (editor)
  (if *cart* (cart-scores *cart*) (notes-scratch editor)))

(defun set-editor-scores (editor scores)
  (if *cart*
      (setf (cart-scores *cart*) scores)
      (setf (notes-scratch editor) scores)))

(defun stored-score (editor)
  "The piece shown as it is kept, or a new empty one when there is none yet (stored at its first change)."
  (let ((scores (editor-scores editor)))
    (or (nth (notes-index editor) scores)
        (new-score (score-new-name scores)))))

;;; The spare bar (item 194). Writing to the end of the last bar takes the
;;; cursor on, to a bar after it, so the next note has somewhere to go. That
;;; bar is only shown: the piece gets it when something is written there,
;;; and it is gone when the cursor leaves it. A piece written to its end
;;; therefore ends at its last note, and has no empty bar to play or save.

(defun shown-score (editor)
  "The piece shown: the one kept, and after its last bar the spare bar while
the cursor stands there."
  (let ((score (stored-score editor)))
    (if (notes-spare editor)
        (let ((made (notes-spare-score editor)))
          (cdr (if (and made (eq (car made) score))
                   made
                   (setf (notes-spare-score editor)
                         (cons score (insert-bar score (score-bar-count score)))))))
        score)))

(defun bar-rests-p (bar)
  "True if BAR has no note."
  (every (lambda (event) (rest-p (first event))) bar))

(defun without-spare-bar (editor score)
  "SCORE, made from the piece shown, as it is to be kept: while the cursor
stands in the spare bar, without its last bar when no staff has a note there."
  (let ((last (1- (score-bar-count score))))
    (if (and (notes-spare editor) (plusp last)
             (every (lambda (part) (bar-rests-p (nth last (part-bars part)))) (score-parts score)))
        (delete-bar score last)
        score)))

(defun shown-part (editor)
  (nth (notes-part editor) (score-parts (shown-score editor))))

(defun bank-data (bank to-data)
  (loop for entry across bank when entry collect (funcall to-data entry)))

(defun install-from-data (bank ids data from-data)
  "Make each of IDS in BANK what DATA has for it, or nothing."
  (dolist (id ids)
    (let ((plist (find id data :key #'data-id)))
      (setf (svref bank id) (and plist (funcall from-data plist))))))

(defun store-scores (editor scores)
  "Make SCORES the pieces and turn them into sound effects and patterns in
the banks and the open cart. If they do not fit, the pieces are kept, the
sound is left as it was, and the editor says why."
  (let ((previous (editor-scores editor)))
    (handler-case
        (multiple-value-bind (compiled sfx-data music-data)
            (compile-scores scores
                            (if *cart* (cart-sfx *cart*) (bank-data *sfx-bank* #'sfx-to-data))
                            (if *cart* (cart-music *cart*) (bank-data *pattern-bank* #'pattern-to-data))
                            :previous previous :reuse t
                            :taken-sfx (and *cart* (mapcar #'sfx-id *code-sfx*))
                            :taken-patterns (and *cart* (mapcar #'pattern-id *code-patterns*)))
          ;; Only what the pieces that changed own is installed again: the
          ;; others keep their sound effects and patterns (item 149).
          (multiple-value-bind (old-sfx old-patterns)
              (owned-ids (set-difference previous compiled :test #'eq))
            (multiple-value-bind (new-sfx new-patterns)
                (owned-ids (set-difference compiled previous :test #'eq))
              (install-from-data *sfx-bank* (union old-sfx new-sfx) sfx-data #'sfx-from-data)
              (install-from-data *pattern-bank* (union old-patterns new-patterns) music-data #'pattern-from-data)))
          (when *cart*
            (setf (cart-sfx *cart*) sfx-data
                  (cart-music *cart*) music-data))
          (set-editor-scores editor compiled)
          (setf *score-songs* (score-songs compiled)
                (notes-message editor) nil))
      (score-full (condition)
        (set-editor-scores editor scores)
        (setf (notes-message editor) (princ-to-string condition)))))
  (request-redraw))

(defun replace-nth (list index value)
  "LIST with element INDEX replaced by VALUE, or VALUE added at the end if INDEX is its length."
  (if (>= index (length list))
      (append list (list value))
      (loop for element in list
            for i from 0
            collect (if (= i index) value element))))

(defun change-scores (editor before after index)
  "Go from the pieces BEFORE to AFTER, showing piece INDEX, as one undoable
change. While a press on the staves lasts (NOTES-GESTURE) its changes are
one (*GESTURE*), back to the pieces as they were at the press, so a note
dragged up the staff is undone in one step."
  (flet ((store (scores)
           (store-scores editor scores)
           (setf (notes-index editor) (max 0 (min index (1- (length scores)))))
           (clamp-cursor editor)))
    (let ((*gesture* (notes-gesture editor)))
      (perform (editor-undo editor) (msg :change-score)
               (lambda () (store after))
               (lambda ()
                 (setf (notes-spare editor) nil)
                 (store before))))))

(defun edit-score (editor function &key keep-spare)
  "Replace the piece shown with what FUNCTION makes of it, as one undoable
change. The spare bar becomes the piece's when FUNCTION wrote a note in it,
or with KEEP-SPARE whatever it wrote there."
  (let* ((scores (editor-scores editor))
         (made (funcall function (shown-score editor)))
         (new (if keep-spare made (without-spare-bar editor made))))
    (unless (equal new (stored-score editor))
      (change-scores editor scores (replace-nth scores (notes-index editor) new) (notes-index editor))
      t)))

(defun clamp-cursor (editor)
  "Keep the cursor on a staff, bar and sixteenth the piece has, or in the
spare bar right after its last; anywhere else there is no spare bar."
  (unless (= (notes-bar editor) (score-bar-count (stored-score editor)))
    (setf (notes-spare editor) nil))
  (let ((score (shown-score editor)))
    (setf (notes-part editor) (clamp (notes-part editor) 0 (1- (length (score-parts score))))
          (notes-bar editor) (clamp (notes-bar editor) 0 (1- (score-bar-count score)))
          (notes-time editor) (clamp (notes-time editor) 0 (1- (score-steps score)))
          (notes-reveal editor) t)
    (request-redraw)))

(defun move-score-cursor (editor &key (part (notes-part editor)) (bar (notes-bar editor)) (time (notes-time editor)))
  (setf (notes-part editor) part (notes-bar editor) bar (notes-time editor) time
        (notes-written editor) nil
        (notes-anchor editor) nil)
  (clamp-cursor editor))

;;; Staves (item 170): one for each instrument, at most four. The button
;;; «+ Instrument» adds one below the others and opens its menu, so the
;;; instrument is chosen at once; a press on an instrument's name, left of
;;; its staff, opens the menu of that staff: its instrument, its clef, and
;;; taking the staff away.

(defun staff-room-p (editor)
  "True while the piece shown can have one more staff."
  (< (length (score-parts (shown-score editor))) +channels+))

(defun close-staff-menu (editor)
  (setf (staff-menu-shown editor) nil)
  (request-redraw))

(defun choose-instrument (editor part instrument)
  "Let staff PART be played by INSTRUMENT, and hear it."
  (when (edit-score editor (lambda (score) (set-part-instrument score part instrument)))
    (let ((clef (part-clef (nth part (score-parts (shown-score editor))))))
      (preview-score-note editor (make-note 0 0 (if (eq clef :bass) 3 4)) 4))))

(defun choose-clef (editor part clef)
  (edit-score editor (lambda (score) (change-part score part (lambda (staff) (with-key staff :clef clef))))))

(defun remove-staff (editor part)
  "Take staff PART and its notes out of the piece, as one undoable change."
  (when (edit-score editor (lambda (score) (remove-part score part)))
    (when (> (notes-part editor) part) (decf (notes-part editor)))
    (move-score-cursor editor)))

(defun staff-menu-items (editor part)
  "What a staff's menu offers: the instruments and the clefs, the staff's own
marked, and taking the staff away where the piece has another."
  (let* ((score (shown-score editor))
         (staff (nth part (score-parts score))))
    (flet ((choice (text chosen action)
             (list (format nil "~:[  ~;▸ ~]~A" chosen text) action)))
      (append (list (list (msg :staff-menu-instrument) nil))
              (loop for (instrument) in *instruments*
                    collect (let ((instrument instrument))
                              (choice (instrument-name instrument) (eq instrument (part-instrument staff))
                                      (lambda () (choose-instrument editor part instrument)))))
              (list (list (msg :staff-menu-clef) nil))
              (loop for (clef message) in '((:treble :clef-treble) (:bass :clef-bass))
                    collect (let ((clef clef))
                              (choice (msg message) (eq clef (part-clef staff))
                                      (lambda () (choose-clef editor part clef)))))
              (list (list (msg :staff-menu-remove)
                          (and (rest (score-parts score)) (lambda () (remove-staff editor part)))))))))

(defun open-staff-menu (editor part x y &key (title (msg :staff-menu-title (1+ part))))
  "Put the cursor on staff PART and open its menu with its corner at X, Y."
  (move-score-cursor editor :part part)
  (setf (notes-naming editor) nil
        (staff-menu-shown editor) t)
  (let ((items (staff-menu-items editor part)))
    ;; The staff's own instrument is the choice marked first.
    (open-menu (staff-menu editor) items x y :title title
               :selected (position-if (lambda (item) (and (second item) (string= "▸ " (first item) :end2 2)))
                                      items))))

(defun add-staff (editor)
  "«+ Instrument»: a new staff below the others, with the cursor on it. Its
menu opens by its name once the staves are laid out again
(OPEN-DUE-STAFF-MENU), so its instrument can be chosen at once. With four
staves already, a notice says that is as many as there are channels."
  (if (not (staff-room-p editor))
      (show-notice (msg :score-parts-full))
      (when (edit-score editor #'add-part)
        (let ((part (1- (length (score-parts (shown-score editor))))))
          (move-score-cursor editor :part part)
          (setf (staff-menu-due editor) part)))))

;;; Pieces: new, deleted, chosen.

(defmethod editor-cart-opened ((editor score-editor))
  "Begin at the cart's first piece, at its first bar (item 191)."
  (setf (notes-naming editor) nil
        (staff-menu-shown editor) nil)
  (select-score editor 0))

(defun select-score (editor index)
  (setf (notes-index editor) (clamp index 0 (max 0 (1- (length (editor-scores editor)))))
        (notes-message editor) nil)
  (move-score-cursor editor :part 0 :bar 0 :time 0))

(defun add-score (editor)
  (let* ((scores (editor-scores editor))
         (shown (stored-score editor))
         (stored (if (nth (notes-index editor) scores) scores (append scores (list shown))))
         (after (append stored (list (new-score (score-new-name stored))))))
    (change-scores editor scores after (1- (length after)))
    (move-score-cursor editor :part 0 :bar 0 :time 0)))

(defun delete-score (editor)
  (let ((scores (editor-scores editor))
        (index (notes-index editor)))
    (when (nth index scores)
      (change-scores editor scores (remove-if (constantly t) scores :start index :count 1) index))))

;;; Writing notes.

(defun input-steps (editor)
  "The length in sixteenths of the notes written: the value chosen, dotted or not."
  (let ((length (notes-length editor)))
    (if (and (notes-dotted editor) (> length 1)) (* 3/2 length) length)))

(defun cursor-place (editor)
  "The cursor's sixteenth counted from the start of the piece."
  (+ (* (notes-bar editor) (score-steps (shown-score editor))) (notes-time editor)))

(defun write-event (editor note &optional tie-from)
  "Write NOTE (or a rest) at the cursor with the length chosen and move on.
A note longer than what is left of the bar goes on in the next, tied
(item 051); writing to the end of the last bar takes the cursor on to the
spare bar (item 194). TIE-FROM, a place (part bar start), is a note to tie
to this one in the same change."
  (let* ((part (notes-part editor)) (bar (notes-bar editor)) (time (notes-time editor))
         (length (input-steps editor))
         (steps (score-steps (shown-score editor)))
         (place (cursor-place editor)))
    (multiple-value-bind (next-bar next-time) (floor (+ place length) steps)
      (edit-score editor (lambda (score)
                           (let ((score (put-long-note score part place note length)))
                             (when tie-from
                               (destructuring-bind (part bar start) tie-from
                                 (setf score (change-bar score part bar (lambda (old) (with-tie old start t))))))
                             score))
                  :keep-spare t)        ; a rest written in the spare bar is a bar of the piece too
      (unless (rest-p note) (preview-score-note editor note length))
      (when (>= next-bar (score-bar-count (stored-score editor)))
        (setf (notes-spare editor) t))
      (move-score-cursor editor :bar next-bar :time next-time)
      (unless (rest-p note)
        (setf (notes-written editor) (list part bar time))))))

(defun tie-key (editor)
  "t: right after writing a note, write it again (with the length chosen)
tied to it; on a note the cursor was moved to, tie it to the next or untie it."
  (multiple-value-bind (note start length part bar) (edited-event editor)
    (declare (ignore length))
    (cond ((rest-p note))
          ((notes-written editor) (write-event editor note (list part bar start)))
          (t (edit-score editor (lambda (score) (toggle-tie score part bar start)))))))

(defun toggle-tie (score part bar start)
  "SCORE with the event at START in bar BAR of staff PART tied to the next, or
untied when it is."
  (change-bar score part bar
              (lambda (old)
                (with-tie old start (not (event-tied-p (event-starting-at old start)))))))

(defun write-letter (editor letter &optional accidental)
  "Write the note LETTER (0-6), with ACCIDENTAL or the key's, near the note before."
  (let* ((score (shown-score editor))
         (note (letter-note score (notes-part editor) (notes-bar editor) (notes-time editor) letter)))
    (write-event editor (if accidental
                            (multiple-value-bind (letter old octave) (note-parts note)
                              (declare (ignore old))
                              (make-in-range letter accidental octave))
                            note))))

(defun cursor-event (editor)
  "The event at the cursor: its note, its start and its length."
  (event-at (score-bar (shown-score editor) (notes-part editor) (notes-bar editor)) (notes-time editor)))

(defun edited-place (editor)
  "The staff, bar and sixteenth of the note the keys change: the note just
written, while the cursor has not moved since, else the one at the cursor."
  (let ((written (notes-written editor)))
    (if (and written
             (destructuring-bind (part bar start) written
               (let ((parts (score-parts (shown-score editor))))
                 (and (< part (length parts))
                      (< bar (score-bar-count (shown-score editor)))
                      (multiple-value-bind (note at) (event-at (score-bar (shown-score editor) part bar) start)
                        (and (not (rest-p note)) (= at start)))))))
        (values-list written)
        (values (notes-part editor) (notes-bar editor) (notes-time editor)))))

(defun edited-event (editor)
  "The note the keys change (see EDITED-PLACE): its note, start and length, and its staff and bar."
  (multiple-value-bind (part bar time) (edited-place editor)
    (multiple-value-bind (note start length) (event-at (score-bar (shown-score editor) part bar) time)
      (values note start length part bar))))

(defun edited-chain (editor)
  "The note the keys change and the notes tied after it, as (place note length tied)."
  (multiple-value-bind (note start length part bar) (edited-event editor)
    (declare (ignore length))
    (unless (rest-p note)
      (let ((score (shown-score editor)))
        (tie-chain score part (+ start (* bar (score-steps score))))))))

(defun change-chain (score part chain function)
  "SCORE with each note of CHAIN on staff PART replaced by what FUNCTION makes of it, ties kept."
  (let ((steps (score-steps score)))
    (dolist (event chain score)
      (destructuring-bind (place note length tied) event
        (multiple-value-bind (bar start) (floor place steps)
          (setf score (put-note score part bar start (funcall function note) length tied)))))))

(defun change-cursor-note (editor how)
  "Move the notes selected, or the note just written, or the one at the
cursor, as MOVED-NOTE says, with the notes tied to it."
  (if (notes-anchor editor)
      (transpose-selection editor how)
      (change-edited-note editor how)))

(defun set-edited-note (editor new)
  "Make the note the keys change (see EDITED-PLACE), and the notes tied after
it, the note NEW, and let it be heard."
  (multiple-value-bind (note start length part) (edited-event editor)
    (declare (ignore start))
    (unless (or (rest-p note) (eql note new))
      (let ((chain (edited-chain editor)))
        (edit-score editor (lambda (score) (change-chain score part chain (constantly new))))
        (preview-score-note editor new length)))))

(defun change-edited-note (editor how)
  (let ((note (edited-event editor)))
    (unless (rest-p note)
      (let ((moved (moved-note note (score-key (shown-score editor)) how)))
        (when moved (set-edited-note editor moved))))))

(defun delete-cursor-note (editor)
  "Make the notes selected, or the note just written, or the one at the
cursor, rests, with the notes tied to them. A note just written is taken
back: the cursor goes back to where it was, for the next."
  (if (notes-anchor editor)
      (clear-selection editor)
      (delete-edited-note editor)))

(defun delete-edited-note (editor)
  (let ((written (notes-written editor)))
    (multiple-value-bind (note start length part bar) (edited-event editor)
      (declare (ignore length))
      (unless (rest-p note)
        (let ((chain (edited-chain editor)))
          (edit-score editor (lambda (score) (change-chain score part chain (constantly (rest-symbol))))))
        (if written
            (move-score-cursor editor :part part :bar bar :time start)
            (setf (notes-written editor) nil))))))

(defun note-under-cursor (editor)
  "The note the cursor stands at the start of, when it was moved there rather than written: its note, start and length."
  (unless (notes-written editor)
    (multiple-value-bind (note start length) (cursor-event editor)
      (and (not (rest-p note)) (= start (notes-time editor))
           (values note start length)))))

(defun set-note-length (editor length)
  "Give the note at the cursor LENGTH sixteenths, going on tied in the next
bar if it must; a longer note writes over what follows, a shorter one
leaves rest after it."
  (multiple-value-bind (note start old) (note-under-cursor editor)
    (when note
      (let ((place (+ start (* (notes-bar editor) (score-steps (shown-score editor))))))
        (edit-score editor (lambda (score)
                             (put-long-note (put-long-note score (notes-part editor) place (rest-symbol) old)
                                            (notes-part editor) place note length)))))))

(defun press-length (editor length)
  "A note value key: the length notes are written with, and the length of
the note at the cursor when the cursor was moved onto one."
  (choose-length editor length)
  (set-note-length editor length))

(defun dot-key (editor)
  "The dot key: dot or undot the note at the cursor when the cursor was
moved onto one, and the notes written from now on."
  (multiple-value-bind (note start length) (note-under-cursor editor)
    (declare (ignore start))
    (cond ((and note (member length '(3 6 12 24)))
           (choose-length editor (* 2/3 length))
           (set-note-length editor (* 2/3 length)))
          ((and note (member length '(2 4 8 16)))
           (choose-length editor length)
           (setf (notes-dotted editor) t)
           (set-note-length editor (* 3/2 length)))
          ((/= (notes-length editor) 1)
           (setf (notes-dotted editor) (not (notes-dotted editor))))))
  (request-redraw))

(defun place-note (editor part bar time step)
  "Write a note at staff position STEP at TIME in BAR of staff PART; true if there is such a note."
  (let ((note (note-at-step step (score-key (shown-score editor)))))
    (when note
      (move-score-cursor editor :part part :bar bar :time time)
      (write-event editor note)
      t)))

;;; The piano under the staves: its keys write at the cursor, as the letter
;;; keys do, but the very note pressed. It shows the two octaves from c4
;;; for a staff in the G clef and from c2 for one in the F clef.

(defun piano-base (editor)
  "The pitch of the piano's lowest key."
  (if (eq (part-clef (shown-part editor)) :bass) 0 24))

(defun piano-note (editor offset)
  "The note of the piano key OFFSET semitones above its lowest, as the piece's key spells it."
  (pitch-in-key (+ (piano-base editor) offset) (score-key (shown-score editor))))

(defun write-piano-note (editor offset)
  (write-event editor (piano-note editor offset)))

(defun hear-piano-note (editor offset)
  "Let a key a drag along the piano reaches be heard, without writing it."
  (preview-score-note editor (piano-note editor offset) (input-steps editor)))

(defun marked-piano-key (editor)
  "The piano key of the note the keys change, or nil if it is a rest or not on the piano."
  (let ((note (edited-event editor)))
    (unless (rest-p note)
      (let ((offset (- (note-pitch note) (piano-base editor))))
        (and (<= 0 offset 24) offset)))))

;;; Tools and «Mer».

(defun choose-tool (editor tool)
  (setf (notes-tool editor) tool
        (notes-message editor) nil)
  (request-redraw))

(defun show-more (editor on)
  "Show or hide the seldom used widgets, and remember it for the next start."
  (setf (notes-more editor) (and on t)
        (setting :score-more) (and on t))
  (request-redraw))

;;; Moving the cursor.

(defun step-left (editor)
  "To the start of the event before the cursor, in this bar or the one before."
  (let* ((score (shown-score editor))
         (bar (notes-bar editor))
         (starts (event-starts (score-bar score (notes-part editor) bar)))
         (before (remove-if-not (lambda (start) (< start (notes-time editor))) starts)))
    (cond (before (move-score-cursor editor :time (car (last before))))
          ((plusp bar)
           (move-score-cursor editor :bar (1- bar)
                               :time (car (last (event-starts (score-bar score (notes-part editor) (1- bar))))))))))

(defun step-right (editor)
  "To the start of the event after the cursor, in this bar or the next."
  (multiple-value-bind (note start length) (cursor-event editor)
    (declare (ignore note))
    (let ((end (+ start length))
          (score (shown-score editor)))
      (cond ((< end (score-steps score)) (move-score-cursor editor :time end))
            ((< (1+ (notes-bar editor)) (score-bar-count score))
             (move-score-cursor editor :bar (1+ (notes-bar editor)) :time 0))))))

(defun choose-length (editor length)
  "Write notes LENGTH sixteenths long from now on, not dotted."
  (setf (notes-length editor) length
        (notes-dotted editor) nil)
  (request-redraw))

;;; Bars.

(defun insert-bar-at-cursor (editor)
  (let ((bar (notes-bar editor)))
    (edit-score editor (lambda (score) (insert-bar score bar)))
    (move-score-cursor editor :time 0)))

(defun delete-bar-at-cursor (editor)
  "Take the cursor's bar out of every staff; the spare bar is only let go of."
  (let ((bar (notes-bar editor)))
    (if (notes-spare editor)
        (setf (notes-spare editor) nil)
        (edit-score editor (lambda (score) (delete-bar score bar))))
    (clamp-cursor editor)))

(defun copy-bar (editor)
  "Ctrl-C: copy the passage selected, or else the cursor's bar on its staff."
  (multiple-value-bind (first-part last-part from to) (score-selection editor)
    (let ((score (shown-score editor)))
      (setf (notes-clipboard editor)
            (if first-part
                (list (- to from) (loop for part from first-part to last-part
                                        collect (span-events score part from to)))
                (let* ((steps (score-steps score))
                       (from (* steps (notes-bar editor))))
                  (list steps (list (span-events score (notes-part editor) from (+ from steps))))))))))

(defun paste-bar (editor)
  "Ctrl-V: write what was copied from the cursor on, a staff for each staff copied."
  (let ((copied (notes-clipboard editor))
        (place (cursor-place editor))
        (first (notes-part editor)))
    (when copied
      (edit-score editor (lambda (score)
                           (loop for events in (second copied)
                                 for part from first
                                 when (< part (length (score-parts score)))
                                   do (setf score (put-span score part place events)))
                           score))
      (setf (notes-anchor editor) nil))))

(defun cut-selection (editor)
  (copy-bar editor)
  (when (notes-anchor editor) (clear-selection editor)))

;;; A passage selected with Shift (item 052): from where the selection began
;;; (the anchor) to the cursor, over the staves between them.

(defun event-end (score part place)
  "Where the event of staff PART playing at PLACE ends, counted from the start."
  (let ((steps (score-steps score)))
    (multiple-value-bind (bar time) (floor place steps)
      (multiple-value-bind (note start length) (event-at (score-bar score part bar) time)
        (declare (ignore note))
        (+ (* bar steps) start (max 1 length))))))

(defun score-selection (editor)
  "The passage selected: its first and last staff and its sixteenths FROM
and TO (counted from the start), the event at the later end included; nil if none."
  (let ((anchor (notes-anchor editor)))
    (when anchor
      (destructuring-bind (anchor-part anchor-place) anchor
        (let* ((score (shown-score editor))
               (place (cursor-place editor))
               (part (notes-part editor))
               (later-part (if (>= place anchor-place) part anchor-part))
               (later (max place anchor-place)))
          (values (min part anchor-part) (max part anchor-part)
                  (min place anchor-place) (event-end score later-part later)))))))

(defun extend-selection (editor move)
  "Move the cursor with MOVE, keeping or starting a selection from where it was."
  (let ((anchor (or (notes-anchor editor) (list (notes-part editor) (cursor-place editor)))))
    (funcall move)
    (setf (notes-anchor editor) anchor)
    (request-redraw)))

(defun clear-selection (editor)
  "Make the passage selected rests."
  (multiple-value-bind (first-part last-part from to) (score-selection editor)
    (edit-score editor (lambda (score)
                         (loop for part from first-part to last-part
                               do (setf score (put-long-note score part from (rest-symbol) (- to from))))
                         score))))

(defun transpose-selection (editor how)
  "Move every note that starts in the passage selected as MOVED-NOTE says;
if one would leave the 64 pitches, nothing is moved and the status line says so."
  (multiple-value-bind (first-part last-part from to) (score-selection editor)
    (let* ((score (shown-score editor))
           (steps (score-steps score))
           (new score))
      (loop for part from first-part to last-part
            do (loop for (place note length tied) in (part-events (nth part (score-parts score)) steps)
                     when (and (<= from place) (< place to) (not (rest-p note)))
                       do (let ((moved (moved-note note (score-key score) how)))
                            (unless moved
                              (setf (notes-message editor) (msg :score-out-of-range))
                              (return-from transpose-selection nil))
                            (multiple-value-bind (bar start) (floor place steps)
                              (setf new (put-note new part bar start moved length tied))))))
      (edit-score editor (constantly new)))))

;;; Giving a piece a new name: the game plays it by its name.

(defun toggle-naming (editor)
  (setf (notes-naming editor) (if (notes-naming editor) nil "")
        (notes-message editor) nil)
  (request-redraw))

(defun naming-key (editor event)
  "A key while a new name is typed: Enter gives it, Backspace takes a letter back."
  (case (key-event-key event)
    ((:return :keypad-enter) (finish-naming editor))
    (:backspace (let ((name (notes-naming editor)))
                  (setf (notes-naming editor) (subseq name 0 (max 0 (1- (length name))))))))
  (request-redraw)
  t)

(defun finish-naming (editor)
  (let ((name (notes-naming editor))
        (scores (editor-scores editor)))
    (cond ((not (valid-cart-name-p name))
           (setf (notes-message editor) (msg :score-bad-name name)))
          ((find name (remove (stored-score editor) scores) :key #'score-name :test #'string-equal)
           (setf (notes-message editor) (msg :score-name-taken name)))
          (t (edit-score editor (lambda (score) (with-key score :name name)))
             (setf (notes-message editor) (msg :score-renamed name))))
    (setf (notes-naming editor) nil)))

;;; Playing.

(defun samples-per-step (score)
  (round (* (tempo-speed (score-tempo score)) +sample-rate+) +ticks-per-second+))

(defun preview-score-note (editor note length)
  "Let NOTE be heard on the staff's instrument for LENGTH sixteenths (at most a
half note), unless music is playing (here or from another editor)."
  (unless (or (music-playing editor) (music-holds-channel-p 3))
    (let* ((score (shown-score editor))
           (part (shown-part editor))
           (length (min 8 length))
           (cells (bar-cells (list (list note length)) length))
           (notes (loop for i below length
                        collect (step-spec cells i (part-instrument part) (part-volume part)))))
      (audio-command :sfx (make-sfx :speed (tempo-speed (score-tempo score)) :notes notes :preview t) 3 t))))

(defmethod start-music ((editor score-editor))
  "Play the piece from the start of the cursor's bar, as (music 'stykke-n)
does in the game: from the pattern holding that bar, that far into it."
  (let* ((score (stored-score editor))
         (bar (min (notes-bar editor) (1- (score-bar-count score)))) ; from the spare bar: the last bar
         (id (bar-pattern score bar))
         (pattern (and id (svref *pattern-bank* id)))
         (into (* (mod bar (bars-per-pattern (score-time score))) (score-steps score) (samples-per-step score))))
    (cond ((pattern-empty-p pattern)
           (setf (notes-message editor) (msg :score-nothing-to-play))
           nil)
          (t (audio-command :music pattern '(0 1 2 3) 0 into) t))))

(defun playing-place (score)
  "The bar and sixteenth of SCORE the music is playing, or nil."
  (multiple-value-bind (id elapsed) (playing-pattern)
    (destructuring-bind (&optional start count) (getf score :patterns)
      (when (and id start (<= start id (+ start count -1)))
        (let* ((steps (score-steps score))
               (chunk (* steps (bars-per-pattern (score-time score))))
               (place (+ (* chunk (- id start))
                         (min (1- chunk) (floor elapsed (samples-per-step score))))))
          (floor place steps))))))

(defmethod follow-music ((editor score-editor))
  "Keep the bar playing in view; only when it is not shown already, so
following asks for no redraw in the frames between (item 144)."
  (let ((bar (playing-place (shown-score editor))))
    (when (and bar (not (place-system editor bar)))
      (reveal-bar editor bar))))

(defmethod music-shown ((editor score-editor))
  "The bar and sixteenth playing, where the red line is drawn."
  (multiple-value-list (playing-place (shown-score editor))))

(defmethod widget-hover ((view staff-view) x y)
  "Keep the place under the pointer; a redraw only when it changes, for the
eraser's mark and the ghost note (item 144)."
  (let* ((editor (content-area-editor view))
         (place (and x (score-place-at editor x y))))
    (unless (equal place (notes-hover editor))
      (setf (notes-hover editor) place)
      (request-redraw))))

;;; Widgets to the piece and back.

(defmethod initialize-instance :after ((editor score-editor) &key)
  ;; The widgets read the piece, the staff at the cursor and the editor,
  ;; and change them, through a getter and a setter (item 164).
  (connect-score-list editor)
  (connect-score-tools editor)
  (connect-score-fields editor)
  (connect-key-buttons editor (score-key-buttons editor))
  (mark-active (score-key-buttons editor) '(:ctrl :v) (lambda () (notes-clipboard editor)))
  (mark-active (score-key-buttons editor) '(:ctrl :x) (lambda () (notes-anchor editor))))

(defun bind-score-widget (editor widget reader setter)
  "Let WIDGET show (READER piece) of the piece shown and change the piece to
(SETTER piece value)."
  (bind-widget widget (lambda () (funcall reader (shown-score editor)))
               (lambda (value) (edit-score editor (lambda (score) (funcall setter score value))))))

(defun with-part-key (score index key value)
  "SCORE with KEY of staff INDEX set to VALUE."
  (change-part score index (lambda (part) (with-key part key value))))

(defun bind-part-widget (editor widget reader key value)
  "Let WIDGET show (READER staff) of the staff at the cursor, and set that
staff's KEY to (VALUE n) when it is set to N."
  (bind-widget widget (lambda () (funcall reader (shown-part editor)))
               (lambda (n)
                 (edit-score editor (lambda (score)
                                      (with-part-key score (notes-part editor) key (funcall value n)))))))

(defun connect-score-list (editor)
  "The pieces' number field and buttons, playing, the piano and the loop."
  (bind-widget (score-field editor) (lambda () (1+ (notes-index editor))) (lambda (n) (select-score editor (1- n))))
  (setf (number-field-maximum (score-field editor)) (lambda () (max 1 (length (editor-scores editor)))))
  (setf (button-action (new-score-button editor)) (lambda () (add-score editor))
        (button-action (delete-score-button editor)) (lambda () (delete-score editor))
        (button-action (rename-score-button editor)) (lambda () (toggle-naming editor))
        (button-label (score-play-button editor)) (lambda () (msg (if (music-playing editor) :stop-button :play-button)))
        (button-action (score-play-button editor)) (lambda () (toggle-music editor))
        (piano-octave (score-piano editor)) (lambda () (+ 2 (floor (piano-base editor) 12)))
        (piano-marked (score-piano editor)) (lambda () (marked-piano-key editor))
        (piano-on-press (score-piano editor)) (lambda (offset) (write-piano-note editor offset))
        (piano-on-pass (score-piano editor)) (lambda (offset) (hear-piano-note editor offset)))
  (bind-widget (score-follow-toggle editor) (lambda () (music-follow editor))
               (lambda (on) (setf (music-follow editor) on)))
  (bind-score-widget editor (score-loop-toggle editor) #'score-loop (lambda (score on) (with-key score :loop on))))

(defun connect-score-tools (editor)
  "The dot and more toggles, the tools and the lengths."
  (bind-widget (dot-toggle editor) (lambda () (notes-dotted editor)) (lambda (on) (declare (ignore on)) (dot-key editor)))
  (bind-widget (more-toggle editor) (lambda () (notes-more editor)) (lambda (on) (show-more editor on)))
  (loop for pick in (tool-picks editor)
        for tool in *score-tools*
        do (let ((tool tool))
             (bind-widget pick (lambda () (eq tool (notes-tool editor)))
                          (lambda (on) (declare (ignore on)) (choose-tool editor tool)))))
  (loop for toggle in (length-toggles editor)
        for length in *input-lengths*
        do (let ((length length))
             (bind-widget toggle (lambda () (= length (notes-length editor)))
                          (lambda (on) (declare (ignore on)) (press-length editor length))))))

(defun connect-score-fields (editor)
  "Tempo, key, time signature, the staves and the staff's dynamic."
  (bind-score-widget editor (tempo-field editor) #'score-tempo (lambda (score tempo) (with-key score :tempo tempo)))
  (bind-score-widget editor (key-field editor) #'score-key (lambda (score key) (with-key score :key key)))
  (bind-widget (time-field editor)
               (lambda () (or (position (score-time (shown-score editor)) *time-signatures* :test #'equal) 0))
               (lambda (i) (edit-score editor (lambda (score) (set-time-signature score (nth i *time-signatures*))))
                 (clamp-cursor editor)))
  (setf (button-action (add-part-button editor)) (lambda () (add-staff editor))
        (button-color (add-part-button editor)) (lambda () (if (staff-room-p editor) :text :dim))
        (menu-on-close (staff-menu editor)) (lambda () (close-staff-menu editor)))
  (bind-part-widget editor (dynamic-field editor) #'part-volume :volume #'identity))

;;; Keys.

(defun letter-of-key (key)
  "The letter (0 to 6, from c) that KEY writes, or nil: the notes' names in
the user's language, so h is B in Norwegian and b is B in English."
  (let ((name (symbol-name key)))
    (and (= 1 (length name)) (position (char name 0) (msg :piano-letters) :test #'char-equal))))

(defparameter *length-keys* '((:|1| . 16) (:|2| . 8) (:|4| . 4) (:|8| . 2) (:|6| . 1)))

(defun score-plain-key (editor key)
  (let ((letter (letter-of-key key))
        (length (cdr (assoc key *length-keys*))))
    (cond (letter (write-letter editor letter) t)
          ((eq key :b) (write-letter editor 6 -1) t)                ; with h for B, b is B flat
          (length (press-length editor length) t)
          ((member key '(:|0| :p)) (write-event editor (rest-symbol)) t)
          ((eq key :t) (tie-key editor) t)
          (t (case key
               (:up (change-cursor-note editor :up) t)
               (:down (change-cursor-note editor :down) t)
               (:left (step-left editor) t)
               (:right (step-right editor) t)
               (:pageup (move-score-cursor editor :part (1- (notes-part editor))) t)
               (:pagedown (move-score-cursor editor :part (1+ (notes-part editor))) t)
               (:home (move-score-cursor editor :bar 0 :time 0) t)
               (:end (move-score-cursor editor :bar (1- (score-bar-count (shown-score editor))) :time 0) t)
               (:delete (delete-cursor-note editor) t)
               (:backspace (step-left editor) (delete-cursor-note editor) t)
               (:insert (insert-bar-at-cursor editor) t)
               (:space (toggle-music editor) t))))))

(defun selection-key (editor event)
  "Shift with Left and Right (and Ctrl, by bars), Page Up and Page Down select a passage."
  (flet ((extend (move) (extend-selection editor move) t))
    (cond ((chord-p event '(:shift :left)) (extend (lambda () (step-left editor))))
          ((chord-p event '(:shift :right)) (extend (lambda () (step-right editor))))
          ((chord-p event '(:ctrl :shift :left))
           (extend (lambda () (move-score-cursor editor :bar (1- (notes-bar editor)) :time 0))))
          ((chord-p event '(:ctrl :shift :right))
           (extend (lambda () (move-score-cursor editor :bar (1+ (notes-bar editor)) :time 0))))
          ((chord-p event '(:shift :pageup)) (extend (lambda () (move-score-cursor editor :part (1- (notes-part editor))))))
          ((chord-p event '(:shift :pagedown)) (extend (lambda () (move-score-cursor editor :part (1+ (notes-part editor)))))))))

(defun score-command-key (editor event)
  (cond ((notes-naming editor) (naming-key editor event))
        ((selection-key editor event))
        ((chord-p event '(:ctrl :x)) (cut-selection editor) t)
        ((chord-p event '(:ctrl :up)) (change-cursor-note editor :octave-up) t)
        ((chord-p event '(:ctrl :down)) (change-cursor-note editor :octave-down) t)
        ((chord-p event '(:shift :up)) (change-cursor-note editor :sharper) t)
        ((chord-p event '(:shift :down)) (change-cursor-note editor :flatter) t)
        ((chord-p event '(:ctrl :left)) (move-score-cursor editor :bar (1- (notes-bar editor)) :time 0) t)
        ((chord-p event '(:ctrl :right)) (move-score-cursor editor :bar (1+ (notes-bar editor)) :time 0) t)
        ((chord-p event '(:ctrl :delete)) (delete-bar-at-cursor editor) t)
        ((chord-p event '(:ctrl :c)) (copy-bar editor) t)
        ((chord-p event '(:ctrl :v)) (paste-bar editor) t)
        ((key-event-modifiers event) nil)
        (t (score-plain-key editor (key-event-key event)))))

(defmethod editor-key ((editor score-editor) event)
  (or (and (staff-menu-shown editor)
           (or (widget-key (staff-menu editor) event) t))
      (score-command-key editor event)
      (call-next-method)))

(defmethod editor-text ((editor score-editor) text)
  (cond ((staff-menu-shown editor) t)
        ((notes-naming editor)
         (let ((name (concatenate 'string (notes-naming editor) (string-downcase text))))
           (setf (notes-naming editor) (subseq name 0 (min 40 (length name))))
           (request-redraw)
           t))
        ((member text '("+" "#") :test #'string=) (change-cursor-note editor :sharper) t)
        ((string= text "-") (change-cursor-note editor :flatter) t)
        ((string= text ".") (dot-key editor) t)))

(defmethod editor-help ((editor score-editor)) :score-help)

(register-editor :score (lambda () (make-instance 'score-editor)))

(defmethod editor-cancel ((editor score-editor))
  "Esc closes a staff's menu (item 170), stops naming the piece, else drops
the selection (item 128)."
  (cond ((staff-menu-shown editor) (close-staff-menu editor) t)
        ((notes-naming editor) (setf (notes-naming editor) nil) t)
        ((notes-anchor editor) (setf (notes-anchor editor) nil) t)))
