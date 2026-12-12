(in-package #:clonsol.console)

;;; Lisp text (backlog item 109): scanning Lisp source for parentheses,
;;; strings and comments, and colouring it, for the console's input and the
;;; code editor alike. Pure Lisp; the colours are the UI theme's roles.

;;; Reading Lisp text: depth of parentheses, strings and comments.

(defun skip-character-literal (text i)
  "The index after the character literal whose #\\ starts at I."
  (let ((end (+ i 3)))
    (loop while (and (< end (length text)) (alphanumericp (char text end))
                     (alphanumericp (char text (1- end))))
          do (incf end))
    (min end (length text))))

(defun lisp-token-kind (text i)
  "What starts at I: :open, :close, :string, :comment, :block-comment, :char, :pipe or nil."
  (let ((c (char text i))
        (next (and (< (1+ i) (length text)) (char text (1+ i)))))
    (case c
      (#\( :open)
      (#\) :close)
      (#\" :string)
      (#\; :comment)
      (#\| :pipe)
      (#\# (case next (#\\ :char) (#\| :block-comment)))
      (t nil))))

(defun ordinary-run-end (text i)
  "The index after the run of ordinary characters (atoms, spaces) that starts
at I: the next character that may start a token of its own."
  (let ((j (1+ i)))
    (loop (setf j (or (position-if (lambda (c) (find c "()\";|#")) text :start j) (length text)))
          (when (or (= j (length text)) (lisp-token-kind text j))
            (return j))
          (incf j))))

(defun delimited-end (text i delimiter)
  "The index after the DELIMITER that closes the one at I (backslash escapes), or nil."
  (let ((j (1+ i)))
    (loop while (< j (length text))
          do (let ((c (char text j)))
               (cond ((char= c #\\) (incf j 2))
                     ((char= c delimiter) (return-from delimited-end (1+ j)))
                     (t (incf j)))))
    nil))

(defun block-comment-end (text from nesting)
  "The index after the |# that closes a #| comment NESTING deep, scanning from
FROM (#| ... |# nest); if TEXT ends first, its length, :block-comment and the
nesting left."
  (let ((j from))
    (loop while (< (1+ j) (length text))
          do (let ((pair (subseq text j (+ j 2))))
               (cond ((string= pair "|#")
                      (incf j 2)
                      (when (zerop (decf nesting))
                        (return-from block-comment-end (values j nil 0))))
                     ((string= pair "#|") (incf nesting) (incf j 2))
                     (t (incf j)))))
    (values (length text) :block-comment nesting)))

(defun literal-end (text kind from nesting)
  "The end of the string, |...| or #|...|# of KIND whose inside starts at
FROM; if it runs to the end of TEXT unclosed, also KIND and its nesting."
  (if (eq kind :block-comment)
      (block-comment-end text from nesting)
      (let ((end (delimited-end text (1- from) (if (eq kind :string) #\" #\|))))
        (if end (values end nil 0) (values (length text) kind 0)))))

(defun token-end (text i kind)
  "The end of the token of KIND at I, and the literal it leaves open, if any, with its nesting."
  (case kind
    ((:string :pipe) (literal-end text kind (1+ i) 0))
    (:block-comment (literal-end text kind (+ i 2) 1))
    (:comment (values (or (position #\Newline text :start i) (length text)) nil 0))
    (:char (values (skip-character-literal text i) nil 0))
    ((:open :close) (values (1+ i) nil 0))
    (t (values (ordinary-run-end text i) nil 0))))

(defun scan-lisp (text function &optional state)
  "Call FUNCTION with each token's kind, start, end and the paren depth
before it (a run of ordinary characters is one token of kind nil). STATE, the third value of scanning the text before TEXT, carries
its depth and a string or comment still open (so a buffer can be scanned a
line at a time). Return the final depth, whether a string, |...| or #|...|#
is still open, and the state at the end."
  (destructuring-bind (&optional (depth 0) open (nesting 0)) state
    (let ((i 0))
      (when open
        (let ((kind open))
          (multiple-value-setq (i open nesting) (literal-end text kind 0 nesting))
          (when (plusp i) (funcall function kind 0 i depth))))
      (loop while (< i (length text))
            do (let ((kind (lisp-token-kind text i)))
                 (multiple-value-bind (end still-open left) (token-end text i kind)
                   (funcall function kind i end depth)
                   (case kind (:open (incf depth)) (:close (decf depth)))
                   (setf i end open still-open nesting left))))
      (values depth (and open t) (list depth open nesting)))))

(defun input-complete-p (text)
  "True if TEXT holds whole forms: its parentheses balance and no string is open."
  (multiple-value-bind (depth open-literal) (scan-lisp text (constantly nil))
    (and (<= depth 0) (not open-literal) (string/= "" (string-trim '(#\Space #\Newline) text)))))

(defun paren-role (depth)
  "The palette colour of a parenthesis at DEPTH (rainbow parentheses)."
  (let ((colors (getf *default-theme* :parens)))
    (nth (mod depth (length colors)) colors)))

(defun token-role (kind depth)
  "The colour of a token of KIND with DEPTH open parentheses before it."
  (case kind
    (:open (paren-role depth))
    (:close (paren-role (1- depth)))
    (:string :string)
    ((:comment :block-comment) :comment)
    (t :text)))

(defun token-style (kind)
  "The style a token of KIND is written in: parentheses in bold, so they
are told from the code between them whatever its colour (item 186)."
  (and (member kind '(:open :close)) '(:bold)))

(defun lisp-runs (text &optional state)
  "TEXT as coloured runs (string role), parentheses with the style bold as
well: rainbow parentheses, strings, comments, and atoms coloured by what
they are. STATE is where TEXT starts, as for SCAN-LISP; the second value
is the state at its end."
  (let ((runs '()))
    (flet ((add (kind start end depth)
             (push (list* (subseq text start end) (token-role kind depth) (token-style kind)) runs)))
      (let ((end (nth-value 2 (scan-lisp text #'add state))))
        (values (colour-atoms (merge-runs (nreverse runs))) end)))))

(defun lisp-lines-runs (lines)
  "Each of LINES as coloured runs, with strings, comments and depth carried from line to line."
  (let ((state nil))
    (loop for line in lines
          collect (multiple-value-bind (runs end) (lisp-runs line state)
                    (setf state end)
                    runs))))

;;; Syntax colours for atoms: numbers, keywords, operators and the names
;;; being defined.

(defparameter *defining-operators*
  '("defun" "defmacro" "defvar" "defparameter" "defconstant" "defstruct" "defclass"
    "defgeneric" "defmethod" "defsfx" "defsong" "deftype")
  "Operators whose next atom is the name of what they define.")

(defun number-token-p (token)
  "True if TOKEN reads as a number: digits with an optional sign, point, ratio or exponent."
  (let ((body (string-left-trim "+-" token)))
    (and (plusp (length body))
         (digit-char-p (char body 0))
         (every (lambda (c) (or (digit-char-p c) (find c "./eEdD+-"))) body))))

(defun operator-token-p (token)
  "True if TOKEN names a macro or special operator of Common Lisp or clonsol."
  (let ((symbol (or (find-symbol (string-upcase token) '#:cl)
                    (find-symbol (string-upcase token) '#:clonsol))))
    (and symbol (or (special-operator-p symbol) (macro-function symbol)))))

(defun atom-role (token previous)
  "The colour of the atom TOKEN, after the atom PREVIOUS."
  (cond ((member previous *defining-operators* :test #'string-equal) :definition)
        ((number-token-p token) :number)
        ((and (> (length token) 1) (char= #\: (char token 0))) :accent)
        ((operator-token-p token) :keyword)
        (t :text)))

(defun split-atoms (text)
  "TEXT cut into atoms and the spaces and quote characters between them."
  (let ((pieces '()) (start 0))
    (loop for i from 0 to (length text)
          for boundary = (or (= i (length text)) (find (char text i) " 	'`,"))
          when boundary
            do (when (> i start) (push (subseq text start i) pieces))
               (when (< i (length text)) (push (string (char text i)) pieces))
               (setf start (1+ i)))
    (nreverse pieces)))

(defun separator-p (piece)
  (find (char piece 0) " 	'`,"))

(defun colour-atoms (runs)
  "RUNS with each atom in the plain-text runs given its own colour."
  (let ((previous nil) (result '()))
    (flet ((add-piece (piece)
             (if (separator-p piece)
                 (push (list piece :text) result)
                 (let ((role (atom-role piece previous)))
                   (push (list piece role) result)
                   (setf previous piece)))))
      (dolist (run runs)
        (if (eq (second run) :text)
            (mapc #'add-piece (split-atoms (first run)))
            (progn (push run result)
                   (unless (eq (second run) :comment) (setf previous nil))))))
    (merge-runs (nreverse result))))

(defun merge-runs (runs)
  "RUNS with neighbours of the same colour joined."
  (let ((merged '()))
    (dolist (run runs (nreverse merged))
      (let ((last (first merged)))
        (if (and last (equal (rest run) (rest last)))
            (setf (first last) (concatenate 'string (first last) (first run)))
            (push (copy-list run) merged))))))

(defun matching-paren (text cursor)
  "The index of the parenthesis matching the one just before CURSOR (or at
it), and the index of that one; nil if there is none."
  (let ((parens '()) (pairs '()))
    (flet ((note (kind start end depth)
             (declare (ignore end depth))
             (cond ((eq kind :open) (push start parens))
                   ((and (eq kind :close) parens)
                    (let ((open (pop parens))) (push (cons open start) pairs))))))
      (scan-lisp text #'note))
    (loop for (open . close) in pairs
          when (or (= close (1- cursor)) (= open cursor))
            return (values (if (= close (1- cursor)) open close)
                           (if (= close (1- cursor)) close open)))))

;;; Completing a name: the names a package can see that start with a prefix.

(defun completions (prefix package)
  "Names of functions, macros and variables PACKAGE can see that start with PREFIX, in order."
  (let ((names (make-hash-table :test 'equal)))  ; each name once, without a search per name (item 166)
    (do-symbols (symbol package)
      (let ((name (symbol-name symbol)))
        (when (and (<= (length prefix) (length name))
                   (string-equal prefix name :end2 (length prefix))
                   (or (fboundp symbol) (boundp symbol)))
          (setf (gethash (string-downcase name) names) t))))
    (sort (loop for name being the hash-keys of names collect name) #'string<)))

(defun common-prefix (strings)
  (reduce (lambda (a b) (subseq a 0 (or (mismatch a b) (length a)))) strings))

(defun completion-list (names)
  (let ((shown (subseq names 0 (min 12 (length names)))))
    (msg :completions shown)))
