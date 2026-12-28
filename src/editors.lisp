(in-package #:clonsol.shell)

;;; The editor shell (design.md, "Editors"): a tab bar for the console and
;;; the editors, function keys F1-F7, a button that runs the cart, the mouse
;;; cursor, and the protocol every editor follows.

(defclass editor ()
  ((undo :initform (make-undo-stack) :reader editor-undo)
   (widgets :initform '() :accessor editor-widgets)
   (focus :initform nil :accessor editor-focus)
   (pressed :initform nil :accessor editor-pressed)
   (hovered :initform nil :accessor editor-hovered)  ; the widget the pointer was last over
   (panels :initform '() :accessor editor-panels)    ; the panels drawn under the widgets, as rectangles
   (help :initform nil :accessor editor-help-shown)  ; the key help ? shows is open
   (shown-cart :initform :none :accessor editor-shown-cart)) ; the name of the cart it last showed, nil for none
  (:documentation "An editor in a tab. Subclasses lay out widgets and draw their content."))

;;; Panels: an editor's widgets stand on a few panels, each for one thing,
;;; on the darker background. The layout places them; they do nothing.

(defun forget-panels (editor)
  "Begin a new layout of EDITOR, with no panels."
  (setf (editor-panels editor) '()))

(defun add-panel (editor x y width height)
  "Let EDITOR have a panel at X, Y."
  (push (list x y (max 0 width) (max 0 height)) (editor-panels editor)))

(defun draw-panels (editor)
  (dolist (panel (editor-panels editor))
    (destructuring-bind (x y width height) panel
      (ui-fill-rect x y width height :panel)
      (ui-rect x y width height :border))))

;;; Content areas (item 161): where an editor shows and edits its own
;;; content, such as the sprite canvas, the map or the staves. Each is a
;;; widget the editor draws itself, and takes the mouse as every widget
;;; does: a press on it, the drags after it and the release, wherever the
;;; pointer then is, go to it, as do the wheel and the pointer over it.

(defstruct (content-area (:include widget))
  (editor nil))                         ; the editor whose content it shows

(defmethod draw-widget ((area content-area))
  "The editor draws its content areas itself."
  nil)

(defmethod widget-buttons ((area content-area))
  "A content area takes every button its editor does."
  (editor-buttons (content-area-editor area)))

(defgeneric editor-areas (editor)
  (:documentation "EDITOR's content areas: widgets it draws itself, which take
the pointer after its other widgets (item 161).")
  (:method ((editor editor)) '()))

(defgeneric editor-overlay (editor)
  (:documentation "A widget open over EDITOR, such as the overview of the sound
effects, or nil. While it is open it alone takes the pointer, and a press
anywhere else closes it, as Esc does (EDITOR-CANCEL).")
  (:method ((editor editor)) nil))

(defmethod initialize-instance :after ((editor editor) &key)
  (dolist (area (editor-areas editor))
    (setf (content-area-editor area) editor)))

(defun editor-widget-at (editor x y)
  "The widget of EDITOR at window pixel X, Y, or nil: the overlay while one
is open, else one of its widgets, else one of its content areas."
  (let ((overlay (editor-overlay editor)))
    (if overlay
        (and (inside-p overlay x y) overlay)
        (or (widget-at (editor-widgets editor) x y)
            (widget-at (editor-areas editor) x y)))))

(defgeneric layout-editor (editor x y width height)
  (:documentation "Place EDITOR's widgets in the rectangle it has.")
  (:method ((editor editor) x y width height) (declare (ignore x y width height)) nil))

(defgeneric draw-editor (editor x y width height)
  (:documentation "Draw EDITOR in its rectangle.")
  (:method ((editor editor) x y width height)
    (declare (ignore x y width height))
    (mapc #'draw-widget (editor-widgets editor))))

(defgeneric editor-key (editor event)
  (:documentation "A key for EDITOR; true if it used it. By default the focused widget gets it.")
  (:method ((editor editor) event)
    (let ((widget (editor-focus editor)))
      (and widget (widget-key widget event)))))

(defgeneric editor-help (editor)
  (:documentation "The message key of EDITOR's key help, which ? shows over it,
or nil where ? is a character to type.")
  (:method ((editor editor)) nil))

(defgeneric editor-cancel (editor)
  (:documentation "Esc in EDITOR: close or drop what is open in it (a search,
a name being typed, a selection); true if something was (item 128).")
  (:method ((editor editor)) nil))

(defgeneric editor-cart-opened (editor)
  (:documentation "EDITOR is about to show a cart it did not show last (or
no cart, or its first): let go of what it had chosen in the other one, such
as the number of a sound effect, and begin where this cart has something
(item 191). A cart opened again under the same name keeps what was chosen.")
  (:method ((editor editor)) nil))

(defun follow-cart (editor)
  "EDITOR, told first if the open cart is not the one it last showed."
  (let ((name (and *cart* (cart-name *cart*))))
    (unless (equal name (editor-shown-cart editor))
      (setf (editor-shown-cart editor) name)
      (editor-cart-opened editor)))
  editor)

(defgeneric editor-update (editor)
  (:documentation "Once a frame, for the tab shown, before it is laid out and
drawn: follow the music, take in changes, and ask for a redraw only when
what the editor shows changed (items 144 and 160).")
  (:method ((editor editor)) nil))

(defgeneric editor-status (editor)
  (:documentation "EDITOR's status line: what is selected and what is under the
pointer, ending with where its keys are shown. The shell draws it in the
bottom row of every tab (items 130 and 164); nil for none.")
  (:method ((editor editor)) nil))

(defgeneric editor-status-sizing (editor)
  (:documentation "The longest form EDITOR's status line takes, which the
status row is made high enough for, so the editor does not move as the
pointer does.")
  (:method ((editor editor)) (editor-status editor)))

(defgeneric editor-text (editor text)
  (:documentation "Text typed in EDITOR.")
  (:method ((editor editor) text) (declare (ignore text)) nil))

(defvar *pointer-button* 1
  "The mouse button of the press, drag or release the shell gives an editor:
1 the left button (and a pen or a finger), 2 the middle one, 3 the right
one or a pen's barrel button (items 138 and 139).")

(defgeneric editor-buttons (editor)
  (:documentation "The mouse buttons EDITOR takes presses of (*POINTER-BUTTON*
says which); the shell gives it no others.")
  (:method ((editor editor)) '(1)))

(defgeneric editor-press (editor x y)
  (:documentation "The mouse button went down at X, Y in EDITOR: the widget
there takes it, if it takes that button (WIDGET-BUTTONS), and the drags
and the release that follow.")
  (:method ((editor editor) x y)
    (let* ((at (editor-widget-at editor x y))
           (widget (and at (member *pointer-button* (widget-buttons at)) at)))
      (setf (editor-pressed editor) widget)
      (cond (widget
             ;; Only a field takes the keyboard after a click; a button or a
             ;; toggle does not, so the editor's own keys stay the editor's (item 135).
             (setf (editor-focus editor) (and (number-field-p widget) widget))
             (widget-press widget x y))
            ((and (editor-overlay editor) (null at))
             (editor-cancel editor)
             (request-redraw))))))

(defgeneric editor-release (editor x y)
  (:method ((editor editor) x y)
    (let ((widget (editor-pressed editor)))
      (setf (editor-pressed editor) nil)
      (when widget (widget-release widget x y)))))

(defgeneric editor-drag (editor x y)
  (:method ((editor editor) x y)
    (let ((widget (editor-pressed editor)))
      (when widget (widget-drag widget x y)))))

(defgeneric editor-hover (editor x y)
  (:documentation "The mouse is at X, Y in EDITOR, pressed or not (item 065):
the widget under it is told where it is, and the one it was over before
that it has left (WIDGET-HOVER).")
  (:method ((editor editor) x y)
    (let ((widget (editor-widget-at editor x y))
          (before (editor-hovered editor)))
      (when (and before (not (eq before widget)))
        (widget-hover before nil nil))
      (setf (editor-hovered editor) widget)
      (when widget (widget-hover widget x y)))))

(defgeneric editor-wheel (editor x y steps)
  (:method ((editor editor) x y steps)
    (let ((widget (editor-widget-at editor x y)))
      (when widget (widget-wheel widget steps)))))

(defgeneric editor-sideways-wheel (editor x y steps)
  (:documentation "The wheel turned STEPS sideways at X, Y in EDITOR, positive
to the right, as a touchpad or two fingers on the phone turn it (item 139).")
  (:method ((editor editor) x y steps)
    (let ((widget (editor-widget-at editor x y)))
      (when widget (widget-sideways-wheel widget steps)))))

;;; Ctrl-+ and Ctrl-- change the UI font in every screen.

(defun font-size-step (event)
  "+1 or -1 for Ctrl-+ and Ctrl--, else nil."
  (when (member :ctrl (key-event-modifiers event))
    (case (key-event-key event)
      ((:+ := :keypad-+) 1)
      ((:- :keypad--) -1))))

;;; Tabs.

(defparameter *tabs*
  '((:console :f1 :tab-console)
    (:code :f2 :tab-code)
    (:sprites :f3 :tab-sprites)
    (:map :f4 :tab-map)
    (:sfx :f5 :tab-sfx)
    (:music :f6 :tab-music)
    (:score :f7 :tab-score))
  "Each tab: its name, its key and its label's message key.")

(defvar *editors* '() "Editors made so far: (tab . editor).")
(defvar *editor-makers* '() "Functions that make the editor for a tab: (tab . function).")

(defun register-editor (tab maker)
  "Use MAKER, a function of no arguments, to make the editor for TAB."
  (setf *editor-makers* (cons (cons tab maker) (remove tab *editor-makers* :key #'car)))
  (setf *editors* (remove tab *editors* :key #'car)))

(defun tab-label (tab)
  (msg (third (assoc tab *tabs*))))

(defun tab-editor (tab)
  "The editor for TAB, made the first time, and told when the open cart is
another than it last showed (EDITOR-CART-OPENED); nil for the console."
  (unless (eq tab :console)
    (follow-cart
     (or (cdr (assoc tab *editors*))
         (let* ((maker (or (cdr (assoc tab *editor-makers*))
                           (error "No editor is registered for the tab ~S." tab)))
                (editor (funcall maker)))
           (push (cons tab editor) *editors*)
           editor)))))

(defun show-tab (tab)
  (when (assoc tab *tabs*)
    (setf *tab* tab)
    (request-redraw))
  tab)

(defun tab-for-key (event)
  (and (null (key-event-modifiers event))
       (first (find (key-event-key event) *tabs* :key #'second))))

;;; Layout of the shell: a bar of tabs and the run button, then the tab's content.

(defun bar-row-height ()
  "The height of a row of the tab bar: nearly two lines for the mouse, and as
a row of widgets, two lines, for a pen or a finger (item 190)."
  (max (row-height) (round (* 19/10 (ui-line-height *ui*)))))

(defun tab-bar-height ()
  "The height of the tab bar: one row, or two in a window too narrow for one
(BAR-ROWS)."
  (* (bar-rows (floor (ui-width *ui*) (ui-cell-width *ui*))) (bar-row-height)))

(defparameter *narrowest-columns* 94
  "The narrowest window, in columns of the UI font, the editors are laid out
for (item 044): every widget label and status line is whole at this width.")

(defun status-lines (text width)
  "TEXT broken at spaces into lines that fit WIDTH pixels of the UI font (item 044)."
  (let ((columns (max 1 (floor width (ui-cell-width *ui*)))))
    (loop for (start . end) in (word-breaks text columns)
          collect (subseq text start end))))

(defun status-width (width)
  "The width of the status line in an editor WIDTH pixels wide: a margin on each side."
  (- width (* 2 (ui-cell-width *ui*))))

(defun draw-status-row (text x y width)
  "TEXT on the status row at X, Y, on as many lines as WIDTH pixels need (DRAW-STATUS)."
  (loop for line in (status-lines text width)
        for line-y from (+ y 2) by (ui-line-height *ui*)
        do (ui-label line x line-y :color :dim)))

(defun tab-label-text (tab key)
  "TAB's label in the tab bar, after its KEY, or alone when KEY is nil."
  (format nil " ~@[~A ~]~A " key (tab-label tab)))

(defun tab-labels (keys)
  "The tabs' labels in the tab bar, as (tab label), with their function keys
when KEYS is true; without the tabs the seat's bar leaves out, and then
without the keys too: such a seat, the phone's, sends no function keys."
  (loop with hidden = (seat-hidden *seat*)
        for (tab key) in *tabs*
        unless (member tab hidden)
          collect (list tab (tab-label-text tab (and keys (null hidden) key)))))

(defun labels-columns (labels)
  "The columns the (name label) of LABELS take together."
  (reduce #'+ labels :key (lambda (label) (length (second label)))))

(defun bar-button-forms (editor)
  "The tab bar's buttons but ?, as lists of (name label) from the longest
form to the shortest: undo and redo with EDITOR true (a tab with an
editor), save, run; without the buttons the seat's bar leaves out."
  (let* ((run (format nil " ▶ ~A  Ctrl-R " (msg :run-button)))
         (short-run (format nil " ▶ ~A " (msg :run-button)))
         (save (format nil " ↓ ~A " (msg :save-button)))
         (undo (format nil " ↩ ~A " (msg :undo-button)))
         (redo (format nil " ↪ ~A " (msg :redo-button)))
         (forms (if editor
                    (list (list undo redo save run) (list undo redo save short-run)
                          (list undo " ↪ " save short-run) (list " ↩ " " ↪ " save short-run)
                          (list " ↩ " " ↪ " " ↓ " short-run))
                    (list (list save run) (list save short-run) (list " ↓ " short-run))))
         (names (if editor '(:undo :redo :save :run) '(:save :run))))
    (remove-duplicates
     (loop for form in forms
           collect (loop for name in names
                         for label in form
                         unless (member name (seat-hidden *seat*))
                           collect (list name label)))
     :test #'equal :from-end t)))

(defparameter *help-button-label* " ? " "The key help's button in the tab bar.")

(defun bar-buttons (room)
  "The buttons at the right end of the tab bar, as (name label) from left to
right, in the longest form that fits ROOM columns: undo and redo in the
editors, save, the key help (?) in editors that have one, then run."
  (let* ((editor (and (not (eq *tab* :console)) (tab-editor *tab*)))
         (help (and (tab-help-key) (list (list :help *help-button-label*))))
         (forms (bar-button-forms editor))
         (width (labels-columns help))
         (buttons (or (find-if (lambda (form) (<= (+ width (labels-columns form)) room)) forms)
                      (car (last forms))))
         ;; The key help goes before run, the last button, when run is there.
         (run (member :run buttons :key #'first)))
    (append (ldiff buttons run) help run)))

(defun cart-unsaved-p ()
  "True if the open cart has changes not saved: an editor changed it, or a
look now and then found a change made outside them (item 113)."
  (and *cart* (cart-dirty *cart*)))

(defun bar-button-colour (name)
  "Run is dark, on its own bright ground; undo and redo are dim when there is
nothing to undo or redo, save when nothing is unsaved; ? is marked while the
help shows."
  (let* ((editor (and (not (eq *tab* :console)) (tab-editor *tab*)))
         (stack (and editor (editor-undo editor))))
    (case name
      (:run :well)
      (:undo (if (can-undo-p stack) :text :off))
      (:redo (if (can-redo-p stack) :text :off))
      (:save (if (cart-unsaved-p) :text :off))
      (:help (if (tab-help-shown-p) :accent :text)))))

(defun open-game-label ()
  "The open game's name, with • while it has unsaved changes, or \"ingen
spill\" (item 127), and the ▾ of the list of games it opens (item 171)."
  (if *cart*
      (format nil " ~A~:[~; •~] ▾ " (cart-name *cart*) (cart-unsaved-p))
      (format nil " ~A ▾ " (msg :no-game-open))))

(defparameter *name-columns* 16
  "The room the open game's name gets in the tab bar before the buttons'
words and the tabs' function keys (item 171); a longer name is cut short.")

(defun bar-plan (columns)
  "What a tab bar COLUMNS wide shows: the tabs as (tab label), the buttons
as (name label) and the open game's name, or nil when not even a few
letters of it fit. The name is the way to the list of games and says which
game is open and whether it is saved, so it gets its room first (item
171): the run button drops \"Ctrl-R\" and the buttons their words for it,
and when it still does not fit the tabs drop their function keys, which
the key help lists."
  (let* ((label (open-game-label))
         (wanted (min (length label) *name-columns*)))
    (flet ((plan (keys)
             (let* ((tabs (tab-labels keys))
                    (room (- columns (labels-columns tabs)))
                    (buttons (bar-buttons (- room wanted 1)))
                    (name (fitted-label label (- room (labels-columns buttons) 1))))
               (list tabs buttons name))))
      (let ((with-keys (plan t)))
        (if (>= (length (third with-keys)) wanted)
            with-keys
            (let ((without (plan nil)))
              (if (> (length (third without)) (length (third with-keys))) without with-keys)))))))

(defun fitted-label (label columns)
  "LABEL, or as much of it as COLUMNS hold with … at the end; nil when not
even a few letters fit."
  (cond ((<= (length label) columns) label)
        ((>= columns 6) (format nil "~A… " (subseq label 0 (- columns 2))))))

(defun bar-one-row-columns ()
  "The fewest columns the tab bar takes as one row: the tabs without their
keys, an editor's buttons in their shortest form, and the room the open
game's name gets (*NAME-COLUMNS*). The same in every tab and for every
name, so the bar does not change its height as the tab or the name does.
The shell asks in every frame, to know where the bar ends under the mouse,
so the seat keeps the answer while what it is made from stays the same: its
hidden tabs and buttons, the tabs and the texts."
  (let ((key (list (seat-hidden *seat*) *tabs* *messages* *help-button-label* *name-columns*))
        (kept (seat-bar-columns *seat*)))
    (if (and kept (every #'eql key (car kept)))
        (cdr kept)
        (let ((columns (+ (labels-columns (tab-labels nil))
                          (labels-columns (car (last (bar-button-forms t))))
                          (length *help-button-label*)
                          *name-columns* 1)))
          (setf (seat-bar-columns *seat*) (cons key columns))
          columns))))

(defun bar-rows (columns)
  "The rows the tab bar takes in a window COLUMNS wide: one, or two where
one would leave the open game's name out or run past the edge (item 190)."
  (if (>= columns (bar-one-row-columns)) 1 2))

(defun two-row-bar-plan (columns)
  "What a tab bar of two rows shows, as BAR-PLAN gives it: the tabs in the
first row, with their keys where they fit; in the second the open game's
name, and the buttons in the longest form that leaves it its room."
  (let* ((label (open-game-label))
         (wanted (min (length label) *name-columns*))
         (with-keys (tab-labels t))
         (tabs (if (<= (labels-columns with-keys) columns) with-keys (tab-labels nil)))
         (buttons (bar-buttons (- columns wanted 1))))
    (list tabs buttons (fitted-label label (- columns (labels-columns buttons) 1)))))

(defun window-title ()
  "The window's title: clonsol and the open game, marked while unsaved."
  (if *cart*
      (msg :window-title-cart (cart-name *cart*) (cart-unsaved-p))
      (msg :window-title)))

(defun draw-tab-label (tab label x width row)
  "TAB in the tab bar's first row of height ROW, in WIDTH pixels from X: its
name, on the ground of the panels with a line in the accent colour while it
is the one shown, and small after it its key, if it is in LABEL."
  (let* ((chosen (eq tab *tab*))
         (name (tab-label tab))
         (key (subseq label 0 (search name label)))
         (key (string-trim " " key))
         (small (* 7/10 (ui-size *ui*)))
         (gap (if (string= key "") 0 (floor (ui-cell-width *ui*) 2)))
         (used (+ (label-pixels name) gap (label-pixels key :size small)))
         (left (+ x (max 0 (floor (- width used) 2))))
         (top (floor (- row (ui-line-height *ui*)) 2)))
    (cond (chosen (ui-round-rect (+ x 2) 3 (- width 4) (- row 6) :color :panel)
                  (ui-fill-rect left (- row 5) used 2 :accent))
          ((bar-hot-p x width 0 row) (ui-round-rect (+ x 2) 3 (- width 4) (- row 6) :color :control)))
    (ui-label key (+ gap (ui-label name left top :color (if chosen :text :dim))) top :color :dim :size small)))

(defun bar-hot-p (x width top height)
  "True while the mouse is on this part of the tab bar."
  (and *input* (eq (pointer-kind) :mouse)
       (<= x (in-window-x *input*) (+ x width -1))
       (<= top (in-window-y *input*) (+ top height -1))))

(defun draw-bar-button (name label x width top row)
  "Button NAME of the tab bar in WIDTH pixels from X, in the row of height
ROW at TOP: its icon, and the words LABEL has after its sign. Run stands on
the accent colour: it is what one comes back to."
  (let* ((words (string-trim " ↩↪↓▶" label))
         (icon (and (getf *icons* name) (icon-pixels)))
         (gap (if (and icon (string/= words "")) (floor (ui-cell-width *ui*) 2) 0))
         (used (+ (or icon 0) gap (label-pixels words)))
         (left (+ x (max 0 (floor (- width used) 2))))
         (colour (bar-button-colour name)))
    (cond ((eq name :run) (ui-round-rect (+ x 2) (+ top 4) (- width 6) (- row 8) :color :accent))
          ((bar-hot-p x width top row) (ui-round-rect (+ x 1) (+ top 4) (- width 2) (- row 8) :color :control)))
    (when icon
      (draw-icon name left (+ top (floor (- row icon) 2)) icon colour))
    (ui-label words (+ left (or icon 0) gap) (+ top (floor (- row (ui-line-height *ui*)) 2)) :color colour)))

(defun draw-bar-name (name x width top row)
  "The open game's NAME in the tab bar."
  (when (bar-hot-p x width top row)
    (ui-round-rect x (+ top 4) width (- row 8) :color :control))
  (let ((words (string-trim " " name)))
    (ui-label words (+ x (max 0 (floor (- width (label-pixels words)) 2)))
              (+ top (floor (- row (ui-line-height *ui*)) 2)) :color (if *cart* :text :dim))))

(defun draw-tab-bar ()
  "The tabs, the open game's name, and the buttons at the right end, as
BAR-PLAN fits them in the window's width; in a window too narrow for that,
the tabs in one row and the name and the buttons in a second
(TWO-ROW-BAR-PLAN). Each has the room its characters take in cells, and its
label in the middle of that. What is drawn is kept as (name x0 x1 y0 y1) for
the pointer."
  (let* ((cell (ui-cell-width *ui*))
         (columns (floor (ui-width *ui*) cell))
         (rows (bar-rows columns))
         (row (bar-row-height))
         (second-top (* (1- rows) row))
         (x 0))
    (setf (seat-tab-rects *seat*) '())
    (flet ((keep (name x width top)
             (push (list name x (+ x width) top (+ top row)) (seat-tab-rects *seat*))))
      (destructuring-bind (tabs buttons name) (if (= rows 1) (bar-plan columns) (two-row-bar-plan columns))
        (loop for (tab label) in tabs
              for width = (* cell (length label))
              do (draw-tab-label tab label x width row)
                 (keep tab x width 0)
                 (incf x width))
        (let ((left (- (ui-width *ui*) (* cell (labels-columns buttons)))))
          (when name
            (let* ((width (* cell (length name)))
                   ;; In the middle of the room between the tabs and the
                   ;; buttons; at the left of a row of its own.
                   (name-x (if (= rows 1) (max x (floor (- (+ x left) width) 2)) 0)))
              (draw-bar-name name name-x width second-top row)
              (keep :games name-x width second-top)))
          (loop for (name label) in buttons
                for width = (* cell (length label))
                do (draw-bar-button name label left width second-top row)
                   (keep name left width second-top)
                   (incf left width)))))))

(defun bar-hit (rects x y)
  "The name of the tab or button of the tab bar's RECTS at X, Y, or nil."
  (first (find-if (lambda (rect)
                    (destructuring-bind (x0 x1 y0 y1) (rest rect)
                      (and (<= x0 x x1) (<= y0 y) (< y y1))))
                  rects)))

(defun draw-mouse-cursor ()
  "An arrow with a dark edge, seen on every colour, where the mouse is; none
for a finger, which points for itself (item 092)."
  (unless (eq (pointer-kind) :touch)
    (let ((x (1- (round (in-window-x *input*)))) (y (1- (round (in-window-y *input*))))
          (size (max 16 (ui-line-height *ui*))))
      (draw-icon :arrow x y size :text)
      (draw-icon :arrow-edge x y size :well))))

(defun draw-console-tab (top bottom)
  "The console in a panel, from TOP to BOTTOM."
  (let* ((gap (editor-gap))
         (width (max 1 (- (ui-width *ui*) gap gap)))
         (height (max 1 (- bottom top gap gap))))
    (ui-fill-rect gap (+ top gap) width height :panel)
    (ui-rect gap (+ top gap) width height :border)
    (draw-console *console* :left (* 2 gap) :width (max 1 (- width gap gap))
                            :top-y (+ top gap gap) :bottom-y (- bottom gap gap))))

(defun draw-tab (top)
  "The current tab from TOP down to the window's bottom: its content, its
status row in the bottom rows, and over them the key help and the list of
games while they are open. The shell draws it under the tab bar and the
restart panel under itself (item 189)."
  (let* ((bottom (max top (- (ui-height *ui*) (status-height))))
         (height (- bottom top)))
    (if (eq *tab* :console)
        (draw-console-tab top bottom)
        (let ((editor (tab-editor *tab*)))
          (layout-editor editor 0 top (ui-width *ui*) height)
          (draw-editor editor 0 top (ui-width *ui*) height)))
    (draw-status bottom)
    (when (tab-help-shown-p)
      (draw-key-help (tab-help-key) 0 top (ui-width *ui*) height))
    (when (seat-games *seat*)
      (draw-game-list (seat-games *seat*) 0 top (ui-width *ui*) height))))

(defun layout-tab (top)
  "Lay out the current tab's editor from TOP down for *UI*, as DRAW-TAB
would, so input meets the widgets where this UI shows them."
  (when (and *ui* (not (eq *tab* :console)))
    (layout-editor (tab-editor *tab*) 0 top (ui-width *ui*)
                   (max 0 (- (ui-height *ui*) top (status-height))))))

(defun draw-shell ()
  "The tab bar, the current tab under it, any tooltip and the mouse cursor."
  (ui-clear :background)
  (draw-tab-bar)
  (draw-tab (tab-bar-height))
  (draw-hover-tooltip)
  (draw-mouse-cursor))

(defun layout-shell ()
  "Lay out the current tab's editor for *UI*, as drawing the shell would.
Entering and leaving a seat calls it (item 108)."
  (when *ui* (layout-tab (tab-bar-height))))

;;; The status row (items 129, 130 and 164): the bottom rows of every tab
;;; show the tab's status line, or a notice in its place while one shows.

(defun tab-status ()
  "The current tab's status line, and the longest form it takes."
  (if (eq *tab* :console)
      (let ((text (msg :console-status (string-downcase (package-name (console-package *console*))))))
        (values text text))
      (let ((editor (tab-editor *tab*)))
        (values (editor-status editor) (editor-status-sizing editor)))))

(defun status-height ()
  "The height of the status row: room for the longest form of the tab's
status line, and for the notice while one shows."
  (multiple-value-bind (text sizing) (tab-status)
    (declare (ignore text))
    (let ((width (status-width (ui-width *ui*))))
      (+ 4 (* (ui-line-height *ui*)
              (max (if sizing (length (status-lines sizing width)) 0)
                   (if (notice) (length (status-lines (notice) width)) 0)))))))

(defun draw-status (top)
  "The status row from TOP to the bottom: the notice, else the status line."
  (let ((height (- (ui-height *ui*) top))
        (left (ui-cell-width *ui*))
        (width (status-width (ui-width *ui*))))
    (setf (seat-status-top *seat*) top)
    (when (> height 4)
      (ui-fill-rect 0 top (ui-width *ui*) height :background)
      (if (notice)
          (loop for line in (status-lines (notice) width)
                for y from (+ top 2) by (ui-line-height *ui*)
                do (ui-label line left y :color (if (seat-notice-sticky *seat*) :warning :accent)))
          (draw-status-row (tab-status) left top width)))))

(setf *enter-seat-hook* 'layout-shell)

;;; Key help: ? in an editor, F12 and the ? button in every tab show the
;;; tab's keys over it, until the same again, Esc or a click (item 130).

(defvar *console-help-shown* nil "True while the console's key help shows.")

(defun tab-help-key ()
  "The message key of the current tab's key help, or nil."
  (if (eq *tab* :console)
      :console-help
      (editor-help (tab-editor *tab*))))

(defun tab-help-shown-p ()
  (if (eq *tab* :console)
      *console-help-shown*
      (editor-help-shown (tab-editor *tab*))))

(defun toggle-tab-help ()
  "Show or hide the current tab's key help; nil if it has none."
  (if (eq *tab* :console)
      (progn (setf *console-help-shown* (not *console-help-shown*))
             (request-redraw)
             t)
      (toggle-editor-help (tab-editor *tab*))))

(defun toggle-editor-help (editor)
  "Show or hide EDITOR's key help; nil if it has none."
  (when (editor-help editor)
    (setf (editor-help-shown editor) (not (editor-help-shown editor)))
    (request-redraw)
    t))

(defun help-lines (key width)
  "The key help KEY and the keys of every tab, each line broken to fit WIDTH pixels."
  (loop for line in (append (split-at (msg key) #\Newline)
                            (list "")
                            (split-at (msg :editor-help-common) #\Newline))
        append (if (string= line "") (list "") (status-lines line width))))

(defun editor-help-lines (editor width)
  "EDITOR's key help and the keys of every editor, each line broken to fit WIDTH pixels."
  (help-lines (editor-help editor) width))

(defun draw-key-help (key left top width height)
  "The keys of help KEY in a box over the tab."
  (let* ((margin 8)
         (cell (ui-cell-width *ui*))
         (line (ui-line-height *ui*))
         (lines (help-lines key (- width (* 2 margin) (* 2 cell))))
         (box-width (- width (* 2 margin)))
         (box-height (min (- height (* 2 margin)) (* line (+ 2 (length lines))))))
    (ui-fill-rect (+ left margin) (+ top margin) box-width box-height :control)
    (ui-rect (+ left margin) (+ top margin) box-width box-height :border)
    (with-ui-clip ((+ left margin) (+ top margin) box-width box-height)
      (loop for text in lines
            for y from (+ top margin line) by line
            for first = t then nil
            do (ui-text text (+ left margin cell) y :color (if first :accent :text))))))

(defun shell-escape ()
  "Esc in the console or an editor: close what is open in the current tab,
the list of games and the key help first; true if something was. Only an
Esc nothing used goes back to the game (item 128)."
  (let ((editor (and (not (eq *tab* :console)) (tab-editor *tab*)))
        (games (seat-games *seat*)))
    (cond (games (or (game-list-cancel games) (close-games-list)))
          ((tab-help-shown-p) (toggle-tab-help))
          ((null editor) nil)
          ((field-cancel (editor-focus editor)))
          ((editor-cancel editor) (request-redraw) t))))

;;; The list of games (item 126, games.lisp), one per seat.

(defun open-games-list ()
  (setf (seat-games *seat*) (make-games-list))
  (request-redraw)
  t)

(defun close-games-list ()
  (setf (seat-games *seat*) nil)
  (request-redraw)
  t)

(defun toggle-games-list ()
  "Open or close the list of games: Ctrl-O, or the game's name in the tab bar."
  (if (seat-games *seat*) (close-games-list) (open-games-list)))

(defun games-list-result (result)
  "Act on what the list gave: close it, and show the notice of a game opened."
  (cond ((eq result :close) (close-games-list))
        ((stringp result) (close-games-list) (show-notice result))))

(defun games-list-event (event)
  "EVENT for the open list of games: typed text, or a key."
  (let ((games (seat-games *seat*))
        (text (key-event-text event)))
    (if text
        (game-list-text games text)
        (games-list-result (game-list-key games event)))))

;;; Undo and redo, from Ctrl-Z and Ctrl-Y or the buttons in the tab bar,
;;; with a notice that says what was undone.

(defun undo-in-editor (editor &key redo)
  "Undo (or with REDO, redo) EDITOR's last change and say which it was."
  (let ((label (funcall (if redo #'redo #'undo) (editor-undo editor))))
    (show-notice (if label
                     (msg (if redo :redone :undone) label)
                     (msg (if redo :nothing-to-redo :nothing-to-undo))))
    t))

(defun editor-undo-key (editor event)
  "Ctrl-Z, Ctrl-Y and Ctrl-Shift-Z in EDITOR; true if EVENT was one of them."
  (case (undo-chord event)
    (:undo (undo-in-editor editor))
    (:redo (undo-in-editor editor :redo t))))

;;; Notices: a short line the shell shows in the status row of any tab,
;;; such as "Lagret pong." after Ctrl-S (item 129). It goes after
;;; *NOTICE-SECONDS*, at the next key and at the next press anywhere but on
;;; it; one that says something failed stays until a key or a press.

(defparameter *notice-seconds* 4 "How long a notice shows.")

(defun show-notice (text &key sticky)
  "Show TEXT in the current seat's status row for a while; with STICKY (it
says something failed), until the next key or press."
  (setf (seat-notice *seat*) text
        (seat-notice-since *seat*) (get-internal-real-time)
        (seat-notice-sticky *seat*) sticky)
  (request-redraw)
  text)

(defun notice ()
  "The text the current seat shows in its status row, or nil."
  (seat-notice *seat*))

(defun clear-notice ()
  (when (notice)
    (setf (seat-notice *seat*) nil)
    (request-redraw)))

(defun notice-due-p ()
  "True when the notice has shown for its time."
  (and (notice) (not (seat-notice-sticky *seat*))
       (> (- (get-internal-real-time) (seat-notice-since *seat*))
          (* *notice-seconds* internal-time-units-per-second))))

(defun expire-notice ()
  "Take the notice away once it has shown for its time; the frame loop then
redraws."
  (when (notice-due-p) (clear-notice)))

(defun press-on-notice-p (y)
  (let ((top (seat-status-top *seat*)))
    (and (notice) top (>= y top))))

(defun save-failure-text (condition)
  "Why saving failed, in Norwegian."
  (if (typep condition 'cart-error)
      (princ-to-string condition)
      (msg :save-failed (failure-reason condition))))

(defun run-key ()
  "Ctrl-R and ▶ Kjør: run the open cart, or say that none is open (item 127)."
  (if *cart*
      ;; A game that runs beside its code starts again there.
      (let ((there (and *game-beside* (eq *mode* :game))))
        (run-open-cart)
        (when (eq *mode* :game)
          (setf *game-beside* there)))
      (show-notice (msg :no-cart))))

(defun save-key ()
  "Ctrl-S in every tab: save the open cart and say so, or say why not."
  (handler-case (progn (save-cart) (show-notice (msg :saved (cart-name *cart*))))
    (error (condition) (show-notice (save-failure-text condition) :sticky t))))

;;; Input.

(defparameter *tooltip-delay* 1/2 "Seconds over a widget before its tooltip shows.")

(defun bar-click (x y)
  "A click on the tab bar at X, Y: switch tab or run the cart."
  (let ((hit (bar-hit (seat-tab-rects *seat*) x y)))
    (case hit
      ((nil) nil)
      (:run (run-key))
      (:undo (undo-in-editor (tab-editor *tab*)))
      (:redo (undo-in-editor (tab-editor *tab*) :redo t))
      (:save (save-key))
      (:help (toggle-tab-help))
      (:games (toggle-games-list))
      (t (show-tab hit)))))

(defun press-still-p (x y pending)
  "True if X, Y is near enough where PENDING was pressed to be the same press."
  (let ((slack (max 4 (floor (ui-line-height *ui*) 3))))
    (and (<= (abs (- x (pending-press-x pending))) slack)
         (<= (abs (- y (pending-press-y pending))) slack))))

(defun long-press-tooltip (editor pending)
  "Show the tooltip of the widget under PENDING's press; true if it has one."
  (let ((widget (editor-widget-at editor (pending-press-x pending) (pending-press-y pending))))
    (when (and widget (widget-tooltip-at widget (pending-press-x pending) (pending-press-y pending)))
      (setf (seat-hover *seat*) (make-hover :widget widget :since (pending-press-time pending) :shown t))
      (request-redraw)
      t)))

(defun press-pending (editor pending)
  "Give EDITOR the press PENDING held back."
  (editor-press editor (pending-press-x pending) (pending-press-y pending)))

(defun touch-mouse (editor press down was-down x y)
  "A pen's or finger's press, drag and release in EDITOR: a short tap
presses and releases, a move presses where it began and drags, and a press
held still for the tooltip delay shows the widget's tooltip and does
nothing else; held still where there is no tooltip, it presses then."
  (let ((pending (seat-pending *seat*)))
    (flet ((forget () (setf (seat-pending *seat*) nil)))
      (cond (press (setf (seat-pending *seat*)
                         (make-pending-press :x x :y y :time (get-internal-real-time))))
            ((null pending)
             (cond ((and (not down) was-down) (editor-release editor x y))
                   (down (editor-drag editor x y))))
            ((pending-press-tooltip pending)
             (unless down (forget)))
            ((not down)
             (forget)
             (press-pending editor pending)
             (editor-release editor x y))
            ((not (press-still-p x y pending))
             (forget)
             (press-pending editor pending)
             (editor-drag editor x y))
            ((tooltip-due-p (pending-press-time pending))
             (if (long-press-tooltip editor pending)
                 (setf (pending-press-tooltip pending) t)
                 (progn (forget)
                        (press-pending editor pending))))))))

(defun pressed-button ()
  "The button of a press this frame, the left before the others; 1 if none."
  (or (find-if (lambda (n) (or (mouse-buttonp n) (mouse-button n))) '(1 2 3)) 1))

(defun other-button-mouse (editor press down was-down moved x y)
  "A press, drag and release of the middle or right button, for an editor
that takes it; a pen's barrel button is not held back as a tap is."
  (when (member *pointer-button* (editor-buttons editor))
    (cond (press (editor-press editor x y))
          ((and was-down (not down)) (editor-release editor x y))
          ((and down moved) (editor-drag editor x y)))))

(defun shell-mouse (&key (bar t))
  "Turn this frame's mouse into presses, releases, drags and wheel turns.
Without BAR the tab bar is not there to press: the tab is shown under the
restart panel (item 189)."
  (let* ((mouse (seat-mouse *seat*))
         (was-down (mouse-state-down mouse))
         (old-x (mouse-state-x mouse))
         (old-y (mouse-state-y mouse))
         ;; The button of the press under way, or of a new one.
         (button (if was-down (mouse-state-button mouse) (pressed-button)))
         (*pointer-button* button)
         (down (mouse-button button))
         ;; A press since the last frame counts even if the button is
         ;; already up again, as after a touchpad tap (item 059).
         (press (or (mouse-buttonp button) (and down (not was-down))))
         (x (round (in-window-x *input*))) (y (round (in-window-y *input*)))
         (editor (tab-editor *tab*))
         (in-bar (and bar *ui* (< y (tab-bar-height)))))
    (when (and press (not (press-on-notice-p y)))
      (clear-notice))
    (cond ((/= button 1)
           (when (and editor (not (and press in-bar)) (not (seat-games *seat*)) (not (tab-help-shown-p)))
             (other-button-mouse editor press down was-down (or (/= x old-x) (/= y old-y)) x y)))
          ((and press in-bar) (bar-click x y))
          ((seat-games *seat*)
           (when press
             (let ((result (game-list-press (seat-games *seat*) x y)))
               (if (eq result :outside) (close-games-list) (games-list-result result)))))
          ((and press (tab-help-shown-p)) (toggle-tab-help))
          ((and editor (or (seat-pending *seat*) (not (eq (pointer-kind) :mouse))))
           (touch-mouse editor press down was-down x y))
          ((and press editor) (editor-press editor x y))
          ((and (not down) was-down editor) (editor-release editor x y))
          ((and down editor (or (/= x old-x) (/= y old-y))) (editor-drag editor x y)))
    (when (and editor down (editor-pressed editor))
      (widget-hold (editor-pressed editor)))
    (let ((wheel (mouse-wheel))
          (sideways (mouse-wheel-x)))
      (when (and editor (/= wheel 0)) (editor-wheel editor x y wheel))
      (when (and editor (/= sideways 0)) (editor-sideways-wheel editor x y sideways)))
    (when (or (/= x old-x) (/= y old-y) (not (eq down was-down)))
      (request-redraw))
    (track-hover editor x y)
    (setf (mouse-state-down mouse) down
          (mouse-state-button mouse) button
          (mouse-state-x mouse) x
          (mouse-state-y mouse) y)))

(defun mouse-taken-elsewhere ()
  "Something over the shell took this frame's pointer (the restart panel, for
a press on itself): note where the pointer is and whether its button is
down, so the shell does not take a press made there for one of its own when
it next looks, still held (item 189). A move or a change of the button asks
for a redraw, as in SHELL-MOUSE, for the pointer drawn."
  (let ((mouse (seat-mouse *seat*))
        (down (mouse-button 1))
        (x (round (in-window-x *input*)))
        (y (round (in-window-y *input*))))
    (unless (and (eq down (mouse-state-down mouse))
                 (= x (mouse-state-x mouse))
                 (= y (mouse-state-y mouse)))
      (request-redraw))
    (setf (mouse-state-down mouse) down
          (mouse-state-button mouse) 1
          (mouse-state-x mouse) x
          (mouse-state-y mouse) y)))

(defun track-hover (editor x y)
  "Tell EDITOR where the mouse is and note the widget under it; ask for a
redraw when its tooltip is due. A finger does not hover: where it was last
lifted shows no tooltip, only a long press does (item 092)."
  (when editor (editor-hover editor x y))
  (let ((widget (and editor (editor-widget-at editor x y)))
        (hover (seat-hover *seat*)))
    (cond ((not (eq widget (hover-widget hover)))
           (setf (seat-hover *seat*) (make-hover :widget widget :since (get-internal-real-time)))
           (when (hover-shown hover) (request-redraw)))
          ((and widget (not (hover-shown hover)) (widget-tooltip widget) (tooltip-due-p (hover-since hover))
                (not (eq (pointer-kind) :touch)))
           (setf (hover-shown hover) t)
           (request-redraw)))))

(defun tooltip-due-p (since)
  (> (- (get-internal-real-time) since) (* *tooltip-delay* internal-time-units-per-second)))

(defun draw-hover-tooltip ()
  (let* ((hover (seat-hover *seat*))
         (widget (hover-widget hover)))
    (when (and (hover-shown hover) widget (widget-tooltip widget))
      (draw-tooltip (widget-tooltip widget)
                    (round (in-window-x *input*)) (round (in-window-y *input*))))))

(defun editor-event (editor event)
  "Typed text, undo and redo, or a key for EDITOR. A ? the editor does not
type shows or hides its key help."
  (let ((text (key-event-text event))
        (focus (editor-focus editor)))
    (cond ((and (number-field-p focus) (number-field-typing focus))
           (field-typing-key focus event))
          (text (or (editor-text editor text)
                    (and (string= text "?") (toggle-editor-help editor))))
          ((editor-undo-key editor event))
          (t (editor-key editor event)))))

(defun connect-key-buttons (editor buttons)
  "Make each of BUTTONS give EDITOR its key, as the keyboard would (item 090)."
  (dolist (button buttons)
    (let ((button button))
      (setf (button-action button) (lambda () (editor-event editor (key-button-event button)))))))

(defun switch-tab-key (event)
  "F1-F7 show their tab; true if EVENT was one of them."
  (let ((tab (tab-for-key event)))
    (when tab (show-tab tab) t)))

(defun shell-keys (events)
  "Give EVENTS to the current tab; F1-F7 switch tabs."
  (when (and events (notice))
    (setf (seat-notice *seat*) nil)
    (request-redraw))
  (let ((rest (remove-if #'switch-tab-key events)))
    (loop while rest
          do (cond ((chord-p (first rest) '(:ctrl :o)) (toggle-games-list) (pop rest))
                   ((help-key-p (first rest)) (toggle-tab-help) (pop rest))
                   ((seat-games *seat*) (games-list-event (pop rest)))
                   ((eq *tab* :console)
                    (let ((stop (position-if (lambda (event) (or (chord-p event '(:ctrl :o)) (help-key-p event)))
                                             rest)))
                      (handle-console-keys *console* :events (subseq rest 0 stop))
                      (setf rest (and stop (nthcdr stop rest)))))
                   (t (editor-event (tab-editor *tab*) (pop rest)))))))

(defun help-key-p (event)
  "F12, which shows the tab's keys in every tab, also where ? is typed (item 130)."
  (and (eq (key-event-key event) :f12) (null (key-event-modifiers event))))

(defun handle-shell-input (events)
  "The console's and editors' share of this frame's EVENTS, and the mouse."
  (expire-notice)
  (shell-keys events)
  (when *ui* (shell-mouse))
  (unless (eq *tab* :console)
    (editor-update (tab-editor *tab*))))
