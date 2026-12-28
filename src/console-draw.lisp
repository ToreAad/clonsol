(in-package #:clonsol.console)

;;; The console on the UI layer (design.md, "Console and streams"): wrapping
;;; the scrollback and the input to the window, the argument hint under the
;;; input, and drawing. The console's model is in console.lisp.

;;; Drawing on the UI layer.

(defun wrap-runs (runs columns)
  "RUNS broken into screen lines of exactly COLUMNS characters, as a terminal
would; at least one line. Used for the input, whose cursor maps a text
position to a screen line this way (INPUT-INDEX-POSITION)."
  (let ((lines '()) (line '()) (used 0))
    (dolist (run runs)
      (let ((text (first run)))
        (loop while (> (length text) (- columns used))
              do (let ((fits (- columns used)))
                   (push (list* (subseq text 0 fits) (rest run)) line)
                   (push (nreverse line) lines)
                   (setf line '() used 0 text (subseq text fits))))
        (push (list* text (rest run)) line)
        (incf used (length text))))
    (nreverse (cons (nreverse line) lines))))

(defun runs-slice (runs start end)
  "The characters START to END of RUNS' text, as runs that keep their colours."
  (let ((offset 0) (slice '()))
    (dolist (run runs (nreverse slice))
      (let* ((text (first run))
             (from (max start offset))
             (to (min end (+ offset (length text)))))
        (when (< from to)
          (push (list* (subseq text (- from offset) (- to offset)) (rest run)) slice))
        (incf offset (length text))))))

;;; What was written to the console since a mark, for the code editor,
;;; which shows under the code what an evaluation printed (item 187).

(defun console-mark (console)
  "Where CONSOLE's output ends now: how many whole lines it has been given
and how long the unfinished one is."
  (cons (console-written console) (console-partial-length console)))

(defun console-lines-since (console mark &key (limit 100))
  "The lines written to CONSOLE since MARK (CONSOLE-MARK), each a list of
runs, the unfinished line last; at most the LIMIT newest."
  (let* ((lines (console-lines console))
         (count (length lines))
         ;; The scrollback may have dropped some of them since.
         (new (min count (- (console-written console) (car mark))))
         (whole (loop for i from (- count (min new limit)) below count
                      collect (aref lines i)))
         (partial (reverse (console-partial console)))
         (unfinished (if (plusp new)
                         partial
                         (runs-slice partial (cdr mark) (console-partial-length console)))))
    (append whole (and unfinished (list unfinished)))))

(defun word-wrap-runs (runs columns)
  "RUNS broken into screen lines of at most COLUMNS characters at spaces, and
inside a word only when it is longer than a line; at least one line."
  (let ((text (format nil "~{~A~}" (mapcar #'first runs))))
    (if (<= (length text) columns)
        (list (copy-list runs))
        (loop for (start . end) in (word-breaks text columns)
              collect (runs-slice runs start end)))))

(defun input-lines (console)
  "The input as lines of runs: the prompt (after any unfinished output) and the coloured text."
  (let* ((prompt (prompt-string console))
         (spaces (make-string (length prompt) :initial-element #\Space))
         (lead (append (reverse (console-partial console)) (list (list prompt :dim))))
         (indent (list (list spaces :dim))))
    (loop for runs in (lisp-lines-runs (input-text-lines (console-input console)))
          for first = t then nil
          collect (append (if first lead indent) runs))))

(defun input-lead-width (console)
  (+ (console-output-column console) (length (prompt-string console))))

(defun input-index-position (console index columns)
  "Screen row (from the input's first row) and column of input character INDEX."
  (let* ((text (console-input console))
         (lines-before (count #\Newline text :end index))
         (line-start (nth-value 0 (line-bounds text index)))
         (lead (line-lead-width console lines-before))
         (lines (input-text-lines text))
         (rows-before (loop for line in (subseq lines 0 lines-before)
                            for n from 0
                            sum (wrapped-row-count (+ (line-lead-width console n) (length line))
                                                   columns))))
    (multiple-value-bind (row column) (floor (+ lead (- index line-start)) columns)
      (values (+ rows-before row) column))))

(defun line-lead-width (console n)
  "Columns before the text of input line N: the prompt, and on the first line any unfinished output."
  (if (zerop n) (input-lead-width console) (length (prompt-string console))))

(defun wrapped-row-count (length columns)
  (max 1 (ceiling length columns)))

(defun scrollback-screen-lines (console columns needed)
  "The screen lines of the scrollback's last lines, wrapped from the newest
back until there are NEEDED of them or the first line is reached."
  (let ((lines (console-lines console)) (screen '()) (count 0))
    (loop for index from (1- (length lines)) downto 0
          while (< count needed)
          do (let* ((runs (aref lines index))
                    (wrapped (if (diagram-line-p runs) (list runs) (word-wrap-runs runs columns))))
               (incf count (length wrapped))
               (setf screen (append wrapped screen))))
    screen))

(defun console-screen-lines (console columns &optional (needed most-positive-fixnum))
  "The last screen lines: the scrollback, the input and a hint line; the
index of the input's first line; and how many lines the input is. Only as much of the scrollback is wrapped
as NEEDED lines in all take; by default, all of it (item 147)."
  (let* ((hint (console-hint console))
         (input (loop for runs in (input-lines console)
                      append (wrap-runs runs columns)))
         (tail (append input (and hint (hint-lines hint columns))))
         (lines (scrollback-screen-lines console columns (max 0 (- needed (length tail))))))
    (values (append lines tail) (length lines) (length input))))

(defun console-view (console columns rows)
  "The screen lines shown in ROWS rows, scrolled back as far as the
console's scroll asks and no further; the input's first row and the top row
shown, counted in the same screen lines; and how many rows the input is."
  (multiple-value-bind (lines input-row input-rows)
      (console-screen-lines console columns (+ rows (console-scroll console)))
    (let* ((count (length lines))
           (scroll (min (console-scroll console) (max 0 (- count rows))))
           (top (max 0 (- count rows scroll))))
      (setf (console-scroll console) scroll)
      (values (subseq lines top (min count (+ top rows))) input-row top input-rows))))

(defun hint-lines (hint columns)
  (word-wrap-runs (list (list hint :dim)) columns))

;;; The argument hint: the lambda list of the function being called where
;;; the cursor is, shown under the input.

(defun innermost-open-paren (text)
  "The position of the last ( in TEXT that is not closed, or nil."
  (let ((open '()))
    (flet ((note (kind start end depth)
             (declare (ignore end depth))
             (case kind
               (:open (push start open))
               (:close (pop open)))))
      (scan-lisp text #'note))
    (first open)))

(defun token-after (text start)
  "The symbol-like token beginning after START in TEXT, skipping spaces."
  (let* ((begin (position-if-not (lambda (c) (member c '(#\Space #\Newline))) text :start start))
         (end (and begin (position-if (lambda (c) (find c " ()\"';
")) text :start begin))))
    (and begin (subseq text begin (or end (length text))))))

(defun plain-names (tree)
  "TREE with every symbol replaced by its name in lowercase."
  (cond ((null tree) nil)
        ((symbolp tree) (string-downcase (symbol-name tree)))
        ((consp tree) (cons (plain-names (car tree)) (plain-names (cdr tree))))
        (t tree)))

(defun operator-lambda-list (symbol)
  (let ((function (or (macro-function symbol)
                      (and (fboundp symbol) (not (special-operator-p symbol)) (fdefinition symbol)))))
    (and function (sb-kernel:%fun-lambda-list function))))

(defun first-line (text)
  (and text (subseq text 0 (position #\Newline text))))

(defun symbol-hint (symbol)
  "\"(name arguments)  documentation\" for SYMBOL if it names a function or macro, else nil."
  (when (and symbol (fboundp symbol))
    (format nil "(~(~A~)~{ ~A~})~@[  ~A~]" (symbol-name symbol)
            (plain-names (operator-lambda-list symbol))
            (or (norwegian-description symbol)
                (first-line (documentation symbol 'function))))))

(defun operator-before (text package)
  "The symbol in operator position of the innermost form open at the end of TEXT, in PACKAGE."
  (let* ((open (innermost-open-paren text))
         (token (and open (token-after text (1+ open)))))
    (and token (plusp (length token))
         (find-symbol (string-upcase token) package))))

(defun console-hint (console)
  "The completions Tab just listed, else \"(name arguments)  documentation\"
for the operator at the cursor, or nil."
  (and (not (console-reading console))
       (or (console-note console)
           (symbol-hint (operator-before (subseq (console-input console) 0 (console-cursor console))
                                         (console-package console))))))

(defun highlight-cell (row column left origin)
  "A light ground for the character at COLUMN of the ROW shown, in a console at LEFT, ORIGIN."
  (multiple-value-bind (x y) (text-cell-position column row)
    (ui-fill-rect (+ left x) (+ origin y) (ui-cell-width *ui*) (ui-line-height *ui*) :selection)))

(defun draw-console-highlights (console first-row columns left origin)
  "The cursor and, at a parenthesis, its match; FIRST-ROW is where the input begins among the rows shown."
  (multiple-value-bind (match paren) (matching-paren (console-input console) (console-cursor console))
    (when match
      (dolist (index (list match paren))
        (multiple-value-bind (row column) (input-index-position console index columns)
          (highlight-cell (+ first-row row) column left origin)))))
  (multiple-value-bind (row column)
      (input-index-position console (console-cursor console) columns)
    (multiple-value-bind (x y) (text-cell-position column (+ first-row row))
      (ui-fill-rect (+ left x) (+ origin y) (max 2 (floor (ui-cell-width *ui*) 5)) (ui-line-height *ui*)
                    :cursor))))

(defun draw-console (console &key (left 0) (width (- (ui-width *ui*) left)) (top-y 0) (bottom-y (ui-height *ui*))
                                  (focused t))
  "Draw CONSOLE from pixel LEFT, WIDTH pixels wide, between pixel rows TOP-Y
and BOTTOM-Y: the last lines that fit, scrolled back if asked. The input has
a lighter ground, so it shows where to type; the cursor is drawn when what is
typed goes there, which FOCUSED says."
  (let ((line (ui-line-height *ui*))
        (columns (max 10 (floor width (ui-cell-width *ui*))))
        (rows (max 1 (floor (- bottom-y top-y) (ui-line-height *ui*)))))
    (multiple-value-bind (lines input-row top input-rows) (console-view console columns rows)
      (with-ui-clip (left top-y width (max 0 (- bottom-y top-y)))
        (ui-fill-rect left (+ top-y (* line (- input-row top))) width (* line input-rows) :control)
        (when focused
          (draw-console-highlights console (- input-row top) columns left top-y))
        (loop for runs in lines
              for y from top-y by line
              do (draw-line-runs runs left y))))))
