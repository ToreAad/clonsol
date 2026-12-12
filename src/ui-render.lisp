(in-package #:clonsol.console)

;;; The UI layer (design.md, "Display"): drawing at the window's own
;;; resolution for the console, the editors and the panels. Text is
;;; JetBrains Mono through SDL2_ttf, drawn from a glyph atlas built once per
;;; font size, so a screen of code is a series of texture copies. With
;;; platform.lisp, the only code that calls SDL.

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

(defun open-ui-font (size &optional (style :regular))
  "Open the UI font at SIZE pixels, initialising SDL2_ttf if needed."
  (let ((path (or (ui-font-path style)
                  (error "The UI font ~A was not found; set CLONSOL_FONT_DIR."
                         (getf *ui-font-files* style)))))
    (with-sdl
      (when (zerop (sdl2-ttf:was-init)) (sdl2-ttf:init))
      (sdl2-ttf:open-font (namestring path) size))))

(defun close-ui-font (font)
  (with-sdl (sdl2-ttf:close-font font)))

(defun font-cell-width (size)
  "The cell width of the UI font at SIZE pixels, measured on the opened font
without building its atlases."
  (let ((font (open-ui-font (clamp-font-size size))))
    (unwind-protect (with-sdl (values (font-metrics font)))
      (close-ui-font font))))

(defun font-cell-size (size)
  "The cell width and the line height of the UI font at SIZE pixels, as a UI
has them, measured on the opened font without building its atlases."
  (let ((font (open-ui-font (clamp-font-size size))))
    (unwind-protect
         (with-sdl
           (multiple-value-bind (width height line-height) (font-metrics font)
             (values width (max height line-height))))
      (close-ui-font font))))

(defun clamp-font-size (size)
  (destructuring-bind (low high) *ui-font-size-range*
    (max low (min high (round size)))))

(defun default-font-size (window-height)
  "The font size that fits about 45 lines of code in WINDOW-HEIGHT pixels."
  (clamp-font-size (/ window-height 45 4/3)))

;;; Theme: UI colours are palette colours, named by role.

(defparameter *default-theme*
  '(:background 1 :panel 0 :border 5 :text 7 :dim 6 :selection 2 :cursor 10
    :accent 12 :error 8 :warning 9 :ok 11 :comment 6 :string 11 :number 14
    ;; Parentheses by depth (item 186): yellow and orange first, which no
    ;; other code is written in, so the outermost levels stand apart from
    ;; names, strings and numbers.
    :keyword 13 :definition 12 :parens (10 9 12 11 14 13))
  "Theme roles and the palette colours they use.")

;;; The UI context: a renderer, its size, the fonts and their atlases.

(defstruct atlas
  texture
  (columns 32)
  (slots (make-hash-table) :type hash-table))     ; character -> slot number

