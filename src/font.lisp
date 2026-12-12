(in-package #:clonsol.runtime)

;;; The game font: 4x6 pixel cells, so 32 columns by 21 lines on the game
;;; screen. Glyphs are normally 3x5 in the top-left of the cell; lowercase
;;; letters have one row of ascender above a four-row x-height and may use
;;; the sixth row for descenders, and the Norwegian letters may use the whole
;;; cell (Æ and æ are four wide). The console and editors do not use this font (see ui-render.lisp).
;;;
;;; Each entry is the character and its rows from the top, # for a pixel and
;;; . for none. Rows left out at the bottom are empty.

(defparameter *font-glyphs*
  '((#\Space "..." "..." "..." "..." "...")
    (#\! ".#." ".#." ".#." "..." ".#.")
    (#\" "#.#" "#.#" "..." "..." "...")
    (#\# "#.#" "###" "#.#" "###" "#.#")
    (#\$ ".##" "##." ".#." ".##" "##.")
    (#\% "#.#" "..#" ".#." "#.." "#.#")
    (#\& "##." "##." "###" "#.#" ".##")
    (#\' ".#." ".#." "..." "..." "...")
    (#\( "..#" ".#." ".#." ".#." "..#")
    (#\) "#.." ".#." ".#." ".#." "#..")
    (#\* "..." "#.#" ".#." "#.#" "...")
    (#\+ "..." ".#." "###" ".#." "...")
    (#\, "..." "..." "..." "..." ".#." "#..")
    (#\- "..." "..." "###" "..." "...")
    (#\. "..." "..." "..." "..." ".#.")
    (#\/ "..#" "..#" ".#." "#.." "#..")
    (#\0 "###" "#.#" "#.#" "#.#" "###")
    (#\1 ".#." "##." ".#." ".#." "###")
    (#\2 "##." "..#" ".#." "#.." "###")
    (#\3 "##." "..#" ".#." "..#" "##.")
    (#\4 "#.#" "#.#" "###" "..#" "..#")
    (#\5 "###" "#.." "##." "..#" "##.")
    (#\6 ".##" "#.." "###" "#.#" "###")
    (#\7 "###" "..#" ".#." ".#." ".#.")
    (#\8 "###" "#.#" "###" "#.#" "###")
    (#\9 "###" "#.#" "###" "..#" "##.")
    (#\: "..." ".#." "..." ".#." "...")
    (#\; "..." ".#." "..." ".#." "#..")
    (#\< "..#" ".#." "#.." ".#." "..#")
    (#\= "..." "###" "..." "###" "...")
    (#\> "#.." ".#." "..#" ".#." "#..")
    (#\? "##." "..#" ".#." "..." ".#.")
    (#\@ ".##" "#.#" "#.#" "#.." ".##")
    (#\A ".#." "#.#" "###" "#.#" "#.#")
    (#\B "##." "#.#" "##." "#.#" "##.")
    (#\C ".##" "#.." "#.." "#.." ".##")
    (#\D "##." "#.#" "#.#" "#.#" "##.")
    (#\E "###" "#.." "##." "#.." "###")
    (#\F "###" "#.." "##." "#.." "#..")
    (#\G ".##" "#.." "#.#" "#.#" ".##")
    (#\H "#.#" "#.#" "###" "#.#" "#.#")
    (#\I "###" ".#." ".#." ".#." "###")
    (#\J "..#" "..#" "..#" "#.#" ".#.")
    (#\K "#.#" "#.#" "##." "#.#" "#.#")
    (#\L "#.." "#.." "#.." "#.." "###")
    (#\M "#.#" "###" "###" "#.#" "#.#")
    (#\N "##." "#.#" "#.#" "#.#" "#.#")
    (#\O ".#." "#.#" "#.#" "#.#" ".#.")
    (#\P "##." "#.#" "##." "#.." "#..")
    (#\Q ".#." "#.#" "#.#" "##." ".##")
    (#\R "##." "#.#" "##." "#.#" "#.#")
    (#\S ".##" "#.." ".#." "..#" "##.")
    (#\T "###" ".#." ".#." ".#." ".#.")
    (#\U "#.#" "#.#" "#.#" "#.#" "###")
    (#\V "#.#" "#.#" "#.#" "#.#" ".#.")
    (#\W "#.#" "#.#" "###" "###" "#.#")
    (#\X "#.#" "#.#" ".#." "#.#" "#.#")
    (#\Y "#.#" "#.#" ".#." ".#." ".#.")
    (#\Z "###" "..#" ".#." "#.." "###")
    (#\[ "##." "#.." "#.." "#.." "##.")
    (#\\ "#.." "#.." ".#." "..#" "..#")
    (#\] ".##" "..#" "..#" "..#" ".##")
    (#\^ ".#." "#.#" "..." "..." "...")
    (#\_ "..." "..." "..." "..." "###")
    (#\` "#.." ".#." "..." "..." "...")
    (#\a "..." ".##" "#.#" "#.#" ".##")
    (#\b "#.." "##." "#.#" "#.#" "##.")
    (#\c "..." ".##" "#.." "#.." ".##")
    (#\d "..#" ".##" "#.#" "#.#" ".##")
    (#\e "..." ".#." "###" "#.." ".##")
    (#\f ".##" "#.." "###" "#.." "#..")
    (#\g "..." ".##" "#.#" ".##" "..#" "##.")
    (#\h "#.." "##." "#.#" "#.#" "#.#")
    (#\i ".#." "..." ".#." ".#." ".#.")
    (#\j "..#" "..." "..#" "..#" "#.#" ".#.")
    (#\k "#.." "#.#" "##." "##." "#.#")
    (#\l "##." ".#." ".#." ".#." ".##")
    (#\m "..." "#.#" "###" "#.#" "#.#")
    (#\n "..." "##." "#.#" "#.#" "#.#")
    (#\o "..." ".#." "#.#" "#.#" ".#.")
    (#\p "..." "##." "#.#" "##." "#.." "#..")
    (#\q "..." ".##" "#.#" ".##" "..#" "..#")
    (#\r "..." "#.#" "##." "#.." "#..")
    (#\s "..." ".##" "##." "..#" "##.")
    (#\t ".#." "###" ".#." ".#." "..#")
    (#\u "..." "#.#" "#.#" "#.#" ".##")
    (#\v "..." "#.#" "#.#" "#.#" ".#.")
    (#\w "..." "#.#" "#.#" "###" "#.#")
    (#\x "..." "#.#" ".#." "#.#" "#.#")
    (#\y "..." "#.#" "#.#" ".##" "..#" "##.")
    (#\z "..." "###" "..#" "#.." "###")
    (#\{ ".##" ".#." "##." ".#." ".##")
    (#\| ".#." ".#." ".#." ".#." ".#.")
    (#\} "##." ".#." ".##" ".#." "##.")
    (#\~ "..." "..." "##." ".##" "...")
    ;; The Norwegian letters.
    (#\Æ ".###" "#.#." "####" "#.#." "#.##")
    (#\Ø ".##" "#.#" "#.#" "#.#" "##." "#..")
    (#\Å ".#." "###" "#.#" "###" "#.#" "#.#")
    (#\æ "...." ".##." "####" "##.." ".###")
    (#\ø "..#" ".##" "#.#" "#.#" "##." "#..")
    (#\å ".#." "..." ".##" "#.#" ".##"))
  "The game font as readable data: each character and its pixel rows.")

(defconstant +glyph-advance+ 4 "Horizontal distance from one character to the next.")
(defconstant +line-height+ 6 "Vertical distance from one line of text to the next.")

(defstruct (glyph (:constructor %make-glyph (char width rows)))
  "A character's pixels: ROWS is a list of (Y . XS), the set columns of each row."
  (char #\Space :type character)
  (width 3 :type (integer 1 4))
  (rows nil :type list))

(defun row-pixels (row)
  "The columns of the string ROW that hold #."
  (loop for x from 0 for c across row when (char= c #\#) collect x))

(defun parse-glyph (entry)
  "A glyph from an entry of *FONT-GLYPHS*."
  (destructuring-bind (char &rest rows) entry
    (%make-glyph char
                 (reduce #'max rows :key #'length)
                 (loop for row in rows
                       for y from 0
                       for xs = (row-pixels row)
                       when xs collect (cons y xs)))))

(defun build-font (entries)
  "A hash table from character to glyph."
  (let ((table (make-hash-table)))
    (dolist (entry entries table)
      (setf (gethash (first entry) table) (parse-glyph entry)))))

(defvar *font* (build-font *font-glyphs*))

(defun find-glyph (char)
  "The glyph for CHAR; characters the font lacks are shown as ?."
  (or (gethash char *font*) (gethash #\? *font*)))

;;; For drawing, each glyph is six bytes, one a row from the top, with bit X
;;; set for a pixel in column X; the font's characters all have codes below
;;; 256, so the glyphs are found by code in a vector (item 152).

(defconstant +glyph-rows+ 6)

(defun glyph-bits (glyph)
  "GLYPH's rows as +GLYPH-ROWS+ bytes."
  (let ((bits (make-array +glyph-rows+ :element-type '(unsigned-byte 8) :initial-element 0)))
    (loop for (y . xs) in (glyph-rows glyph)
          do (dolist (x xs)
               (setf (aref bits y) (logior (aref bits y) (ash 1 x)))))
    bits))

(defun build-glyph-bits (font)
  "A vector of 256 glyphs' bytes by character code, ? where FONT has none."
  (let ((vector (make-array 256)))
    (dotimes (code 256 vector)
      (setf (aref vector code) (glyph-bits (or (gethash (code-char code) font) (gethash #\? font)))))))

(defvar *glyph-bits* (build-glyph-bits *font*))

(declaim (type simple-vector *glyph-bits*))

(defun char-glyph-bits (char)
  "The bytes of CHAR's glyph; characters the font lacks are shown as ?."
  (let ((code (char-code char)))
    (svref *glyph-bits* (if (< code 256) code (char-code #\?)))))

(defun draw-glyph-bits (bits sx sy c)
  "Plot the glyph whose rows are BITS with its top-left at screen point SX, SY."
  (declare (type (simple-array (unsigned-byte 8) (*)) bits)
           (type coord sx sy) (type color-index c)
           (optimize (speed 3) (safety 0)))
  (with-clip ()
    (dotimes (y +glyph-rows+)
      (let ((row (aref bits y)))
        (declare (type (unsigned-byte 8) row))
        (unless (zerop row)
          (dotimes (x 4)
            (declare (type (integer 0 4) x))
            (when (logbitp x row)
              (clipped-plot (+ sx x) (+ sy y) c))))))))

;;; Layout: text is split into lines at newlines, and, when a width is
;;; given, at spaces so no line is wider than that.

(defun text-string (object)
  "OBJECT as TEXT draws it: a string as it is, anything else printed on one line."
  (if (stringp object)
      object
      (let ((*print-pretty* nil)) (princ-to-string object))))

(defun split-lines (string)
  (split-at string #\Newline))

(defun wrap-words (line max-chars)
  "LINE broken at spaces into lines of at most MAX-CHARS characters;
words longer than that are broken anywhere."
  (let ((lines '()) (current ""))
    (dolist (word (split-at line #\Space))
      (loop while (> (length word) max-chars)
            do (unless (string= current "") (push current lines) (setf current ""))
               (push (subseq word 0 max-chars) lines)
               (setf word (subseq word max-chars)))
      (cond ((string= current "") (setf current word))
            ((<= (+ (length current) 1 (length word)) max-chars)
             (setf current (concatenate 'string current " " word)))
            (t (push current lines) (setf current word))))
    (nreverse (cons current lines))))

(defun layout-lines (object width)
  "The lines of text that draw OBJECT, wrapped to WIDTH pixels if WIDTH is given."
  (let ((lines (split-lines (text-string object))))
    (if width
        (let ((max-chars (max 1 (floor width +glyph-advance+))))
          (mapcan (lambda (line) (wrap-words line max-chars)) lines))
        lines)))

(defun text-width (object)
  "The width in pixels of OBJECT drawn with TEXT: the widest line, counting
the gap after the last character, so it is also how far TEXT moves along."
  (* +glyph-advance+
     (reduce #'max (layout-lines object nil) :key #'length :initial-value 0)))

(defun draw-text-line (line sx sy c)
  "Draw LINE with its top-left at screen point SX, SY; return the x after it."
  (declare (type string line) (type coord sx sy))
  (let ((x sx)
        (state *draw-state*))
    (declare (type coord x))
    ;; Lines wholly above or below the clip draw nothing.
    (if (or (>= sy (ds-clip-y1 state)) (<= (+ sy +glyph-rows+) (ds-clip-y0 state)))
        (+ x (* +glyph-advance+ (length line)))
        (loop for char across line
              do (draw-glyph-bits (char-glyph-bits char) x sy c)
                 (incf x +glyph-advance+)
              finally (return x)))))

(defun one-line-p (string)
  (not (find #\Newline string)))

(defun text (object x y &optional color width)
  "Draw OBJECT (a string, or anything else printed with PRINC) at X, Y.
Newlines start a new line; with WIDTH, lines are also wrapped at spaces to
fit in WIDTH pixels. Returns the x just after the last character drawn."
  (with-camera ((sx x :x) (sy y :y))
    (let ((c (to-color color)) (end sx) (string (text-string object)))
      ;; A string of one line with no width is drawn as it is (item 152).
      (if (and (null width) (one-line-p string))
          (setf end (draw-text-line string sx sy c))
          (loop for line in (layout-lines string width)
                for line-y from sy by +line-height+
                do (setf end (draw-text-line line sx line-y c))))
      (+ end (ds-camera-x *draw-state*)))))
