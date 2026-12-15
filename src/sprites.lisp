(in-package #:clonsol.runtime)

;;; Sprites, sprite flags and the tile map (design.md, "Sprites and map").
;;; The sheet is 128x128 pixels, 256 sprites of 8x8 numbered row by row; the
;;; map is 128x64 tiles, each a sprite number. Pure Lisp.

(defconstant +sheet-size+ 128)
(defconstant +sprite-size+ 8)
(defconstant +sprites-per-row+ 16)
(defconstant +sprite-count+ 256)
(defconstant +map-width+ 128)
(defconstant +map-height+ 64)

(deftype sheet () `(simple-array (unsigned-byte 8) (,(* +sheet-size+ +sheet-size+))))
(deftype tile-map () `(simple-array (unsigned-byte 8) (,(* +map-width+ +map-height+))))
(deftype sprite-flags () `(simple-array (unsigned-byte 8) (,+sprite-count+)))

(defun make-sheet ()
  (make-array (* +sheet-size+ +sheet-size+) :element-type '(unsigned-byte 8) :initial-element 0))

(defun make-tile-map ()
  (make-array (* +map-width+ +map-height+) :element-type '(unsigned-byte 8) :initial-element 0))

(defun make-sprite-flags ()
  (make-array +sprite-count+ :element-type '(unsigned-byte 8) :initial-element 0))

(defvar *sheet* (make-sheet) "The sprite sheet: one palette index per pixel.")
(defvar *tile-map* (make-tile-map) "The map: one sprite number per tile.")
(defvar *sprite-flags* (make-sprite-flags) "Eight flags per sprite, as a byte.")

(declaim (type sheet *sheet*) (type tile-map *tile-map*) (type sprite-flags *sprite-flags*))

(defun clear-sprites-and-map ()
  "Empty the sprite sheet, the flags and the map."
  (fill *sheet* 0)
  (fill *sprite-flags* 0)
  (fill *tile-map* 0)
  nil)

;;; Sheet pixels.

(defun sget (x y)
  "The colour of sheet pixel X, Y, or 0 outside the sheet."
  (safe-point)
  (let ((x (to-coord x)) (y (to-coord y)))
    (if (and (< -1 x +sheet-size+) (< -1 y +sheet-size+))
        (aref *sheet* (+ x (* y +sheet-size+)))
        0)))

(defun sset (x y &optional color)
  "Set sheet pixel X, Y to COLOR (default the draw colour); ignored outside the sheet."
  (safe-point)
  (let ((x (to-coord x)) (y (to-coord y)))
    (when (and (< -1 x +sheet-size+) (< -1 y +sheet-size+))
      (setf (aref *sheet* (+ x (* y +sheet-size+))) (to-color color))))
  nil)

(defun sprite-origin (n)
  "The sheet pixel at the top-left of sprite N."
  (multiple-value-bind (row column) (floor (logand (to-coord n) 255) +sprites-per-row+)
    (values (* column +sprite-size+) (* row +sprite-size+))))

;;; Blitting: every sprite drawing function ends here. The destination
;;; rectangle is clipped once, then each visible row is drawn straight from
;;; the sheet to the screen, skipping transparent colours and mapping the
;;; rest through the draw map. A source column or row outside the sheet
;;; draws nothing. Stretched sizes step the source offset, the floor of
;;; I * SIZE / DEST-SIZE, with a quotient and a remainder, so no pixel needs
;;; a division. The callers apply the camera. Coordinates stay within 2^26
;;; (TO-COORD clamps at 2^24), so the loops use fixnums, which ECL on wasm32
;;; also keeps unboxed.

(defun visible-offsets (d size lo hi)
  "Two values, the first destination offset and the one past the last, of the
offsets in 0 to SIZE that put D plus the offset in the clip range LO to HI."
  (declare (type coord d size lo hi))
  (let ((start (max 0 (- lo d))) (end (min size (- hi d))))
    (if (< start end) (values start end) (values 0 0))))

(defun scaled-offset (i size dest-size)
  "The floor of I * SIZE / DEST-SIZE and its remainder, with generic
arithmetic: the product may not be a fixnum."
  (floor (* i size) dest-size))

(defmacro do-scaled-offsets ((i offset start end size dest-size) &body body)
  "Run BODY for I from START below END with OFFSET bound to the floor of
I * SIZE / DEST-SIZE, stepped without dividing after the first."
  (let ((rem (gensym "REM")) (q-step (gensym "Q-STEP")) (r-step (gensym "R-STEP"))
        (dest (gensym "DEST")))
    `(let ((,dest ,dest-size))
       (declare (type fixnum ,dest))
       (multiple-value-bind (,offset ,rem) (scaled-offset ,start ,size ,dest)
         (declare (type fixnum ,offset ,rem))
         (multiple-value-bind (,q-step ,r-step) (floor ,size ,dest)
           (declare (type fixnum ,q-step ,r-step))
           (loop for ,i of-type fixnum from ,start below ,end
                 do (progn ,@body)
                    (incf ,offset ,q-step)
                    (incf ,rem ,r-step)
                    (when (>= ,rem ,dest)
                      (decf ,rem ,dest)
                      (incf ,offset))))))))

