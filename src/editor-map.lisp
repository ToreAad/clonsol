(in-package #:clonsol.editors)

;;; The map editor (design.md, "Editors"): the 128x64 tile map drawn from
;;; the sprite sheet, panned and zoomed, with tools to place, fill, select,
;;; copy and paste tiles, a grid and an overlay of sprite flags. Edits go to
;;; the map that MSET changes and to the open cart's own.

(defun map-grid ()
  "The map as a grid of tiles: edits go to the map MSET changes and the open cart's."
  (make-grid (shown-tile-map) (edited-arrays *tile-map* (and *cart* (cart-tile-map *cart*))) +map-width+))

(defun on-map-p (x y)
  (and (< -1 x +map-width+) (< -1 y +map-height+)))

(defun map-tile (x y)
  "The tile at X, Y in the map the editor shows (the cart's), or 0 off the map."
  (if (on-map-p x y) (aref (shown-tile-map) (+ x (* y +map-width+))) 0))

;;; The editor.

(defparameter *map-tools* '(:place :erase :fill :picker :select))
(defparameter *map-tool-keys* '((:p . :place) (:e . :erase) (:f . :fill) (:i . :picker) (:s . :select)))

(defparameter *screen-tiles* 16 "Tiles across and down one screen of the game (item 139).")

(defparameter *map-key-buttons*
  '((:map-button-copy (:ctrl :c) :icon :copy) (:map-button-cut (:ctrl :x) :icon :cut)
    (:map-button-paste (:ctrl :v) :icon :paste))
  "The buttons under the tools that do what a key does (item 140), for MAKE-KEY-BUTTONS.")

(defstruct (map-overview (:include widget))
  "The whole map, with a frame around what is in view."
  (editor nil))

;;; The view of the map (item 161): where the tools draw, and the view
;;; moves with drags of the middle button and the wheel.

(defstruct (tile-view (:include grid-view)))

(defclass map-editor (grid-editor)
  ((tile :initform 1 :accessor editor-tile)
   (tool :initform :place :accessor map-tool)
   (view-x :initform 0 :accessor view-x)            ; the tile at the view's top-left
   (view-y :initform 0 :accessor view-y)
   (zoom :initform 2 :accessor map-zoom)            ; screen pixels per map pixel
   (selection :initform nil :accessor map-selection)
   (clipboard :initform nil :accessor map-clipboard)
   (hover :initform nil :accessor map-hover)         ; (x y), the tile under the mouse
   (view :initform (make-tile-view) :reader map-tile-view)
   (stamp :initform nil :accessor map-stamp)        ; tiles placed at once (rows, columns), or nil for the tile alone
   (picker :initform (make-sprite-picker :selected 1 :rectangle t) :reader map-picker)
   (zoom-field :initform (make-number-field :value 2 :minimum 1 :maximum 6) :reader zoom-field)
   (grid :initform (make-toggle :value t) :reader grid-toggle)
   (flags :initform (make-toggle :value nil) :reader flags-toggle)
   (screens :initform (make-toggle :value t) :reader screens-toggle)
   (across :initform (make-scroller) :reader across-bar)     ; the view's place in the map (item 139)
   (down :initform (make-scroller :vertical t) :reader down-bar)
   (tool-buttons :initform '() :accessor map-tool-buttons)
   (key-buttons :reader map-key-buttons
                :initform (make-key-buttons *map-key-buttons*))
   (overview :reader map-overview :initform (make-map-overview :tooltip (msg :map-overview-tooltip)))
   (headings :reader map-headings               ; over the whole map, and the sheet
             :initform (list (make-heading :label (msg :map-overview-label)) (make-heading :label (msg :sheet-label))))))

(defmethod initialize-instance :after ((editor map-editor) &key)
  (let ((editor editor))
    (setf (sprite-picker-on-change (map-picker editor)) (lambda (tile) (take-picker-stamp editor tile))
          (number-field-on-change (zoom-field editor)) (lambda (zoom) (set-map-zoom editor zoom))
          (number-field-label (zoom-field editor)) (msg :zoom-label)
          (widget-tooltip (zoom-field editor)) (msg :zoom-tooltip)
          (toggle-label (grid-toggle editor)) (msg :grid-label)
          (toggle-label (flags-toggle editor)) (msg :flags-label)
          (widget-tooltip (flags-toggle editor)) (msg :flags-overlay-tooltip)
          (toggle-label (screens-toggle editor)) (msg :screens-label)
          (widget-tooltip (screens-toggle editor)) (msg :screens-tooltip)
          (scroller-on-change (across-bar editor)) (lambda (x) (set-view editor x (view-y editor)))
          (scroller-on-change (down-bar editor)) (lambda (y) (set-view editor (view-x editor) y))
          (map-tool-buttons editor)
          (make-tool-buttons *map-tools* *map-tool-keys* (lambda (tool) (setf (map-tool editor) tool))
                             '(:pencil :eraser :fill :picker :select))
          (map-overview-editor (map-overview editor)) editor)
    (connect-key-buttons editor (map-key-buttons editor))
    (flet ((key-button (key) (find key (map-key-buttons editor) :key #'key-button-key :test #'equal)))
      (setf (key-button-active (key-button '(:ctrl :c))) (lambda () (map-selection editor))
            (key-button-active (key-button '(:ctrl :x))) (lambda () (map-selection editor))
            (key-button-active (key-button '(:ctrl :v))) (lambda () (map-clipboard editor))))))

;;; The stamp (item 140): the tiles the place tool puts down at once, from
;;; a rectangle chosen in the picker, the pipette dragged over the map, or
;;; Ctrl-V; nil for the tile alone.

(defun take-picker-stamp (editor tile)
  "The picker chose TILE, and the rectangle of sprites from it its frame covers."
  (let* ((picker (map-picker editor))
         (columns (sprite-picker-span-width picker))
         (rows (sprite-picker-span-height picker)))
    (setf (editor-tile editor) tile
          (map-stamp editor)
          (and (> (* columns rows) 1)
               (let ((tiles (make-array (list rows columns))))
                 (dotimes (row rows tiles)
                   (dotimes (column columns)
                     (setf (aref tiles row column) (+ tile column (* 16 row)))))))))
  (request-redraw))

(defun take-stamp (editor tiles)
  "Make TILES (rows, columns) the stamp; the picker shows the first."
  (let ((first (aref tiles 0 0)))
    (setf (editor-tile editor) first
          (map-stamp editor) (and (> (array-total-size tiles) 1) tiles))
    (set-picker-span (map-picker editor) 1 1)
    (show-sprite (map-picker editor) first)))

(defun stamp-tiles (editor)
  "The tiles the place tool puts down: the stamp, or the tile alone."
  (or (map-stamp editor)
      (make-array '(1 1) :initial-element (editor-tile editor))))

(defun place-stamps (editor grid x0 y0 from-x from-y x y)
  "Tile the stamp from X0, Y0 at steps of its own size, on every step from
the one tile FROM-X, FROM-Y is in to the one X, Y is in, so a drag leaves no
gaps and no overlaps (items 065 and 140)."
  (let ((tiles (stamp-tiles editor)))
    (destructuring-bind (rows columns) (array-dimensions tiles)
      (flet ((step-of (value start size) (floor (- value start) size)))
        (map-line-points (lambda (column row)
                           ;; What is off the map is left out.
                           (grid-paste grid tiles (+ x0 (* column columns)) (+ y0 (* row rows))))
                         (step-of from-x x0 columns) (step-of from-y y0 rows)
                         (step-of x x0 columns) (step-of y y0 rows))))))

(defun map-change (editor label function)
  "Run FUNCTION, which changes the map, as one undoable change."
  (grid-change (editor-undo editor) label #'map-grid function))

(defun apply-map-tool (editor tool x0 y0 x1 y1)
  "Use TOOL from tile X0, Y0 (the press) to X1, Y1 (the mouse now)."
  (let ((grid (map-grid)))
    (ecase tool
      (:place (place-stamps editor grid x0 y0 x1 y1 x1 y1))
      (:erase (grid-put grid x1 y1 0))
      (:fill (grid-fill grid x1 y1 (editor-tile editor)))
      (:picker (take-stamp editor (grid-copy grid (corners-selection x0 y0 x1 y1))))
      (:select (setf (map-selection editor) (corners-selection x0 y0 x1 y1))))))

(defun copy-map-selection (editor)
  (let ((selection (map-selection editor)))
    (when selection
      (setf (map-clipboard editor) (grid-copy (map-grid) selection)))))

(defun paste-map-clipboard (editor x y)
  (let ((tiles (map-clipboard editor)))
    (when tiles
      (map-change editor (msg :change-paste) (lambda () (grid-paste (map-grid) tiles x y))))))

(defun empty-map-selection (editor label)
  "Tile 0 over the selection, as one change called LABEL (item 139)."
  (let ((selection (map-selection editor)))
    (when selection
      (map-change editor label (lambda () (grid-clear (map-grid) selection))))))

(defun cut-map-selection (editor)
  (when (map-selection editor)
    (copy-map-selection editor)
    (empty-map-selection editor (msg :change-cut))))

;;; Where the view is (item 139): it moves by keys, the wheel, drags and its
;;; scroll bars, and stops where the map's last tiles are wholly in view.

(defun tile-pixels (editor)
  "The width and height of a tile in the view: the zoom counts screen pixels
a map pixel at a desk's font, and more of them on a dense screen (PIXEL-SCALE)."
  (* 8 (map-zoom editor) (pixel-scale)))

(defmethod editor-areas ((editor map-editor))
  (list (map-tile-view editor)))

(defun view-rect (editor)
  "The view's rectangle: left, top, width and height."
  (widget-rect (map-tile-view editor)))

(defun (setf view-rect) (rect editor)
  (apply #'place (map-tile-view editor) rect)
  rect)

(defun whole-tiles (editor)
  "How many whole tiles fit across and down the view."
  (destructuring-bind (left top width height) (view-rect editor)
    (declare (ignore left top))
    (values (floor width (tile-pixels editor)) (floor height (tile-pixels editor)))))

(defun last-view (editor)
  "The view's furthest top-left tile: where the map's edges are in view."
  (multiple-value-bind (columns rows) (whole-tiles editor)
    (values (max 0 (- +map-width+ columns)) (max 0 (- +map-height+ rows)))))

(defun set-view (editor x y)
  "Show the map from tile X, Y, kept within the map's edges."
  (multiple-value-bind (last-x last-y) (last-view editor)
    (let ((x (clamp x 0 last-x)) (y (clamp y 0 last-y)))
      (unless (and (= x (view-x editor)) (= y (view-y editor)))
        (setf (view-x editor) x (view-y editor) y)
        (request-redraw)))))

(defun pan (editor dx dy)
  (set-view editor (+ (view-x editor) dx) (+ (view-y editor) dy)))

(defun set-map-zoom (editor zoom)
  (setf (map-zoom editor) zoom)
  (set-view editor (view-x editor) (view-y editor)))

(defun sync-view-bars (editor)
  "The scroll bars show the view's part of the map."
  (multiple-value-bind (columns rows) (whole-tiles editor)
    (let ((across (across-bar editor)) (down (down-bar editor)))
      (setf (scroller-total across) +map-width+ (scroller-shown across) (min +map-width+ columns)
            (scroller-position across) (view-x editor)
            (scroller-total down) +map-height+ (scroller-shown down) (min +map-height+ rows)
            (scroller-position down) (view-y editor)))))

;;; Layout and drawing.

(defun map-side-width (width)
  "The width of the panels at the right: as wide as the window can spare, a
third of it, with room for a sheet of sprites up to 32 pixels wide (item 139)."
  (let ((cell (ui-cell-width *ui*)))
    (max (min (* 28 cell) (floor width 2))
         (min (floor width 3) (+ (* +sheet-sprites+ 32 (pixel-scale)) (picker-bar-width) (* 2 (editor-gap)))))))

(defun map-options (editor)
  "What is chosen of how the map is shown, for PLACE-ROW."
  (with-cells (list (zoom-field editor) (grid-toggle editor) (flags-toggle editor) (screens-toggle editor))
    '(13 11 9 11)))

(defun place-view (editor x y width height &optional options)
  "The map's panel at X, Y: with OPTIONS its options, and under them the view with its scroll bars."
  (let* ((gap (editor-gap)) (bar (picker-bar-width))
         (left (+ x gap)) (inner (max 1 (- width gap gap)))
         (top (if options (place-row (map-options editor) left (+ y gap) inner) (+ y gap)))
         (view-width (max 1 (- inner bar)))
         (view-height (max 1 (- (+ y height) top gap bar))))
    (add-panel editor x y width height)
    (setf (view-rect editor) (list left top view-width view-height))
    (place (across-bar editor) left (+ top view-height) view-width bar)
    (place (down-bar editor) (+ left view-width) top bar view-height)))

(defun place-map-side (editor x y width height)
  "The whole map, in a panel at X, Y, and under it the sheet, which in a low window has all the room."
  (let* ((gap (editor-gap)) (inner (max 1 (- width gap gap)))
         (heading (first (map-headings editor)))
         (upper (+ (row-height) (floor inner 2) gap gap))
         (shown (>= (- height upper gap) (+ (row-height) (* 8 (picker-cell-for inner)))))
         (sheet-top (if shown (+ y upper gap) y)))
    (when shown
      (add-panel editor x y width upper))
    (place heading (+ x gap) (+ y gap) inner (if shown (row-height) 0))
    (place (map-overview editor) (+ x gap) (+ y gap (row-height)) inner (if shown (floor inner 2) 0))
    (place-map-sheet editor x sheet-top width (max 1 (- (+ y height) sheet-top)))))

(defun place-map-sheet (editor x y width height)
  (add-panel editor x y width height)
  (place-sheet (second (map-headings editor)) (map-picker editor) x y width height))

(defun lay-out-map-tall (editor x y width height)
  "Under each other: the tools and the options, the map, and five rows of the sheet."
  (let* ((gap (editor-gap))
         (left (+ x gap)) (outer (max 1 (- width gap gap))) (inner (max 1 (- outer gap gap)))
         (buttons (append (map-tool-buttons editor) (map-key-buttons editor)))
         (count (length buttons))
         (options-top (place-icons buttons (+ left gap) (+ y gap gap) count (max 1 (- (floor (+ inner 2) count) 2))))
         (tools-bottom (+ gap (place-row (map-options editor) (+ left gap) options-top inner :most nil)))
         (sheet (+ gap gap (* 5 (picker-cell-for inner))))
         (sheet-top (max (+ tools-bottom gap) (- (+ y height) gap sheet)))
         (view-top (+ tools-bottom gap)))
    (add-panel editor left (+ y gap) outer (- tools-bottom y gap))
    (place-view editor left view-top outer (max 1 (- sheet-top gap view-top)))
    (place-map-sheet editor left sheet-top outer sheet)
    (dolist (widget (list (map-overview editor) (first (map-headings editor))))
      (place widget left view-top 0 0))))

(defun lay-out-map-wide (editor x y width height)
  "The tools at the left, the map, and at the right the whole of it and the sheet."
  (let* ((gap (editor-gap))
         (top (+ y gap)) (tall (max 1 (- height gap gap)))
         (left (+ x gap gap (place-strip editor (map-tool-buttons editor) (map-key-buttons editor) (+ x gap) top tall)))
         (side-width (map-side-width width))
         (side (max left (- (+ x width) gap side-width))))
    (place-view editor left top (max 1 (- side gap left)) tall t)
    (place-map-side editor side top side-width tall)))

(defmethod layout-editor ((editor map-editor) x y width height)
  (forget-panels editor)
  (if (< width (* 4/5 height))
      (lay-out-map-tall editor x y width height)
      (lay-out-map-wide editor x y width height))
  (set-view editor (view-x editor) (view-y editor))
  (sync-view-bars editor)
  (setf (editor-widgets editor)
        (append (map-headings editor)
                (list (map-picker editor) (zoom-field editor) (grid-toggle editor) (flags-toggle editor)
                      (screens-toggle editor) (across-bar editor) (down-bar editor) (map-overview editor))
                (map-tool-buttons editor) (map-key-buttons editor))))

(defun visible-tiles (editor)
  "How many tiles fit across and down the view."
  (destructuring-bind (left top width height) (view-rect editor)
    (declare (ignore left top))
    (values (min (- +map-width+ (view-x editor)) (ceiling width (tile-pixels editor)))
            (min (- +map-height+ (view-y editor)) (ceiling height (tile-pixels editor))))))

(defstruct map-picture
  "The map as pixels (item 148): tiles drawn from the sheet, and the map and
the sheet as they were when they were drawn."
  (pixels (make-array (* 64 +map-width+ +map-height+) :element-type '(unsigned-byte 8)))
  (tile-map nil)
  (sheet nil))

(defun changed-sprites (old sheet)
  "A bit for each sprite: 1 if its pixels in SHEET differ from those in OLD,
a copy of the sheet before (all of them without one)."
  (let ((bits (make-array 256 :element-type 'bit :initial-element (if old 0 1))))
    (when (and old (not (same-cells-p sheet old)))
      (dotimes (index (length sheet))
        (unless (= (aref old index) (aref sheet index))
          (setf (sbit bits (sprite-of-cell index)) 1))))
    bits))

(defun sprite-of-cell (index)
  "The number of the 8 by 8 sprite that sheet cell INDEX lies in."
  (multiple-value-bind (y x) (floor index +sheet-size+)
    (+ (floor x 8) (* 16 (floor y 8)))))

(defun draw-tile-pixels (pixels sheet tile column row)
  "Tile TILE's 8 by 8 pixels from SHEET at map tile COLUMN, ROW of PIXELS; tile 0 is colour 0."
  (multiple-value-bind (sx sy) (sprite-origin tile)
    (dotimes (y 8)
      (let ((to (+ (* 8 column) (* (+ (* 8 row) y) 8 +map-width+))))
        (if (zerop tile)
            (fill pixels 0 :start to :end (+ to 8))
            (replace pixels sheet :start1 to :end1 (+ to 8) :start2 (+ sx (* (+ sy y) +sheet-size+))))))))

(defun redraw-changed-tiles (picture tile-map sheet)
  "Draw again in PICTURE each tile of TILE-MAP that, or whose sprite in
SHEET, changed since PICTURE was last drawn; return the rectangle of tiles
drawn as left, top, right and bottom (inclusive), or nil if none was."
  (let ((old (map-picture-tile-map picture))
        (sprites (changed-sprites (map-picture-sheet picture) sheet))
        (left nil) (top 0) (right 0) (bottom 0))
    (dotimes (index (length tile-map))
      (let ((tile (aref tile-map index)))
        (when (or (null old) (/= tile (aref old index)) (= 1 (sbit sprites tile)))
          (multiple-value-bind (row column) (floor index +map-width+)
            (draw-tile-pixels (map-picture-pixels picture) sheet tile column row)
            (setf top (if left top row) left (min column (or left column))
                  right (max right column) bottom row)))))
    ;; Kept in the same arrays from the second draw on.
    (setf (map-picture-tile-map picture) (if old (replace old tile-map) (copy-seq tile-map))
          (map-picture-sheet picture) (let ((kept (map-picture-sheet picture)))
                                        (if kept (replace kept sheet) (copy-seq sheet))))
    (and left (values left top right bottom))))

(defun map-canvas ()
  "The whole map as a canvas of this UI, 1024 by 512 pixels (item 148): a
tile is drawn again only when it or its sprite changed since the last draw,
and only the rectangle around those is uploaded."
  (let* ((canvas (ui-canvas :map (* 8 +map-width+) (* 8 +map-height+)))
         (picture (or (canvas-kept canvas) (setf (canvas-kept canvas) (make-map-picture)))))
    (multiple-value-bind (left top right bottom) (redraw-changed-tiles picture (shown-tile-map) (shown-sheet))
      (when left
        (update-canvas-region canvas (map-picture-pixels picture) (* 8 left) (* 8 top)
                              (* 8 (- right left -1)) (* 8 (- bottom top -1)))))
    canvas))

(defun draw-flag-dots (tile x y size)
  "A dot for each flag TILE has, in colours 8 to 15."
  (let ((bits (aref (shown-flags) tile))
        (dot (max 2 (floor size 6))))
    (dotimes (flag 8)
      (when (logbitp flag bits)
        (multiple-value-bind (row column) (floor flag 4)
          (ui-fill-rect (+ x (* column dot)) (+ y (* row dot)) dot dot (+ 8 flag)))))))

(defun draw-map-tiles (editor left top)
  "The tiles in view, as one copy from the map's canvas, and their flags' dots if shown."
  (let ((size (tile-pixels editor)))
    (multiple-value-bind (columns rows) (visible-tiles editor)
      (draw-canvas-region (map-canvas) (* 8 (view-x editor)) (* 8 (view-y editor)) (* 8 columns) (* 8 rows)
                          left top (* size columns) (* size rows))
      (when (toggle-value (flags-toggle editor))
        (dotimes (row rows)
          (dotimes (column columns)
            (let ((tile (map-tile (+ (view-x editor) column) (+ (view-y editor) row))))
              (unless (zerop tile)
                (draw-flag-dots tile (+ left (* column size)) (+ top (* row size)) size)))))))))

(defun draw-map-grid (editor left top width height)
  (let ((size (tile-pixels editor)))
    (loop for x from left to (+ left width) by size
          do (ui-faint-line x top x (+ top height)))
    (loop for y from top to (+ top height) by size
          do (ui-faint-line left y (+ left width) y))))

(defun screen-lines (start count)
  "The offsets, in tiles from START, of the screen edges among COUNT tiles."
  (loop for offset from (mod (- start) *screen-tiles*) to count by *screen-tiles*
        collect offset))

(defun draw-screen-lines (editor left top width height)
  "A stronger line every 16 tiles, where one screen of the game ends and the
next begins (item 139)."
  (let ((size (tile-pixels editor)))
    (multiple-value-bind (columns rows) (visible-tiles editor)
      (dolist (offset (screen-lines (view-x editor) columns))
        (let ((x (+ left (* offset size))))
          (ui-fill-rect (1- x) top 2 height :dim)))
      (dolist (offset (screen-lines (view-y editor) rows))
        (let ((y (+ top (* offset size))))
          (ui-fill-rect left (1- y) width 2 :dim))))))

(defun draw-map-selection (editor left top)
  (let ((selection (map-selection editor))
        (size (tile-pixels editor)))
    (when selection
      (let* ((dx (- (selection-x selection) (view-x editor)))
             (dy (- (selection-y selection) (view-y editor)))
             (x (+ left (* size dx)))
             (y (+ top (* size dy))))
        (ui-rect x y (* size (selection-width selection)) (* size (selection-height selection)) :cursor)))))

(defun draw-stamp-preview (editor left top)
  "What the place tool will put down, half bright under the pointer, for a
mouse or a pen that hovers; a finger does not (item 140)."
  (let ((hover (map-hover editor)))
    (when (and hover (eq (map-tool editor) :place) (null (editor-stroke editor))
               (not (eq (pointer-kind) :touch)))
      (let ((size (tile-pixels editor))
            (canvas (sheet-canvas :see-through nil))
            (tiles (stamp-tiles editor)))
        (destructuring-bind (rows columns) (array-dimensions tiles)
          (let ((x (+ left (* size (- (first hover) (view-x editor)))))
                (y (+ top (* size (- (second hover) (view-y editor))))))
            (dotimes (row rows)
              (dotimes (column columns)
                (let ((tile (aref tiles row column)))
                  (unless (zerop tile)
                    (multiple-value-bind (sx sy) (sprite-origin tile)
                      (draw-faded-canvas-region canvas sx sy 8 8 (+ x (* column size)) (+ y (* row size))
                                                size size))))))
            (ui-rect x y (* columns size) (* rows size) :dim)))))))

(defmethod editor-status ((editor map-editor))
  (map-status-text editor))

(defmethod editor-status-sizing ((editor map-editor))
  ;; Room for the longest hover text, so the view does not jump as the mouse moves.
  (map-status-text editor '(127 63)))

(defun map-status-text (editor &optional (hover (map-hover editor)))
  "The status line, with the tile under the mouse and its number if it is
over the map (item 065)."
  (let ((tool (msg (tool-message (map-tool editor)))))
    (format nil "~A~@[   ~A~]~@[   ~A~]   ~A"
            (msg :map-status (view-x editor) (view-y editor) (editor-tile editor) tool)
            (let ((stamp (map-stamp editor)))
              (and stamp (destructuring-bind (rows columns) (array-dimensions stamp)
                           (msg :stamp-status columns rows))))
            (and hover (destructuring-bind (x y) hover (msg :map-hover x y (map-tile x y))))
            (msg :map-status-end))))

;;; The whole map at the side: a press or a drag on it takes the view there.

(defun overview-view-rect (overview)
  "The part of OVERVIEW that is in the view: x, y, width and height in window pixels."
  (let* ((editor (map-overview-editor overview))
         (across (/ (widget-width overview) +map-width+))
         (down (/ (widget-height overview) +map-height+)))
    (multiple-value-bind (columns rows) (visible-tiles editor)
      (list (+ (widget-x overview) (floor (* across (view-x editor))))
            (+ (widget-y overview) (floor (* down (view-y editor))))
            (max 2 (floor (* across columns))) (max 2 (floor (* down rows)))))))

(defun view-from-overview (overview x y)
  "Move the view so that what is at window pixel X, Y of OVERVIEW is in its middle."
  (let ((editor (map-overview-editor overview))
        (column (floor (* +map-width+ (- x (widget-x overview))) (max 1 (widget-width overview))))
        (row (floor (* +map-height+ (- y (widget-y overview))) (max 1 (widget-height overview)))))
    (multiple-value-bind (columns rows) (whole-tiles editor)
      (set-view editor (- column (floor columns 2)) (- row (floor rows 2))))))

(defmethod widget-press ((overview map-overview) x y)
  (view-from-overview overview x y))

(defmethod widget-drag ((overview map-overview) x y)
  (view-from-overview overview x y))

(defmethod draw-widget ((overview map-overview))
  (let ((x (widget-x overview)) (y (widget-y overview))
        (width (widget-width overview)) (height (widget-height overview)))
    (when (plusp height)
      (draw-canvas-region (map-canvas) 0 0 (* 8 +map-width+) (* 8 +map-height+) x y width height)
      (ui-rect x y width height :border)
      (destructuring-bind (left top wide high) (overview-view-rect overview)
        (ui-rect left top wide high :cursor)))))

(defmethod draw-editor ((editor map-editor) x y width height)
  (declare (ignorable x y width height))
  (draw-panels editor)
  (sync-view-bars editor)
  (destructuring-bind (left top view-width view-height) (view-rect editor)
    (ui-fill-rect left top view-width view-height 0)
    (with-ui-clip (left top view-width view-height)
      (draw-map-tiles editor left top)
      (when (toggle-value (grid-toggle editor))
        (draw-map-grid editor left top view-width view-height))
      (when (toggle-value (screens-toggle editor))
        (draw-screen-lines editor left top view-width view-height))
      (draw-map-selection editor left top)
      (draw-stamp-preview editor left top)))
  (mapc #'draw-widget (editor-widgets editor)))

;;; The mouse and keys.

(defun view-tile (editor x y)
  "The map tile under window pixel X, Y, or nil outside the view."
  (let ((view (map-tile-view editor)))
    (when (inside-p view x y)
      (let ((tx (+ (view-x editor) (floor (- x (widget-x view)) (tile-pixels editor))))
            (ty (+ (view-y editor) (floor (- y (widget-y view)) (tile-pixels editor)))))
        (when (on-map-p tx ty)
          (values tx ty))))))

(defun clamped-view-tile (editor x y)
  "The map tile under window pixel X, Y, moved inside the view and the map
if it is outside (item 065)."
  (destructuring-bind (left top width height) (view-rect editor)
    (declare (ignore width height))
    (multiple-value-bind (columns rows) (visible-tiles editor)
      (let ((size (tile-pixels editor)))
        (values (+ (view-x editor) (clamp (floor (- x left) size) 0 (max 0 (1- columns))))
                (+ (view-y editor) (clamp (floor (- y top) size) 0 (max 0 (1- rows)))))))))

(defun pan-past-edge (editor x y)
  "Pan a tile towards X, Y if a drag has gone past the view's edge (item 065)."
  (destructuring-bind (left top width height) (view-rect editor)
    (flet ((direction (value start length)
             (cond ((< value start) -1) ((>= value (+ start length)) 1) (t 0))))
      (let ((dx (direction x left width)) (dy (direction y top height)))
        (unless (and (zerop dx) (zerop dy))
          (pan editor dx dy))))))

(defmethod editor-buttons ((editor map-editor)) '(1 2 3))

(defun press-tool (editor)
  "What a press on the map does (item 139): the middle button, Space held
or, but with the place and erase tools, the right button move the view;
the right button with those tools erases."
  (let ((tool (map-tool editor)))
    (case *pointer-button*
      (2 :pan)
      (3 (if (member tool '(:place :erase)) :erase :pan))
      (t (if (key-held-p :space) :pan tool)))))

(defmethod widget-press ((view tile-view) x y)
  (let ((editor (content-area-editor view)))
    (multiple-value-bind (tx ty) (view-tile editor x y)
      (cond ((null tx) nil)
            ((eq (press-tool editor) :pan)
             ;; Moving the view holds no changes; it keeps the view at the press as its last point.
             (let ((stroke (make-stroke :pan nil x y)))
               (setf (stroke-last-x stroke) (view-x editor) (stroke-last-y stroke) (view-y editor)
                     (editor-stroke editor) stroke)))
            (t (let ((tool (press-tool editor)))
                 (setf (editor-stroke editor)
                       (make-stroke tool (hold-grid-changes (editor-undo editor) #'map-grid) tx ty))
                 (apply-map-tool editor tool tx ty tx ty)))))))

(defun drag-view (editor x y)
  "Move the view with a drag that began at the stroke's point, so the tile
under the pointer stays under it (item 139)."
  (let ((stroke (editor-stroke editor))
        (size (tile-pixels editor)))
    (set-view editor (- (stroke-last-x stroke) (round (- x (stroke-x0 stroke)) size))
              (- (stroke-last-y stroke) (round (- y (stroke-y0 stroke)) size)))))

(defmethod stroke-drag ((editor map-editor) x y)
  (let* ((stroke (editor-stroke editor))
         (tool (stroke-mode stroke)))
    (cond ((eq tool :pan) (drag-view editor x y))
          ((member tool '(:place :erase :select :picker))
           (pan-past-edge editor x y)
           (multiple-value-bind (tx ty) (clamped-view-tile editor x y)
             (let ((x0 (stroke-x0 stroke)) (y0 (stroke-y0 stroke))
                   (last-x (stroke-last-x stroke)) (last-y (stroke-last-y stroke)))
               (case tool
                 (:place (place-stamps editor (map-grid) x0 y0 last-x last-y tx ty))
                 (:erase (grid-line (map-grid) last-x last-y tx ty 0))
                 ((:select :picker) (apply-map-tool editor tool x0 y0 tx ty))))
             (setf (stroke-last-x stroke) tx (stroke-last-y stroke) ty)
             (request-redraw))))))

(defmethod widget-hover ((view tile-view) x y)
  (let* ((editor (content-area-editor view))
         (hover (and x (multiple-value-bind (tx ty) (view-tile editor x y)
                         (and tx (list tx ty))))))
    (unless (equal hover (map-hover editor))
      (setf (map-hover editor) hover)
      (request-redraw))))

(defun ctrl-held-p ()
  (or (key-held-p :left-ctrl) (key-held-p :right-ctrl)))

(defmethod widget-wheel ((view tile-view) steps)
  "Over the map the wheel moves it up and down, with Shift sideways, and
with Ctrl it zooms (item 139)."
  (let ((editor (content-area-editor view)))
    (cond ((ctrl-held-p) (bump-number (zoom-field editor) steps))
          ((shift-held-p) (pan editor (- (* 4 steps)) 0))
          (t (pan editor 0 (- (* 4 steps)))))))

(defmethod widget-sideways-wheel ((view tile-view) steps)
  (pan (content-area-editor view) (* 4 steps) 0))

(defun map-pan-key (editor event)
  (let ((step (if (member :shift (key-event-modifiers event)) 8 1)))
    (case (key-event-key event)
      (:left (pan editor (- step) 0) t)
      (:right (pan editor step 0) t)
      (:up (pan editor 0 (- step)) t)
      (:down (pan editor 0 step) t))))

(defmethod editor-key ((editor map-editor) event)
  (let ((tool (tool-key event *map-tool-keys*)))
    (cond (tool (setf (map-tool editor) tool) (request-redraw) t)
          ((chord-p event '(:ctrl :c)) (copy-map-selection editor) t)
          ((chord-p event '(:ctrl :x)) (cut-map-selection editor) t)
          ((chord-p event '(:ctrl :v))
           ;; The copied tiles become the stamp, put down where the pointer presses (item 140).
           (when (map-clipboard editor)
             (take-stamp editor (map-clipboard editor))
             (setf (map-tool editor) :place))
           t)
          ((chord-p event '(:delete)) (empty-map-selection editor (msg :change-delete)) t)
          ((and (eq (key-event-key event) :g) (null (key-event-modifiers event)))
           (flip (grid-toggle editor)) t)
          ((map-pan-key editor event))
          (t (call-next-method)))))

(defmethod editor-help ((editor map-editor)) :map-help)

(register-editor :map (lambda () (make-instance 'map-editor)))

(defmethod editor-cancel ((editor map-editor))
  "Esc drops the selection (item 128)."
  (when (map-selection editor)
    (setf (map-selection editor) nil)
    t))

(defmethod editor-update ((editor map-editor))
  "Show the tool chosen, once a frame and not while drawing (item 160)."
  (show-tool (map-tool-buttons editor) *map-tools* (map-tool editor)))
