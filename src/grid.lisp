(in-package #:clonsol.shell)

;;; Editing a grid of cells (design.md, "Editors"; backlog item 163): what
;;; the sprite editor (a grid of pixels) and the map editor (a grid of
;;; tiles) share. A grid is built once per stroke or command, not per cell:
;;; the array the editor shows, the arrays an edit writes to (the game's and
;;; the open cart's), and the rectangle edits stay inside. Undo keeps only
;;; the rectangle a change touched, before and after (item 162).

;;; Selections: a rectangle of cells.

(defstruct selection x y width height)

(defun corners-selection (x0 y0 x1 y1)
  "The selection from corner X0, Y0 to corner X1, Y1 (in either order), both inside it."
  (multiple-value-bind (left top right bottom) (sorted-rect x0 y0 x1 y1)
    (make-selection :x left :y top :width (1+ (- right left)) :height (1+ (- bottom top)))))

(defun selection-inside-p (selection x y)
  "True if cell X, Y is in SELECTION."
  (and (<= (selection-x selection) x (+ (selection-x selection) (selection-width selection) -1))
       (<= (selection-y selection) y (+ (selection-y selection) (selection-height selection) -1))))

;;; The grid.

(defstruct (grid (:constructor %make-grid))
  shown                                 ; the array the editor shows, row by row
  targets                               ; the arrays an edit writes to, each once
  width height                          ; of the whole grid, in cells
  clip)                                 ; the SELECTION edits stay inside

(defun edited-arrays (game cart)
  "GAME, the array the game uses, and CART, the open cart's own or nil: the
arrays an edit writes to, each once, so a running game shows it at once."
  (if (and cart (not (eq cart game))) (list game cart) (list game)))

(defun make-grid (shown targets width &optional clip)
  "A grid WIDTH cells wide over the array SHOWN, whose edits go to every
array of TARGETS (which holds SHOWN) and, with CLIP, a selection, stay
inside it."
  (let ((height (floor (length shown) width)))
    (%make-grid :shown shown :targets targets :width width :height height
                :clip (or clip (make-selection :x 0 :y 0 :width width :height height)))))

(defun grid-on-p (grid x y)
  "True if X, Y is a cell of GRID."
  (and (< -1 x (grid-width grid)) (< -1 y (grid-height grid))))

(defun grid-inside-p (grid x y)
  "True if X, Y is a cell of GRID that edits may change."
  (and (grid-on-p grid x y) (selection-inside-p (grid-clip grid) x y)))

(defun grid-ref (grid x y)
  "The value of cell X, Y as GRID shows it, or 0 off the grid."
  (if (grid-on-p grid x y)
      (aref (grid-shown grid) (+ x (* y (grid-width grid))))
      0))

(defun grid-put (grid x y value)
  "Set cell X, Y to VALUE in every array GRID writes to, if edits may change it."
  (when (grid-inside-p grid x y)
    (let ((index (+ x (* y (grid-width grid)))))
      (dolist (target (grid-targets grid))
        (setf (aref target index) value)))))

(defun map-line-points (function x0 y0 x1 y1)
  "Call FUNCTION with each point of the line from X0, Y0 to X1, Y1."
  (let* ((dx (max (- x1 x0) (- x0 x1))) (sx (if (< x0 x1) 1 -1))
         (dy (min (- y1 y0) (- y0 y1))) (sy (if (< y0 y1) 1 -1))
         (err (+ dx dy)))
    (loop (funcall function x0 y0)
          (when (and (= x0 x1) (= y0 y1)) (return))
          (let ((e2 (* 2 err)))
            (when (>= e2 dy) (incf err dy) (incf x0 sx))
            (when (<= e2 dx) (incf err dx) (incf y0 sy))))))

(defun grid-line (grid x0 y0 x1 y1 value)
  "VALUE on every cell of the line from X0, Y0 to X1, Y1, so a fast stroke has no gaps."
  (map-line-points (lambda (x y) (grid-put grid x y value)) x0 y0 x1 y1))

(defun grid-fill (grid x y value)
  "Flood fill from X, Y with VALUE over the cells of the value there, as
far as edits may go."
  (let ((target (grid-ref grid x y)))
    (unless (or (= target value) (not (grid-inside-p grid x y)))
      (let ((stack (list (cons x y))))
        (loop while stack
              do (destructuring-bind (px . py) (pop stack)
                   (when (and (grid-inside-p grid px py) (= target (grid-ref grid px py)))
                     (grid-put grid px py value)
                     (push (cons (1+ px) py) stack) (push (cons (1- px) py) stack)
                     (push (cons px (1+ py)) stack) (push (cons px (1- py)) stack))))))))

(defun grid-copy (grid selection)
  "The cells of SELECTION as a 2D array (rows, columns); 0 off the grid."
  (let ((cells (make-array (list (selection-height selection) (selection-width selection)))))
    (dotimes (row (selection-height selection) cells)
      (dotimes (column (selection-width selection))
        (setf (aref cells row column)
              (grid-ref grid (+ column (selection-x selection)) (+ row (selection-y selection))))))))

(defun grid-paste (grid cells x y)
  "Put CELLS (rows, columns) with their top-left at X, Y, as far as edits may go."
  (destructuring-bind (rows columns) (array-dimensions cells)
    (dotimes (row rows)
      (dotimes (column columns)
        (grid-put grid (+ x column) (+ y row) (aref cells row column))))))

(defun grid-clear (grid selection)
  "0 on the cells of SELECTION, as far as edits may go."
  (loop for y from (selection-y selection) repeat (selection-height selection)
        do (loop for x from (selection-x selection) repeat (selection-width selection)
                 do (grid-put grid x y 0))))

;;; Undo: a patch is a rectangle of cells and what they held.

(defstruct patch x y width height cells) ; CELLS row by row

(defun grid-snapshot (grid)
  "A patch of the whole of GRID as it is shown."
  (make-patch :x 0 :y 0 :width (grid-width grid) :height (grid-height grid)
              :cells (copy-seq (grid-shown grid))))

(defun grid-restore (grid patch)
  "Make the cells under PATCH hold what it holds, writing each that differs
from the shown array to every array GRID writes to; the game keeps its own
changes elsewhere."
  (let ((shown (grid-shown grid)) (cells (patch-cells patch)) (width (patch-width patch)))
    (dotimes (row (patch-height patch))
      (dotimes (column width)
        (let ((value (aref cells (+ column (* row width))))
              (index (+ (patch-x patch) column (* (+ (patch-y patch) row) (grid-width grid)))))
          (unless (= value (aref shown index))
            (dolist (target (grid-targets grid)) (setf (aref target index) value))))))
    (request-redraw)))

(defun sub-patch (patch x y width height)
  "The part of PATCH, a patch of a whole grid, from X, Y, WIDTH by HEIGHT."
  (let ((cells (make-array (* width height) :element-type (array-element-type (patch-cells patch)))))
    (dotimes (row height)
      (replace cells (patch-cells patch) :start1 (* row width) :end1 (* (1+ row) width)
                                         :start2 (+ x (* (+ y row) (patch-width patch)))))
    (make-patch :x x :y y :width width :height height :cells cells)))

(defun changed-patches (before after)
  "Of BEFORE and AFTER, patches of a whole grid, the parts within the
smallest rectangle around the cells that differ, as two values (both empty
if none does)."
  (let ((width (patch-width before)) (left nil) (top nil) (right 0) (bottom 0))
    (dotimes (index (length (patch-cells before)))
      (unless (= (aref (patch-cells before) index) (aref (patch-cells after) index))
        (multiple-value-bind (y x) (floor index width)
          (setf left (min x (or left x)) top (or top y) right (max right x) bottom y))))
    (if left
        (values (sub-patch before left top (1+ (- right left)) (1+ (- bottom top)))
                (sub-patch after left top (1+ (- right left)) (1+ (- bottom top))))
        (values (sub-patch before 0 0 0 0) (sub-patch after 0 0 0 0)))))

(defun grid-keeper (make-grid)
  "The functions HOLD-CHANGES takes for the grid MAKE-GRID makes when
called, as three values: take, restore and compact. The grid is made again
at each undo and redo, so they write to the arrays edited then."
  (values (lambda () (grid-snapshot (funcall make-grid)))
          (lambda (patch) (grid-restore (funcall make-grid) patch))
          #'changed-patches))

(defun hold-grid-changes (stack make-grid)
  "Hold the changes a stroke makes to the grid MAKE-GRID makes, to perform
them as one change when it ends (FINISH-HELD); undo keeps only the
rectangle the stroke changed."
  (multiple-value-bind (take restore compact) (grid-keeper make-grid)
    (hold-changes stack take restore :compact compact)))

(defun grid-change (stack label make-grid function)
  "Call FUNCTION, which changes the grid MAKE-GRID makes, and perform what
it changed as one change called LABEL."
  (multiple-value-bind (take restore compact) (grid-keeper make-grid)
    (perform-changes stack label take restore function :compact compact)))

;;; Tools: a button for each, the one in use drawn chosen (item 135), and a
;;; plain key for each.

(defun tool-message (tool)
  "The message key that names TOOL: TOOL-PENCIL and so on."
  (intern (format nil "TOOL-~A" tool) :keyword))

(defun make-tool-buttons (tools keys choose icons)
  "A button for each of TOOLS, with its icon of ICONS, whose tooltip names it
and its key in KEYS ((key . tool) ...); a press calls CHOOSE with the tool."
  (loop for tool in tools
        for icon in icons
        collect (let ((tool tool)
                      (name (msg (tool-message tool))))
                  (make-button :label name :icon icon
                               :tooltip (msg :tool-tooltip name (string-downcase (car (rassoc tool keys))))
                               :action (lambda () (funcall choose tool))))))

(defun show-tool (buttons tools tool)
  "Draw the button of TOOL, of the BUTTONS for TOOLS, as the one chosen."
  (choose-button buttons (position tool tools)))

(defun tool-key (event keys)
  "The tool of KEYS ((key . tool) ...) a plain key EVENT chooses, or nil."
  (and (null (key-event-modifiers event))
       (cdr (assoc (key-event-key event) keys))))

;;; Strokes: a press on the grid begins one (each editor's WIDGET-PRESS on
;;; its view of the grid), drags continue it, and the release ends it as one
;;; change, wherever the pointer then is.

(defstruct (stroke (:constructor make-stroke (mode held x0 y0 &aux (last-x x0) (last-y y0))))
  mode                                  ; what the stroke does: a tool, or the editor's own
  held                                  ; the changes held (HOLD-GRID-CHANGES), or nil if it changes nothing
  x0 y0                                 ; where it began
  last-x last-y)                        ; where it was last

(defclass grid-editor (editor)
  ((stroke :initform nil :accessor editor-stroke))
  (:documentation "An editor of a grid of cells, with strokes on it."))

(defgeneric stroke-drag (editor x y)
  (:documentation "A drag to window pixel X, Y while EDITOR's stroke goes on."))

(defgeneric stroke-end (editor stroke)
  (:documentation "STROKE, EDITOR's, ended: perform what it held as one change.")
  (:method ((editor grid-editor) stroke)
    (let ((held (stroke-held stroke)))
      (when held (finish-held held (msg (tool-message (stroke-mode stroke))))))))

(defun finish-stroke (editor)
  "End EDITOR's stroke."
  (let ((stroke (editor-stroke editor)))
    (setf (editor-stroke editor) nil)
    (stroke-end editor stroke)))

(defstruct (grid-view (:include content-area))
  "Where a grid editor shows its grid, which strokes are drawn on (item 161).")

(defmethod widget-drag ((view grid-view) x y)
  (let ((editor (content-area-editor view)))
    (when (editor-stroke editor)
      (stroke-drag editor x y))))

(defmethod widget-release ((view grid-view) x y)
  (declare (ignore x y))
  (let ((editor (content-area-editor view)))
    (when (editor-stroke editor)
      (finish-stroke editor))))

;;; What both editors lay out the same way: the strip of tools, and the
;;; sheet of sprites under its heading.

(defun place-strip (editor tools actions x y height)
  "Place TOOLS, and under them ACTIONS, what acts at once, in a strip at X, Y as
high as HEIGHT, in as many columns as they need; return its width."
  (let* ((gap (editor-gap))
         (step (+ 2 (icon-button-size)))
         (rows (max 1 (floor (- height (* 3 gap)) step)))
         (columns (loop for n from 1 to (length tools)
                        when (<= (+ (ceiling (length tools) n) (ceiling (length actions) n)) rows) return n
                        finally (return (length tools))))
         (width (+ gap gap (* columns step) -2)))
    (add-panel editor x y width height)
    (place-icons actions (+ x gap) (+ gap (place-icons tools (+ x gap) (+ y gap) columns)) columns)
    width))

(defun smallest-sheet-width ()
  "The width of a panel whose sheet has sprites large enough to choose among."
  (+ (* +sheet-sprites+ 20 (pixel-scale)) (picker-bar-width) (* 2 (editor-gap))))

(defun place-sheet (heading picker x y width height)
  "Place PICKER, the sheet, in a panel at X, Y of WIDTH and at most HEIGHT: as wide as
the panel, or a little narrower where the whole sheet then shows. Its
HEADING is left out where there is little room. Return the height the panel
needs."
  (let* ((gap (editor-gap))
         (line (if (> height (* 12 (ui-line-height *ui*))) (row-height) 0))
         (room (max 1 (- height gap gap line)))
         (widest (max 1 (- width gap gap)))
         (whole (+ (* +sheet-sprites+ (floor room +sheet-sprites+)) (picker-bar-width)))
         (across (if (<= (* 3/5 widest) whole widest) whole widest))
         (used (picker-height-for across room)))
    (place heading (+ x gap) (+ y gap) widest line)
    (place picker (+ x gap) (+ y gap line) across (min room used))
    ;; Fewer rows may now show; keep the view within the sheet.
    (scroll-picker picker (sprite-picker-scroll picker))
    (min height (+ used line gap gap))))
