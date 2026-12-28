(in-package #:clonsol.editors)

;;; The sprite editor (design.md, "Editors"): a zoomed view of one sprite or
;;; a block of sprites, tools to draw in it, the palette, the sprite's flags
;;; and the sheet as a picker. Edits go to the open cart's sheet and to the
;;; sheet the game draws from, so a running game shows them at once.

;;; The sheet as a grid of pixels (grid.lisp), and the flags.

(defun edited-flags ()
  (edited-arrays *sprite-flags* (and *cart* (cart-flags *cart*))))

;;; The area being edited: sprite N and the block of SIZE by SIZE sprites from it.

(defstruct area x y size)          ; in sheet pixels: left, top and width = height

(defun sprite-area (sprite block)
  (multiple-value-bind (x y) (sprite-origin sprite)
    (make-area :x x :y y :size (min (* 8 block) (- +sheet-size+ (max x y))))))

(defun in-area-p (area x y)
  (and (<= (area-x area) x (+ (area-x area) (area-size area) -1))
       (<= (area-y area) y (+ (area-y area) (area-size area) -1))))

(defun area-selection (area)
  (make-selection :x (area-x area) :y (area-y area) :width (area-size area) :height (area-size area)))

(defun sheet-grid (&optional area)
  "The sheet as a grid of pixels: edits go to the sheet the game draws from
and the open cart's, so a running game shows them at once, and stay inside
AREA if it is given."
  (make-grid (shown-sheet) (edited-arrays *sheet* (and *cart* (cart-sheet *cart*))) +sheet-size+
             (and area (area-selection area))))

;;; Tools, as functions on the sheet's grid, which keeps them in the area.

(defun tool-rectangle (grid x0 y0 x1 y1 colour &key fill)
  (multiple-value-bind (left top right bottom) (sorted-rect x0 y0 x1 y1)
    (loop for y from top to bottom
          do (loop for x from left to right
                   when (or fill (= y top) (= y bottom) (= x left) (= x right))
                     do (grid-put grid x y colour)))))

(defun tool-circle (grid cx cy x y colour &key fill)
  "A circle around CX, CY through X, Y; with FILL, filled (item 138)."
  (let ((r (round (sqrt (+ (expt (- x cx) 2) (expt (- y cy) 2))))))
    (do-circle-octant (dx dy r)
      (if fill
          (progn (circle-span grid cx (+ cy dy) dx colour) (circle-span grid cx (- cy dy) dx colour)
                 (circle-span grid cx (+ cy dx) dy colour) (circle-span grid cx (- cy dx) dy colour))
          (progn (mirrored-points grid cx cy dx dy colour)
                 (mirrored-points grid cx cy dy dx colour))))))

(defun circle-span (grid cx y half colour)
  "The pixels of row Y from HALF left of CX to HALF right of it."
  (loop for x from (- cx half) to (+ cx half)
        do (grid-put grid x y colour)))

(defun mirrored-points (grid cx cy px py colour)
  "The four points PX, PY away from CX, CY in each direction."
  (grid-put grid (+ cx px) (+ cy py) colour)
  (grid-put grid (- cx px) (+ cy py) colour)
  (grid-put grid (+ cx px) (- cy py) colour)
  (grid-put grid (- cx px) (- cy py) colour))

(defun sheet-colour (x y)
  (aref (shown-sheet) (+ x (* y +sheet-size+))))

(defun sprite-flag (sprite flag)
  "True if FLAG of SPRITE is set in the flags the editors show."
  (logbitp flag (aref (shown-flags) sprite)))

;;; Selections: a rectangle of the area; copy, paste, flip, rotate, shift.

(defun clip-selection (area selection)
  "The part of SELECTION inside AREA (item 064), or nil if none of it is."
  (let ((left (max (area-x area) (selection-x selection)))
        (top (max (area-y area) (selection-y selection)))
        (right (min (+ (area-x area) (area-size area)) (+ (selection-x selection) (selection-width selection))))
        (bottom (min (+ (area-y area) (area-size area)) (+ (selection-y selection) (selection-height selection)))))
    (when (and (< left right) (< top bottom))
      (make-selection :x left :y top :width (- right left) :height (- bottom top)))))

(defun clamp-selection-corner (area selection x y)
  "X, Y moved so that SELECTION, with its corner there, stays inside AREA (item 064)."
  (flet ((limit (value start length)
           (max start (min value (- (+ start (area-size area)) length)))))
    (values (limit x (area-x area) (selection-width selection))
            (limit y (area-y area) (selection-height selection)))))

(defun copy-region (selection)
  "The pixels of SELECTION as a 2D array (rows, columns); 0 off the sheet."
  (grid-copy (sheet-grid) selection))

(defun transform-region (area selection function)
  "Replace SELECTION's pixels with FUNCTION of them (a 2D array to a 2D array)."
  (grid-paste (sheet-grid area) (funcall function (copy-region selection))
              (selection-x selection) (selection-y selection)))

(defun mirror (pixels &key horizontal)
  (destructuring-bind (rows columns) (array-dimensions pixels)
    (let ((result (make-array (list rows columns))))
      (dotimes (row rows result)
        (dotimes (column columns)
          (setf (aref result row column) (mirrored-pixel pixels row column horizontal)))))))

(defun mirrored-pixel (pixels row column horizontal)
  "The pixel that lands at ROW, COLUMN when PIXELS are mirrored."
  (destructuring-bind (rows columns) (array-dimensions pixels)
    (if horizontal
        (aref pixels row (- columns column 1))
        (aref pixels (- rows row 1) column))))

(defun rotate-clockwise (pixels)
  "PIXELS turned a quarter clockwise (square selections keep their size)."
  (destructuring-bind (rows columns) (array-dimensions pixels)
    (let ((result (make-array (list columns rows))))
      (dotimes (row rows result)
        (dotimes (column columns)
          (setf (aref result column (- rows row 1)) (aref pixels row column)))))))

(defun shift-pixels (pixels dx dy)
  "PIXELS moved DX right and DY down, wrapping around."
  (destructuring-bind (rows columns) (array-dimensions pixels)
    (let ((result (make-array (list rows columns))))
      (dotimes (row rows result)
        (dotimes (column columns)
          (let ((to-row (mod (+ row dy) rows))
                (to-column (mod (+ column dx) columns)))
            (setf (aref result to-row to-column) (aref pixels row column))))))))

;;; The editor.

(defparameter *sprite-tools* '(:pencil :fill :line :rectangle :circle :picker :select))

(defparameter *sprite-tool-keys*
  '((:p . :pencil) (:f . :fill) (:l . :line) (:r . :rectangle) (:c . :circle)
    (:i . :picker) (:s . :select)))

(defparameter *sprite-key-buttons*
  '((:sprite-button-flip-h :h :flip-h) (:sprite-button-flip-v :v :flip-v) (:sprite-button-turn :t :turn)
    (:sprite-button-copy (:ctrl :c) :copy) (:sprite-button-cut (:ctrl :x) :cut)
    (:sprite-button-paste (:ctrl :v) :paste) (:sprite-button-empty :delete :empty))
  "The buttons under the tools that do what a key does (item 138): a message
key for the label, whose name with -TOOLTIP is the tooltip's, the key and the icon.")

;;; The canvas (item 161): the area zoomed, where the tools draw.

(defstruct (sprite-canvas (:include grid-view))
  (zoom 1))                             ; window pixels to a sheet pixel

;;; The sprite beside itself, and the flags' buttons.

(defstruct (sprite-tiles (:include widget))
  (editor nil))

(defstruct (sprite-flag-toggle (:include toggle))
  (flag 0))

(defclass sprite-editor (grid-editor)
  ((sprite :initform 1 :accessor editor-sprite)
   (block :initform 1 :accessor editor-block)
   (colour :initform 7 :accessor editor-colour)
   (tool :initform :pencil :accessor editor-tool)
   (selection :initform nil :accessor editor-selection)
   (clipboard :initform nil :accessor editor-clipboard)
   (pasting :initform nil :accessor editor-pasting)          ; true: the clipboard follows the pointer (item 138)
   (canvas :initform (make-sprite-canvas) :reader editor-canvas)
   (palette :initform (make-palette-picker :columns 8) :reader editor-palette)
   (picker :initform (make-sprite-picker :selected 1) :reader editor-picker)
   (block-field :initform (make-number-field :label (msg :block-label) :value 1 :minimum 1 :maximum 4
                                             :tooltip (msg :block-tooltip))
                :reader editor-block-field)
   (tool-buttons :initform '() :accessor editor-tool-buttons)
   (grid :initform (make-toggle :label (msg :grid-label) :value t :tooltip (msg :pixel-grid-tooltip))
         :reader editor-grid-toggle)
   (pixel-hover :initform nil :accessor pixel-hover)        ; (x y), the sheet pixel under the pointer
   (fill-toggle :initform (make-toggle :label (msg :filled-label) :tooltip (msg :filled-tooltip))
                :reader editor-fill-toggle)
   (key-buttons :reader sprite-key-buttons
                :initform (loop for (label key icon) in *sprite-key-buttons*
                                collect (make-key-button :label (msg label) :key key :icon icon
                                                         :tooltip (msg (intern (format nil "~A-TOOLTIP" label)
                                                                               :keyword)))))
   (flag-toggles :initform '() :accessor editor-flag-toggles)
   (flags-heading :initform (make-heading :label (msg :flags-label)) :reader flags-heading)
   (sheet-heading :initform (make-heading :label (msg :sheet-label)) :reader sheet-heading)
   (tiles-heading :initform (make-heading :label (msg :tiles-label)) :reader tiles-heading)
   (tiles :initform (make-sprite-tiles :tooltip (msg :tiles-tooltip)) :reader sprite-tiles)))

(defun sprite-headings (editor)
  (list (flags-heading editor) (sheet-heading editor) (tiles-heading editor)))

(defun editor-area (editor)
  (sprite-area (editor-sprite editor) (editor-block editor)))

;;; The canvas: its rectangle, and what is under the pointer.

(defmethod editor-areas ((editor sprite-editor))
  (list (editor-canvas editor)))

(defun canvas-rect (editor)
  "The canvas's left, top and zoom."
  (let ((canvas (editor-canvas editor)))
    (list (widget-x canvas) (widget-y canvas) (sprite-canvas-zoom canvas))))

(defun (setf canvas-rect) (rect editor)
  "Place the canvas at RECT's left and top, as large as the area at RECT's zoom."
  (destructuring-bind (left top zoom) rect
    (let ((canvas (editor-canvas editor))
          (side (* zoom (area-size (editor-area editor)))))
      (setf (sprite-canvas-zoom canvas) zoom)
      (place canvas left top side side)))
  rect)

(defun sprite-hover (editor)
  "What is under the pointer: (:pixel x y) on the canvas, (:sprite n) on the picker, or nil."
  (let ((pixel (pixel-hover editor))
        (sprite (sprite-picker-hover (editor-picker editor))))
    (cond (pixel (cons :pixel pixel))
          (sprite (list :sprite sprite)))))

(defun select-sprite (editor sprite)
  "Edit SPRITE; the picker scrolls to it and marks it (item 158)."
  (setf (editor-sprite editor) (mod sprite 256)
        (editor-selection editor) nil)
  (show-sprite (editor-picker editor) sprite)
  (sync-flag-toggles editor)
  (request-redraw))

(defun set-block (editor block)
  "Edit BLOCK by BLOCK sprites; the picker's frame covers them (item 137)."
  (setf (editor-block editor) block
        (editor-selection editor) nil)
  (set-picker-span (editor-picker editor) block block))

(defun sync-flag-toggles (editor)
  (loop for toggle in (editor-flag-toggles editor)
        for flag from 0
        do (setf (toggle-value toggle) (sprite-flag (editor-sprite editor) flag))))

(defmethod initialize-instance :after ((editor sprite-editor) &key)
  (let ((editor editor))
    (setf (palette-picker-on-change (editor-palette editor))
          (lambda (colour) (setf (editor-colour editor) colour))
          (sprite-picker-on-change (editor-picker editor))
          (lambda (sprite) (select-sprite editor sprite))
          (number-field-on-change (editor-block-field editor))
          (lambda (block) (set-block editor block))
          (editor-tool-buttons editor)
          (make-tool-buttons *sprite-tools* *sprite-tool-keys* (lambda (tool) (choose-sprite-tool editor tool)) *sprite-tools*)
          (editor-flag-toggles editor) (make-flag-toggles editor))
    (setf (sprite-tiles-editor (sprite-tiles editor)) editor)
    (connect-key-buttons editor (sprite-key-buttons editor))
    (setf (key-button-active (find '(:ctrl :v) (sprite-key-buttons editor) :key #'key-button-key :test #'equal))
          (lambda () (editor-clipboard editor)))
    (sync-flag-toggles editor)))

(defun choose-sprite-tool (editor tool)
  "Draw with TOOL from now on; a paste waiting to be put down is dropped."
  (setf (editor-tool editor) tool
        (editor-pasting editor) nil)
  (request-redraw))

(defun make-flag-toggles (editor)
  (loop for flag below 8
        collect (let ((flag flag))
                  (make-sprite-flag-toggle :flag flag :label (princ-to-string flag)
                               :tooltip (msg :flag-tooltip flag)
                               :on-change (lambda (value) (set-flag editor flag value))))))

;;; Changes, each undoable.

(defun change-sheet (editor label function)
  "Run FUNCTION, which changes the sheet, as one undoable change called LABEL."
  (grid-change (editor-undo editor) label #'sheet-grid function))

(defun set-flag (editor flag value)
  (let ((sprite (editor-sprite editor))
        (before (sprite-flag (editor-sprite editor) flag)))
    (flet ((store (v) (dolist (flags (edited-flags))
                        (let ((*sprite-flags* flags)) (fset sprite flag v)))
                 (sync-flag-toggles editor)))
      (perform (editor-undo editor) (msg :change-flag)
               (lambda () (store value)) (lambda () (store before))))))

(defun apply-tool (editor tool x0 y0 x1 y1)
  "Use TOOL from sheet pixel X0, Y0 to X1, Y1 (the press and the current point)."
  (let ((grid (sheet-grid (editor-area editor))) (colour (editor-colour editor)))
    (ecase tool
      ((:pencil :line) (grid-line grid x0 y0 x1 y1 colour))
      (:rectangle (tool-rectangle grid x0 y0 x1 y1 colour :fill (filled-p editor)))
      (:circle (tool-circle grid x0 y0 x1 y1 colour :fill (filled-p editor)))
      (:fill (grid-fill grid x1 y1 colour))
      (:picker (pick-colour (editor-palette editor) (sheet-colour x1 y1)))
      (:select (select-region editor x0 y0 x1 y1)))))


(defun filled-p (editor)
  "True if rectangles and circles are filled: with \"Fylt\" on, or Shift held (item 138)."
  (or (toggle-value (editor-fill-toggle editor)) (shift-held-p)))

(defun select-region (editor x0 y0 x1 y1)
  (setf (editor-selection editor)
        (clip-selection (editor-area editor) (corners-selection x0 y0 x1 y1))))

(defun target-selection (editor)
  "The selection inside the area, or the whole area when nothing is selected."
  (let ((area (editor-area editor)))
    (or (and (editor-selection editor) (clip-selection area (editor-selection editor)))
        (area-selection area))))

(defun sheet-and-selection-keeper (editor)
  "As GRID-KEEPER, for the sheet and EDITOR's selection together, so that
undoing a change puts the selection back too (item 064)."
  (multiple-value-bind (take-sheet restore-sheet compact-sheet) (grid-keeper #'sheet-grid)
    (values (lambda ()
              (let ((selection (editor-selection editor)))
                (cons (funcall take-sheet) (and selection (copy-selection selection)))))
            (lambda (state)
              (destructuring-bind (sheet . selection) state
                (funcall restore-sheet sheet)
                (setf (editor-selection editor) (and selection (copy-selection selection)))))
            (lambda (before after)
              (multiple-value-bind (sheet-before sheet-after) (funcall compact-sheet (car before) (car after))
                (values (cons sheet-before (cdr before)) (cons sheet-after (cdr after))))))))

(defun change-sheet-and-selection (editor label function)
  "Run FUNCTION, which changes the sheet and the selection, as one undoable
change that also puts the selection back (item 064)."
  (multiple-value-bind (take restore compact) (sheet-and-selection-keeper editor)
    (perform-changes (editor-undo editor) label take restore function :compact compact)))

(defun transform (editor label function)
  (change-sheet editor label
                (lambda () (transform-region (editor-area editor) (target-selection editor) function))))

(defun rotate-selection (editor)
  "Turn the selection a quarter clockwise about its corner; a selection
that is not square takes its new shape, cut to the area (item 064)."
  (let* ((area (editor-area editor))
         (selection (target-selection editor))
         (pixels (rotate-clockwise (copy-region selection))))
    (change-sheet-and-selection
     editor (msg :change-rotate)
     (lambda ()
       (let ((grid (sheet-grid area)))
         (grid-clear grid selection)
         (grid-paste grid pixels (selection-x selection) (selection-y selection)))
       (when (editor-selection editor)
         (setf (editor-selection editor)
               (clip-selection area (make-selection :x (selection-x selection) :y (selection-y selection)
                                                    :width (selection-height selection)
                                                    :height (selection-width selection)))))))))

(defun copy-to-clipboard (editor)
  (setf (editor-clipboard editor) (copy-region (target-selection editor))))

(defun paste-clipboard (editor &optional x y)
  "Paste at X, Y in sheet pixels, or at the selection's (or the area's) corner."
  (let ((pixels (editor-clipboard editor))
        (target (target-selection editor)))
    (when pixels
      (let ((x (or x (selection-x target)))
            (y (or y (selection-y target)))
            (area (editor-area editor)))
        (change-sheet editor (msg :change-paste)
                      (lambda () (grid-paste (sheet-grid area) pixels x y)))))))

(defun paste-key (editor)
  "Ctrl-V: with a selection, paste at its corner; without one, the copied
pixels follow the pointer until a press puts them down (item 138)."
  (cond ((null (editor-clipboard editor)) nil)
        ((editor-selection editor) (paste-clipboard editor))
        (t (setf (editor-pasting editor) t) (request-redraw))))

(defun empty-selection (editor label)
  "Colour 0 over the selection, or over the whole area when nothing is
selected, as one change called LABEL (item 138)."
  (let ((area (editor-area editor))
        (target (target-selection editor)))
    (change-sheet editor label (lambda () (grid-clear (sheet-grid area) target)))))

(defun cut-to-clipboard (editor)
  (copy-to-clipboard editor)
  (empty-selection editor (msg :change-cut)))

(defun place-selection-at (editor x y)
  "Move the selected pixels so their corner is at X, Y, leaving colour 0
behind; the selection stays inside the area (item 064)."
  (let* ((selection (target-selection editor))
         (pixels (copy-region selection))
         (area (editor-area editor)))
    (multiple-value-bind (x y) (clamp-selection-corner area selection x y)
      (let ((grid (sheet-grid area)))
        (grid-clear grid selection)
        (grid-paste grid pixels x y))
      (setf (editor-selection editor)
            (make-selection :x x :y y :width (selection-width selection)
                            :height (selection-height selection))))))

(defun move-selection-to (editor x y)
  "PLACE-SELECTION-AT as one undoable change."
  (change-sheet-and-selection editor (msg :change-move) (lambda () (place-selection-at editor x y))))

;;; Layout and drawing.

;;; The editor stands on panels: a strip of tools, the canvas with its
;;; options over it, the colours and flags, and the sheet. Where they go
;;; depends on the window's shape: beside each other where it is wide, and on
;;; a phone held on its end under each other, the canvas over the whole width.

(defun swatch-pixels (width)
  "The height of a colour's square, eight of them in WIDTH pixels: as high as
it is wide up to two lines, and never lower than a row, for the finger."
  (max (row-height) (min (floor (1- width) 8) (* 2 (ui-line-height *ui*)))))

(defun colours-height (width)
  "The height of the colours and the flags in WIDTH pixels."
  (+ (* 2 (swatch-pixels width)) 1 (editor-gap) (row-height)))

(defun place-colours (editor x y width &optional (swatch (swatch-pixels width)))
  "Place the palette, eight colours a row in WIDTH pixels and each SWATCH
high, at X, Y and the flags under it."
  (let* ((used (1+ (* 8 (floor (1- width) 8))))
         (top (+ y (* 2 swatch) 1 (editor-gap)))
         (label (floor used 6))
         (step (floor (- used label) 8)))
    (place (editor-palette editor) x y used (1+ (* 2 swatch)))
    (place (flags-heading editor) x top label (row-height))
    (loop for toggle in (editor-flag-toggles editor)
          for left from (+ x label) by (max 1 step)
          do (place toggle left top (max 1 (- step 2)) (row-height)))))

(defun place-canvas (editor x y side)
  "Place the canvas at X, Y in a square of SIDE pixels, with its options in a
row over it; return the height of the panel they need."
  (let* ((gap (editor-gap))
         (row (row-height))
         (size (area-size (editor-area editor)))
         (zoom (max 1 (floor side size)))
         (rest (floor (- side (* zoom size)) 2))
         (height (+ side row (* 3 gap)))
         (cell (min (ui-cell-width *ui*) (floor side 40))))
    (loop with left = (+ x gap)
          for (widget cells) in (list (list (editor-block-field editor) 14) (list (editor-grid-toggle editor) 13)
                                      (list (editor-fill-toggle editor) 10))
          do (place widget left (+ y gap) (* cells cell) row)
             (incf left (+ cell (* cells cell))))
    (setf (canvas-rect editor) (list (+ x gap (max 0 rest)) (+ y gap row gap) zoom))
    height))

(defun place-tiles (editor x y width height)
  "Place the picture of the sprite beside itself in WIDTH by HEIGHT pixels at
X, Y, under its heading, as large as a whole zoom allows; take it away where
there is no room for it."
  (let* ((line (row-height))
         (size (* 3 (area-size (editor-area editor))))
         (zoom (floor (min width (- height line)) size))
         (side (* zoom size)))
    (if (and (plusp zoom) (>= width (label-pixels (heading-label (tiles-heading editor)))))
        (progn (place (tiles-heading editor) x y width line)
               (place (sprite-tiles editor) x (+ y line) side side))
        (progn (place (tiles-heading editor) x y 0 0)
               (place (sprite-tiles editor) x y 0 0)))))

(defun lay-out-wide (editor x y width height)
  "The tools at the left, the canvas, and at the right the sheet. The colours
go under the canvas, which is then as large as that leaves it, or in a low
window over the sheet."
  (let* ((gap (editor-gap))
         (top (+ y gap))
         (tall (max 1 (- height gap gap)))
         (left (+ x gap (place-strip editor (editor-tool-buttons editor) (sprite-key-buttons editor) (+ x gap) top tall) gap))
         (room (max 1 (- (+ x width) left gap)))
         (highest (- tall (row-height) (* 3 gap)))
         (half (min highest (- (floor (* 3/5 room)) gap gap)))
         (over (min (- highest (colours-height half) (* 3 gap)) (- room gap (smallest-sheet-width) gap gap)))
         ;; The colours go under it when that costs it little.
         (under (>= over (* 9/10 half)))
         (side (max 8 (if under over half)))
         (canvas-height (place-canvas editor left top side))
         (right (+ left side (* 3 gap)))
         (rest (max 1 (- (+ x width) right gap))))
    (if under
        (let ((below (+ top canvas-height gap)))
          (add-panel editor left top (+ side gap gap) canvas-height)
          (add-panel editor left below (+ side gap gap) (- tall canvas-height gap))
          (place-colours editor (+ left gap) (+ below gap) side
                         (max 1 (min (floor side 8) (floor (- tall canvas-height (row-height) 1 (* 4 gap)) 2))))
          (lay-out-sheet-and-tiles editor right top rest tall))
        (progn
          (add-panel editor left top (+ side gap gap) tall)
          (lay-out-colours-and-sheet editor right top rest tall)))))

(defun lay-out-sheet-and-tiles (editor x y width height)
  "The sheet, and under it the sprite beside itself where there is room."
  (let* ((gap (editor-gap))
         (used (place-sheet (sheet-heading editor) (editor-picker editor) x y width height))
         (below (+ y used gap))
         (left (- (+ y height) below))
         (room (> left (* 5 (row-height)))))
    (add-panel editor x y width (if room used height))
    (when room (add-panel editor x below width left))
    (place-tiles editor (+ x gap) (+ below gap) (- width gap gap) (if room (- left gap gap) 0))))

(defun lay-out-colours-and-sheet (editor x y width height)
  "The colours over the sheet, and the sprite beside itself at the right of
the colours, or where that is too narrow under the sheet."
  (let* ((gap (editor-gap))
         (inner (max 1 (- width gap gap)))
         (colours (min inner (1+ (* 8 (swatch-pixels inner)))))
         (beside (+ x gap colours gap gap))
         (room (- (+ x width) gap beside))
         (narrow (< room (label-pixels (heading-label (tiles-heading editor)))))
         (upper (+ gap gap (max (colours-height colours)
                                (if narrow 0 (min (floor height 4) (* 9 (ui-line-height *ui*)))))))
         (left-over (max 1 (- height upper gap))))
    (add-panel editor x y width upper)
    (place-colours editor (+ x gap) (+ y gap) colours)
    (if narrow
        (lay-out-sheet-and-tiles editor x (+ y upper gap) width left-over)
        (progn (place-tiles editor beside (+ y gap) room (- upper gap gap))
               (add-panel editor x (+ y upper gap) width left-over)
               (place-sheet (sheet-heading editor) (editor-picker editor) x (+ y upper gap) width left-over)))))

(defun lay-out-tall (editor x y width height)
  "Under each other: the tools, the canvas, the colours and the sheet, of which
at least three rows show."
  (let* ((gap (editor-gap))
         (left (+ x gap))
         (outer (max 1 (- width gap gap)))
         (inner (max 1 (- outer gap gap)))
         (buttons (append (editor-tool-buttons editor) (sprite-key-buttons editor)))
         ;; Two rows are the tools and what acts at once.
         (across (max 1 (min 7 (floor (+ inner 2) (+ 2 (icon-button-size))))))
         (tools-bottom (+ gap (place-icons buttons (+ left gap) (+ y gap gap) across
                                           (- (floor (+ inner 2) across) 2))))
         (colours (+ gap gap (colours-height inner)))
         (sheet (+ gap gap (* 3 (picker-cell-for inner))))
         (side (max 8 (min inner (- (+ y height) tools-bottom colours sheet (row-height) (* 7 gap)))))
         (canvas-left (+ left (floor (- inner side) 2))) ; in the middle
         (canvas-top (+ tools-bottom gap))
         (colours-top (+ canvas-top (place-canvas editor canvas-left canvas-top side) gap))
         (sheet-top (+ colours-top colours gap)))
    (add-panel editor left canvas-top outer (- colours-top canvas-top gap))
    (add-panel editor left (+ y gap) outer (- tools-bottom y gap))
    (add-panel editor left colours-top outer colours)
    (place-colours editor (+ left gap) (+ colours-top gap) inner)
    (let ((left-over (max 1 (- (+ y height) sheet-top gap))))
      (add-panel editor left sheet-top outer (place-sheet (sheet-heading editor) (editor-picker editor) left sheet-top outer left-over)))
    (place-tiles editor left sheet-top 0 0)))

(defmethod layout-editor ((editor sprite-editor) x y width height)
  (forget-panels editor)
  (if (< width (* 4/5 height))
      (lay-out-tall editor x y width height)
      (lay-out-wide editor x y width height))
  (setf (editor-widgets editor)
        (append (sprite-headings editor)
                (list (editor-palette editor) (editor-block-field editor) (editor-grid-toggle editor)
                      (editor-fill-toggle editor) (editor-picker editor) (sprite-tiles editor))
                (editor-tool-buttons editor) (sprite-key-buttons editor) (editor-flag-toggles editor))))

(defmethod draw-widget ((tiles sprite-tiles))
  "Three by three of what is edited, side by side: whether it fits to itself,
as ground and walls must, and how it looks when it is small."
  (let* ((area (editor-area (sprite-tiles-editor tiles)))
         (size (area-size area))
         (step (floor (widget-width tiles) 3)))
    (when (plusp step)
      (ui-fill-rect (widget-x tiles) (widget-y tiles) (* 3 step) (* 3 step) :well)
      (dotimes (i 9)
        (multiple-value-bind (row column) (floor i 3)
          (draw-canvas-region (sheet-canvas) (area-x area) (area-y area) size size
                              (+ (widget-x tiles) (* column step)) (+ (widget-y tiles) (* row step)) step step))))))

(defmethod draw-widget ((flag sprite-flag-toggle))
  "A flag is a round button with its number, in a colour of its own while it is on."
  (let ((on (toggle-on-p flag)))
    (ui-round-rect (widget-x flag) (widget-y flag) (widget-width flag) (widget-height flag)
                   :color (cond (on (+ 8 (sprite-flag-toggle-flag flag))) ((widget-hot-p flag) :control-hot) (t :control))
                   :radius (widget-height flag))
    (draw-centred-label flag (toggle-label flag) (if on :well :dim))))

(defun draw-sprite-grid (left top zoom size)
  "Lines between the sprites of the zoomed area."
  (loop for offset from 8 below size by 8
        for pixel = (* offset zoom)
        do (ui-line (+ left pixel) top (+ left pixel) (+ top (* size zoom)) :border)
           (ui-line left (+ top pixel) (+ left (* size zoom)) (+ top pixel) :border)))

(defparameter *smallest-gridded-pixel* 6
  "The zoom from which faint lines show where one pixel ends and the next begins (item 137).")

(defun draw-pixel-grid (left top zoom size)
  "Faint lines between the pixels of the zoomed area."
  (loop for offset from 1 below size
        for pixel = (* offset zoom)
        unless (zerop (mod offset 8))
          do (ui-faint-line (+ left pixel) top (+ left pixel) (+ top (* size zoom) -1))
             (ui-faint-line left (+ top pixel) (+ left (* size zoom) -1) (+ top pixel))))

(defun draw-selection-outline (editor left top zoom)
  (let ((selection (editor-selection editor))
        (area (editor-area editor)))
    (when selection
      (let ((dx (- (selection-x selection) (area-x area)))
            (dy (- (selection-y selection) (area-y area))))
        (ui-rect (+ left (* zoom dx)) (+ top (* zoom dy))
                 (* zoom (selection-width selection)) (* zoom (selection-height selection))
                 :cursor)))))

(defmethod editor-status ((editor sprite-editor))
  (sprite-status-text editor))

(defmethod editor-status-sizing ((editor sprite-editor))
  ;; Room for the longest text under the pointer, so the canvas does not move with it.
  (let ((pixel (sprite-status-text editor '(:pixel 127 127)))
        (sprite (sprite-status-text editor '(:sprite 255))))
    (if (> (length pixel) (length sprite)) pixel sprite)))

(defun hover-text (editor hover)
  "What is under the pointer (item 137): a pixel of the canvas, relative to
the sprite or block, and its colour; or a sprite of the picker."
  (case (first hover)
    (:pixel (destructuring-bind (x y) (rest hover)
              (let ((area (editor-area editor)))
                (msg :pixel-hover (- x (area-x area)) (- y (area-y area)) (sheet-colour x y)))))
    (:sprite (msg :sprite-hover (second hover)))))

(defun sprite-status-text (editor &optional (hover (sprite-hover editor)))
  (msg :sprite-status (editor-sprite editor) (msg (tool-message (editor-tool editor)))
       (editor-colour editor)
       (if (editor-pasting editor) (msg :paste-hint) (hover-text editor hover))))

(defmethod widget-hover ((canvas sprite-canvas) x y)
  (let* ((editor (content-area-editor canvas))
         (hover (and x (multiple-value-bind (sx sy) (canvas-pixel editor x y)
                         (and sx (list sx sy))))))
    (unless (equal hover (pixel-hover editor))
      (setf (pixel-hover editor) hover)
      (request-redraw))))

(defun draw-canvas-pixels (editor left top zoom)
  "The area's pixels, colour 0 as a checker that shows it is see-through (item 137)."
  (let* ((area (editor-area editor))
         (size (area-size area))
         (pixels (* size zoom))
         (squares (* size (max 1 (round zoom 8)))))
    (draw-checker left top pixels pixels squares squares)
    (draw-canvas-region (sheet-canvas) (area-x area) (area-y area) size size
                        left top pixels pixels)
    (when (and (toggle-value (editor-grid-toggle editor)) (>= zoom *smallest-gridded-pixel*))
      (draw-pixel-grid left top zoom size))
    (draw-sprite-grid left top zoom size)
    (ui-rect (1- left) (1- top) (+ 2 pixels) (+ 2 pixels) :border)))

(defun draw-paste-preview (editor left top zoom)
  "What Ctrl-V will put down, under the pointer (item 138)."
  (let ((hover (sprite-hover editor))
        (pixels (editor-clipboard editor))
        (area (editor-area editor)))
    (when (and (editor-pasting editor) pixels (eq (first hover) :pixel))
      (destructuring-bind (x y) (rest hover)
        (destructuring-bind (rows columns) (array-dimensions pixels)
          (let* ((right (min (+ x columns) (+ (area-x area) (area-size area))))
                 (bottom (min (+ y rows) (+ (area-y area) (area-size area))))
                 (sx (+ left (* zoom (- x (area-x area)))))
                 (sy (+ top (* zoom (- y (area-y area))))))
            (loop for py from y below bottom
                  do (loop for px from x below right
                           for colour = (aref pixels (- py y) (- px x))
                           for cx = (+ sx (* zoom (- px x)))
                           for cy = (+ sy (* zoom (- py y)))
                           do (if (zerop colour)
                                  (draw-checker cx cy zoom zoom 2 2)
                                  (ui-fill-rect cx cy zoom zoom colour))))
            (ui-rect sx sy (* zoom (- right x)) (* zoom (- bottom y)) :cursor)))))))

(defmethod draw-editor ((editor sprite-editor) x y width height)
  (declare (ignorable x y width height))
  (draw-panels editor)
  (destructuring-bind (left top zoom) (canvas-rect editor)
    (draw-canvas-pixels editor left top zoom)
    (draw-selection-outline editor left top zoom)
    (draw-paste-preview editor left top zoom))
  (mapc #'draw-widget (editor-widgets editor)))

(defmethod editor-update ((editor sprite-editor))
  "Show the colour and tool chosen in the widgets, once a frame and not
while drawing (item 160)."
  (setf (palette-picker-selected (editor-palette editor)) (editor-colour editor))
  (show-tool (editor-tool-buttons editor) *sprite-tools* (editor-tool editor)))

;;; The mouse on the canvas.

(defun canvas-pixel (editor x y)
  "The sheet pixel under window pixel X, Y, or nil outside the canvas."
  (destructuring-bind (left top zoom) (canvas-rect editor)
    (let* ((area (editor-area editor))
           (sx (+ (area-x area) (floor (- x left) zoom)))
           (sy (+ (area-y area) (floor (- y top) zoom))))
      (when (in-area-p area sx sy)
        (values sx sy)))))

(defun start-stroke (editor sx sy)
  "A press on the canvas at sheet pixel SX, SY: draw with the tool, or with
the select tool inside the selection, move it."
  (let* ((selection (editor-selection editor))
         (mode (if (and (eq (editor-tool editor) :select) selection (selection-inside-p selection sx sy))
                   :move
                   (editor-tool editor))))
    (setf (editor-stroke editor)
          (make-stroke mode
                       (if (eq mode :move)
                           (multiple-value-bind (take restore compact) (sheet-and-selection-keeper editor)
                             (hold-changes (editor-undo editor) take restore :compact compact))
                           (hold-grid-changes (editor-undo editor) #'sheet-grid))
                       sx sy))
    (unless (eq mode :move)
      (apply-tool editor mode sx sy sx sy))))

(defun continue-stroke (editor sx sy)
  "The stroke dragged to sheet pixel SX, SY: the pencil draws on from where
it was, a line, rectangle or circle is drawn again from the press."
  (let* ((stroke (editor-stroke editor))
         (mode (stroke-mode stroke)))
    (case mode
      (:pencil (apply-tool editor :pencil (stroke-last-x stroke) (stroke-last-y stroke) sx sy))
      ((:line :rectangle :circle)
       (grid-restore (sheet-grid) (held-before (stroke-held stroke)))
       (apply-tool editor mode (stroke-x0 stroke) (stroke-y0 stroke) sx sy))
      (:select (apply-tool editor :select (stroke-x0 stroke) (stroke-y0 stroke) sx sy))
      (:move (unless (and (= sx (stroke-last-x stroke)) (= sy (stroke-last-y stroke)))
               (move-held-selection editor stroke sx sy))))
    (setf (stroke-last-x stroke) sx (stroke-last-y stroke) sy)
    (request-redraw)))

(defun move-held-selection (editor stroke sx sy)
  "Show the selection of a move STROKE dragged to sheet pixel SX, SY: the
sheet and the selection as they were at the press, the pixels moved by
how far the pointer has gone, so they move with it."
  (let ((held (stroke-held stroke)))
    (funcall (held-restore held) (held-before held))
    (let ((selection (editor-selection editor)))
      (place-selection-at editor (+ (selection-x selection) (- sx (stroke-x0 stroke)))
                          (+ (selection-y selection) (- sy (stroke-y0 stroke)))))))

(defmethod stroke-end ((editor sprite-editor) stroke)
  "A move, done as it was dragged, is one change called a move; the tools'
strokes are one change each."
  (if (eq (stroke-mode stroke) :move)
      (finish-held (stroke-held stroke) (msg :change-move))
      (call-next-method)))

(defmethod editor-buttons ((editor sprite-editor)) '(1 3))

(defun put-down-paste (editor sx sy)
  "Paste the copied pixels with their corner at SX, SY (item 138)."
  (setf (editor-pasting editor) nil)
  (paste-clipboard editor sx sy))

(defmethod widget-press ((canvas sprite-canvas) x y)
  (let ((editor (content-area-editor canvas)))
    (multiple-value-bind (sx sy) (canvas-pixel editor x y)
      (cond ((null sx) nil)
            ((= *pointer-button* 3)
             ;; The right button takes the colour, whatever the tool (item 138).
             (pick-colour (editor-palette editor) (sheet-colour sx sy)))
            ((/= *pointer-button* 1) nil)
            ((editor-pasting editor) (put-down-paste editor sx sy))
            (t (start-stroke editor sx sy))))))

(defun clamped-canvas-pixel (editor x y)
  "The sheet pixel under window pixel X, Y, moved inside the area if it is outside."
  (let* ((area (editor-area editor))
         (last (1- (area-size area))))
    (destructuring-bind (left top zoom) (canvas-rect editor)
      (let ((dx (floor (- x left) zoom))
            (dy (floor (- y top) zoom)))
        (values (+ (area-x area) (max 0 (min last dx)))
                (+ (area-y area) (max 0 (min last dy))))))))

(defmethod stroke-drag ((editor sprite-editor) x y)
  (multiple-value-call #'continue-stroke editor (clamped-canvas-pixel editor x y)))

;;; Keys.

(defun shift-direction (key)
  (case key (:left '(-1 0)) (:right '(1 0)) (:up '(0 -1)) (:down '(0 1))))

(defun sprite-command-key (editor event)
  "Copy, paste, flip, rotate, shift and the tool keys; true if EVENT was one."
  (let ((key (key-event-key event)) (modifiers (key-event-modifiers event)))
    (cond ((chord-p event '(:ctrl :c)) (copy-to-clipboard editor) t)
          ((chord-p event '(:ctrl :x)) (cut-to-clipboard editor) t)
          ((chord-p event '(:ctrl :v)) (paste-key editor) t)
          ((and (equal modifiers '(:shift)) (shift-direction key))
           (destructuring-bind (dx dy) (shift-direction key)
             (transform editor (msg :change-shift) (lambda (p) (shift-pixels p dx dy))))
           t)
          (modifiers nil)
          ((eq key :h) (transform editor (msg :change-flip) (lambda (p) (mirror p :horizontal t))) t)
          ((eq key :v) (transform editor (msg :change-flip) #'mirror) t)
          ((eq key :t) (rotate-selection editor) t)
          ((eq key :delete) (empty-selection editor (msg :change-delete)) t)
          ((tool-key event *sprite-tool-keys*)
           (choose-sprite-tool editor (tool-key event *sprite-tool-keys*)) t))))

(defun sprite-move-key (editor event)
  "Plain arrows go to the neighbouring sprite."
  (let ((step (and (null (key-event-modifiers event))
                   (case (key-event-key event) (:left -1) (:right 1) (:up -16) (:down 16)))))
    (when step
      (select-sprite editor (+ (editor-sprite editor) step))
      t)))

(defmethod editor-key ((editor sprite-editor) event)
  (or (sprite-command-key editor event)
      (sprite-move-key editor event)
      (call-next-method)))

(defmethod editor-help ((editor sprite-editor)) :sprite-help)

(register-editor :sprites (lambda () (make-instance 'sprite-editor)))

(defmethod editor-cancel ((editor sprite-editor))
  "Esc drops a paste waiting to be put down (item 138), else the selection (item 128)."
  (cond ((editor-pasting editor) (setf (editor-pasting editor) nil) t)
        ((editor-selection editor) (setf (editor-selection editor) nil) t)))
