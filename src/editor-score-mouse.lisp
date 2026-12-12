(in-package #:clonsol.editors)

;;; The pointer in the sheet music editor (design.md, "Editors"; backlog
;;; item 125). What a press on the staves does follows the tool chosen:
;;;
;;; - the pencil writes a note of the chosen value where it is pressed, or
;;;   takes hold of the note already there, and a drag up or down moves the
;;;   note it wrote or holds;
;;; - the eraser makes the notes it is pressed on and dragged over rests;
;;; - select puts the cursor where it is pressed, and a drag selects a
;;;   passage, as Shift with the arrows does (item 090).
;;;
;;; Everything one press changes is one undoable change (CHANGE-SCORES). A
;;; press on an instrument's name moves the cursor to its staff and opens
;;; the staff's menu (item 170). Where each thing is drawn comes from
;;; editor-score-draw.lisp.

(defun staff-name-at (editor x y)
  "The staff whose instrument's name, left of the staves, is at X, Y, or nil."
  (let ((parts (length (score-parts (shown-score editor)))))
    (dolist (system (notes-systems editor))
      (let ((part (floor (- y (system-y system)) (staff-slot))))
        (when (and (< -1 part parts) (< x (system-left system)))
          (return part))))))

;;; The pencil.

(defun hold-note (editor place step)
  "Remember that the pencil holds the note the keys change: pressed at
PLACE, the note at staff position STEP."
  (destructuring-bind (part bar time pressed) place
    (declare (ignore time))
    (let ((system (place-system editor bar)))
      (when system
        (setf (notes-held editor)
              (list (staff-top system part) (part-clef (nth part (score-parts (shown-score editor))))
                    pressed step))))))

(defun pencil-press (editor place)
  (destructuring-bind (part bar time step) place
    (declare (ignore time))
    (multiple-value-bind (what start length note) (pencil-target editor place)
      (let ((there (note-at-step step (score-key (shown-score editor)))))
        (ecase what
          (:write (when (place-note editor part bar start step)
                    (hold-note editor place step)))
          (:hold (move-score-cursor editor :part part :bar bar :time start)
                 (preview-score-note editor note length)
                 (hold-note editor place (note-step note)))
          (:move (move-score-cursor editor :part part :bar bar :time start)
                 (when there
                   (set-edited-note editor there)
                   (hold-note editor place step))))))))

(defun pencil-drag (editor y)
  "Move the note the pencil holds as far up or down the staff as the pointer has gone since the press."
  (destructuring-bind (top clef pressed held) (notes-held editor)
    (let ((step (+ held (- (staff-step top clef y) pressed)))
          (note (edited-event editor)))
      (unless (or (rest-p note) (= step (note-step note)))
        (let ((new (note-at-step step (score-key (shown-score editor)))))
          (when new (set-edited-note editor new)))))))

;;; The eraser.

(defun erase-at (editor place)
  "Make the note at PLACE, and the notes tied after it, rests."
  (destructuring-bind (part bar time step) place
    (declare (ignore step))
    (multiple-value-bind (note start) (event-at (score-bar (shown-score editor) part bar) time)
      (unless (rest-p note)
        (move-score-cursor editor :part part :bar bar :time start)
        (delete-edited-note editor)))))

;;; Selecting.

(defun select-press (editor place)
  (destructuring-bind (part bar time step) place
    (declare (ignore step))
    (move-score-cursor editor :part part :bar bar :time time)
    (setf (notes-drag-from editor) (list part bar time))))

(defun select-drag (editor place)
  "Select from where the press put the cursor to PLACE."
  (unless (equal (butlast place) (list (notes-part editor) (notes-bar editor) (notes-time editor)))
    (destructuring-bind (part bar time step) place
      (declare (ignore step))
      (destructuring-bind (from-part from-bar from-time) (notes-drag-from editor)
        (move-score-cursor editor :part part :bar bar :time time)
        (setf (notes-anchor editor)
              (list from-part (+ (* from-bar (score-steps (shown-score editor))) from-time)))))))

;;; Presses, drags, releases and the wheel.

(defun staff-press (editor place)
  "A press on the staves at PLACE, with the tool chosen."
  (setf (notes-gesture editor) (list :staves))
  (ecase (notes-tool editor)
    (:write (pencil-press editor place))
    (:erase (erase-at editor place))
    (:select (select-press editor place))))

(defmethod widget-press ((view staff-view) x y)
  (let* ((editor (content-area-editor view))
         (place (score-place-at editor x y))
         (staff (staff-name-at editor x y)))
    (setf (notes-naming editor) nil
          (notes-held editor) nil
          (notes-drag-from editor) nil)
    (cond (place (staff-press editor place))
          (staff (open-staff-menu editor staff x y)))))

(defmethod widget-drag ((view staff-view) x y)
  (let* ((editor (content-area-editor view))
         (place (score-place-at editor x y)))
    (cond ((null (notes-gesture editor)) nil)
          ((notes-held editor) (pencil-drag editor y))
          ((null place) nil)
          ((eq (notes-tool editor) :erase) (erase-at editor place))
          ((notes-drag-from editor) (select-drag editor place)))))

(defmethod widget-release ((view staff-view) x y)
  (declare (ignore x y))
  (let ((editor (content-area-editor view)))
    (setf (notes-gesture editor) nil
          (notes-held editor) nil
          (notes-drag-from editor) nil)))

(defmethod widget-wheel ((view staff-view) steps)
  (let ((editor (content-area-editor view)))
    (setf (notes-top editor) (max 0 (- (notes-top editor) steps)))
    (request-redraw)))
