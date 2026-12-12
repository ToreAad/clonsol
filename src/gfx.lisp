(in-package #:clonsol.runtime)

;;; The game screen: a 128x128 indexed framebuffer and the drawing
;;; primitives of design.md, "Runtime API" / "Graphics". Pure Lisp; the
;;; platform layer converts the framebuffer to pixels with SCREEN->ARGB.

(defconstant +screen-width+ 128)
(defconstant +screen-height+ 128)
(defconstant +screen-pixels+ (* +screen-width+ +screen-height+))

(deftype framebuffer () `(simple-array (unsigned-byte 8) (,+screen-pixels+)))
;; A screen or sheet coordinate after TO-COORD and the camera, or a sum of a
;; few: within 2^26. (signed-byte 30) is a fixnum on every implementation
;; clonsol runs on, ECL on wasm32 included, where a (signed-byte 32) is
;; not, and arithmetic on it boxes its results (item 152).
(deftype coord () '(signed-byte 30))

;; ECL, which compiles the browser's player, reads a constant from its
;; symbol at run time and then does generic arithmetic with it; a literal
;; is compiled as a number (item 167).
(defmacro literally (constant)
  "The value of the constant named CONSTANT, put in the code as a literal."
  (symbol-value constant))

(defun make-framebuffer ()
  (make-array +screen-pixels+ :element-type '(unsigned-byte 8) :initial-element 0))

(defvar *screen* (make-framebuffer)
  "The game screen that carts draw on.")

(declaim (type framebuffer *screen*))

(defun make-identity-map ()
  (let ((map (make-array 16 :element-type '(unsigned-byte 8))))
    (dotimes (i 16 map)
      (setf (aref map i) i))))

(defun make-default-transparency ()
  (let ((bits (make-array 16 :element-type 'bit :initial-element 0)))
    (setf (aref bits 0) 1)
    bits))

(defstruct (draw-state (:conc-name ds-))
  "Settings that every drawing call reads: colour, camera, clip, palette swaps."
  (color 7 :type color-index)
  (camera-x 0 :type coord)
  (camera-y 0 :type coord)
  ;; The clip rectangle in screen pixels, x0 and y0 inclusive, x1 and y1 exclusive.
  (clip-x0 0 :type coord)
  (clip-y0 0 :type coord)
  (clip-x1 +screen-width+ :type coord)
  (clip-y1 +screen-height+ :type coord)
  (draw-map (make-identity-map) :type (simple-array (unsigned-byte 8) (16)))
  (transparent (make-default-transparency) :type (simple-bit-vector 16)))

(defvar *draw-state* (make-draw-state))

(declaim (type draw-state *draw-state*))

(defun reset-draw-state ()
  "Restore the default colour, camera, clip, palette swaps and transparency."
  (setf *draw-state* (make-draw-state)))

;;; Argument normalisation: coordinates are floored, colours wrap to 0-15.

(declaim (inline to-coord to-color))

(defconstant +coord-limit+ (expt 2 24)
  "Coordinates are clamped to plus or minus this, far off the screen, so sums stay fixnums.")

(defun to-coord (value)
  ;; A fixnum is checked first, so ECL compares it as one (item 167).
  (if (and (typep value 'fixnum)
           (<= (- (literally +coord-limit+)) (the fixnum value) (literally +coord-limit+)))
      value
      (max (- +coord-limit+) (min (values (floor value)) +coord-limit+))))

(defun to-color (value)
  "The colour index for VALUE, or the current draw colour when VALUE is nil."
  (if value
      (logand (to-coord value) 15)
      (ds-color *draw-state*)))

;;; Drawing reads the clip rectangle, the draw map and the screen into
;;; locals once a call (WITH-CLIP): in the browser's player ECL compiles
;;; each read of a structure's slot as a call, and doing that for each pixel
;;; cost most of a primitive's time (item 167).

(defmacro screen-index (x y)
  "The screen's index of the pixel at X, Y (fixnums)."
  `(the fixnum (+ ,x (the fixnum (* ,y (literally +screen-width+))))))

(defmacro with-clip ((&optional (state '*draw-state*)) &body body)
  "Run BODY with STATE's clip rectangle in CLIP-X0, CLIP-Y0, CLIP-X1 and
CLIP-Y1, its draw map in DRAW-MAP and the screen in SCREEN, and with two
local macros that draw through them: (CLIPPED-PLOT X Y C) plots the screen
pixel X, Y if it is inside the clip rectangle, and (CLIPPED-SPAN X0 X1 Y C)
the pixels from X0 to X1 inclusive on row Y that are. C is a palette
index before the draw map; the coordinates are screen coordinates."
  (let ((place (gensym "STATE")))
    `(let* ((,place ,state)
            (clip-x0 (ds-clip-x0 ,place)) (clip-y0 (ds-clip-y0 ,place))
            (clip-x1 (ds-clip-x1 ,place)) (clip-y1 (ds-clip-y1 ,place))
            (draw-map (ds-draw-map ,place))
            (screen *screen*))
       (declare (type coord clip-x0 clip-y0 clip-x1 clip-y1)
                (type (simple-array (unsigned-byte 8) (16)) draw-map)
                (type framebuffer screen)
                (ignorable clip-x0 clip-y0 clip-x1 clip-y1 draw-map screen))
       (macrolet ((clipped-plot (x y c)
                    (let ((px (gensym "X")) (py (gensym "Y")))
                      `(let ((,px ,x) (,py ,y))
                         (declare (type coord ,px ,py))
                         (when (and (<= clip-x0 ,px) (< ,px clip-x1) (<= clip-y0 ,py) (< ,py clip-y1))
                           (setf (aref screen (screen-index ,px ,py)) (aref draw-map ,c))))))
                  (clipped-span (x0 x1 y c)
                    (let ((from (gensym "FROM")) (to (gensym "TO")) (py (gensym "Y"))
                          (mapped (gensym "MAPPED")) (row (gensym "ROW")) (i (gensym "I")))
                      `(let ((,from ,x0) (,to ,x1) (,py ,y) (,mapped (aref draw-map ,c)))
                         (declare (type coord ,from ,to ,py))
                         (when (< ,from clip-x0) (setf ,from clip-x0))
                         (when (>= ,to clip-x1) (setf ,to (the coord (1- clip-x1))))
                         (when (and (<= clip-y0 ,py) (< ,py clip-y1) (<= ,from ,to))
                           (let ((,row (screen-index 0 ,py)))
                             (declare (type fixnum ,row))
                             (loop for ,i of-type fixnum from (+ ,row ,from) to (+ ,row ,to)
                                   do (setf (aref screen ,i) ,mapped))))))))
         ,@body))))

;;; The pixel primitive everything else is built on: X and Y are screen
;;; coordinates (camera already applied), C is a palette index before the
;;; draw map. A primitive that plots many pixels uses WITH-CLIP instead,
;;; reading the draw state once.

(declaim (inline plot))

(defun plot (x y c)
  (declare (type coord x y) (type color-index c)
           (optimize (speed 3) (safety 0)))
  (with-clip ()
    (clipped-plot x y c)))

(defmacro with-camera ((&rest bindings) &body body)
  "Bind each (VAR VALUE AXIS) to VALUE as a coordinate, minus the camera on AXIS (:x or :y)."
  `(let ,(loop for (var value axis) in bindings
               collect `(,var (- (to-coord ,value)
                                 ,(ecase axis
                                    (:x '(ds-camera-x *draw-state*))
                                    (:y '(ds-camera-y *draw-state*))))))
     (declare (type coord ,@(mapcar #'first bindings)))
     (safe-point)
     ,@body))

;;; Draw state API.

(defun color (c)
  "Set the default draw colour to C; return the previous one."
  (prog1 (ds-color *draw-state*)
    (setf (ds-color *draw-state*) (logand (to-coord c) 15))))

(defun camera (&optional (x 0) (y 0))
  "Offset all drawing by -X, -Y; return the previous offset as two values."
  (let ((state *draw-state*))
    (multiple-value-prog1 (values (ds-camera-x state) (ds-camera-y state))
      (setf (ds-camera-x state) (to-coord x)
            (ds-camera-y state) (to-coord y)))))

(defmacro wrong-argument-count (count)
  "Signal the error SBCL gives for a call with COUNT arguments that does not
fit, so that it is explained in the same way, naming the function it is in."
  `(signal-argument-count-error ,count))

(defun clip (&optional x y w h)
  "Restrict drawing to the W by H rectangle at X, Y (screen coordinates).
With no arguments, drawing is allowed on the whole screen again."
  (let ((state *draw-state*))
    (if (null x)
        (setf (ds-clip-x0 state) 0 (ds-clip-y0 state) 0
              (ds-clip-x1 state) +screen-width+ (ds-clip-y1 state) +screen-height+)
        (let* ((x0 (to-coord x)) (y0 (to-coord (or y (wrong-argument-count 1))))
               (x1 (+ x0 (to-coord (or w 0)))) (y1 (+ y0 (to-coord (or h 0)))))
          (setf (ds-clip-x0 state) (max 0 x0)
                (ds-clip-y0 state) (max 0 y0)
                (ds-clip-x1 state) (min +screen-width+ x1)
                (ds-clip-y1 state) (min +screen-height+ y1))))
    nil))

(defun pal (&optional from to)
  "Draw colour FROM as colour TO from now on. With no arguments, undo all swaps."
  (let ((map (ds-draw-map *draw-state*)))
    (if (null from)
        (dotimes (i 16) (setf (aref map i) i))
        (setf (aref map (to-color from)) (to-color (or to from))))
    nil))

(defun palt (&optional color (transparent t))
  "Make COLOR transparent in sprites, or opaque when TRANSPARENT is nil.
With no arguments, only colour 0 is transparent."
  (let ((bits (ds-transparent *draw-state*)))
    (if (null color)
        (progn (fill bits 0) (setf (aref bits 0) 1))
        (setf (aref bits (to-color color)) (if transparent 1 0)))
    nil))

(defun transparent-p (c)
  "True if palette colour C is currently transparent in sprites."
  (= 1 (aref (ds-transparent *draw-state*) c)))

(defun transparent-mask ()
  "The colours transparent in sprites as a 16-bit mask, bit C for colour C:
LOGBITP of a fixnum is compiled inline by ECL, a bit vector's SBIT is not."
  (let ((bits (ds-transparent *draw-state*)) (mask 0))
    (dotimes (c 16 mask)
      (when (= 1 (aref bits c))
        (setf mask (logior mask (ash 1 c)))))))

;;; Primitives.

(defun cls (&optional (color 0))
  "Clear the whole screen to COLOR, ignoring the camera, clip and palette swaps."
  (safe-point)
  (fill *screen* (logand (to-coord color) 15))
  nil)

(defun pset (x y &optional color)
  "Set the pixel at X, Y."
  (with-camera ((sx x :x) (sy y :y))
    (plot sx sy (to-color color)))
  nil)

(defun pget (x y)
  "The colour of the pixel at X, Y, or 0 off the screen."
  (with-camera ((sx x :x) (sy y :y))
    (if (and (< -1 sx +screen-width+) (< -1 sy +screen-height+))
        (aref *screen* (+ sx (* sy +screen-width+)))
        0)))

(defun plot-line (x0 y0 x1 y1 c)
  "Bresenham's line between screen points, both ends included."
  (declare (type coord x0 y0 x1 y1) (type color-index c)
           (optimize (speed 3) (safety 0)))
  (let* ((dx (abs (- x1 x0))) (sx (if (< x0 x1) 1 -1))
         (dy (min (- y1 y0) (- y0 y1))) (sy (if (< y0 y1) 1 -1))
         (err (+ dx dy)))
    (declare (type coord dx dy sx sy err))
    (with-clip ()
      (loop
        (clipped-plot x0 y0 c)
        (when (and (= x0 x1) (= y0 y1)) (return))
        (let ((e2 (* 2 err)))
          (declare (type coord e2))
          (when (>= e2 dy) (incf err dy) (incf x0 sx))
          (when (<= e2 dx) (incf err dx) (incf y0 sy)))))))

(defconstant +line-margin+ 256
  "Lines with both ends this close to the screen are drawn exactly as given.")

(defun near-screen-p (x y)
  (and (< (- +line-margin+) x (+ +screen-width+ +line-margin+))
       (< (- +line-margin+) y (+ +screen-height+ +line-margin+))))

(defun clip-line-to-margin (x0 y0 x1 y1)
  "Liang-Barsky: the part of the line inside the margin around the screen,
as four rounded coordinates (four values), or nil if none of it is."
  (let ((t0 0) (t1 1) (dx (- x1 x0)) (dy (- y1 y0))
        (lo (- +line-margin+)) (hi-x (+ +screen-width+ +line-margin+))
        (hi-y (+ +screen-height+ +line-margin+)))
    (flet ((edge (p q)
             (cond ((zerop p) (>= q 0))
                   ((< p 0) (let ((r (/ q p))) (when (> r t0) (setf t0 r)) (<= t0 t1)))
                   (t (let ((r (/ q p))) (when (< r t1) (setf t1 r)) (<= t0 t1))))))
      (when (and (edge (- dx) (- x0 lo)) (edge dx (- hi-x x0))
                 (edge (- dy) (- y0 lo)) (edge dy (- hi-y y0)))
        (values (round (+ x0 (* t0 dx))) (round (+ y0 (* t0 dy)))
                (round (+ x0 (* t1 dx))) (round (+ y0 (* t1 dy))))))))

(defun exact-coord (value camera)
  "VALUE floored, minus CAMERA, without the clamp TO-COORD applies."
  (- (values (floor value)) camera))

(defun line (x0 y0 x1 y1 &optional color)
  "Draw a line from X0, Y0 to X1, Y1. The ends are not clamped like other
coordinates: a line far off the screen is clipped exactly first, so its
slope is kept."
  (safe-point)
  (let* ((state *draw-state*)
         (a (exact-coord x0 (ds-camera-x state))) (b (exact-coord y0 (ds-camera-y state)))
         (c (exact-coord x1 (ds-camera-x state))) (d (exact-coord y1 (ds-camera-y state))))
    (if (and (near-screen-p a b) (near-screen-p c d))
        (plot-line a b c d (to-color color))
        (multiple-value-bind (a b c d) (clip-line-to-margin a b c d)
          (when a
            (plot-line a b c d (to-color color))))))
  nil)

(defun sorted-rect (x0 y0 x1 y1)
  "The corners as left, top, right, bottom."
  (values (min x0 x1) (min y0 y1) (max x0 x1) (max y0 y1)))

(defun fill-rect (left top right bottom c)
  "Fill the screen rectangle from LEFT, TOP to RIGHT, BOTTOM inclusive, clipped."
  (declare (type coord left top right bottom) (type color-index c)
           (optimize (speed 3) (safety 0)))
  (with-clip ()
    (loop for y of-type coord from (max top clip-y0) to (min bottom (the coord (1- clip-y1)))
          do (clipped-span left right y c))))

(defun rectfill (x0 y0 x1 y1 &optional color)
  "Fill the rectangle with corners X0, Y0 and X1, Y1 (both included)."
  (with-camera ((a x0 :x) (b y0 :y) (c x1 :x) (d y1 :y))
    (multiple-value-bind (left top right bottom) (sorted-rect a b c d)
      (fill-rect left top right bottom (to-color color))))
  nil)

(defun outline-rect (left top right bottom c)
  "Draw the outline of the screen rectangle from LEFT, TOP to RIGHT, BOTTOM, clipped."
  (declare (type coord left top right bottom) (type color-index c)
           (optimize (speed 3) (safety 0)))
  (with-clip ()
    (clipped-span left right top c)
    (clipped-span left right bottom c)
    (loop for y of-type coord from (max (the coord (1+ top)) clip-y0)
                                to (min (the coord (1- bottom)) (the coord (1- clip-y1)))
          do (clipped-plot left y c) (clipped-plot right y c))))

(defun rect (x0 y0 x1 y1 &optional color)
  "Draw the outline of the rectangle with corners X0, Y0 and X1, Y1."
  (with-camera ((a x0 :x) (b y0 :y) (c x1 :x) (d y1 :y))
    (multiple-value-bind (left top right bottom) (sorted-rect a b c d)
      (outline-rect left top right bottom (to-color color))))
  nil)

(defmacro do-circle-octant ((dx dy r) &body body)
  "Run BODY for each step of the midpoint circle algorithm for radius R,
with DX running from R down and DY from 0 up while DY <= DX."
  (let ((err (gensym "ERR")))
    `(let ((,dx ,r) (,dy 0) (,err (- 1 ,r)))
       (declare (type coord ,dx ,dy ,err))
       (loop while (<= ,dy ,dx)
             do (progn ,@body)
                (incf ,dy)
                (if (< ,err 0)
                    (incf ,err (the coord (1+ (the coord (* 2 ,dy)))))
                    (progn (decf ,dx)
                           (incf ,err (the coord (1+ (the coord (* 2 (the coord (- ,dy ,dx)))))))))))))

(defun outline-circle (cx cy r c)
  "Draw the outline of the circle of radius R around screen point CX, CY, clipped."
  (declare (type coord cx cy r) (type color-index c)
           (optimize (speed 3) (safety 0)))
  (with-clip ()
    (do-circle-octant (dx dy r)
      (clipped-plot (+ cx dx) (+ cy dy) c) (clipped-plot (- cx dx) (+ cy dy) c)
      (clipped-plot (+ cx dx) (- cy dy) c) (clipped-plot (- cx dx) (- cy dy) c)
      (clipped-plot (+ cx dy) (+ cy dx) c) (clipped-plot (- cx dy) (+ cy dx) c)
      (clipped-plot (+ cx dy) (- cy dx) c) (clipped-plot (- cx dy) (- cy dx) c))))

(defun filled-circle (cx cy r c)
  "Fill the circle of radius R around screen point CX, CY, clipped."
  (declare (type coord cx cy r) (type color-index c)
           (optimize (speed 3) (safety 0)))
  (with-clip ()
    (do-circle-octant (dx dy r)
      (clipped-span (- cx dx) (+ cx dx) (+ cy dy) c)
      (clipped-span (- cx dx) (+ cx dx) (- cy dy) c)
      (clipped-span (- cx dy) (+ cx dy) (+ cy dx) c)
      (clipped-span (- cx dy) (+ cx dy) (- cy dx) c))))

(defun circle-box-misses-clip-p (cx cy r)
  "True if the square around the circle lies wholly outside the clip rectangle."
  (let ((state *draw-state*))
    (or (< (+ cx r) (ds-clip-x0 state)) (>= (- cx r) (ds-clip-x1 state))
        (< (+ cy r) (ds-clip-y0 state)) (>= (- cy r) (ds-clip-y1 state)))))

(defun clip-inside-circle-p (cx cy r)
  "True if every pixel of the clip rectangle is well inside the circle, two
pixels clear of its outline."
  (let ((state *draw-state*))
    (flet ((far (center low high) (max (abs (- low center)) (abs (- (1- high) center)))))
      (let ((dx (far cx (ds-clip-x0 state) (ds-clip-x1 state)))
            (dy (far cy (ds-clip-y0 state) (ds-clip-y1 state))))
        (and (> r 2) (< (+ (* dx dx) (* dy dy)) (expt (- r 2) 2)))))))

(defun circ (x y r &optional color)
  "Draw a circle outline of radius R around X, Y."
  (with-camera ((cx x :x) (cy y :y))
    (let ((r (to-coord r)) (c (to-color color)))
      (unless (or (minusp r) (circle-box-misses-clip-p cx cy r) (clip-inside-circle-p cx cy r))
        (outline-circle cx cy r c))))
  nil)

(defun fill-clip (c)
  (with-clip ()
    (fill-rect clip-x0 clip-y0 clip-x1 clip-y1 c)))

(defun circfill (x y r &optional color)
  "Draw a filled circle of radius R around X, Y."
  (with-camera ((cx x :x) (cy y :y))
    (let ((r (to-coord r)) (c (to-color color)))
      (cond ((or (minusp r) (circle-box-misses-clip-p cx cy r)))
            ((clip-inside-circle-p cx cy r) (fill-clip c))
            (t (filled-circle cx cy r c)))))
  nil)

;;; Conversion for presentation and the hex text encoding shared with carts.

(defun screen->argb (screen pixels &optional (palette *argb-palette*))
  "Write SCREEN as 32-bit pixels into PIXELS, a vector of (unsigned-byte 32)."
  (declare (type framebuffer screen) (type argb-palette palette)
           (type (simple-array (unsigned-byte 32) (*)) pixels)
           (optimize (speed 3) (safety 0)))
  (dotimes (i +screen-pixels+ pixels)
    (setf (aref pixels i) (aref palette (aref screen i)))))

(defun hex-digit (value)
  "The lowercase hex digit for VALUE, 0-15."
  (char "0123456789abcdef" value))

(defun pixels->hex-row (pixels start width)
  "WIDTH pixels of PIXELS from index START as a string of hex digits."
  (let ((row (make-string width)))
    (dotimes (x width row)
      (setf (char row x) (hex-digit (aref pixels (+ start x)))))))

(defun pixels->hex-rows (pixels width height)
  "PIXELS (one byte per pixel, values 0-15) as HEIGHT strings of WIDTH hex digits."
  (loop for y below height
        collect (pixels->hex-row pixels (* y width) width)))

(defun hex-row->pixels (row pixels start width)
  "Store the WIDTH hex digits of ROW into PIXELS from index START."
  (dotimes (x width)
    (setf (aref pixels (+ start x)) (digit-char-p (char row x) 16))))

(defun hex-rows->pixels (rows pixels width)
  "Fill PIXELS from ROWS, strings of hex digits WIDTH long; return PIXELS."
  (loop for row in rows
        for start from 0 by width
        do (hex-row->pixels row pixels start width))
  pixels)

(defun screen-hex-rows (&optional (screen *screen*))
  "The game screen as 128 strings of 128 hex digits."
  (pixels->hex-rows screen +screen-width+ +screen-height+))