(defun blit-row (src-row sx sw dw flip-x screen-row x-start x-end draw-map transparent)
  "Draw destination offsets X-START to X-END of one row from the sheet row
starting at index SRC-ROW; SCREEN-ROW is the screen index of offset 0.
DRAW-MAP and TRANSPARENT (TRANSPARENT-MASK) are the draw state's, read once
by the caller."
  (declare (type fixnum src-row sx sw dw screen-row x-start x-end)
           (type (simple-array (unsigned-byte 8) (16)) draw-map)
           (type (unsigned-byte 16) transparent)
           (optimize (speed 3) (safety 0)))
  (let ((sheet *sheet*) (screen *screen*) (sheet-size (literally +sheet-size+)))
    (declare (type fixnum sheet-size))
    (macrolet ((put (i index)
                 `(let ((c (logand (aref sheet (the fixnum ,index)) 15)))
                    (declare (type (integer 0 15) c))
                    (unless (logbitp c transparent)
                      (setf (aref screen (the fixnum (+ screen-row ,i))) (aref draw-map c))))))
      (cond ((/= sw dw)
             (do-scaled-offsets (i offset x-start x-end sw dw)
               (let ((x (if flip-x (the fixnum (- (the fixnum (+ sx sw -1)) offset)) (the fixnum (+ sx offset)))))
                 (declare (type fixnum x))
                 (when (< -1 x sheet-size)
                   (put i (+ src-row x))))))
            (flip-x
             ;; Offset I reads sheet column SX + SW - 1 - I.
             (let* ((last (the fixnum (+ sx sw -1)))
                    (first-index (the fixnum (+ src-row last))))
               (declare (type fixnum last first-index))
               (loop for i of-type fixnum from (max x-start (the fixnum (- last (1- sheet-size))))
                       below (min x-end (the fixnum (1+ last)))
                     do (put i (- first-index i)))))
            (t
             (let ((first-index (the fixnum (+ src-row sx))))
               (declare (type fixnum first-index))
               (loop for i of-type fixnum from (max x-start (the fixnum (- sx)))
                       below (min x-end (the fixnum (- sheet-size sx)))
                     do (put i (+ first-index i)))))))))

(defun blit (sx sy sw sh dx dy dw dh flip-x flip-y)
  "Draw the SW by SH sheet region at SX, SY as DW by DH screen pixels at DX, DY,
visiting only the destination pixels inside the clip rectangle."
  (declare (type coord sx sy sw sh dx dy dw dh))
  (when (and (plusp sw) (plusp sh))
    (with-clip ()
      (let ((transparent (transparent-mask)))
        (multiple-value-bind (x-start x-end) (visible-offsets dx dw clip-x0 clip-x1)
          (multiple-value-bind (y-start y-end) (visible-offsets dy dh clip-y0 clip-y1)
            (when (and (< x-start x-end) (< y-start y-end))
              (do-scaled-offsets (j offset y-start y-end sh dh)
                (let ((y (if flip-y (- (+ sy sh -1) offset) (+ sy offset)))
                      (row-start (+ dx (* (+ dy j) +screen-width+))))
                  (when (< -1 y +sheet-size+)
                    (blit-row (* y +sheet-size+) sx sw dw flip-x row-start x-start x-end
                              draw-map transparent)))))))))))

(defun spr (n x y &key (w 1) (h 1) flip-x flip-y)
  "Draw sprite N with its top-left at X, Y. W and H draw a block of W by H
sprites from the sheet, starting at N; FLIP-X and FLIP-Y mirror it."
  (multiple-value-bind (sx sy) (sprite-origin n)
    (let ((pw (to-coord (* w +sprite-size+))) (ph (to-coord (* h +sprite-size+))))
      (with-camera ((dx x :x) (dy y :y))
        (blit sx sy pw ph dx dy pw ph flip-x flip-y))))
  nil)

(defun sspr (sx sy sw sh dx dy &key dw dh flip-x flip-y)
  "Draw the SW by SH region of the sheet at SX, SY on the screen at DX, DY,
stretched to DW by DH pixels (default: the same size)."
  (let ((sw (to-coord sw)) (sh (to-coord sh)))
    (with-camera ((x dx :x) (y dy :y))
      (blit (to-coord sx) (to-coord sy) sw sh x y
            (if dw (to-coord dw) sw) (if dh (to-coord dh) sh) flip-x flip-y)))
  nil)

;;; Flags.

(defun sprite-index (n)
  (logand (to-coord n) 255))

(defun fget (n &optional flag)
  "With FLAG (0-7), true if that flag of sprite N is set; without, all eight flags as a byte."
  (let ((bits (aref *sprite-flags* (sprite-index n))))
    (if flag
        (logbitp (logand (to-coord flag) 7) bits)
        bits)))

(defun fset (n flag-or-bits &optional (value nil value-p))
  "(fset n flag value) sets or clears one flag of sprite N; (fset n bits) sets all eight."
  (let* ((index (sprite-index n))
         (number (to-coord flag-or-bits))
         (old (aref *sprite-flags* index)))
    (setf (aref *sprite-flags* index)
          (if value-p
              (dpb (if value 1 0) (byte 1 (logand number 7)) old)
              (logand number 255))))
  nil)

;;; The map.

(defun mget (x y)
  "The sprite number at map tile X, Y, or 0 outside the map."
  (safe-point)
  (let ((x (to-coord x)) (y (to-coord y)))
    (if (and (< -1 x +map-width+) (< -1 y +map-height+))
        (aref *tile-map* (+ x (* y +map-width+)))
        0)))

(defun mset (x y n)
  "Set map tile X, Y to sprite N; ignored outside the map."
  (safe-point)
  (let ((x (to-coord x)) (y (to-coord y)))
    (when (and (< -1 x +map-width+) (< -1 y +map-height+))
      (setf (aref *tile-map* (+ x (* y +map-width+))) (sprite-index n))))
  nil)

(defun draw-tile (tile x y clip-x0 clip-y0 clip-x1 clip-y1 draw-map transparent)
  "Draw sprite TILE at screen point X, Y (camera already applied) inside the
clip rectangle, as BLIT does at its own size; the caller passes the draw
state's clip, draw map and transparent colours (TRANSPARENT-MASK)."
  (declare (type (unsigned-byte 8) tile) (type coord x y clip-x0 clip-y0 clip-x1 clip-y1)
           (type (simple-array (unsigned-byte 8) (16)) draw-map)
           (type (unsigned-byte 16) transparent)
           (optimize (speed 3) (safety 0)))
  (let* ((sheet *sheet*) (screen *screen*)
         (size (literally +sprite-size+)) (sheet-size (literally +sheet-size+))
         (screen-width (literally +screen-width+))
         ;; The sheet index of the sprite's top-left pixel.
         (origin (the fixnum (+ (the fixnum (* (the fixnum (* (the fixnum (ash tile -4)) size)) sheet-size))
                                (the fixnum (* (logand tile 15) size)))))
         (x-start (max 0 (the coord (- clip-x0 x)))) (x-end (min size (the coord (- clip-x1 x))))
         (y-start (max 0 (the coord (- clip-y0 y)))) (y-end (min size (the coord (- clip-y1 y)))))
    (declare (type fixnum size sheet-size screen-width origin x-start x-end y-start y-end))
    (loop for v of-type fixnum from y-start below y-end
          for from of-type fixnum = (the fixnum (+ origin (the fixnum (* v sheet-size))))
          for to of-type fixnum = (the fixnum (+ x (the fixnum (* (the fixnum (+ y v)) screen-width))))
          do (loop for u of-type fixnum from x-start below x-end
                   do (let ((c (logand (aref sheet (the fixnum (+ from u))) 15)))
                        (declare (type (integer 0 15) c))
                        (unless (logbitp c transparent)
                          (setf (aref screen (the fixnum (+ to u))) (aref draw-map c))))))))

(defun touching-tiles (first count origin lo hi limit)
  "Two values, the first and one past the last of the tile offsets 0 to COUNT
whose map index FIRST plus the offset is inside 0 to LIMIT and whose eight
pixels from ORIGIN plus eight times the offset touch the clip range LO to HI."
  (declare (type coord first count origin lo hi limit))
  (values (max 0 (- first) (ash (- lo origin) -3))
          (min count (- limit first) (ash (+ (- hi origin) 7) -3))))

(defun tilemap (&key (cx 0) (cy 0) (x 0) (y 0) (w 16) (h 16) layer)
  "Draw the W by H map tiles from tile CX, CY with their top-left at X, Y.
Tile 0 is never drawn; with LAYER, only tiles whose flags include all of
LAYER's bits are drawn. Only the tiles that can touch the clip rectangle
are visited."
  (let ((cx (to-coord cx)) (cy (to-coord cy))
        (rows (min (to-coord h) +map-height+))
        (columns (min (to-coord w) +map-width+))
        (layer-bits (and layer (logand (to-coord layer) 255))))
    (with-camera ((sx x :x) (sy y :y))
      (with-clip ()
        (multiple-value-bind (i0 i1) (touching-tiles cx columns sx clip-x0 clip-x1 +map-width+)
          (multiple-value-bind (j0 j1) (touching-tiles cy rows sy clip-y0 clip-y1 +map-height+)
            (draw-tiles cx cy i0 i1 j0 j1 sx sy layer-bits
                        clip-x0 clip-y0 clip-x1 clip-y1 draw-map (transparent-mask)))))))
  nil)

(defun draw-tiles (cx cy i0 i1 j0 j1 sx sy layer-bits clip-x0 clip-y0 clip-x1 clip-y1 draw-map transparent)
  "Draw the map's tiles I0 to I1 by J0 to J1 from tile CX, CY with tile 0 at
screen point SX, SY, as TILEMAP says."
  (declare (type coord cx cy i0 i1 j0 j1 sx sy clip-x0 clip-y0 clip-x1 clip-y1)
           (type (or null (unsigned-byte 8)) layer-bits)
           (optimize (speed 3) (safety 0)))
  (let ((tile-map *tile-map*) (flags *sprite-flags*)
        (map-width (literally +map-width+)) (size (literally +sprite-size+)))
    (declare (type fixnum map-width size))
    (loop for j of-type fixnum from j0 below j1
          for row of-type fixnum = (the fixnum (+ (the fixnum (* (the fixnum (+ cy j)) map-width)) cx))
          for y of-type fixnum = (the fixnum (+ sy (the fixnum (* j size))))
          do (loop for i of-type fixnum from i0 below i1
                   for tile of-type (unsigned-byte 8) = (aref tile-map (the fixnum (+ row i)))
                   ;; Tile 0 is empty; with LAYER-BITS, a tile is drawn only if it has all of them.
                   when (and (plusp tile)
                             (or (null layer-bits) (= layer-bits (logand layer-bits (aref flags tile)))))
                     do (draw-tile tile (the fixnum (+ sx (the fixnum (* i size)))) y
                                   clip-x0 clip-y0 clip-x1 clip-y1 draw-map transparent)))))

;;; Hex text for carts: the sheet as 128 rows of 128 hex digits, the map as
;;; 64 rows of 256 hex digits (two per tile).

(defun sheet-hex-rows (&optional (sheet *sheet*))
  (pixels->hex-rows sheet +sheet-size+ +sheet-size+))

(defun read-sheet-hex-rows (rows &optional (sheet *sheet*))
  (hex-rows->pixels rows sheet +sheet-size+))

(defun byte-hex-row (bytes start count)
  "COUNT bytes of BYTES from START as a string of two hex digits each."
  (let ((row (make-string (* 2 count))))
    (dotimes (i count row)
      (let ((byte (aref bytes (+ start i))))
        (setf (char row (* 2 i)) (hex-digit (ash byte -4))
              (char row (1+ (* 2 i))) (hex-digit (logand byte 15)))))))

(defun map-hex-rows (&optional (tile-map *tile-map*))
  (loop for y below +map-height+
        collect (byte-hex-row tile-map (* y +map-width+) +map-width+)))

(defun read-hex-byte-row (row bytes start count)
  (dotimes (i count)
    (setf (aref bytes (+ start i))
          (parse-integer row :start (* 2 i) :end (+ 2 (* 2 i)) :radix 16))))

(defun read-map-hex-rows (rows &optional (tile-map *tile-map*))
  (loop for row in rows
        for start from 0 by +map-width+
        do (read-hex-byte-row row tile-map start +map-width+))
  tile-map)
