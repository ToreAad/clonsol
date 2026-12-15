(in-package #:clonsol.app)

;;; What the phone's page is sent (design.md, "Editors in a browser"; item
;;; 165 moved it out of web.lisp): the bands of rows that changed between two
;;; frames, each packed as a PNG, and sound blocks. Pure functions of their
;;; arguments, so the sender's thread (web.lisp) can call them.

;;; Frames: the bands of rows that changed, each sent as a PNG.

(defun changed-row-span (old new width y)
  "The first and last x where row Y of OLD and NEW differ, or nil."
  (declare (type (simple-array (unsigned-byte 32) (*)) old new)
           (type fixnum width y))
  (let ((start (* y width)))
    (let ((first (loop for x of-type fixnum below width
                       unless (= (aref old (+ start x)) (aref new (+ start x))) return x)))
      (when first
        (values first (loop for x of-type fixnum from (1- width) downto first
                            unless (= (aref old (+ start x)) (aref new (+ start x))) return x))))))

(defun changed-bands (old new width height &key (gap 16))
  "Rectangles (x y w h) covering where NEW differs from OLD, a band of
neighbouring rows each (rows less than GAP apart join one band); all of NEW
when there is no OLD."
  (if (or (null old) (/= (length old) (length new)))
      (list (list 0 0 width height))
      (loop for (x0 x1 y0 y1) in (reverse (changed-row-bands old new width height gap))
            collect (list x0 y0 (1+ (- x1 x0)) (1+ (- y1 y0))))))

(defun changed-row-bands (old new width height gap)
  "The bands (x0 x1 y0 y1) of rows where NEW differs from OLD, the last first."
  (let ((bands '()))
    (dotimes (y height bands)
      (multiple-value-bind (first last) (changed-row-span old new width y)
        (when first
          (setf bands (add-band-row bands first last y gap)))))))

(defun add-band-row (bands first last y gap)
  "BANDS, the last first, with row Y changed from column FIRST to LAST: in the
last band when that ends less than GAP rows above, else in a new one."
  (let ((band (first bands)))
    (if (and band (< (- y (fourth band)) gap))
        (progn (setf (first band) (min (first band) first)
                     (second band) (max (second band) last)
                     (fourth band) y)
               bands)
        (cons (list first last y y) bands))))

(defun band-rgb (pixels width x y w h)
  "The W by H rectangle of PIXELS (#xAARRGGBB, WIDTH a row) at X, Y as red,
green and blue bytes, row by row, as zpng keeps a truecolor image."
  (declare (type (simple-array (unsigned-byte 32) (*)) pixels)
           (type (integer 0 65535) width x y w h)
           (optimize speed))
  (let ((data (make-array (* 3 w h) :element-type '(unsigned-byte 8)))
        (i 0))
    (declare (type fixnum i))
    (dotimes (row h data)
      (let ((start (+ (* (+ y row) width) x)))
        (declare (type fixnum start))
        (dotimes (column w)
          (let ((pixel (aref pixels (+ start column))))
            (setf (aref data i) (ldb (byte 8 16) pixel)
                  (aref data (+ i 1)) (ldb (byte 8 8) pixel)
                  (aref data (+ i 2)) (ldb (byte 8 0) pixel))
            (incf i 3)))))))

(defun band-png (pixels width x y w h)
  "The W by H rectangle of PIXELS (#xAARRGGBB, WIDTH a row) at X, Y as PNG octets."
  (let ((png (make-instance 'zpng:png :width w :height h :color-type :truecolor
                                      :image-data (band-rgb pixels width x y w h))))
    (flexi-streams:with-output-to-sequence (out)
      (zpng:write-png-stream png out))))

(defun band-message (pixels width x y w h last)
  "A band for the page: 0 (a band), x, y, width and height as 16-bit
numbers, whether it ends the frame, then the PNG."
  (let* ((png (band-png pixels width x y w h))
         (message (make-array (+ 10 (length png)) :element-type '(unsigned-byte 8))))
    (setf (aref message 0) 0)
    (loop for value in (list x y w h)
          for i from 1 by 2
          do (setf (aref message i) (ldb (byte 8 8) value)
                   (aref message (1+ i)) (ldb (byte 8 0) value)))
    (setf (aref message 9) (if last 1 0))
    (replace message png :start1 10)
    message))

;;; Sound (item 094).

(defun audio-message (samples)
  "A sound block for the page: 1 (sound), then SAMPLES as 16-bit little-endian
numbers at 22050 Hz."
  (let ((message (make-array (1+ (* 2 (length samples))) :element-type '(unsigned-byte 8))))
    (setf (aref message 0) 1)
    (loop for sample across samples
          for i from 1 by 2
          do (let ((bits (ldb (byte 16 0) sample)))
               (setf (aref message i) (ldb (byte 8 0) bits)
                     (aref message (1+ i)) (ldb (byte 8 8) bits))))
    message))

;;; The text size (item 190).

(defun zoom-message (percent)
  "The text size the phone got, for the page: 2 (the text size), then
PERCENT as a 16-bit number."
  (let ((message (make-array 3 :element-type '(unsigned-byte 8))))
    (setf (aref message 0) 2
          (aref message 1) (ldb (byte 8 8) percent)
          (aref message 2) (ldb (byte 8 0) percent))
    message))