(defstruct ui
  renderer
  (width 0) (height 0)
  (size 0)
  (fonts '())                                      ; style -> TTF font
  (atlases '())                                    ; style -> atlas
  (extra-glyphs (make-hash-table :test #'equal))   ; (style . char) -> texture or :none
  (cell-width 0) (cell-height 0) (line-height 0) (ascent 0)
  (theme *default-theme*)
  (dirty t)
  (source-rect (sdl2:make-rect 0 0 0 0))
  (dest-rect (sdl2:make-rect 0 0 0 0))
  (clip-rect (sdl2:make-rect 0 0 0 0))                ; the clip, set again for each call (item 166)
  (canvases (make-hash-table :test #'eq)))           ; owner -> canvas made with this renderer

(defvar *ui* nil "The UI context drawn on.")

(defparameter *atlas-characters*
  (coerce (append (loop for code from 32 to 126 collect (code-char code))
                  (loop for code from 160 to 255 collect (code-char code))
                  (coerce "–—‘’“”…•→←↑↓√≤≥≠λ" 'list))
          'string)
  "Characters drawn into the atlas: ASCII, Latin-1 (with æ, ø, å) and some punctuation.
Other characters get a texture of their own the first time they are drawn.")

(defun ui-color-rgb (designator &optional (ui *ui*))
  "The 24-bit colour for DESIGNATOR: a theme role keyword or a palette index."
  (let ((value (if (keywordp designator)
                   (getf (ui-theme ui) designator 7)
                   designator)))
    (color-rgb (if (integerp value) (logand value 15) 7))))

;;; Glyphs: each is rendered white, so drawing it in a colour is a colour
;;; modulation of the texture copy.

(defun render-glyph-surface (font char)
  "A new surface with CHAR drawn white on transparent; the caller frees it."
  (let ((surface (sdl2-ttf:render-utf8-blended font (string char) 255 255 255 255)))
    ;; SDL2_ttf frees its surfaces when they are garbage collected; this one
    ;; is freed by hand, so the finalizer must not free it again.
    (autowrap:autocollect-cancel surface)
    surface))

(defun font-metrics (font)
  "Cell width, glyph height, line height and ascent of the monospace FONT."
  (values (sdl2-ttf:size-utf8 font "M")
          (sdl2-ffi.functions:ttf-font-height font)
          (sdl2-ffi.functions:ttf-font-line-skip font)
          (sdl2-ffi.functions:ttf-font-ascent font)))

(defun glyph-provided-p (font char)
  (let ((code (char-code char)))
    (and (< code 65536) (plusp (sdl2-ffi.functions:ttf-glyph-is-provided font code)))))

(defun blit-glyph (font char atlas-surface x y width height)
  "Draw CHAR into ATLAS-SURFACE with its cell at X, Y."
  (let ((glyph (render-glyph-surface font char)))
    (unwind-protect
         (progn
           (sdl2-ffi.functions:sdl-set-surface-blend-mode glyph 0)
           (sdl2:blit-surface glyph (sdl2:make-rect 0 0 width height)
                              atlas-surface (sdl2:make-rect x y width height)))
      (sdl2:free-surface glyph))))

(defun new-atlas-surface (columns rows cell-width cell-height)
  (sdl2-ffi.functions:sdl-create-rgb-surface-with-format
   0 (* columns cell-width) (* rows cell-height) 32 sdl2-ffi:+sdl-pixelformat-argb8888+))

(defun fill-atlas (atlas font chars surface width height)
  "Draw CHARS into SURFACE, cell by cell, recording their slots in ATLAS.
Characters that draw nothing (spaces, the soft hyphen) get no slot."
  (loop for char across chars
        for slot from 0
        do (multiple-value-bind (row column) (floor slot (atlas-columns atlas))
             (when (ignore-errors
                    (blit-glyph font char surface (* column width) (* row height) width height)
                    t)
               (setf (gethash char (atlas-slots atlas)) slot)))))

(defun build-atlas (ui font)
  "An atlas of *ATLAS-CHARACTERS* in FONT for UI's renderer."
  (let* ((atlas (make-atlas))
         (chars (remove-if-not (lambda (char) (glyph-provided-p font char)) *atlas-characters*))
         (width (ui-cell-width ui)) (height (ui-cell-height ui))
         (rows (ceiling (length chars) (atlas-columns atlas)))
         (surface (new-atlas-surface (atlas-columns atlas) rows width height)))
    (unwind-protect
         (progn
           (fill-atlas atlas font chars surface width height)
           (setf (atlas-texture atlas) (sdl2:create-texture-from-surface (ui-renderer ui) surface)))
      (sdl2:free-surface surface))
    (sdl2:set-texture-blend-mode (atlas-texture atlas) :blend)
    atlas))

(defun destroy-glyphs (ui)
  (loop for (nil atlas) on (ui-atlases ui) by #'cddr
        do (sdl2:destroy-texture (atlas-texture atlas)))
  (loop for texture being the hash-values of (ui-extra-glyphs ui)
        unless (eq texture :none) do (sdl2:destroy-texture texture))
  (clrhash (ui-extra-glyphs ui))
  (setf (ui-atlases ui) '()))

(defun close-fonts (ui)
  (loop for (nil font) on (ui-fonts ui) by #'cddr
        do (sdl2-ttf:close-font font))
  (setf (ui-fonts ui) '()))

(defun measure-fonts (ui)
  (multiple-value-bind (width height line-height ascent)
      (font-metrics (getf (ui-fonts ui) :regular))
    (setf (ui-cell-width ui) width (ui-cell-height ui) height
          (ui-line-height ui) (max height line-height) (ui-ascent ui) ascent)))

(defun load-fonts (ui size)
  "Open the fonts at SIZE, measure them and build their atlases. The new
fonts are opened before the old ones are closed, so a font that does not
open leaves the UI as it was (item 166)."
  (with-sdl
    (let* ((regular (open-ui-font size :regular))
           (bold (handler-case (open-ui-font size :bold)
                   (error (condition) (close-ui-font regular) (error condition)))))
      (destroy-glyphs ui)
      (close-fonts ui)
      (setf (ui-size ui) size
            (ui-fonts ui) (list :regular regular :bold bold)))
    (measure-fonts ui)
    (setf (ui-atlases ui)
          (loop for (style font) on (ui-fonts ui) by #'cddr
                append (list style (build-atlas ui font)))
          (ui-dirty ui) t)
    ui))

(defun ui-font-size-setting (height)
  (let ((size (setting :font-size)))
    (if (realp size) (clamp-font-size size) (default-font-size height))))

(defun open-ui (renderer width height &key size)
  "A UI context drawing with RENDERER on WIDTH by HEIGHT pixels, with the
font at SIZE (by default the saved size, or one that suits the height)."
  (load-fonts (make-ui :renderer renderer :width width :height height)
              (or size (ui-font-size-setting height))))

(defun close-ui (&optional (ui *ui*))
  (when ui
    (with-sdl
      (destroy-glyphs ui)
      (destroy-ui-canvases ui)
      (close-fonts ui))
    (when (eq ui *ui*) (setf *ui* nil)))
  nil)

(defun set-ui-font-size (size &key (ui *ui*) (save t))
  "Change the UI font size, rebuilding the atlases; with SAVE, remember it.
The settings file is written when the key is let go, or on the way out,
not at every repeat of a key held down (item 153)."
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

(defun set-draw-color (rgb &optional (ui *ui*))
  (multiple-value-bind (r g b) (rgb-components rgb)
    (sdl2:set-render-draw-color (ui-renderer ui) r g b 255)))

(declaim (inline pixel))
(defun pixel (value)
  (if (integerp value) value (round value)))

(defun set-rect (rect x y w h)
  (plus-c:c-let ((r sdl2-ffi:sdl-rect :from rect))
    (setf (r :x) (pixel x) (r :y) (pixel y) (r :w) (pixel w) (r :h) (pixel h)))
  rect)

(defun ui-clear (&optional (color :background))
  "Fill the whole UI with COLOR."
  (with-sdl
    (set-draw-color (ui-color-rgb color))
    (sdl2:render-clear (ui-renderer *ui*))))

(defun ui-fill-rect (x y width height &optional (color :panel))
  (with-sdl
    (set-draw-color (ui-color-rgb color))
    (sdl2:render-fill-rect (ui-renderer *ui*) (set-rect (ui-dest-rect *ui*) x y width height))))

(defun ui-rect (x y width height &optional (color :border))
  "Draw a one-pixel rectangle outline."
  (with-sdl
    (set-draw-color (ui-color-rgb color))
    (sdl2:render-draw-rect (ui-renderer *ui*) (set-rect (ui-dest-rect *ui*) x y width height))))

(defun ui-line (x0 y0 x1 y1 &optional (color :border))
  (with-sdl
    (set-draw-color (ui-color-rgb color))
    (sdl2:render-draw-line (ui-renderer *ui*) (round x0) (round y0) (round x1) (round y1))))

(defun make-glyph-texture (ui style char)
  "A texture of its own for CHAR, or :none if the font lacks it or it draws nothing."
  (let* ((font (getf (ui-fonts ui) style))
         (surface (and (glyph-provided-p font char)
                       (ignore-errors (render-glyph-surface font char)))))
    (if surface
        (prog1 (sdl2:create-texture-from-surface (ui-renderer ui) surface)
          (sdl2:free-surface surface))
        :none)))

(defun extra-glyph-texture (ui style char)
  "The texture for CHAR, which is not in the atlas, made the first time it is needed."
  (let ((key (cons style char)))
    (or (gethash key (ui-extra-glyphs ui))
        (setf (gethash key (ui-extra-glyphs ui)) (make-glyph-texture ui style char)))))

(defun blit-glyph-cell (ui texture source-x source-y x y)
  (let ((width (ui-cell-width ui)) (height (ui-cell-height ui)))
    (sdl2-ffi.functions:sdl-render-copy
     (ui-renderer ui) texture
     (set-rect (ui-source-rect ui) source-x source-y width height)
     (set-rect (ui-dest-rect ui) x y width height))))

(defun draw-extra-glyph (ui atlas style char x y rgb)
  (let ((texture (extra-glyph-texture ui style char)))
    (if (eq texture :none)
        (draw-glyph-at ui atlas style #\? x y rgb)
        (multiple-value-bind (r g b) (rgb-components rgb)
          (sdl2:set-texture-color-mod texture r g b)
          (blit-glyph-cell ui texture 0 0 x y)))))

(defun draw-glyph-at (ui atlas style char x y rgb)
  "Copy CHAR's glyph to X, Y: from the atlas, from its own texture, or as ?."
  (let ((slot (gethash char (atlas-slots atlas))))
    (if slot
        (multiple-value-bind (row column) (floor slot (atlas-columns atlas))
          (blit-glyph-cell ui (atlas-texture atlas)
                      (* column (ui-cell-width ui)) (* row (ui-cell-height ui)) x y))
        (draw-extra-glyph ui atlas style char x y rgb))))

(defun ui-text (string x y &key (color :text) (style :regular) background)
  "Draw STRING with its top-left at pixel X, Y, one character per cell;
with BACKGROUND, fill the cells first. Returns the x after the text."
  (let* ((ui *ui*)
         (atlas (getf (ui-atlases ui) style))
         (rgb (ui-color-rgb color))
         (width (ui-cell-width ui)))
    (when background
      (ui-fill-rect x y (* width (length string)) (ui-line-height ui) background))
    (with-sdl
      (multiple-value-bind (r g b) (rgb-components rgb)
        (sdl2:set-texture-color-mod (atlas-texture atlas) r g b))
      (loop for char across string
            for cx from x by width
            unless (char= char #\Space)
              do (draw-glyph-at ui atlas style char cx y rgb)))
    (+ x (* width (length string)))))

(defun ui-text-runs (runs x y)
  "Draw RUNS, a list of (string color &optional style), one after another
from pixel X, Y; return the x after the last."
  (loop for (string color style) in runs
        do (setf x (ui-text string x y :color color :style (or style :regular))))
  x)

(defun set-ui-clip (x y width height)
  "Limit drawing to the rectangle at X, Y; with X nil, allow the whole UI again."
  (with-sdl
    (sdl2-ffi.functions:sdl-render-set-clip-rect
     (ui-renderer *ui*)
     (if x
         (set-rect (ui-clip-rect *ui*) (round x) (round y) (round width) (round height))
         (cffi:null-pointer)))))

(defmacro with-ui-clip ((x y width height) &body body)
  "Run BODY with drawing limited to the rectangle at X, Y of WIDTH by HEIGHT pixels."
  `(progn
     (set-ui-clip ,x ,y ,width ,height)
     (unwind-protect (progn ,@body)
       (set-ui-clip nil nil nil nil))))

;;; Pixel canvases: the game screen, the sprite sheet or the map, shown in
;;; the UI as textures scaled with nearest-neighbour filtering.

(defstruct canvas
  texture
  (width 0) (height 0)
  (pixels nil :type (or null (simple-array (unsigned-byte 32) (*))))
  (kept nil))                           ; what its owner keeps to know when to refresh it (item 148)

(defun make-ui-canvas (width height &optional (ui *ui*))
  "A canvas of WIDTH by HEIGHT palette pixels."
  (with-sdl
    (let ((texture (sdl2:create-texture (ui-renderer ui) :argb8888 :streaming width height)))
      (sdl2-ffi.functions:sdl-set-texture-scale-mode texture 0)
      (make-canvas :texture texture :width width :height height
                   :pixels (make-array (* width height) :element-type '(unsigned-byte 32))))))

(defun destroy-canvas (canvas)
  (with-sdl (sdl2:destroy-texture (canvas-texture canvas))))

(defun ui-canvas (owner width height &optional (ui *ui*))
  "The WIDTH by HEIGHT canvas OWNER (an editor or widget) draws on UI with,
made the first time. A canvas is a texture of the renderer that made it,
which no other renderer can draw, so each UI keeps its own: the window and
the phone (item 093) each draw the sprite sheet with theirs."
  (let ((canvases (ui-canvases ui)))
    (or (gethash owner canvases)
        (setf (gethash owner canvases) (make-ui-canvas width height ui)))))

(defun destroy-ui-canvases (ui)
  (maphash (lambda (owner canvas) (declare (ignore owner)) (destroy-canvas canvas))
           (ui-canvases ui))
  (clrhash (ui-canvases ui)))

(defun update-canvas (canvas indexed &optional (palette *argb-palette*))
  "Fill CANVAS from INDEXED, a vector of palette indices row by row."
  (let ((pixels (canvas-pixels canvas)))
    (dotimes (i (length pixels))
      (setf (aref pixels i) (aref palette (logand 15 (aref indexed i)))))
    (with-sdl
      (sb-sys:with-pinned-objects (pixels)
        (sdl2:update-texture (canvas-texture canvas) nil (sb-sys:vector-sap pixels)
                             (* 4 (canvas-width canvas)))))
    canvas))

(defun update-canvas-region (canvas indexed x y width height &optional (palette *argb-palette*))
  "Refresh the WIDTH by HEIGHT region at X, Y of CANVAS from INDEXED, palette
indices for the whole canvas row by row: only that region is converted and
uploaded (item 148)."
  (let ((pixels (canvas-pixels canvas))
        (stride (canvas-width canvas)))
    (loop for row from y below (+ y height)
          do (loop for i from (+ x (* row stride)) repeat width
                   do (setf (aref pixels i) (aref palette (logand 15 (aref indexed i))))))
    (with-sdl
      (sb-sys:with-pinned-objects (pixels)
        (sdl2:update-texture (canvas-texture canvas) (set-rect (ui-source-rect *ui*) x y width height)
                             (sb-sys:sap+ (sb-sys:vector-sap pixels) (* 4 (+ x (* y stride))))
                             (* 4 stride))))
    canvas))

(defun draw-canvas (canvas x y &key (zoom 1) width height)
  "Draw CANVAS at X, Y, ZOOM screen pixels per canvas pixel (or stretched to WIDTH by HEIGHT)."
  (let ((rect (set-rect (ui-dest-rect *ui*) x y
                        (or width (* zoom (canvas-width canvas)))
                        (or height (* zoom (canvas-height canvas))))))
    (with-sdl
      (sdl2-ffi.functions:sdl-render-copy (ui-renderer *ui*) (canvas-texture canvas) nil rect))))

(defun draw-canvas-region (canvas sx sy sw sh x y width height)
  "Draw the SW by SH region of CANVAS at SX, SY into WIDTH by HEIGHT pixels at X, Y."
  (let ((source (set-rect (ui-source-rect *ui*) sx sy sw sh))
        (dest (set-rect (ui-dest-rect *ui*) x y width height)))
    (with-sdl
      (sdl2-ffi.functions:sdl-render-copy (ui-renderer *ui*) (canvas-texture canvas) source dest))))

;;; Colour 0 as see-through, and faint lines (item 137): the sprite editor
;;; draws the sheet with colour 0 transparent over a checker, and lines
;;; between the pixels that show on every colour without standing out.

(defparameter *checker-rgb* '(#x000000 #x3a3a3a)
  "The checker's two colours: black and a grey that is no palette colour,
so the checker is never taken for pixels drawn.")

(defparameter *checker-squares* 512 "Squares across and down the checker canvas.")

(defvar *see-through-palette*
  (let ((argb (copy-seq *argb-palette*)))
    (setf (aref argb 0) 0)
    argb)
  "The palette as 32-bit pixels with colour 0 transparent.")

(defun see-through-canvas (canvas)
  "Make CANVAS blend over what is under it, so its transparent pixels show it."
  (with-sdl (sdl2:set-texture-blend-mode (canvas-texture canvas) :blend))
  canvas)

(defun checker-canvas ()
  "A canvas of squares in the checker's colours, made once for each UI."
  (let ((canvases (ui-canvases *ui*)))
    (or (gethash :checker canvases)
        (let* ((count *checker-squares*)
               (canvas (make-ui-canvas count count))
               (indexed (make-array (* count count)))
               (colours (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)))
          (setf (aref colours 0) (logior #xff000000 (first *checker-rgb*))
                (aref colours 1) (logior #xff000000 (second *checker-rgb*)))
          (dotimes (i (length indexed))
            (multiple-value-bind (row column) (floor i count)
              (setf (aref indexed i) (logand 1 (+ row column)))))
          (update-canvas canvas indexed colours)
          (setf (gethash :checker canvases) canvas)))))

(defun draw-checker (x y width height columns rows)
  "A checker of COLUMNS by ROWS squares stretched over WIDTH by HEIGHT pixels at X, Y."
  (draw-canvas-region (checker-canvas) 0 0 (max 1 (min columns *checker-squares*))
                      (max 1 (min rows *checker-squares*)) x y width height))

(defun draw-faded-canvas-region (canvas sx sy sw sh x y width height)
  "As DRAW-CANVAS-REGION, half way between the canvas and what is under it:
what a tool will put down, before it does (item 140)."
  (let ((texture (canvas-texture canvas)))
    (with-sdl
      (sdl2:set-texture-blend-mode texture :blend)
      (sdl2:set-texture-alpha-mod texture 128))
    (unwind-protect (draw-canvas-region canvas sx sy sw sh x y width height)
      (with-sdl (sdl2:set-texture-alpha-mod texture 255)))))

(defun ui-faint-line (x0 y0 x1 y1)
  "A line half way from what is under it to grey: it shows on every palette
colour, black and white alike, and stays in the background."
  (with-sdl
    (let ((renderer (ui-renderer *ui*)))
      (sdl2:set-render-draw-blend-mode renderer :blend)
      (sdl2:set-render-draw-color renderer 128 128 128 112)
      (sdl2:render-draw-line renderer (round x0) (round y0) (round x1) (round y1))
      (sdl2:set-render-draw-blend-mode renderer :none))))

;;; Headless drawing, for tests: a software renderer on an in-memory surface.

(defstruct (surface-target (:conc-name target-)) surface renderer)

(defun make-surface-ui (width height &key size)
  "A UI context drawing on a new in-memory surface, and the target to free
with FREE-SURFACE-UI."
  (with-sdl
    (let* ((surface (sdl2-ffi.functions:sdl-create-rgb-surface-with-format
                     0 width height 32 sdl2-ffi:+sdl-pixelformat-argb8888+))
           (renderer (sdl2:create-software-renderer surface)))
      (values (open-ui renderer width height :size (or size 16))
              (make-surface-target :surface surface :renderer renderer)))))

(defun free-surface-ui (ui target)
  (close-ui ui)
  (with-sdl
    (sdl2:destroy-renderer (target-renderer target))
    (sdl2:free-surface (target-surface target))))

(defun read-ui-pixels (&optional (ui *ui*) pixels)
  "The UI's pixels as 32-bit #xAARRGGBB values, row by row: into PIXELS when
given (an (unsigned-byte 32) vector of the UI's width times height), else
into a new vector."
  (let* ((width (ui-width ui)) (height (ui-height ui))
         (pixels (or pixels (make-array (* width height) :element-type '(unsigned-byte 32)))))
    (assert (= (length pixels) (* width height)))
    (with-sdl
      (sb-sys:with-pinned-objects (pixels)
        (sdl2-ffi.functions:sdl-render-read-pixels
         (ui-renderer ui) nil sdl2-ffi:+sdl-pixelformat-argb8888+
         (sb-sys:vector-sap pixels) (* 4 width))))
    pixels))

(defun open-window-ui (&optional (platform *platform*))
  "Make *UI* draw on PLATFORM's window."
  (multiple-value-bind (width height) (window-size platform)
    (setf *ui* (open-ui (platform-renderer platform) width height))))
