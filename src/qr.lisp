(in-package #:clonsol.app)

;;; QR codes (ISO/IEC 18004) for the link that --web prints, so a phone can
;;; open it with its camera: byte mode (the text as UTF-8), error correction
;;; level L, versions 1 to 40, and the mask the standard's penalty rules
;;; prefer. QR-MATRIX gives the modules, 1 for dark; the quiet zone around
;;; them is the caller's to draw.

;;; Reed-Solomon over GF(256) with the polynomial x^8+x^4+x^3+x^2+1.

(defun gf-double (z)
  (let ((shifted (ash z 1)))
    (if (> shifted 255) (logxor shifted #x11d) shifted)))

(defun gf-multiply (x y)
  (let ((z 0))
    (loop for i from 7 downto 0
          do (setf z (gf-double z))
          when (logbitp i y)
            do (setf z (logxor z x)))
    z))

(defun poly-at (poly i)
  (if (< i (length poly)) (aref poly i) 0))

(defun rs-times-root (poly root)
  "POLY times (x - ROOT), in place, highest power first without its leading 1."
  (dotimes (j (length poly) poly)
    (let ((scaled (gf-multiply (aref poly j) root)))
      (setf (aref poly j) (logxor scaled (poly-at poly (1+ j)))))))

(defun rs-divisor (degree)
  "The generator polynomial of DEGREE, highest power first without its
leading 1."
  (let ((poly (make-array degree :initial-element 0)))
    (setf (aref poly (1- degree)) 1)
    (loop for root = 1 then (gf-double root)
          repeat degree
          do (rs-times-root poly root))
    poly))

(defun rs-step (remainder divisor octet)
  (let ((factor (logxor octet (aref remainder 0))))
    (dotimes (i (length remainder) remainder)
      (let ((term (gf-multiply (aref divisor i) factor)))
        (setf (aref remainder i) (logxor (poly-at remainder (1+ i)) term))))))

(defun rs-remainder (data divisor)
  "The error correction codewords for DATA."
  (let ((remainder (make-array (length divisor) :initial-element 0)))
    (loop for octet across data
          do (rs-step remainder divisor octet))
    remainder))

;;; Sizes. Level L's error correction codewords per block and blocks, by
;;; version (index 0 unused).

(defparameter *qr-ecc-per-block*
  #(0 7 10 15 20 26 18 20 24 30 18 20 24 26 30 22 24 28 30 28 28
    28 28 30 30 26 28 30 30 30 30 30 30 30 30 30 30 30 30 30 30))

(defparameter *qr-ecc-blocks*
  #(0 1 1 1 1 1 2 2 2 2 4 4 4 4 4 6 6 6 6 7 8
    8 9 9 10 12 12 12 13 14 15 16 17 18 19 19 20 21 22 24 25))

(defun qr-size (version) (+ 17 (* 4 version)))

(defun qr-alignment-count (version)
  "Alignment pattern positions along each side (their rows and columns)."
  (if (= version 1) 0 (+ (floor version 7) 2)))

(defun qr-raw-modules (version)
  "The modules of VERSION left for data and error correction: all but the
finders with their separators, the timing patterns, the format and version
information, the dark module and the alignment patterns."
  (let* ((size (qr-size version))
         (count (qr-alignment-count version))
         (alignment (if (zerop count) 0 (- (* 25 (- (* count count) 3)) (* 10 (- count 2)))))
         (version-information (if (>= version 7) 36 0)))
    (- (* size size) 192 (* 2 (- size 16)) 31 version-information alignment)))

(defun qr-ecc-codewords (version)
  (* (aref *qr-ecc-per-block* version) (aref *qr-ecc-blocks* version)))

(defun qr-raw-codewords (version)
  (floor (qr-raw-modules version) 8))

(defun qr-data-codewords (version)
  (- (qr-raw-codewords version) (qr-ecc-codewords version)))

(defun qr-count-bits (version) (if (< version 10) 8 16))

(defun qr-capacity (version)
  "The octets VERSION holds in byte mode."
  (let ((data-bits (* 8 (qr-data-codewords version))))
    (floor (- data-bits 4 (qr-count-bits version)) 8)))

(defun qr-version-for (length)
  "The smallest version that holds LENGTH octets."
  (or (loop for version from 1 to 40
            when (<= length (qr-capacity version))
              return version)
      (error "~D octets are too many for a QR code." length)))

;;; The data codewords: mode, count, octets, terminator and padding.

(defun put-bits (bits value width)
  (loop for i from (1- width) downto 0
        do (vector-push-extend (ldb (byte 1 i) value) bits)))

(defun bits-octet (bits start)
  (loop for j below 8
        sum (ash (bit bits (+ start j)) (- 7 j))))

(defun bits-octets (bits)
  (let ((octets (make-array (floor (length bits) 8))))
    (dotimes (i (length octets) octets)
      (setf (aref octets i) (bits-octet bits (* 8 i))))))

(defun qr-data (octets version)
  (let ((bits (make-array 0 :element-type 'bit :adjustable t :fill-pointer 0))
        (capacity (* 8 (qr-data-codewords version))))
    (put-bits bits #b0100 4)
    (put-bits bits (length octets) (qr-count-bits version))
    (loop for octet across octets
          do (put-bits bits octet 8))
    (let ((room (- capacity (length bits))))
      (put-bits bits 0 (min 4 room)))
    (let ((to-octet (mod (- (length bits)) 8)))
      (put-bits bits 0 to-octet))
    (loop for i from 0
          while (< (length bits) capacity)
          do (put-bits bits (if (evenp i) #xec #x11) 8))
    (bits-octets bits)))

;;; Blocks: the data split in blocks, short ones first, each with its error
;;; correction; the symbol holds them interleaved.

(defun qr-short-block-data (version)
  (let ((raw (qr-raw-codewords version)))
    (- (floor raw (aref *qr-ecc-blocks* version)) (aref *qr-ecc-per-block* version))))

(defun qr-blocks (data version)
  (let* ((blocks (aref *qr-ecc-blocks* version))
         (long-blocks (mod (qr-raw-codewords version) blocks))
         (short-blocks (- blocks long-blocks))
         (short-size (qr-short-block-data version))
         (start 0))
    (loop for i below blocks
          for size = (if (< i short-blocks) short-size (1+ short-size))
          collect (subseq data start (+ start size))
          do (incf start size))))

(defun interleave (vectors)
  "The first element of each of VECTORS, then the second of each, and so on,
passing over those that are too short."
  (let ((longest (reduce #'max vectors :key #'length)))
    (coerce (loop for i below longest
                  nconc (loop for vector in vectors
                              when (< i (length vector))
                                collect (aref vector i)))
            'vector)))

(defun qr-codewords (data version)
  (let ((blocks (qr-blocks data version))
        (divisor (rs-divisor (aref *qr-ecc-per-block* version))))
    (concatenate 'vector
                 (interleave blocks)
                 (interleave (mapcar (lambda (block) (rs-remainder block divisor)) blocks)))))

;;; The patterns. MODULES and FUNCTION are square bit arrays indexed (row
;;; column); FUNCTION marks the modules that patterns and format take.

(defun qr-set (modules function row column dark)
  (setf (aref modules row column) (if dark 1 0)
        (aref function row column) 1))

(defun qr-draw-rings (modules function row column radius dark-p)
  "The square of RADIUS around ROW, COLUMN, each module dark if DARK-P is
true of the ring it is in; modules outside the symbol are left out."
  (let ((size (array-dimension modules 0)))
    (loop for dy from (- radius) to radius
          for y = (+ row dy)
          when (< -1 y size)
            do (loop for dx from (- radius) to radius
                     for x = (+ column dx)
                     for ring = (max (abs dx) (abs dy))
                     when (< -1 x size)
                       do (qr-set modules function y x (funcall dark-p ring))))))

(defun qr-finder-ring-p (ring)
  "Finder patterns: a dark centre and ring, a light separator around them."
  (/= ring 2 4))

(defun qr-alignment-ring-p (ring)
  (/= ring 1))

(defun qr-alignment-step (version count)
  (let ((spread (+ (* 4 version) (* 2 count) 1))
        (gaps (- (* 2 count) 2)))
    (if (= version 32) 26 (* 2 (floor spread gaps)))))

(defun qr-alignment-positions (version)
  (let ((count (qr-alignment-count version))
        (last (- (qr-size version) 7)))
    (when (plusp count)
      (let ((step (qr-alignment-step version count)))
        (cons 6 (loop for i from (- count 2) downto 0
                      collect (- last (* i step))))))))

(defun qr-alignment-centres (version)
  "Where alignment patterns go: every pair of positions but the three under
the finders."
  (let* ((positions (qr-alignment-positions version))
         (last (car (last positions)))
         (finders (list (cons 6 6) (cons 6 last) (cons last 6))))
    (loop for row in positions
          nconc (loop for column in positions
                      for centre = (cons row column)
                      unless (member centre finders :test #'equal)
                        collect centre))))

(defun bch-step (remainder degree polynomial)
  (logxor (ash remainder 1) (* (ash remainder (- degree)) polynomial)))

(defun qr-format-bits (mask)
  "Level L's two bits and MASK, with their BCH code, masked."
  (let* ((data (logior (ash 1 3) mask))
         (remainder data))
    (dotimes (i 10)
      (setf remainder (bch-step remainder 9 #x537)))
    (logxor (logior (ash data 10) remainder) #x5412)))

(defun qr-draw-format (modules function mask)
  (let ((bits (qr-format-bits mask))
        (size (array-dimension modules 0)))
    ;; Around the top left finder.
    (dotimes (i 6)
      (qr-set modules function i 8 (logbitp i bits)))
    (qr-set modules function 7 8 (logbitp 6 bits))
    (qr-set modules function 8 8 (logbitp 7 bits))
    (qr-set modules function 8 7 (logbitp 8 bits))
    (loop for i from 9 below 15
          do (qr-set modules function 8 (- 14 i) (logbitp i bits)))
    ;; The copy beside the other two finders, and the dark module.
    (dotimes (i 8)
      (qr-set modules function 8 (- size 1 i) (logbitp i bits)))
    (loop for i from 8 below 15
          do (qr-set modules function (+ size -15 i) 8 (logbitp i bits)))
    (qr-set modules function (- size 8) 8 t)))

(defun qr-version-bits (version)
  (let ((remainder version))
    (dotimes (i 12)
      (setf remainder (bch-step remainder 11 #x1f25)))
    (logior (ash version 12) remainder)))

(defun qr-draw-version (modules function version)
  "Version 7 and up: the version, beside the top right and bottom left finders."
  (when (>= version 7)
    (let ((bits (qr-version-bits version))
          (corner (- (array-dimension modules 0) 11)))
      (dotimes (i 18)
        (let ((a (+ corner (mod i 3)))
              (b (floor i 3))
              (dark (logbitp i bits)))
          (qr-set modules function b a dark)
          (qr-set modules function a b dark))))))

(defun qr-draw-patterns (modules function version)
  (let ((size (qr-size version)))
    (dotimes (i size)
      (qr-set modules function 6 i (evenp i))
      (qr-set modules function i 6 (evenp i)))
    (dolist (centre (list (cons 3 3) (cons 3 (- size 4)) (cons (- size 4) 3)))
      (qr-draw-rings modules function (car centre) (cdr centre) 4 #'qr-finder-ring-p))
    (dolist (centre (qr-alignment-centres version))
      (qr-draw-rings modules function (car centre) (cdr centre) 2 #'qr-alignment-ring-p))
    ;; Reserve the format areas until the mask is known.
    (qr-draw-format modules function 0)
    (qr-draw-version modules function version)))

;;; The data's place: two-module columns from the right, up and down in
;;; turn, passing over the vertical timing pattern and the patterns.

(defun qr-zigzag-column (size right)
  (let ((upward (zerop (logand (1+ right) 2))))
    (loop for vertical below size
          for y = (if upward (- size 1 vertical) vertical)
          nconc (list (cons y right) (cons y (1- right))))))

(defun qr-zigzag (size)
  (loop for right from (1- size) downto 1 by 2
        nconc (qr-zigzag-column size (if (<= right 6) (1- right) right))))

(defun qr-free-p (function cell)
  (zerop (aref function (car cell) (cdr cell))))

(defun codeword-bit (codewords i)
  (ldb (byte 1 (- 7 (mod i 8))) (aref codewords (floor i 8))))

(defun qr-place-codewords (modules function codewords)
  (let ((free (remove-if-not (lambda (cell) (qr-free-p function cell))
                             (qr-zigzag (array-dimension modules 0)))))
    (loop for (y . x) in free
          for i below (* 8 (length codewords))
          do (setf (aref modules y x) (codeword-bit codewords i)))))

;;; Masks, and the penalty rules that choose one.

(defun qr-mask-p (mask row column)
  (let* ((x column)
         (y row)
         (sum (+ x y))
         (product (* x y)))
    (zerop (ecase mask
             (0 (mod sum 2))
             (1 (mod y 2))
             (2 (mod x 3))
             (3 (mod sum 3))
             (4 (mod (+ (floor x 3) (floor y 2)) 2))
             (5 (+ (mod product 2) (mod product 3)))
             (6 (mod (+ (mod product 2) (mod product 3)) 2))
             (7 (mod (+ (mod sum 2) (mod product 3)) 2))))))

(defun qr-flip-p (function mask y x)
  (and (zerop (aref function y x)) (qr-mask-p mask y x)))

(defun flip-module (modules i)
  (setf (row-major-aref modules i) (- 1 (row-major-aref modules i))))

(defun qr-apply-mask (modules function mask)
  "Flip the data modules MASK selects; applying it twice undoes it."
  (let ((size (array-dimension modules 0)))
    (dotimes (i (* size size))
      (multiple-value-bind (y x) (floor i size)
        (when (qr-flip-p function mask y x)
          (flip-module modules i))))))

(defun run-cost (run)
  (if (>= run 5) (- run 2) 0))

(defun qr-run-penalty (line)
  "Rule 1: a run of five or more alike costs its length less two."
  (let ((penalty 0)
        (run 1))
    (loop for i from 1 below (length line)
          do (if (= (bit line i) (bit line (1- i)))
                 (incf run)
                 (setf penalty (+ penalty (run-cost run))
                       run 1)))
    (+ penalty (run-cost run))))

(defparameter *qr-finder-like* '(#*10111010000 #*00001011101))

(defun qr-line-module (line i)
  (if (< -1 i (length line)) (bit line i) 0))

(defun qr-finder-like-at-p (line start pattern)
  (loop for j below 11
        always (= (qr-line-module line (+ start j)) (bit pattern j))))

(defun qr-finder-penalty (line)
  "Rule 3: 1:1:3:1:1 with four light modules on one side; outside is light."
  (loop for start from -4 below (length line)
        sum (* 40 (count-if (lambda (pattern) (qr-finder-like-at-p line start pattern))
                            *qr-finder-like*))))

(defun qr-line (modules i rowp)
  "Row I of MODULES, or column I unless ROWP, as a bit vector."
  (let* ((size (array-dimension modules 0))
         (line (make-array size :element-type 'bit)))
    (dotimes (j size line)
      (setf (bit line j) (if rowp (aref modules i j) (aref modules j i))))))

(defun qr-lines-penalty (modules)
  (loop for i below (array-dimension modules 0)
        sum (loop for rowp in '(t nil)
                  for line = (qr-line modules i rowp)
                  sum (+ (qr-run-penalty line) (qr-finder-penalty line)))))

(defun qr-same-block-p (modules y x)
  (let ((module (aref modules y x)))
    (= module (aref modules y (1+ x)) (aref modules (1+ y) x) (aref modules (1+ y) (1+ x)))))

(defun qr-row-blocks (modules y last)
  "Blocks alike whose top left module is in row Y."
  (loop for x below last
        count (qr-same-block-p modules y x)))

(defun qr-blocks-penalty (modules)
  "Rule 2: each two by two block alike."
  (let ((last (1- (array-dimension modules 0))))
    (* 3 (loop for y below last
               sum (qr-row-blocks modules y last)))))

(defun qr-balance-penalty (modules)
  "Rule 4: ten for each five percent the dark modules are away from half."
  (let* ((total (array-total-size modules))
         (flat (make-array total :element-type 'bit :displaced-to modules))
         (deviation (abs (- (* 20 (count 1 flat)) (* 10 total)))))
    (* 10 (1- (ceiling deviation total)))))

(defun qr-penalty (modules)
  (+ (qr-lines-penalty modules) (qr-blocks-penalty modules) (qr-balance-penalty modules)))

(defun qr-mask-penalty (modules function mask)
  "The penalty of MODULES with MASK, leaving MODULES unmasked."
  (qr-apply-mask modules function mask)
  (qr-draw-format modules function mask)
  (let ((penalty (qr-penalty modules)))
    (qr-apply-mask modules function mask)
    penalty))

(defun qr-best-mask (modules function)
  (let ((penalties (loop for mask below 8
                         collect (qr-mask-penalty modules function mask))))
    (position (reduce #'min penalties) penalties)))

(defun qr-matrix (text &key mask)
  "TEXT as a QR code: a square array of bits, indexed (row column), 1 for a
dark module. MASK (0-7) is chosen by the penalty rules unless given."
  (let* ((octets (sb-ext:string-to-octets text :external-format :utf-8))
         (version (qr-version-for (length octets)))
         (size (qr-size version))
         (modules (make-array (list size size) :element-type 'bit :initial-element 0))
         (function (make-array (list size size) :element-type 'bit :initial-element 0))
         (data (qr-data octets version)))
    (qr-draw-patterns modules function version)
    (qr-place-codewords modules function (qr-codewords data version))
    (let ((chosen (or mask (qr-best-mask modules function))))
      (qr-apply-mask modules function chosen)
      (qr-draw-format modules function chosen))
    modules))
