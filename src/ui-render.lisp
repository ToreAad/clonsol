(in-package #:clonsol.console)

;;; The UI layer (design.md, "Display"): drawing at the window's own
;;; resolution for the console, the editors and the panels. Text is
;;; JetBrains Mono, in cells of whole pixels. What is drawn is gathered by
;;; raclette and reaches the screen when the window is presented. With
;;; platform.lisp, the only code that calls raclette.

;;; Fonts.

(defparameter *ui-font-files*
  '(:regular "JetBrainsMono-Regular.ttf" :bold "JetBrainsMono-Bold.ttf"))

(defparameter *ui-font-size-range* '(8 72))

(defun font-directory ()
  "The directory holding the UI fonts: $CLONSOL_FONT_DIR, or fonts/ beside
the executable."
  (let ((dir (uiop:getenv "CLONSOL_FONT_DIR")))
    (if (and dir (plusp (length dir)))
        (uiop:ensure-directory-pathname dir)
        (beside-executable "fonts/"))))

(defun ui-font-path (&optional (style :regular))
  "The font file for STYLE, or nil if it cannot be found."
  (let ((dir (font-directory)))
    (when dir
      (probe-file (merge-pathnames (getf *ui-font-files* style) dir)))))

(defvar *open-fonts* (make-hash-table :test #'equal) "The font files read so far, by path. A font has no size.")

(defun open-ui-font (style)
  "The UI font in STYLE, :regular or :bold."
  (let ((path (or (ui-font-path style)
                  (error "The UI font ~A was not found; set CLONSOL_FONT_DIR."
                         (getf *ui-font-files* style)))))
    (or (gethash path *open-fonts*)
        (setf (gethash path *open-fonts*) (rl:load-font path)))))

(defun font-metrics (font size)
  "The cell width and the line height of the monospace FONT at SIZE pixels, and
how far down in its line text goes to be in the middle of it."
  (let* ((height (rl:line-height :font font :size size))
         (line-height (ceiling (- height 1/100)))) ; a sum of floats may be a little over
    (values (max 1 (round (rl:text-width "M" :font font :size size)))
            line-height
            (/ (- line-height height) 2))))

(defun font-cell-size (size)
  "The cell width and the line height of the UI font at SIZE pixels, as a UI
has them."
  (multiple-value-bind (width line-height) (font-metrics (open-ui-font :regular) (clamp-font-size size))
    (values width line-height)))

(defun font-cell-width (size)
  "The cell width of the UI font at SIZE pixels."
  (values (font-cell-size size)))

(defun clamp-font-size (size)
  (destructuring-bind (low high) *ui-font-size-range*
    (max low (min high (round size)))))

(defun default-font-size (window-height)
  "The font size that fits about 45 lines of code in WINDOW-HEIGHT pixels."
  (clamp-font-size (/ window-height 45 4/3)))

;;; Theme: UI colours named by role. Text and marks are palette colours; the
;;; surfaces are shades around the palette's night blue, close enough to each
;;; other to stay in the background: (:rgb value).

(defparameter *default-theme*
  '(:background (:rgb #x12152c) :panel 1 :well (:rgb #x0c0e1d) :border (:rgb #x343a63) :off (:rgb #x656c9c)
    :control (:rgb #x2b3159) :control-hot (:rgb #x3b4376) :selection (:rgb #x28537b)
    :text 7 :dim (:rgb #x9aa0c2) :cursor 10
    :accent 12 :error 8 :warning 9 :ok 11 :comment (:rgb #x8f95b8) :string 11 :number 14
    ;; Parentheses by depth (item 186): yellow and orange first, which no
    ;; other code is written in, so the outermost levels stand apart from
    ;; names, strings and numbers.
    :keyword 13 :definition 12 :parens (10 9 12 11 14 13))
  "Theme roles and their colours. :background is behind everything, :panel
under a group of widgets, :well where something is drawn or played, :control
a button, :control-hot while the pointer is on it, and :off what cannot be
chosen now.")

;;; The UI context: a renderer, its size, the fonts and their atlases.

(defstruct ui
  window                                           ; of raclette: the platform's, or one in memory
  (width 0) (height 0)
  (size 0)
  (fonts '())                                      ; style -> font of raclette
  (cell-width 0) (line-height 0) (text-top 0)
  (theme *default-theme*)
  (dirty t)
  (clip nil)                                       ; (x y width height) that drawing is limited to, or nil
  (canvases (make-hash-table :test #'eq)))         ; owner -> canvas shown in this UI

(defvar *ui* nil "The UI context drawn on.")

(defun ui-color-rgb (designator &optional (ui *ui*))
  "The 24-bit colour for DESIGNATOR: a theme role keyword, a palette index or (:rgb value)."
  (let ((value (if (keywordp designator)
                   (getf (ui-theme ui) designator 7)
                   designator)))
    (cond ((integerp value) (color-rgb (logand value 15)))
          ((and (consp value) (eq (first value) :rgb)) (second value))
          (t (color-rgb 7)))))

(defun ui-color (designator &optional (ui *ui*))
  "The colour for DESIGNATOR as raclette has it."
  (logior (ash (ui-color-rgb designator ui) 8) 255))

(defun load-fonts (ui size)
  "Give UI its fonts at SIZE. Both are read before anything is changed, so a
font that cannot be leaves the UI as it was (item 166)."
  (let ((fonts (list :regular (open-ui-font :regular) :bold (open-ui-font :bold))))
    (multiple-value-bind (width line-height text-top) (font-metrics (getf fonts :regular) size)
      (setf (ui-size ui) size
            (ui-fonts ui) fonts
            (ui-cell-width ui) width
            (ui-line-height ui) line-height
            (ui-text-top ui) text-top
            (ui-dirty ui) t)))
  ui)

(defun ui-font-size-setting (height)
  (let ((size (setting :font-size)))
    (if (realp size) (clamp-font-size size) (default-font-size height))))

(defun open-ui (window width height &key size)
  "A UI context drawing in WINDOW, of raclette, on WIDTH by HEIGHT pixels, with
the font at SIZE (by default the saved size, or one that suits the height)."
  (load-fonts (make-ui :window window :width width :height height)
              (or size (ui-font-size-setting height))))

(defun close-ui (&optional (ui *ui*))
  "Forget UI and its canvases; the window it drew in stays."
  (when ui
    (clrhash (ui-canvases ui))
    (when (eq ui *ui*) (setf *ui* nil)))
  nil)

(defun set-ui-font-size (size &key (ui *ui*) (save t))
  "Change the UI font size; with SAVE, remember it. The settings file is
written when the key is let go, or on the way out, not at every repeat of a
key held down (item 153)."
  (let ((size (clamp-font-size size)))
    (unless (= size (ui-size ui))
      (load-fonts ui size))
    (when save (change-setting :font-size size))
    size))

(defun resize-ui (width height &optional (ui *ui*))
  "Follow a new window size: the layout reflows on the next redraw."
  (setf (ui-width ui) width (ui-height ui) height (ui-dirty ui) t)
  (unless (realp (setting :font-size))
    (set-ui-font-size (default-font-size height) :ui ui :save nil))
  ui)

(defvar *redraw-count* 0
  "How many times a redraw was asked for, of any UI: the phone's view (item
093) draws again when it changed, whichever UI the change was made in.")

(defun request-redraw (&optional (ui *ui*))
  (incf *redraw-count*)
  (when ui (setf (ui-dirty ui) t)))

;;; Metrics for monospace layout.

(defun text-cell-position (column row &optional (ui *ui*))
  "The pixel position of the top-left of text cell COLUMN, ROW."
  (values (* column (ui-cell-width ui)) (* row (ui-line-height ui))))

(defun ui-columns (&optional (ui *ui*))
  (floor (ui-width ui) (ui-cell-width ui)))

(defun ui-rows (&optional (ui *ui*))
  (floor (ui-height ui) (ui-line-height ui)))

;;; Drawing.

(defmacro drawing (() &body body)
  "Run BODY, which draws with raclette, on *UI* inside its clip."
  `(flet ((body () ,@body))
     (declare (dynamic-extent #'body))
     (call-drawing #'body)))

(defun call-drawing (body)
  (critical-section
    (rl:with-drawing ((ui-window *ui*))
      (if (ui-clip *ui*)
          (destructuring-bind (x y width height) (ui-clip *ui*)
            (rl:with-clip (x y width height) (funcall body)))
          (funcall body)))))

(defun ui-clear (&optional (color :background))
  "Begin a new picture of the whole UI, filled with COLOR."
  (critical-section (rl:begin-drawing (ui-window *ui*)))
  (drawing () (rl:clear (ui-color color))))

(defun fill-pixels (x y width height color)
  "Fill whole pixels with COLOR, of raclette."
  (rl:draw-rectangle (round x) (round y) (round width) (round height) color))

(defun ui-fill-rect (x y width height &optional (color :panel))
  (drawing () (fill-pixels x y width height (ui-color color))))

(defun ui-rect (x y width height &optional (color :border))
  "Draw a one-pixel rectangle outline."
  (let ((x (round x)) (y (round y)) (width (round width)) (height (round height)) (color (ui-color color)))
    (when (and (plusp width) (plusp height))
      (drawing ()
        (fill-pixels x y width 1 color)
        (fill-pixels x (+ y height -1) width 1 color)
        (fill-pixels x (1+ y) 1 (- height 2) color)
        (fill-pixels (+ x width -1) (1+ y) 1 (- height 2) color)))))

(defun draw-pixel-line (x0 y0 x1 y1 color)
  "A line one pixel thick with the pixels X0, Y0 and X1, Y1 as its ends."
  (let ((x0 (round x0)) (y0 (round y0)) (x1 (round x1)) (y1 (round y1)))
    (if (or (= x0 x1) (= y0 y1))
        (fill-pixels (min x0 x1) (min y0 y1) (1+ (abs (- x1 x0))) (1+ (abs (- y1 y0))) color)
        ;; Half a pixel longer at each end than from middle to middle, so that
        ;; lines that go on from each other have no gap between them.
        (let* ((dx (- x1 x0)) (dy (- y1 y0)) (length (sqrt (+ (* dx dx) (* dy dy))))
               (ex (/ dx length 2)) (ey (/ dy length 2)))
          (rl:draw-line (+ x0 1/2 (- ex)) (+ y0 1/2 (- ey)) (+ x1 1/2 ex) (+ y1 1/2 ey) color)))))

(defun ui-line (x0 y0 x1 y1 &optional (color :border))
  (drawing () (draw-pixel-line x0 y0 x1 y1 (ui-color color))))

(defun drawable-text (string font)
  "STRING with ? for each character that FONT has no picture of."
  (flet ((drawable-p (char)
           (or (char<= #\Space char #\~) (rl:font-covers-p font char))))
    (if (every #'drawable-p string)
        string
        (map 'string (lambda (char) (if (drawable-p char) char #\?)) string))))

(defun ui-text (string x y &key (color :text) (style :regular) background)
  "Draw STRING with its top-left at pixel X, Y, one character per cell;
with BACKGROUND, fill the cells first. Returns the x after the text."
  (let* ((ui *ui*) (font (getf (ui-fonts ui) style)) (width (* (ui-cell-width ui) (length string))))
    (drawing ()
      (when background
        (fill-pixels x y width (ui-line-height ui) (ui-color background)))
      (rl:draw-text (drawable-text string font) (round x) (+ (round y) (ui-text-top ui)) (ui-color color)
                    :font font :size (ui-size ui) :advance (ui-cell-width ui)))
    (+ x width)))

;;; Labels: the words on buttons, tabs and panels, in raclette's proportional
;;; font. Code, the console and whatever stands in columns keep to the cells.
;;; A label is no wider than its characters' cells but for a row of the widest
;;; letters, so room counted in cells holds it.

(defun label-size (size)
  "The font size a label has where text in cells has SIZE: a whole number,
at which letters are sharpest and drawn quickest."
  (max 1 (round (* 0.96 size))))

(defun label-font (char)
  "The font CHAR of a label is drawn in: the proportional one, or that of the cells for a sign it lacks."
  (if (or (char<= #\Space char #\~) (rl:font-covers-p rl:*font* char))
      rl:*font*
      (getf (ui-fonts *ui*) :regular)))

(defun label-runs (string)
  "STRING as (font start end) for each part of it that one font draws."
  (let ((runs '()))
    (loop for char across string
          for i from 0
          for font = (label-font char)
          do (if (and runs (eq font (first (first runs))))
                 (setf (third (first runs)) (1+ i))
                 (push (list font i (1+ i)) runs)))
    (nreverse runs)))

(defun label-pixels (string &key (size (ui-size *ui*)))
  "The width of STRING as UI-LABEL draws it, in whole pixels."
  (ceiling (loop for (font start end) in (label-runs string)
                 sum (rl:text-width string :font font :size (label-size size) :start start :end end))))

(defun ui-label (string x y &key (color :text) (size (ui-size *ui*)))
  "Draw STRING as a label in the line of text whose top left is at X, Y;
return the x after it."
  (let ((size (label-size size)) (x (round x)) (line (ui-line-height *ui*)))
    (drawing ()
      (loop for (font start end) in (label-runs string)
            for top = (+ (round y) (/ (- line (rl:line-height :font font :size size)) 2))
            do (setf x (rl:draw-text string x top (ui-color color)
                                     :font font :size size :start start :end end))))
    x))

(defun fit-label (string width)
  "STRING, or as much of its beginning as is no wider than WIDTH pixels, with … after it."
  (if (<= (label-pixels string) width)
      string
      (loop for end from (1- (length string)) downto 1
            for text = (concatenate 'string (string-right-trim " " (subseq string 0 end)) "…")
            when (<= (label-pixels text) width) return text
            finally (return ""))))

;;; Rounded shapes and icons, with smooth edges.

(defun ui-round-rect (x y width height &key (color :control) outline (radius (corner-radius)))
  "A rectangle with round corners, filled, or with OUTLINE, a thickness, only its edge."
  (when (and (plusp width) (plusp height))
    (drawing ()
      (rl:draw-rectangle (round x) (round y) (round width) (round height) (ui-color color)
                         :radius (min radius (/ width 2) (/ height 2)) :outline outline))))

(defun corner-radius ()
  "How round the corners of buttons are."
  (max 2 (round (ui-line-height *ui*) 4)))

(defun ui-smooth-line (points &key (color :text) (thickness 2))
  "A line through POINTS, a list of x y x y ..., with smooth edges."
  (drawing () (rl:draw-lines points (ui-color color) :thickness thickness)))

(defun ui-ellipse (x y radius-x radius-y &key (color :text) outline)
  "An ellipse around X, Y with smooth edges, filled, or with OUTLINE, a thickness, only its edge."
  (drawing () (rl:draw-ellipse x y radius-x radius-y (ui-color color) :outline outline)))

(defun mixed-color (color ground part)
  "A colour PART, from 0 to 1, of the way from GROUND to COLOR."
  (let ((above (ui-color-rgb color)) (below (ui-color-rgb ground)))
    (flet ((mix (place)
             (let ((from (ldb (byte 8 place) below))
                   (to (ldb (byte 8 place) above)))
               (ash (+ from (round (* part (- to from)))) place))))
      (list :rgb (+ (mix 16) (mix 8) (mix 0))))))

(defun draw-shape (shape color)
  "Draw SHAPE, one part of an icon (icons.lisp), in the icon's own units."
  (destructuring-bind (kind . places) shape
    (ecase kind
      (:line (rl:draw-lines places color :thickness 1.8))
      (:box (destructuring-bind (x y width height) places
              (rl:draw-rectangle x y width height color :radius 1.5 :outline 1.8)))
      (:block (destructuring-bind (x y width height) places
                (rl:draw-rectangle x y width height color)))
      (:ring (destructuring-bind (x y radius &optional (start 0) (end 360)) places
               (rl:draw-circle x y radius color :outline 1.8 :start start :end end)))
      (:dot (destructuring-bind (x y radius) places
              (rl:draw-circle x y radius color)))
      (:triangle (apply #'rl:draw-triangle (append places (list color)))))))

(defun ui-shapes (shapes x y size &optional (color :text))
  "Draw SHAPES, which are made for a square of 20 by 20, SIZE pixels wide with the top left at X, Y."
  (drawing ()
    (rl:with-transform (:x (round x) :y (round y) :scale (/ size 20.0))
      (dolist (shape shapes)
        (draw-shape shape (ui-color color))))))

(defun ui-text-runs (runs x y)
  "Draw RUNS, a list of (string color &optional style), one after another
from pixel X, Y; return the x after the last."
  (loop for (string color style) in runs
        do (setf x (ui-text string x y :color color :style (or style :regular))))
  x)

(defun set-ui-clip (x y width height)
  "Limit drawing to the rectangle at X, Y; with X nil, allow the whole UI again."
  (setf (ui-clip *ui*) (and x (list (round x) (round y) (round width) (round height)))))

(defmacro with-ui-clip ((x y width height) &body body)
  "Run BODY with drawing limited to the rectangle at X, Y of WIDTH by HEIGHT pixels."
  `(progn
     (set-ui-clip ,x ,y ,width ,height)
     (unwind-protect (progn ,@body)
       (set-ui-clip nil nil nil nil))))

;;; Pixel canvases: the sprite sheet or the map, shown in the UI scaled with
;;; nearest-neighbour filtering. raclette copies a canvas to the graphics card
;;; when it is shown, if it was changed.

(defstruct canvas
  (image nil)                           ; of raclette
  (kept nil))                           ; what its owner keeps to know when to refresh it (item 148)

(defun make-ui-canvas (width height)
  "A canvas of WIDTH by HEIGHT palette pixels, black."
  (make-canvas :image (rl:make-image width height :color rl:+black+ :filter :nearest)))

(defun ui-canvas (owner width height &optional (ui *ui*))
  "The WIDTH by HEIGHT canvas OWNER (an editor or widget) draws on UI with,
made the first time. Each UI keeps its own, since the window and the phone
(item 093) may show an owner differently in one frame."
  (let ((canvases (ui-canvases ui)))
    (or (gethash owner canvases)
        (setf (gethash owner canvases) (make-ui-canvas width height)))))

(defun update-canvas-region (canvas indexed x y width height &optional (palette *color-palette*))
  "Refresh the WIDTH by HEIGHT region at X, Y of CANVAS from INDEXED, palette
indices for the whole canvas row by row: only that region is converted (item 148)."
  (let* ((image (canvas-image canvas)) (pixels (rl:image-pixels image)) (stride (rl:image-width image)))
    (loop for row from y below (+ y height)
          do (loop for i from (+ x (* row stride)) repeat width
                   do (setf (aref pixels i) (aref palette (logand 15 (aref indexed i))))))
    (rl:touch image)
    canvas))

(defun update-canvas (canvas indexed &optional (palette *color-palette*))
  "Fill CANVAS from INDEXED, a vector of palette indices row by row."
  (let ((image (canvas-image canvas)))
    (update-canvas-region canvas indexed 0 0 (rl:image-width image) (rl:image-height image) palette)))

(defun draw-canvas-region (canvas sx sy sw sh x y width height &optional (tint rl:+white+))
  "Draw the SW by SH region of CANVAS at SX, SY into WIDTH by HEIGHT pixels at
X, Y, its colours multiplied by TINT."
  (drawing ()
    (rl:draw-image (canvas-image canvas) (round x) (round y) :width (round width) :height (round height)
                                                             :source (list sx sy sw sh) :tint tint)))

(defun draw-canvas (canvas x y &key (zoom 1))
  "Draw CANVAS at X, Y, ZOOM screen pixels per canvas pixel."
  (let* ((image (canvas-image canvas)) (width (rl:image-width image)) (height (rl:image-height image)))
    (draw-canvas-region canvas 0 0 width height x y (* zoom width) (* zoom height))))

;;; Colour 0 as see-through, and faint lines (item 137): the sprite editor
;;; draws the sheet with colour 0 transparent over a checker, and lines
;;; between the pixels that show on every colour without standing out.

(defparameter *checker-rgb* '(#x3a3e57 #x464b68)
  "The checker's two colours: greys that are no palette colour and lighter
than its dark ones, so neither the checker is taken for pixels drawn nor
dark pixels for the checker.")

(defparameter *checker-squares* 512 "Squares across and down the checker canvas.")

(defvar *see-through-palette*
  (let ((colors (copy-seq *color-palette*)))
    (setf (aref colors 0) 0)
    colors)
  "*COLOR-PALETTE* with colour 0 transparent.")

(defun checker-image ()
  "One pixel for each square of the checker."
  (let ((colors (mapcar (lambda (rgb) (logior (ash rgb 8) 255)) *checker-rgb*)))
    (flet ((color-at (x y) (elt colors (logand 1 (+ x y)))))
      (rl:generate-image *checker-squares* *checker-squares* #'color-at :filter :nearest))))

(defun checker-canvas ()
  "A canvas of squares in the checker's colours, made once for each UI."
  (let ((canvases (ui-canvases *ui*)))
    (or (gethash :checker canvases)
        (setf (gethash :checker canvases) (make-canvas :image (checker-image))))))

(defun draw-checker (x y width height columns rows)
  "A checker of COLUMNS by ROWS squares stretched over WIDTH by HEIGHT pixels at X, Y."
  (draw-canvas-region (checker-canvas) 0 0 (max 1 (min columns *checker-squares*))
                      (max 1 (min rows *checker-squares*)) x y width height))

(defun draw-faded-canvas-region (canvas sx sy sw sh x y width height)
  "As DRAW-CANVAS-REGION, half way between the canvas and what is under it:
what a tool will put down, before it does (item 140)."
  (draw-canvas-region canvas sx sy sw sh x y width height #xFFFFFF80))

(defun ui-faint-line (x0 y0 x1 y1)
  "A line half way from what is under it to grey: it shows on every palette
colour, black and white alike, and stays in the background."
  (drawing () (draw-pixel-line x0 y0 x1 y1 #x80808070)))

;;; A UI in memory, drawn without the graphics card: the phone's (item 093), and
;;; for tests.

(defun make-memory-ui (width height &key (size 16))
  "A UI context that draws on a new image in memory: read it with READ-UI-PIXELS."
  (open-ui (rl:make-offscreen-window width height) width height :size size))

(defun read-ui-pixels (&optional (ui *ui*) pixels)
  "What has been drawn on UI since UI-CLEAR as 32-bit #xAARRGGBB values, row by
row: into PIXELS when given (an (unsigned-byte 32) vector of the UI's width
times height), else into a new vector."
  (critical-section
    (image-argb (rl:window-image (ui-window ui))
                (or pixels (make-array (* (ui-width ui) (ui-height ui)) :element-type '(unsigned-byte 32))))))

(defun open-window-ui (&optional (platform *platform*))
  "Make *UI* draw on PLATFORM's window."
  (multiple-value-bind (width height) (window-size platform)
    (setf *ui* (open-ui (platform-window platform) width height))))
