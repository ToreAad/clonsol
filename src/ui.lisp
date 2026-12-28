(in-package #:clonsol.shell)

;;; Shared widgets and the undo model for the editors (design.md,
;;; "Editors"). Widgets are structures with a rectangle in window pixels;
;;; they are drawn on the UI layer and driven by press, release, drag, wheel
;;; and key events, so tests can drive them with synthetic events.

;;; Undo and redo: every editor keeps a stack of changes, each a pair of
;;; functions that do and undo it.

(defstruct (change (:constructor make-change (label do undo &optional gesture)))
  (label "" :type string)
  (do nil :type function)
  (undo nil :type function)
  (gesture nil))                        ; the gesture it belongs to, or nil

(defvar *gesture* nil
  "While one gesture goes on (a number field's button held, item 134), a
token for it: the changes it makes are one change, undone together.")

(defstruct undo-stack
  (done '())
  (undone '())
  (limit 200)
  (cart nil))                           ; the cart the changes were made to

(defun reset-undo (stack)
  "Forget STACK's changes: there is nothing to undo or redo."
  (setf (undo-stack-done stack) '()
        (undo-stack-undone stack) '())
  stack)

(defun cart-history (stack)
  "STACK, emptied first if its changes were made while another cart was
open, so they never act on this one (item 072)."
  (unless (eq (undo-stack-cart stack) *cart*)
    (reset-undo stack)
    (setf (undo-stack-cart stack) *cart*))
  stack)

(defun amend-last-change (stack token do)
  "If STACK's newest change was made under TOKEN (a gesture, or a run of
typing; not nil), let DO take the place of its DO and return true: the
change is then one with it, and undoing takes both back. DO is not called,
as what it does has been done. Else return nil."
  (let ((last (first (undo-stack-done (cart-history stack)))))
    (when (and token last (eq token (change-gesture last)))
      (setf (change-do last) do
            (undo-stack-undone stack) '())
      (note-cart-change)
      (request-redraw)
      t)))

(defun perform (stack label do undo)
  "Do a change (DO, a function of no arguments) that UNDO takes back, and
remember it. During a *GESTURE*, a change after its first amends that one
(AMEND-LAST-CHANGE), so the gesture is one change."
  (cart-history stack)
  (funcall do)
  (unless (amend-last-change stack *gesture* do)
    (push (make-change label do undo *gesture*) (undo-stack-done stack))
    (when (> (length (undo-stack-done stack)) (undo-stack-limit stack))
      (setf (undo-stack-done stack) (subseq (undo-stack-done stack) 0 (undo-stack-limit stack))))
    (setf (undo-stack-undone stack) '())
    (note-cart-change)
    (request-redraw))
  label)

;;; Changes held until a gesture ends: a stroke of the pencil or a drag over
;;; the bars changes what it changes at once, so it is seen and heard, and
;;; becomes one change when it ends.

(defstruct (held (:constructor %hold-changes))
  stack                                 ; the undo stack the change goes to
  take                                  ; function of no arguments: the state now
  restore                               ; function of one argument: make the state that
  same                                  ; function of two states: true if they are alike
  compact                               ; nil, or a function of the states before and after
  before)                               ; the state when the gesture began

(defun hold-changes (stack take restore &key (same #'equalp) compact)
  "Begin a gesture whose changes are held: TAKE returns the state now, and
RESTORE (of one argument) makes a state taken by TAKE the state again.
FINISH-HELD ends it. COMPACT, if given, takes the states before and after
and returns, as two values, the (smaller) states to keep for undo and redo;
RESTORE takes those too."
  (%hold-changes :stack stack :take take :restore restore :same same :compact compact
                 :before (funcall take)))

(defun finish-held (held label)
  "End HELD's gesture: if the state is not as it was at its start, perform
the change from the one to the other, called LABEL, as one change; return
LABEL, or nil if nothing changed."
  (let ((before (held-before held))
        (after (funcall (held-take held)))
        (restore (held-restore held)))
    (unless (funcall (held-same held) before after)
      (multiple-value-bind (before after)
          (if (held-compact held) (funcall (held-compact held) before after) (values before after))
        (perform (held-stack held) label
                 (lambda () (funcall restore after))
                 (lambda () (funcall restore before)))))))

(defun perform-changes (stack label take restore function &rest keys)
  "Call FUNCTION, which changes the state that TAKE returns, and perform
what it changed as one change called LABEL (see HOLD-CHANGES)."
  (let ((held (apply #'hold-changes stack take restore keys)))
    (funcall function)
    (finish-held held label)))

(defun undo (stack)
  "Take back the last change; return its label, or nil if there was none."
  (let ((change (pop (undo-stack-done (cart-history stack)))))
    (when change
      (funcall (change-undo change))
      (note-cart-change)
      (push change (undo-stack-undone stack))
      (request-redraw)
      (change-label change))))

(defun redo (stack)
  "Do again the last change taken back; return its label, or nil."
  (let ((change (pop (undo-stack-undone (cart-history stack)))))
    (when change
      (funcall (change-do change))
      (note-cart-change)
      (push change (undo-stack-done stack))
      (request-redraw)
      (change-label change))))

(defun undo-chord (event)
  ":undo for Ctrl-Z, :redo for Ctrl-Y and Ctrl-Shift-Z, else nil."
  (cond ((chord-p event '(:ctrl :z)) :undo)
        ((or (chord-p event '(:ctrl :y)) (chord-p event '(:ctrl :shift :z))) :redo)
        (t nil)))

(defun can-undo-p (stack)
  "True if STACK has a change of the open cart to take back."
  (and (eq (undo-stack-cart stack) *cart*) (undo-stack-done stack) t))

(defun can-redo-p (stack)
  "True if STACK has a change of the open cart to do again."
  (and (eq (undo-stack-cart stack) *cart*) (undo-stack-undone stack) t))

;;; Widgets.

(defstruct widget
  (x 0) (y 0) (width 0) (height 0)
  (tooltip nil))

(defun inside-p (widget x y)
  "True if window pixel X, Y is in WIDGET's rectangle: from its left and top
edges up to, but not on, its left plus width and its top plus height. The
one test of being inside every widget and content area has (item 161)."
  (and (<= (widget-x widget) x (+ (widget-x widget) (widget-width widget) -1))
       (<= (widget-y widget) y (+ (widget-y widget) (widget-height widget) -1))))

(defun widget-rect (widget)
  "WIDGET's rectangle as a list: left, top, width and height."
  (list (widget-x widget) (widget-y widget) (widget-width widget) (widget-height widget)))

;;; What a widget shows can be bound to its editor (item 164): a number
;;; field's or a toggle's value, a button's label or whether it is the one
;;; chosen, a field's maximum, a piano's octave and marked key may each be
;;; a function of no arguments in place of the value. The widget then reads
;;; the editor each time it is drawn or used, and gives what it is changed
;;; to to its on-change function, so nothing has to be brought in line
;;; after a change, an undo or a key.

(defun bound-value (value)
  "VALUE, or what it returns when it is a function: what a widget shows, read from its editor."
  (if (functionp value) (funcall value) value))

(defgeneric bind-widget (widget getter setter)
  (:documentation "Make WIDGET show what GETTER, a function of no arguments,
returns, and call SETTER with the value it is changed to; return WIDGET."))

(defun widget-at (widgets x y)
  (find-if (lambda (widget) (inside-p widget x y)) widgets))

(defun place (widget x y width height)
  "Set WIDGET's rectangle; return WIDGET."
  (setf (widget-x widget) x (widget-y widget) y
        (widget-width widget) width (widget-height widget) height)
  widget)

(defun row-height ()
  "The height of a row of widgets in the editors: a line of the UI font and a
little room for the mouse; for a pen or a finger, which need a larger
target, two lines (item 136), or what the seat says a finger needs where
that is less, so that larger text does not make the rows higher than a
finger needs them (item 190)."
  (let ((line (ui-line-height *ui*)))
    (if (and *input* (member (pointer-kind) '(:pen :touch)))
        (max (+ 6 line) (min (* 2 line) (or (seat-touch-row *seat*) (* 2 line))))
        (+ 6 line))))

(defun pixel-scale ()
  "How many pixels of the screen one counted pixel is, where a size is
counted in pixels (the map's zoom, the smallest sprite in a picker): one at
the fonts a window on a desk gets, two or three on a phone's dense screen,
where the font is that much larger and a pixel that much smaller (item 190)."
  (if *ui* (max 1 (round (ui-line-height *ui*) 24)) 1))

(defun editor-gap ()
  "The room between the panels of an editor, and around what is in them."
  (max 4 (round (ui-line-height *ui*) 3)))

(defun icon-button-size ()
  "The width and height of a button with an icon: half as high again as a
line for the mouse, a row of widgets for a pen or a finger."
  (max (row-height) (round (* 3/2 (ui-line-height *ui*)))))

(defun place-icons (widgets x y columns &optional (width (icon-button-size)))
  "Place WIDGETS, buttons with icons, in rows of COLUMNS from X, Y, each WIDTH
pixels wide; return the y below them."
  (let ((height (icon-button-size)))
    (loop for widget in widgets
          for i from 0
          do (multiple-value-bind (row column) (floor i columns)
               (place widget (+ x (* column (+ 2 width))) (+ y (* row (+ 2 height))) width height)))
    (+ y (* (+ 2 height) (ceiling (length widgets) columns)))))

(defun place-in-columns (widgets x y columns width)
  "Place WIDGETS in rows of COLUMNS widgets, each WIDTH pixels wide, from X,
Y; return the y below them."
  (let ((step (+ 2 (row-height))))
    (loop for widget in widgets
          for i from 0
          do (multiple-value-bind (row column) (floor i columns)
               (place widget (+ x (* column (+ 2 width))) (+ y (* row step)) width (row-height))))
    (+ y (* step (ceiling (length widgets) columns)))))

(defgeneric draw-widget (widget)
  (:documentation "Draw WIDGET in its rectangle on the UI layer."))
(defgeneric widget-press (widget x y)
  (:documentation "The mouse button went down over WIDGET at window pixel X, Y.")
  (:method (widget x y) (declare (ignore widget x y)) nil))
(defgeneric widget-release (widget x y)
  (:documentation "The mouse button came up after a press on WIDGET.")
  (:method (widget x y) (declare (ignore widget x y)) nil))
(defgeneric widget-drag (widget x y)
  (:documentation "The mouse moved with the button down after a press on WIDGET.")
  (:method (widget x y) (declare (ignore widget x y)) nil))
(defgeneric widget-wheel (widget steps)
  (:documentation "The mouse wheel turned STEPS over WIDGET.")
  (:method (widget steps) (declare (ignore widget steps)) nil))
(defgeneric widget-sideways-wheel (widget steps)
  (:documentation "The wheel turned STEPS sideways over WIDGET, positive to the right (item 139).")
  (:method (widget steps) (declare (ignore widget steps)) nil))
(defgeneric widget-hover (widget x y)
  (:documentation "The pointer is at window pixel X, Y over WIDGET, pressed or
not; X and Y are nil once it has left WIDGET (item 161).")
  (:method (widget x y) (declare (ignore widget x y)) nil))
(defgeneric widget-buttons (widget)
  (:documentation "The mouse buttons WIDGET takes presses of, as *POINTER-BUTTON*
numbers them: the left one alone but for the editors' content areas.")
  (:method (widget) (declare (ignore widget)) '(1)))
(defgeneric widget-hold (widget)
  (:documentation "Each frame while the pointer is held down after a press on WIDGET (item 134).")
  (:method (widget) (declare (ignore widget)) nil))
(defgeneric widget-key (widget event)
  (:documentation "A key for WIDGET, which has the keyboard; true if it used it.")
  (:method (widget event) (declare (ignore widget event)) nil))

(defun notify (function &rest arguments)
  (when function (apply function arguments))
  (request-redraw))

(defun draw-frame (widget fill &optional (border :border))
  (ui-fill-rect (widget-x widget) (widget-y widget) (widget-width widget) (widget-height widget) fill)
  (ui-rect (widget-x widget) (widget-y widget) (widget-width widget) (widget-height widget) border))

(defun label-columns (widget)
  "How many characters fit in WIDGET, with a little margin."
  (let ((room (- (widget-width widget) 8)))
    (max 0 (floor room (ui-cell-width *ui*)))))

(defun label-top (widget)
  "The top of a line of text in the middle of WIDGET's height."
  (+ (widget-y widget) (floor (- (widget-height widget) (ui-line-height *ui*)) 2)))

(defun draw-label (widget text &optional (color :text))
  "TEXT centred vertically, a little in from the left."
  (ui-label (fit-label text (- (widget-width widget) 8)) (+ (widget-x widget) 4) (label-top widget)
            :color color))

(defun draw-centred-label (widget text &optional (color :text))
  "TEXT in the middle of WIDGET."
  (let ((text (fit-label text (- (widget-width widget) 4))))
    (ui-label text (+ (widget-x widget) (floor (- (widget-width widget) (label-pixels text)) 2)) (label-top widget)
              :color color)))

(defun widget-hot-p (widget)
  "True while the mouse is on WIDGET, which then lights up a little; a finger does not hover."
  (and *input* (eq (pointer-kind) :mouse) (eq widget (hover-widget (seat-hover *seat*)))))

(defun draw-button-ground (widget &key chosen pressed (active t) (ground :control))
  "What is behind the label of a button, a toggle or a field: GROUND, or
nothing where that is nil, lighter while the mouse is on it. The one chosen
of a group is in the selection's colour with a frame."
  (flet ((fill-with (color &optional outline)
           (ui-round-rect (widget-x widget) (widget-y widget) (widget-width widget) (widget-height widget)
                          :color color :outline outline)))
    (cond ((or chosen pressed) (fill-with :selection))
          ((and active (widget-hot-p widget)) (fill-with :control-hot))
          (ground (fill-with ground)))
    (when chosen (fill-with :accent 2))))

;;; Button.

(defstruct (button (:include widget))
  (label "")
  (icon nil)                            ; the icon drawn in place of the label (icons.lisp), or nil
  (action nil)
  (pressed nil)
  (chosen nil)                          ; true: the one chosen of its group, drawn filled (item 135)
  (color :text))                        ; the label's colour

(defmethod widget-press ((button button) x y)
  (declare (ignore x y))
  (setf (button-pressed button) t)
  (request-redraw))

(defmethod widget-release ((button button) x y)
  (when (button-pressed button)
    (setf (button-pressed button) nil)
    (when (inside-p button x y)
      (notify (button-action button)))))

(defmethod widget-key ((button button) event)
  (when (member (key-event-key event) '(:return :keypad-enter :space))
    (notify (button-action button))
    t))

(defun draw-button-icon (button active)
  "BUTTON's icon alone, on nothing until the mouse is on it; the one chosen
of its group is dark on the accent colour, so the tool in hand is seen at once."
  (let* ((chosen (button-chosen-p button))
         (size (icon-pixels))
         (x (+ (widget-x button) (floor (- (widget-width button) size) 2)))
         (y (+ (widget-y button) (floor (- (widget-height button) size) 2))))
    (if chosen
        (ui-round-rect (widget-x button) (widget-y button) (widget-width button) (widget-height button) :color :accent)
        (draw-button-ground button :pressed (and active (button-pressed button)) :active active :ground nil))
    (draw-icon (button-icon button) x y size (cond (chosen :well) (active :text) (t :off)))))

(defun button-text (button)
  "BUTTON's label as it is now (it may be bound to its editor)."
  (bound-value (button-label button)))

(defun button-chosen-p (button)
  (bound-value (button-chosen button)))

(defmethod draw-widget ((button button))
  (cond ((button-icon button) (draw-button-icon button t))
        (t (draw-button-ground button :chosen (button-chosen-p button) :pressed (button-pressed button))
           (draw-centred-label button (button-text button) (bound-value (button-color button))))))

;;; Key button: a button that does what a key does (item 090), so an
;;; editor can be used with a pointer alone and the button and the key
;;; share one path. The editor gives it an action that sends its event.

(defstruct (key-button (:include button))
  (key nil)                             ; a key, (modifiers... key), or a string typed
  (active nil))                         ; nil, or a function: false while it would do nothing

(defun key-button-event (button)
  "The key event BUTTON stands for."
  (let ((key (key-button-key button)))
    (cond ((stringp key) (make-key-event :text-input '() nil key))
          ((listp key) (make-key-event (car (last key)) (butlast key)))
          (t (make-key-event key)))))

(defun key-button-active-p (button)
  (let ((active (key-button-active button)))
    (or (null active) (funcall active))))

(defmethod widget-release ((button key-button) x y)
  (if (key-button-active-p button)
      (call-next-method)
      (setf (button-pressed button) nil)))

(defmethod widget-key ((button key-button) event)
  (and (key-button-active-p button) (call-next-method)))

(defmethod draw-widget ((button key-button))
  (let ((active (key-button-active-p button)))
    (cond ((button-icon button) (draw-button-icon button active))
          (t (draw-button-ground button :pressed (and active (button-pressed button)) :active active)
             (draw-centred-label button (button-text button) (if active :text :dim))))))

(defun key-button-cells (button)
  "Cells for BUTTON: its label and a little room, and at least four, so a
button with one sign on it is still easy to hit with a pen."
  (max 4 (1+ (length (button-text button)))))

(defun make-key-buttons (specs &optional (make #'make-key-button))
  "A key button for each of SPECS, (message key . initargs) (item 164): its
label the message, its tooltip the message named the same with -TOOLTIP
after it, doing what KEY does; MAKE, the constructor, gets INITARGS too."
  (loop for (label key . initargs) in specs
        collect (apply make :label (msg label) :key key
                            :tooltip (msg (intern (format nil "~A-TOOLTIP" label) :keyword))
                            initargs)))

(defun mark-active (buttons key active)
  "Let the button of BUTTONS that does KEY be dim while ACTIVE, a function
of no arguments, returns false."
  (setf (key-button-active (find key buttons :key #'key-button-key :test #'equal)) active))

;;; Toggle.

(defstruct (toggle (:include widget))
  (label "")
  (value nil)
  (on-change nil))

(defun toggle-on-p (toggle)
  "True while TOGGLE is on (its value may be bound to its editor)."
  (bound-value (toggle-value toggle)))

(defun flip (toggle)
  (let ((on (not (toggle-on-p toggle))))
    (unless (functionp (toggle-value toggle))
      (setf (toggle-value toggle) on))
    (notify (toggle-on-change toggle) on)))

(defmethod bind-widget ((toggle toggle) getter setter)
  (setf (toggle-value toggle) getter
        (toggle-on-change toggle) setter)
  toggle)

(defmethod widget-press ((toggle toggle) x y)
  (declare (ignore x y))
  (flip toggle))

(defmethod widget-key ((toggle toggle) event)
  (when (member (key-event-key event) '(:return :keypad-enter :space))
    (flip toggle)
    t))

(defun toggle-box-size (toggle)
  (max 6 (min (- (widget-height toggle) 6) (- (ui-line-height *ui*) 6))))

(defmethod draw-widget ((toggle toggle))
  "A box, filled while the toggle is on, and its label (item 135)."
  (draw-button-ground toggle :ground nil)
  (let* ((size (toggle-box-size toggle))
         (x (+ (widget-x toggle) 4))
         (y (+ (widget-y toggle) (floor (- (widget-height toggle) size) 2))))
    (ui-round-rect x y size size :color (if (toggle-on-p toggle) :accent :background) :radius 3)
    (if (toggle-on-p toggle)
        (draw-icon :check x y size :well)
        (ui-round-rect x y size size :color :dim :radius 3 :outline 1))
    (let ((label-x (+ x size 6)))
      (ui-label (fit-label (toggle-label toggle) (- (+ (widget-x toggle) (widget-width toggle)) label-x 1))
                label-x (label-top toggle)))))

;;; Heading: a small name over a group of widgets (item 135); it does nothing.

(defun choose-button (buttons index)
  "Mark button INDEX of BUTTONS as the one chosen of its group, and no other
(or bind BUTTON-CHOSEN to the editor instead)."
  (loop for button in buttons
        for i from 0
        do (setf (button-chosen button) (eql i index))))

(defun heading-cells (heading)
  "Cells for HEADING in a row of widgets: its label and a space."
  (1+ (length (heading-label heading))))

(defstruct (heading (:include widget))
  (label ""))

(defmethod draw-widget ((heading heading))
  "The label; a heading its layout left out has no height."
  (when (plusp (widget-height heading))
    (ui-label (fit-label (heading-label heading) (widget-width heading)) (widget-x heading) (label-top heading)
              :color :dim)))

;;; Rows of widgets (item 164): every editor places its rows of widgets the
;;; same way, in groups that go on to a new line rather than past the
;;; editor's right edge.

(defun with-cells (widgets cells)
  "Each of WIDGETS with its width in cells: CELLS is a list, or one width for them all."
  (loop for widget in widgets
        collect (list widget (if (listp cells) (pop cells) cells))))

(defun key-button-group (buttons)
  "BUTTONS as a group of (widget cells), each as wide as its label needs."
  (loop for button in buttons collect (list button (key-button-cells button))))

(defun place-groups (groups x y right height)
  "Place GROUPS, each a list of (widget cells), side by side from X, Y, each
widget HEIGHT pixels high, with a cell between groups. A group that would
cross RIGHT goes on a new line, whole if it fits on one, else widget by
widget; return the y below them."
  (let ((cell (ui-cell-width *ui*))
        (start x))
    (flet ((new-line ()
             (setf x start)
             (incf y (+ 2 height)))
           (pixels (cells) (+ 2 (* cell cells))))
      (dolist (group groups)
        (let ((whole (reduce #'+ group :key (lambda (item) (pixels (second item))))))
          (when (and (> x start) (> (+ x whole) right) (<= (+ start whole) right))
            (new-line)))
        (loop for (widget cells) in group
              do (when (and (> x start) (> (+ x (* cell cells)) right))
                   (new-line))
                 (place widget x y (* cell cells) height)
                 (incf x (pixels cells)))
        (incf x cell)))
    (+ y height 2)))

(defun row-cells (items)
  "The cells ITEMS, a row for PLACE-ROW, take side by side, with the room between them."
  (+ (reduce #'+ items :key #'second) (ceiling (* 2 (length items)) (ui-cell-width *ui*))))

(defun place-row (items x y width &key (height (row-height)) (most 1))
  "Place ITEMS, each (widget cells), in one row from X, Y that is never wider
than WIDTH pixels: each is as wide as its cells say, up to MOST times that
(nil: as wide as it takes to fill the row), and all are narrower where there
is less room. A widget of nil leaves its place empty. Return the y below."
  (let* ((total (max 1 (reduce #'+ items :key #'second)))
         (free (max 0 (- width (* 2 (1- (length items))))))
         (room (if most (min free (round (* most total (ui-cell-width *ui*)))) free))
         (done 0))
    (loop for (widget cells) in items
          for between from 0 by 2
          for start = (floor (* room done) total)
          do (incf done cells)
             (when widget
               (place widget (+ x start between) y (max 1 (- (floor (* room done) total) start)) height)))
    (+ y height 2)))

;;; Number field (item 134): a value between two small arrow buttons. A
;;; press on an arrow steps once, and held it steps again and again, faster
;;; the longer it is held, as one undoable change; Shift steps ten. A press
;;; in the middle, or Enter while the field has the keyboard, lets a number
;;; be typed: Enter takes it (clamped), Esc leaves it. The wheel and the
;;; arrow keys step too, Home and End go to the ends.

(defstruct (number-field (:include widget))
  (label "")
  (value 0) (minimum 0) (maximum 100) (step 1)
  (on-change nil)
  (typing nil)                          ; the digits typed so far, or nil
  (held nil))                           ; while an arrow is held: (direction next-time since gesture)

(defparameter *repeat-delay* 0.4 "Seconds an arrow is held before it steps again.")
(defparameter *repeat-intervals* '((1.0 . 0.12) (2.0 . 0.06) (nil . 0.03))
  "How often a held arrow steps, by how long it has been held: (up-to-seconds . interval).")

(defun field-value (field)
  "The value FIELD shows (it may be bound to its editor)."
  (bound-value (number-field-value field)))

(defun field-maximum (field)
  (bound-value (number-field-maximum field)))

(defmethod bind-widget ((field number-field) getter setter)
  (setf (number-field-value field) getter
        (number-field-on-change field) setter)
  field)

(defun set-number (field value)
  (let ((clamped (max (number-field-minimum field) (min (field-maximum field) value))))
    (unless (= clamped (field-value field))
      (unless (functionp (number-field-value field))
        (setf (number-field-value field) clamped))
      (notify (number-field-on-change field) clamped))
    clamped))

(defun shift-held-p ()
  "True while a Shift key is held."
  (and *input* (or (key-held-p :left-shift) (key-held-p :right-shift))))

(defun bump-number (field steps)
  "Step FIELD by STEPS of its step, ten times as many with Shift held."
  (set-number field (+ (field-value field)
                       (* steps (number-field-step field) (if (shift-held-p) 10 1)))))

(defun arrow-width (field)
  "The width of each of FIELD's arrow buttons: two cells, or a fifth of a narrow field."
  (min (* 2 (if *ui* (ui-cell-width *ui*) 8)) (floor (widget-width field) 5)))

(defun arrow-reach (field)
  "How far in from each end of FIELD a press steps it: its arrow for the
mouse; a third of the field for a pen or a finger, which need a larger
target than two cells (item 190). The middle third still types and shows
the tooltip."
  (if (and *input* (member (pointer-kind) '(:pen :touch)))
      (max (arrow-width field) (floor (widget-width field) 3))
      (arrow-width field)))

(defun field-part (field x)
  ":down, :up or :middle: the part of FIELD at window pixel column X."
  (let ((arrow (arrow-reach field)))
    (cond ((< x (+ (widget-x field) arrow)) :down)
          ((>= x (+ (widget-x field) (widget-width field) (- arrow))) :up)
          (t :middle))))

(defun seconds-since (time)
  (/ (- (get-internal-real-time) time) internal-time-units-per-second))

(defun after-seconds (seconds)
  (+ (get-internal-real-time) (round (* seconds internal-time-units-per-second))))

(defmethod widget-press ((field number-field) x y)
  (declare (ignore y))
  (let ((part (field-part field x)))
    (if (and (eq part :middle) (field-typable-p field))
        (start-typing field)
        (let ((direction (if (eq part :down) -1 1))
              (gesture (list :held field)))
          (setf (number-field-typing field) nil
                (number-field-held field) (list direction (after-seconds *repeat-delay*)
                                                (get-internal-real-time) gesture))
          (let ((*gesture* gesture)) (bump-number field direction))))))

(defun repeat-interval (since)
  "The seconds between steps of an arrow held since SINCE."
  (cdr (find-if (lambda (limit) (or (null limit) (< (seconds-since since) limit)))
                *repeat-intervals* :key #'car)))

(defmethod widget-hold ((field number-field))
  (let ((held (number-field-held field)))
    (when held
      (destructuring-bind (direction next since gesture) held
        (when (>= (get-internal-real-time) next)
          (let ((interval (repeat-interval since)))
            (setf (second held) (after-seconds interval))
            (let ((*gesture* gesture)) (bump-number field direction))))))))

(defmethod widget-release ((field number-field) x y)
  (declare (ignore x y))
  (setf (number-field-held field) nil))

(defmethod widget-wheel ((field number-field) steps)
  (bump-number field steps))

(defun start-typing (field)
  (setf (number-field-typing field) "")
  (request-redraw))

(defun field-typing-key (field event)
  "A key while FIELD takes a typed number: digits, Backspace, a minus at
the start, Enter to take it, Esc to leave it. True if it was used."
  (let ((key (key-event-key event))
        (text (key-event-text event))
        (typed (number-field-typing field)))
    (request-redraw)
    (cond ((and text (every #'digit-char-p text))
           (setf (number-field-typing field) (subseq (concatenate 'string typed text) 0 (min 6 (+ (length typed) (length text)))))
           t)
          ((and (equal text "-") (string= typed "") (minusp (number-field-minimum field)))
           (setf (number-field-typing field) "-") t)
          (text t)
          ((eq key :backspace)
           (setf (number-field-typing field) (subseq typed 0 (max 0 (1- (length typed))))) t)
          ((member key '(:return :keypad-enter))
           (setf (number-field-typing field) nil)
           (let ((value (parse-integer typed :junk-allowed t)))
             (when value (set-number field value)))
           t)
          ((eq key :escape) (setf (number-field-typing field) nil) t)
          (t t))))

(defgeneric widget-tooltip-at (widget x y)
  (:documentation "The tooltip a long press at X, Y on WIDGET shows, or nil:
a number field's arrows step and repeat instead (item 134).")
  (:method ((widget widget) x y) (declare (ignore x y)) (widget-tooltip widget))
  (:method ((field number-field) x y)
    (declare (ignore y))
    (and (eq (field-part field x) :middle) (widget-tooltip field))))

(defun field-cancel (field)
  "Esc: leave a number being typed in FIELD; true if one was."
  (when (and (number-field-p field) (number-field-typing field))
    (setf (number-field-typing field) nil)
    (request-redraw)
    t))

(defmethod widget-key ((field number-field) event)
  (cond ((number-field-typing field) (field-typing-key field event))
        (t (case (key-event-key event)
             ((:up :right) (bump-number field 1) t)
             ((:down :left) (bump-number field -1) t)
             (:home (set-number field (number-field-minimum field)) t)
             (:end (set-number field (field-maximum field)) t)
             ((:return :keypad-enter) (when (field-typable-p field) (start-typing field)) t)
             (t nil)))))

(defgeneric field-text (field)
  (:documentation "The text a number field shows between its arrows.")
  (:method ((field number-field))
    (format nil "~A ~D" (number-field-label field) (field-value field))))

(defgeneric field-typable-p (field)
  (:documentation "True if a number can be typed into FIELD; a press in the
middle of one that cannot steps it on.")
  (:method ((field number-field)) t))

(defun draw-arrow-button (x y width height icon pressed)
  (when pressed (ui-round-rect x y width height :color :selection))
  (let ((size (min width (icon-pixels))))
    (draw-icon icon (+ x (floor (- width size) 2)) (+ y (floor (- height size) 2)) size :accent)))

(defmethod draw-widget ((field number-field))
  (draw-button-ground field)
  (let* ((arrow (arrow-width field))
         (x (widget-x field)) (y (widget-y field))
         (width (widget-width field)) (height (widget-height field))
         (held (first (number-field-held field)))
         (typing (number-field-typing field))
         (text (if typing
                   (format nil "~A ~A_" (number-field-label field) typing)
                   (field-text field)))
         (text (fit-label text (- width (* 2 arrow) 4))))
    (draw-arrow-button x y arrow height :step-down (eql held -1))
    (draw-arrow-button (+ x width (- arrow)) y arrow height :step-up (eql held 1))
    (ui-label text (+ x (max 0 (floor (- width (label-pixels text)) 2))) (label-top field)
              :color (if typing :accent :text))))

;;; Palette picker: the 16 colours in a grid, 4 by 4 or as many across as COLUMNS says.

(defstruct (palette-picker (:include widget))
  (selected 7)
  (columns 4)                           ; 2, 4 or 8
  (on-change nil))

(defun swatch-size (picker)
  "The steps from one swatch to the next, across and down; one pixel is left
for the frame's far edge."
  (let ((columns (palette-picker-columns picker)))
    (values (max 1 (floor (1- (widget-width picker)) columns))
            (max 1 (floor (1- (widget-height picker)) (/ 16 columns))))))

(defun swatch-rect (picker colour)
  "The left, top, width and height of COLOUR's swatch in PICKER."
  (multiple-value-bind (width height) (swatch-size picker)
    (multiple-value-bind (row column) (floor colour (palette-picker-columns picker))
      (list (+ (widget-x picker) (* column width)) (+ (widget-y picker) (* row height)) width height))))

(defun pick-colour (picker colour)
  (setf (palette-picker-selected picker) colour)
  (notify (palette-picker-on-change picker) colour))

(defmethod widget-press ((picker palette-picker) x y)
  (multiple-value-bind (width height) (swatch-size picker)
    (let* ((columns (palette-picker-columns picker))
           (column (floor (- x (widget-x picker)) width))
           (row (floor (- y (widget-y picker)) height)))
      (pick-colour picker (+ (min column (1- columns)) (* columns (min row (1- (/ 16 columns)))))))))

(defmethod widget-key ((picker palette-picker) event)
  (let ((delta (case (key-event-key event)
                 (:left -1) (:right 1)
                 (:up (- (palette-picker-columns picker))) (:down (palette-picker-columns picker)))))
    (when delta
      (let ((colour (+ (palette-picker-selected picker) delta)))
        (pick-colour picker (mod colour 16)))
      t)))

(defmethod draw-widget ((picker palette-picker))
  "Sixteen swatches, each framed by a line in the border colour, so a
colour that matches the background still shows its square (item 046). The
selected one is framed in white. Colour 0 is a checker, as it is
see-through in a game, and the swatches carry their numbers where they are
large enough (item 137)."
  (dotimes (colour 16)
    (apply #'draw-swatch colour (swatch-rect picker colour)))
  (destructuring-bind (x y width height) (swatch-rect picker (palette-picker-selected picker))
    (let ((thick (max 2 (floor (min width height) 14))))
      (ui-round-rect (+ x thick) (+ y thick) (- width thick thick) (- height thick thick) :color :well :outline thick)
      (ui-round-rect x y width height :color :text :outline thick))))

(defun draw-swatch (colour x y width height)
  "The swatch of COLOUR in WIDTH by HEIGHT pixels at X, Y."
  (ui-round-rect x y width height :color :border)
  (if (zerop colour)
      (draw-checker (+ x 2) (+ y 2) (- width 4) (- height 4) 4 4)
      (ui-round-rect (1+ x) (1+ y) (- width 2) (- height 2) :color colour))
  (when (swatch-numbers-p (min width height))
    (ui-label (princ-to-string colour) (+ x (floor width 6)) (+ y (floor height 8))
              :color (contrasting-colour colour) :size (* 3/4 (ui-size *ui*)))))

(defun swatch-numbers-p (size)
  "True if a swatch SIZE pixels wide has room for its number with the colour around it."
  (and (>= size (+ 6 (* 2 (ui-cell-width *ui*))))
       (>= size (* 3/2 (ui-line-height *ui*)))))

(defun contrasting-colour (colour)
  "Black on a light palette COLOUR, white on a dark one."
  (multiple-value-bind (r g b) (rgb-components (color-rgb colour))
    (if (> (+ (* 299 r) (* 587 g) (* 114 b)) 140000) 0 7)))

;;; Sprite picker (item 137): the sprite sheet as it is, 16 sprites a row
;;; as the game and the map number them, as many rows as fit, scrolled by
;;; the wheel, by dragging and by a scroll bar at its right edge. A frame
;;; marks the chosen sprite and the block or rectangle that goes with it.
;;; With RECTANGLE (the map editor, item 140) a drag chooses a rectangle of
;;; sprites instead of scrolling.

(defstruct (sprite-picker (:include widget))
  (selected 0)
  (scroll 0)                            ; the sheet's row of sprites at the top
  (span-width 1) (span-height 1)        ; the frame, in sprites from the chosen one
  (rectangle nil)
  (drag nil)                            ; what a press began, while the button is down
  (hover nil)                           ; the sprite under the pointer, or nil (item 161)
  (on-change nil))

(defconstant +sheet-sprites+ 16 "Sprites across and down the sheet.")

(defun picker-bar-width ()
  "The width of the picker's scroll bar, with the gap before it: a line of
text for a pen or a finger (item 136), a cell for the mouse."
  (cond ((null *ui*) 10)
        ((and *input* (member (pointer-kind) '(:pen :touch))) (+ 2 (ui-line-height *ui*)))
        (t (max 10 (+ 2 (ui-cell-width *ui*))))))

(defun picker-cell-for (width)
  "The size of a sprite in a picker WIDTH pixels wide."
  (max 1 (floor (- width (picker-bar-width)) +sheet-sprites+)))

(defun sprite-cell-size (picker)
  "The width and height of one sprite in PICKER."
  (picker-cell-for (widget-width picker)))

(defun picker-rows (picker)
  "How many rows of sprites PICKER shows."
  (max 1 (min +sheet-sprites+ (floor (widget-height picker) (sprite-cell-size picker)))))

(defun picker-height-for (width height)
  "The height a sprite picker WIDTH pixels wide uses of HEIGHT: whole rows,
no more than the sheet has."
  (let ((cell (picker-cell-for width)))
    (* cell (max 1 (min +sheet-sprites+ (floor height cell))))))

(defun last-scroll (picker)
  (- +sheet-sprites+ (picker-rows picker)))

(defun scroll-picker (picker scroll)
  "Show PICKER's rows from SCROLL, kept within the sheet."
  (let ((scroll (max 0 (min (last-scroll picker) scroll))))
    (unless (= scroll (sprite-picker-scroll picker))
      (setf (sprite-picker-scroll picker) scroll)
      (request-redraw))))

(defun sprite-cell (picker sprite)
  "The left, top and size of SPRITE's cell in PICKER, or nil while it is
scrolled out of view."
  (multiple-value-bind (row column) (floor sprite +sheet-sprites+)
    (let ((size (sprite-cell-size picker))
          (shown-row (- row (sprite-picker-scroll picker))))
      (when (< -1 shown-row (picker-rows picker))
        (values (+ (widget-x picker) (* column size)) (+ (widget-y picker) (* shown-row size)) size)))))

(defun picker-cell-at (picker x y)
  "The column and the sheet's row of the sprite under X, Y, held to the
sprites shown; the third value is true if X, Y is on one."
  (let* ((size (sprite-cell-size picker))
         (column (floor (- x (widget-x picker)) size))
         (row (floor (- y (widget-y picker)) size))
         (rows (picker-rows picker)))
    (values (max 0 (min (1- +sheet-sprites+) column))
            (+ (sprite-picker-scroll picker) (max 0 (min (1- rows) row)))
            (and (< -1 column +sheet-sprites+) (< -1 row rows)))))

(defun picker-sprite-at (picker x y)
  "The sprite under window pixel X, Y in PICKER, or nil."
  (multiple-value-bind (column row on) (picker-cell-at picker x y)
    (and on (+ column (* +sheet-sprites+ row)))))

(defmethod widget-hover ((picker sprite-picker) x y)
  "Keep the sprite under the pointer, for an editor's status line."
  (let ((sprite (and x (picker-sprite-at picker x y))))
    (unless (eql sprite (sprite-picker-hover picker))
      (setf (sprite-picker-hover picker) sprite)
      (request-redraw))))

(defun scroll-to-sprite (picker sprite)
  "Scroll PICKER so SPRITE's row, and as much of its frame as fits, is shown."
  (let* ((row (floor sprite +sheet-sprites+))
         (bottom (min (1- +sheet-sprites+) (+ row (sprite-picker-span-height picker) -1)))
         (scroll (sprite-picker-scroll picker))
         (rows (picker-rows picker)))
    (when (> bottom (+ scroll rows -1)) (setf scroll (- bottom rows -1)))
    (when (< row scroll) (setf scroll row))
    (scroll-picker picker scroll)))

(defun show-sprite (picker sprite)
  "Make SPRITE PICKER's choice and scroll it into view, without telling the
picker's owner: for a sprite chosen elsewhere (item 158)."
  (setf (sprite-picker-selected picker) (mod sprite 256))
  (scroll-to-sprite picker (sprite-picker-selected picker))
  (request-redraw))

(defun set-picker-span (picker width height)
  "Make PICKER's frame WIDTH by HEIGHT sprites from the chosen one."
  (setf (sprite-picker-span-width picker) width
        (sprite-picker-span-height picker) height)
  (scroll-to-sprite picker (sprite-picker-selected picker))
  (request-redraw))

(defun pick-sprite (picker sprite)
  (show-sprite picker sprite)
  (notify (sprite-picker-on-change picker) (sprite-picker-selected picker)))

(defun on-scroll-bar-p (picker x)
  (>= x (+ (widget-x picker) (* +sheet-sprites+ (sprite-cell-size picker)))))

(defun scroll-track (picker)
  "The scroll bar's height: the sprites' rows."
  (* (picker-rows picker) (sprite-cell-size picker)))

(defun scroll-thumb (picker)
  "The top and height of the scroll bar's thumb."
  (let ((track (scroll-track picker)))
    (values (+ (widget-y picker) (floor (* track (sprite-picker-scroll picker)) +sheet-sprites+))
            (max 4 (floor (* track (picker-rows picker)) +sheet-sprites+)))))

(defun drag-thumb (picker y grip)
  "Scroll PICKER so its thumb, held GRIP pixels from its top, is at Y."
  (scroll-picker picker (round (* +sheet-sprites+ (- y grip (widget-y picker))) (scroll-track picker))))

(defun press-scroll-bar (picker y)
  "A press on the scroll bar holds the thumb where it was taken, or, beside
it, takes the thumb there by its middle."
  (multiple-value-bind (top height) (scroll-thumb picker)
    (let ((grip (if (<= top y (+ top height -1)) (- y top) (floor height 2))))
      (drag-thumb picker y grip)
      (setf (sprite-picker-drag picker) (list :bar grip)))))

(defun choose-rectangle (picker column0 row0 column1 row1)
  "Choose the sprites from COLUMN0, ROW0 to COLUMN1, ROW1 of the sheet (item 140)."
  (multiple-value-bind (left top right bottom) (sorted-rect column0 row0 column1 row1)
    (setf (sprite-picker-span-width picker) (1+ (- right left))
          (sprite-picker-span-height picker) (1+ (- bottom top)))
    (setf (sprite-picker-selected picker) (+ left (* +sheet-sprites+ top)))
    (notify (sprite-picker-on-change picker) (sprite-picker-selected picker))))

(defmethod widget-press ((picker sprite-picker) x y)
  (cond ((on-scroll-bar-p picker x) (press-scroll-bar picker y))
        ((sprite-picker-rectangle picker)
         (multiple-value-bind (column row) (picker-cell-at picker x y)
           (setf (sprite-picker-drag picker) (list :rectangle column row))
           (choose-rectangle picker column row column row)))
        (t (setf (sprite-picker-drag picker)
                 (list :sheet y (sprite-picker-scroll picker) nil (picker-sprite-at picker x y))))))

(defun drag-sheet (picker y)
  "Scroll PICKER with a drag on its sprites, once it has moved more than a
little from where it began, so a tap still chooses."
  (destructuring-bind (y0 scroll0 moved sprite) (rest (sprite-picker-drag picker))
    (let ((size (sprite-cell-size picker)))
      (when (or moved (> (abs (- y y0)) (max 4 (floor size 3))))
        (setf (sprite-picker-drag picker) (list :sheet y0 scroll0 t sprite))
        (scroll-picker picker (+ scroll0 (round (- y0 y) size)))))))

(defun drag-rectangle (picker x y column0 row0)
  "Stretch the rectangle from COLUMN0, ROW0 to the sprite under X, Y; past
the top or the bottom, the sheet scrolls a row towards the pointer."
  (cond ((< y (widget-y picker)) (scroll-picker picker (1- (sprite-picker-scroll picker))))
        ((>= y (+ (widget-y picker) (scroll-track picker)))
         (scroll-picker picker (1+ (sprite-picker-scroll picker)))))
  (multiple-value-bind (column row) (picker-cell-at picker x y)
    (choose-rectangle picker column0 row0 column row)))

(defmethod widget-drag ((picker sprite-picker) x y)
  (let ((drag (sprite-picker-drag picker)))
    (case (first drag)
      (:bar (drag-thumb picker y (second drag)))
      (:sheet (drag-sheet picker y))
      (:rectangle (drag-rectangle picker x y (second drag) (third drag))))))

(defmethod widget-release ((picker sprite-picker) x y)
  (declare (ignore x y))
  (let ((drag (sprite-picker-drag picker)))
    (setf (sprite-picker-drag picker) nil)
    (request-redraw)
    (when (and (eq (first drag) :sheet) (not (fourth drag)) (fifth drag))
      (pick-sprite picker (fifth drag)))))

(defmethod widget-wheel ((picker sprite-picker) steps)
  (scroll-picker picker (- (sprite-picker-scroll picker) steps)))

(defmethod widget-key ((picker sprite-picker) event)
  (let ((delta (case (key-event-key event) (:left -1) (:right 1) (:up -16) (:down 16))))
    (when delta
      (pick-sprite picker (+ (sprite-picker-selected picker) delta))
      t)))

(defun same-cells-p (cells kept)
  "True if KEPT, a copy of CELLS or nil, still holds what CELLS hold."
  (and kept
       (if (and (typep cells '(simple-array (unsigned-byte 8) (*)))
                (typep kept '(simple-array (unsigned-byte 8) (*))))
           (locally (declare (type (simple-array (unsigned-byte 8) (*)) cells kept) (optimize speed))
             (and (= (length cells) (length kept))
                  (loop for i of-type fixnum below (length cells)
                        always (= (aref cells i) (aref kept i)))))
           (equalp cells kept))))

(defun sheet-canvas (&key (see-through t))
  "The sprite sheet as a canvas of this UI, with colour 0 see-through or
not: one for all the editors and pickers that draw it, converted and
uploaded again only when the sheet is not as it was then (item 148)."
  (let ((canvas (ui-canvas (if see-through :see-through-sheet :sheet) +sheet-size+ +sheet-size+))
        (sheet (shown-sheet)))
    (unless (same-cells-p sheet (canvas-kept canvas))
      (update-canvas canvas sheet (if see-through *see-through-palette* *color-palette*))
      (setf (canvas-kept canvas) (copy-seq sheet)))
    canvas))

(defun draw-sprite-frame (picker)
  "The frame around the chosen sprite and its block, as far as it is shown."
  (let* ((size (sprite-cell-size picker))
         (scroll (sprite-picker-scroll picker)))
    (multiple-value-bind (row column) (floor (sprite-picker-selected picker) +sheet-sprites+)
      (let ((top (max row scroll))
            (bottom (min (+ row (sprite-picker-span-height picker)) +sheet-sprites+
                         (+ scroll (picker-rows picker))))
            (right (min +sheet-sprites+ (+ column (sprite-picker-span-width picker)))))
        (when (< top bottom)
          (let ((x (+ (widget-x picker) (* column size)))
                (y (+ (widget-y picker) (* (- top scroll) size)))
                (width (* size (- right column)))
                (height (* size (- bottom top))))
            (dotimes (i (if (< size 16) 1 2))
              (ui-rect (+ x i) (+ y i) (- width i i) (- height i i) :cursor))))))))

(defun draw-picker-lines (picker)
  "Faint lines between the sprites, where they are large enough to need them."
  (let* ((size (sprite-cell-size picker))
         (x (widget-x picker)) (y (widget-y picker))
         (width (* +sheet-sprites+ size))
         (height (scroll-track picker)))
    (when (>= size 16)
      (loop for i from 1 below +sheet-sprites+
            do (ui-faint-line (+ x (* i size)) y (+ x (* i size)) (+ y height -1)))
      (loop for i from 1 below (picker-rows picker)
            do (ui-faint-line x (+ y (* i size)) (+ x width -1) (+ y (* i size)))))))

(defun draw-sheet-scroll-bar (picker)
  "The bar at the picker's right edge: the whole sheet, and where the view is in it."
  (let* ((x (+ (widget-x picker) (* +sheet-sprites+ (sprite-cell-size picker)) 2))
         (width (- (picker-bar-width) 2))
         (height (scroll-track picker)))
    (ui-fill-rect x (widget-y picker) width height :panel)
    (ui-rect x (widget-y picker) width height :border)
    (multiple-value-bind (top thumb) (scroll-thumb picker)
      (ui-fill-rect (1+ x) top (- width 2) thumb
                    (if (eq (first (sprite-picker-drag picker)) :bar) :accent :dim)))))

(defmethod draw-widget ((picker sprite-picker))
  (let* ((size (sprite-cell-size picker))
         (rows (picker-rows picker))
         (x (widget-x picker)) (y (widget-y picker))
         (width (* +sheet-sprites+ size))
         (height (* rows size)))
    ;; A checker of two squares a sprite, which colour 0 lets through.
    (draw-checker x y width height (* 2 +sheet-sprites+) (* 2 rows))
    (draw-canvas-region (sheet-canvas) 0 (* 8 (sprite-picker-scroll picker)) +sheet-size+ (* 8 rows)
                        x y width height)
    (draw-picker-lines picker)
    (draw-sprite-frame picker)
    (when (plusp (last-scroll picker))
      (draw-sheet-scroll-bar picker))))

;;; Scroller (item 139): a scroll bar for for something TOTAL long of which SHOWN
;;; is in view from POSITION; its thumb is that part, and dragging it, or
;;; pressing beside it, moves the view.

(defstruct (scroller (:include widget))
  (vertical nil)
  (total 1) (shown 1) (position 0)
  (grip nil)                            ; where the thumb is held, while it is
  (on-change nil))

(defun bar-length (bar)
  (if (scroller-vertical bar) (widget-height bar) (widget-width bar)))

(defun bar-start (bar)
  (if (scroller-vertical bar) (widget-y bar) (widget-x bar)))

(defun bar-thumb (bar)
  "The thumb's start along BAR, from its own start, and its length."
  (let ((length (bar-length bar))
        (total (max 1 (scroller-total bar))))
    (values (floor (* length (scroller-position bar)) total)
            (min length (max 6 (floor (* length (scroller-shown bar)) total))))))

(defun move-thumb (bar along)
  "Move BAR's view so its thumb, held at its grip, is at ALONG (a window pixel)."
  (let* ((total (scroller-total bar))
         (position (round (* total (- along (bar-start bar) (scroller-grip bar))) (max 1 (bar-length bar))))
         (position (max 0 (min (- total (scroller-shown bar)) position))))
    (unless (= position (scroller-position bar))
      (setf (scroller-position bar) position)
      (notify (scroller-on-change bar) position))))

(defmethod widget-press ((bar scroller) x y)
  (let ((along (if (scroller-vertical bar) y x)))
    (multiple-value-bind (start length) (bar-thumb bar)
      (let ((offset (- along (bar-start bar) start)))
        (setf (scroller-grip bar) (if (< -1 offset length) offset (floor length 2)))
        (move-thumb bar along)
        (request-redraw)))))

(defmethod widget-drag ((bar scroller) x y)
  (when (scroller-grip bar)
    (move-thumb bar (if (scroller-vertical bar) y x))))

(defmethod widget-release ((bar scroller) x y)
  (declare (ignore x y))
  (setf (scroller-grip bar) nil)
  (request-redraw))

(defmethod draw-widget ((bar scroller))
  (draw-frame bar :panel)
  (multiple-value-bind (start length) (bar-thumb bar)
    (let ((colour (if (scroller-grip bar) :accent :dim)))
      (if (scroller-vertical bar)
          (ui-fill-rect (1+ (widget-x bar)) (+ (widget-y bar) start) (- (widget-width bar) 2) length colour)
          (ui-fill-rect (+ (widget-x bar) start) (1+ (widget-y bar)) length (- (widget-height bar) 2) colour)))))

;;; Menu (item 169): a short list of choices in a box, opened over an
;;; editor where it belongs (under a file's tab, beside a staff's name). The
;;; editor shows it as its overlay, so it alone takes the pointer and a
;;; press outside it, or Esc, closes it. A choice is (label action): ACTION
;;; is a function of no arguments, or nil for a choice that cannot be made
;;; now, which is drawn dim.

(defstruct (menu (:include widget))
  (title nil)                           ; a line above the choices, or nil
  (items '())                           ; each (label action)
  (selected nil)                        ; the index of the choice marked, or nil
  (on-close nil))                       ; called before a choice's action: the editor closes the menu

(defun menu-item-height ()
  (row-height))

(defun menu-title-height (menu)
  (if (menu-title menu) (menu-item-height) 0))

(defun menu-step (menu from delta)
  "The index of the next choice that can be made, DELTA (1 or -1) from FROM
and going round, or nil when none can."
  (let ((count (length (menu-items menu))))
    (loop repeat count
          for index = (mod (+ from delta) count) then (mod (+ index delta) count)
          when (second (nth index (menu-items menu))) return index)))

(defun open-menu (menu items x y &key title selected)
  "Give MENU the choices ITEMS and place it with its top left corner at X, Y,
moved up or left as far as it must be to stay inside the window. The choice
at index SELECTED is marked, if it can be made, else the first that can."
  (let* ((cell (ui-cell-width *ui*))
         (columns (reduce #'max (mapcar (lambda (item) (length (first item))) items)
                          :initial-value (length (or title ""))))
         (width (* cell (+ columns 2))))
    (setf (menu-items menu) items
          (menu-title menu) title
          (menu-selected menu) nil)
    (let ((height (+ 4 (menu-title-height menu) (* (length items) (menu-item-height)))))
      (place menu (max 0 (min x (- (ui-width *ui*) width))) (max 0 (min y (- (ui-height *ui*) height)))
             width height))
    (setf (menu-selected menu) (if (and selected (second (nth selected items)))
                                   selected
                                   (menu-step menu -1 1)))
    (request-redraw)
    menu))

(defun menu-index-at (menu y)
  "The index of the choice at window pixel row Y of MENU, or nil."
  (let ((row (floor (- y (widget-y menu) 2 (menu-title-height menu)) (menu-item-height))))
    (and (>= (- y (widget-y menu) 2) (menu-title-height menu))
         (< -1 row (length (menu-items menu)))
         row)))

(defun choose-menu-item (menu index)
  "Make choice INDEX of MENU, if it can be made: the menu is closed first."
  (let ((action (second (nth index (menu-items menu)))))
    (when action
      (notify (menu-on-close menu))
      (notify action)
      t)))

(defmethod widget-press ((menu menu) x y)
  (declare (ignore x))
  (let ((index (menu-index-at menu y)))
    (when index (choose-menu-item menu index))))

(defmethod widget-hover ((menu menu) x y)
  "The choice under the pointer is the one marked."
  (declare (ignore x))
  (let ((index (and y (menu-index-at menu y))))
    (when (and index (second (nth index (menu-items menu)))
               (not (eql index (menu-selected menu))))
      (setf (menu-selected menu) index)
      (request-redraw))))

(defmethod widget-key ((menu menu) event)
  "Up and Down move the mark, Enter makes the choice marked."
  (let ((selected (menu-selected menu)))
    (case (key-event-key event)
      (:up (setf (menu-selected menu) (menu-step menu (or selected 0) -1)) (request-redraw) t)
      (:down (setf (menu-selected menu) (menu-step menu (or selected -1) 1)) (request-redraw) t)
      ((:return :keypad-enter :space) (when selected (choose-menu-item menu selected)) t))))

(defmethod draw-widget ((menu menu))
  (let* ((cell (ui-cell-width *ui*))
         (line (ui-line-height *ui*))
         (row (menu-item-height))
         (x (widget-x menu))
         (pad (floor (- row line) 2)))
    (draw-frame menu :control :border)
    (when (menu-title menu)
      (ui-label (menu-title menu) (+ x cell) (+ (widget-y menu) 2 pad) :color :accent))
    (loop for (label action) in (menu-items menu)
          for index from 0
          for y from (+ (widget-y menu) 2 (menu-title-height menu)) by row
          do (when (eql index (menu-selected menu))
               (ui-fill-rect (1+ x) y (- (widget-width menu) 2) row :selection))
             (ui-label label (+ x cell) (+ y pad) :color (if action :text :dim)))))

;;; Tooltips.

(defun draw-tooltip (text x y)
  "A box with TEXT near window pixel X, Y, kept inside the window; on more
lines, broken at spaces, where the window is narrower than TEXT (item 190)."
  (let* ((cell (ui-cell-width *ui*))
         (line (ui-line-height *ui*))
         (columns (max 1 (- (floor (ui-width *ui*) cell) 2)))
         (lines (or (loop for (start . end) in (word-breaks text columns)
                          collect (subseq text start end))
                    (list text)))
         (width (+ (* 2 cell) (reduce #'max lines :key #'label-pixels)))
         (height (+ 6 (* line (length lines))))
         (left (max 0 (min x (- (ui-width *ui*) width))))
         (top (max 0 (min (+ y line) (- (ui-height *ui*) height)))))
    (ui-round-rect left top width height :color :control-hot)
    (loop for text in lines
          for text-y from (+ top 3) by line
          do (ui-label text (+ left cell) text-y))))
