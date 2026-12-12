(in-package #:clonsol.editors)

;;; The code editor's Lisp (design.md, "Editors"; backlog item 112):
;;; parentheses and strings that close themselves, indentation, evaluating
;;; where the code is written, unbalanced parentheses, jumping to a
;;; definition, and help from the live image. Loaded before the editor
;;; itself (editor-code.lisp), which calls these.

;;; Lisp-aware editing (item 024): parentheses and strings that close
;;; themselves, indentation, evaluation where the form is written, and
;;; marking unbalanced parentheses.

(defun form-start-line (buffer line)
  "The line where the top-level form holding LINE starts: the nearest line
at or above it that starts with an opening parenthesis."
  (loop for n from line downto 0
        for text = (buffer-line-text buffer n)
        when (and (plusp (length text)) (char= #\( (char text 0)))
          return n
        finally (return 0)))

(defun text-from (buffer line &optional (end-line (buffer-line buffer)) (end-column (buffer-column buffer)))
  "The text from the start of LINE to END-LINE, END-COLUMN."
  (with-output-to-string (out)
    (loop for n from line to end-line
          for text = (buffer-line-text buffer n)
          do (if (= n end-line)
                 (write-string text out :end (min end-column (length text)))
                 (progn (write-string text out) (terpri out))))))

(defun scan-state (text)
  "Whether the end of TEXT is inside a string or a comment, and the unclosed
parentheses as offsets, innermost first."
  (let ((open '()) (inside nil))
    (flet ((note (kind start end depth)
             (declare (ignore depth))
             (setf inside (and (eq kind :comment) (= end (length text)) :comment))
             (case kind
               (:open (push start open))
               (:close (pop open)))))
      (let ((literal (second (nth-value 2 (scan-lisp text #'note)))))
        (values (case literal (:string :string) (:block-comment :comment) (t inside))
                open)))))

(defun cursor-context (buffer)
  "What the cursor is in: :string, :comment or nil; and the unclosed parentheses."
  (let ((text (text-from buffer (form-start-line buffer (buffer-line buffer)))))
    (scan-state text)))

(defun char-at-cursor (buffer)
  (let ((text (current-line-text buffer)) (column (buffer-column buffer)))
    (and (< column (length text)) (char text column))))

(defun char-before-cursor (buffer)
  (let ((text (current-line-text buffer)) (column (buffer-column buffer)))
    (and (plusp column) (char text (1- column)))))

(defun escaped-at-p (text column)
  "True if an odd run of backslashes ends just before COLUMN of TEXT, so the
character there is escaped (a quote in a string, or #\\( and the like)."
  (and (plusp column)
       (let ((start (position #\\ text :end column :from-end t :test-not #'char=)))
         (oddp (- column (if start (1+ start) 0))))))

(defun lisp-type (buffer text)
  "Type TEXT, closing ( and \" by themselves and stepping over a ) or \" already
there; right after a backslash TEXT goes in as it is."
  (let ((inside (cursor-context buffer))
        (next (char-at-cursor buffer)))
    (cond ((or (region buffer) (escaped-at-p (current-line-text buffer) (buffer-column buffer)))
           (insert-string buffer text))
          ((and (string= text "(") (not inside))
           (insert-string buffer "()") (move-char buffer -1))
          ((and (string= text ")") (eql next #\)) (not inside)) (move-char buffer 1))
          ((and (string= text "\"") (eq inside :string) (eql next #\")) (move-char buffer 1))
          ((and (string= text "\"") (not inside))
           (insert-string buffer "\"\"") (move-char buffer -1))
          (t (insert-string buffer text)))))

(defun lisp-delete-backward (buffer)
  "Backspace; between an empty pair () or \"\", delete both (not after #\\( or \\\")."
  (let ((before (char-before-cursor buffer)) (after (char-at-cursor buffer)))
    (when (and (not (region buffer))
               (not (escaped-at-p (current-line-text buffer) (1- (buffer-column buffer))))
               (or (and (eql before #\() (eql after #\)))
                   (and (eql before #\") (eql after #\"))))
      (buffer-delete-forward buffer))
    (buffer-delete-backward buffer)))

;;; Indentation.

(defparameter *body-operators*
  '("defun" "defmacro" "defmethod" "defgeneric" "lambda" "let" "let*" "flet" "labels" "macrolet"
    "when" "unless" "dolist" "dotimes" "do" "do*" "loop" "progn" "prog1" "block" "case" "ecase"
    "typecase" "etypecase" "handler-case" "handler-bind" "unwind-protect" "destructuring-bind"
    "multiple-value-bind" "with-open-file" "with-output-to-string" "defstruct" "defclass"
    "defsfx" "defsong" "defpackage" "restart-case")
  "Operators whose body is indented by two spaces, whatever follows them.")

(defun offset-position (text offset)
  "The line (counted from the start of TEXT) and column of OFFSET."
  (let ((line (count #\Newline text :end offset))
        (line-start (let ((newline (position #\Newline text :end offset :from-end t)))
                      (if newline (1+ newline) 0))))
    (values line (- offset line-start))))

(defun quoted-at-p (text open)
  "True if the list opening at OPEN is quoted data: '( or `(."
  (and (plusp open) (find (char text (1- open)) "'`")))

(defun form-indentation (text column)
  "The column for a new line inside the form whose ( is at COLUMN of its line TEXT."
  (let* ((words (split-atoms (subseq text (1+ column))))
         (operator (first words)))
    (cond ((or (null operator) (find (char operator 0) "(\"';")
               (quoted-at-p text column) (number-token-p operator))
           (1+ column))
          ((member operator *body-operators* :test #'string-equal) (+ column 2))
          ((remove " " (rest words) :test #'string=)
           (+ column 2 (length operator)))
          (t (+ column 2)))))

(defun scan-line-parens (text line state open)
  "Scan TEXT, the buffer's line LINE, from scan STATE (see SCAN-LISP), with
OPEN the parentheses left open before it as (line . column), innermost
first. Return the state after the line and the parentheses still open, so a
form is read a line at a time and each line once (item 146)."
  (flet ((note (kind start end depth)
           (declare (ignore end depth))
           (case kind
             (:open (push (cons line start) open))
             (:close (pop open)))))
    (let ((after (nth-value 2 (scan-lisp text #'note state))))
      (values after open))))

(defun open-indentation (buffer open)
  "The indentation inside the innermost of the parentheses OPEN, or 0 if none is open."
  (if open
      (destructuring-bind (line . column) (first open)
        (form-indentation (buffer-line-text buffer line) column))
      0))

(defun indentation-for-line (buffer line)
  "How many spaces LINE should start with, from the code above it."
  (if (zerop line)
      0
      (let ((state nil) (open '()))
        (loop for n from (form-start-line buffer (1- line)) below line
              do (multiple-value-setq (state open)
                   (scan-line-parens (buffer-line-text buffer n) n state open)))
        (open-indentation buffer open))))

(defun indent-line (buffer line &optional (new (indentation-for-line buffer line)))
  "Give LINE its proper indentation (or NEW spaces), keeping the cursor on the same text."
  (let* ((text (buffer-line-text buffer line))
         (old (length (line-indentation text))))
    (set-line-text buffer line (concatenate 'string (make-string new :initial-element #\Space)
                                            (subseq text old)))
    (when (= line (buffer-line buffer))
      (set-cursor buffer line (max new (+ (buffer-column buffer) (- new old)))))))

(defun lisp-newline (buffer)
  "Enter: a new line indented for where it is in the code."
  (insert-string buffer (string #\Newline))
  (indent-line buffer (buffer-line buffer)))

(defun form-end-line (buffer start)
  "The last line of the top-level form that starts at line START: one pass
from START, stopping when no parenthesis is open (or at the buffer's end)."
  (let ((state nil) (open '()))
    (loop for n from start below (line-count buffer)
          do (multiple-value-setq (state open)
               (scan-line-parens (buffer-line-text buffer n) n state open))
          unless open return n
          finally (return (1- (line-count buffer))))))

(defun indent-form (buffer)
  "Reindent every line of the top-level form at the cursor, in one pass:
each line is indented from the parentheses open above it, then scanned."
  (let ((state nil) (open '()))
    (loop for n from (form-start-line buffer (buffer-line buffer)) below (line-count buffer)
          for first = t then nil
          do (unless first (indent-line buffer n (open-indentation buffer open)))
             (multiple-value-setq (state open)
               (scan-line-parens (buffer-line-text buffer n) n state open))
          until (null open))))

;;; Evaluating where the code is written.

(defun code-package ()
  (if *cart* (ensure-cart-package (cart-name *cart*)) (find-package '#:clonsol-user)))

(defun read-forms-in (text package)
  (let ((*package* package) (*read-eval* t))
    (with-input-from-string (in text)
      (loop for form = (read in nil in) until (eq form in) collect form))))

(defun evaluate-text (text)
  "Evaluate the forms in TEXT in the code's package, with the restart panel
for errors; the values of the last form, or :abort if it was given up, what
the compiler noted, which the console says too (item 133), and the lines
the evaluation wrote to the console, each a list of runs (item 187)."
  (let* ((console (or *console* (make-console)))
         (package (code-package))
         (mark (console-mark console)))
    (with-console-io ((console-io console))
      (multiple-value-bind (values notes)
          (call-noting-compiler
           (lambda ()
             (with-compilation-unit (:policy *cart-policy* :override t)
               (block evaluation
                 (let ((values '()))
                   (dolist (form (with-eval-restarts (evaluation)
                                   (with-debugger (read-forms-in text package))))
                     (setf values (with-eval-restarts (evaluation)
                                    (with-debugger (let ((*package* package))
                                                     (multiple-value-list (eval form)))))))
                   values)))))
        (let ((written (console-lines-since console mark)))
          (say-compiler-notes notes)
          (values values notes written))))))

(defun result-note (values &optional notes)
  "The note shown beside the code evaluated: its values, and after them in
the warning colour what the compiler noted; a string when it noted nothing."
  (let ((result (if (eq values :abort)
                    (msg :eval-aborted)
                    (let ((*print-length* 10) (*print-level* 3) (*print-circle* t))
                      (format nil "⇒ ~{~S~^, ~}" values)))))
    (if notes
        (list (list result :ok) (list (format nil "  ~{~A~^  ~}" (mapcar #'first notes)) :warning))
        result)))

;;; Unbalanced parentheses.

(defun paren-problem (text)
  "The first problem with TEXT's parentheses, strings and #| comments, as a
keyword and an offset, or nil."
  (let ((open '()) (extra nil) (latest 0))
    (flet ((note (kind start end depth)
             (declare (ignore end depth))
             (setf latest start)
             (case kind
               (:open (push start open))
               (:close (if open (pop open) (unless extra (setf extra start)))))))
      (let ((literal (second (nth-value 2 (scan-lisp text #'note))))
            (oldest (first (last open))))
        (cond (extra (values :extra-paren extra))
              ((eq literal :string) (values :open-string latest))
              ((eq literal :block-comment) (values :open-comment latest))
              (oldest (values :open-paren oldest))
              (t nil))))))

(defun buffer-problem (editor buffer)
  "The paren problem of BUFFER as (kind line column), cached until the next
edit, undo or redo, or another buffer (item 156)."
  (let ((key (list buffer (buffer-lines buffer) (code-tick editor))))
    (destructuring-bind (&optional cached-key . problem) (code-problem editor)
      (if (equal cached-key key)
          problem
          (let ((found (buffer-paren-problem buffer)))
            (setf (code-problem editor) (cons key found))
            found)))))

(defun line-token (buffer n test &key from-end)
  "The start of the first (or with FROM-END, the last) token of line N for
which TEST, given its kind and the depth before it, is true; or 0."
  (let ((found '()))
    (flet ((note (kind start end depth)
             (declare (ignore end))
             (when (funcall test kind depth) (push start found))))
      (scan-lisp (buffer-line-text buffer n) #'note (line-scan-before (line-scan buffer n))))
    (or (if from-end (first found) (car (last found))) 0)))

(defun buffer-paren-problem (buffer)
  "What PAREN-PROBLEM finds in BUFFER's text, as (kind line column), but
from the lines' scans (item 145): only the line with the problem is scanned
again, to find the column."
  (let* ((count (line-count buffer))
         (end (line-scan-after (line-scan buffer (1- count))))
         (scans (buffer-line-scans buffer)))
    (flet ((last-line (test)
             (loop for n from (1- count) downto 0
                   when (funcall test (aref scans n)) return n
                   finally (return 0))))
      (let ((extra (loop for n below count
                         when (minusp (line-scan-low (aref scans n))) return n)))
        (cond (extra
               (list :extra-paren extra
                     (line-token buffer extra (lambda (kind depth) (and (eq kind :close) (<= depth 0))))))
              ((member (second end) '(:string :block-comment))
               (let ((n (last-line (lambda (scan) (null (second (line-scan-before scan)))))))
                 (list (if (eq (second end) :string) :open-string :open-comment)
                       n (line-token buffer n (constantly t) :from-end t))))
              ((plusp (first end))
               (let ((n (last-line (lambda (scan) (<= (line-scan-low scan) 0)))))
                 (list :open-paren n
                       (line-token buffer n (lambda (kind depth) (and (eq kind :open) (= depth 0)))
                                   :from-end t))))
              (t nil))))))

(defun visible-cell (editor line column rows)
  "Window pixels of buffer LINE, COLUMN if it is shown, else nil."
  (let ((row (- line (code-top editor)))
        (shown-column (- column (code-left editor))))
    (when (and (< -1 row rows) (>= shown-column 0))
      (let ((text (code-text-view editor)))
        (values (+ (widget-x text) (* shown-column (ui-cell-width *ui*)))
                (+ (widget-y text) (* row (ui-line-height *ui*))))))))

(defun draw-code-marks (editor buffer rows)
  "The result of the last evaluation beside its line, and a red mark under
the parenthesis or quote that is out of balance."
  (let ((note (code-note editor))
        (problem (buffer-problem editor buffer))
        (height (ui-line-height *ui*)))
    (when note
      (destructuring-bind (line . text) note
        (when (< line (line-count buffer))
          (multiple-value-bind (x y) (visible-cell editor line (+ 2 (line-length buffer line)) rows)
            (when x
              (if (stringp text) (ui-text text x y :color :ok) (ui-text-runs text x y)))))))
    (when problem
      (destructuring-bind (kind line column) problem
        (declare (ignore kind))
        (multiple-value-bind (x y) (visible-cell editor line column rows)
          (when x
            (ui-fill-rect x (+ y height -3) (ui-cell-width *ui*) 3 :error)))))))

;;; Jumping to the source of a function.

(defun show-source (file line)
  "Show line LINE (0-based, of the file as saved) of the cart code FILE in the
code editor; true if FILE is one of the cart's."
  (let* ((editor (tab-editor :code))
         (name (file-namestring file))
         (index (position name (code-buffers-now editor) :key #'buffer-file :test #'equal)))
    (when index
      (setf (current-index editor) index)
      (let* ((buffer (current-buffer editor))
             (hidden (count #\Newline (buffer-header buffer))))
        (set-cursor buffer (max 0 (- (or line 0) hidden)) 0))
      (show-tab :code)
      t)))

(defun show-definition (name)
  "Show where NAME (a string, in lowercase) is defined in the cart's code, in
the code editor; true if it is defined there."
  (let ((editor (tab-editor :code)))
    (loop for buffer in (code-buffers-now editor)
          for index from 0
          for line = (definition-line buffer name)
          when line
            do (setf (current-index editor) index)
               (set-cursor (current-buffer editor) line 0)
               (show-tab :code)
               (return t))))

;;; Help from the live image (item 025): argument lists, completion,
;;; documentation and definitions.

(defun symbol-chars-p (char)
  (not (or (member char '(#\Space #\Tab #\( #\) #\" #\' #\` #\, #\;)))))

(defun prefix-at-cursor (buffer)
  "The part of a symbol just before the cursor."
  (let* ((text (current-line-text buffer))
         (end (buffer-column buffer))
         (start (or (position-if-not #'symbol-chars-p text :end end :from-end t) -1)))
    (subseq text (1+ start) end)))

(defun name-at-cursor (buffer)
  "The name under or just before the cursor, in lowercase, or nil."
  (let* ((text (current-line-text buffer))
         (column (buffer-column buffer))
         (start (1+ (or (position-if-not #'symbol-chars-p text :end column :from-end t) -1)))
         (end (or (position-if-not #'symbol-chars-p text :start column) (length text))))
    (and (< start end)
         (string-downcase (subseq text start end)))))

(defun symbol-at-cursor (buffer package)
  "The symbol under or just before the cursor, if PACKAGE has one by that name."
  (let ((name (name-at-cursor buffer)))
    (and name (find-symbol (string-upcase name) package))))

(defun complete-at-cursor (editor)
  "Ctrl-Space: complete the symbol before the cursor, or list the choices."
  (let* ((buffer (current-buffer editor))
         (prefix (prefix-at-cursor buffer))
         (names (completions prefix (code-package))))
    (if names
        (let* ((common (common-prefix names))
               (missing (subseq common (min (length common) (length prefix)))))
          (unless (string= missing "")
            (edit editor (msg :change-type) (lambda (b) (insert-string b missing))))
          (setf (code-message editor) (and (rest names) (completion-list names))))
        (setf (code-message editor) (msg :no-completions prefix)))
    (request-redraw)))

(defun show-documentation (editor)
  "Ctrl-H: the documentation of the symbol at the cursor, in the status line."
  (let ((symbol (symbol-at-cursor (current-buffer editor) (code-package))))
    (setf (code-message editor) (if symbol (symbol-help symbol) (msg :no-symbol)))
    (request-redraw)))

(defun symbol-help (symbol)
  "SYMBOL's documentation on one line (in Norwegian for clonsol's own symbols),
or its argument list, or a note that there is none."
  (let ((text (or (documentation symbol 'function) (documentation symbol 'variable))))
    (cond ((norwegian-description symbol)
           (or (symbol-hint symbol) (norwegian-description symbol)))
          (text (substitute #\Space #\Newline text))
          ((symbol-hint symbol))
          (t (let ((name (string-downcase (symbol-name symbol))))
               (msg :no-documentation name))))))

(defparameter *definers* '("defun" "defmacro" "defvar" "defparameter" "defsfx" "defsong" "defstruct")
  "Operators whose definitions Ctrl-D looks for.")

(defun definition-line (buffer name)
  "The line in BUFFER where NAME is defined, or nil."
  (let ((patterns (loop for definer in *definers*            ; made once, not for every line (item 166)
                        collect (format nil "(~A ~A" definer name))))
    (loop for n below (line-count buffer)
          for text = (string-downcase (buffer-line-text buffer n))
          when (and (search name text)
                    (loop for pattern in patterns thereis (search pattern text)))
            return n)))

(defun go-to-definition (editor)
  "Ctrl-D: go to where the symbol at the cursor is defined in the cart's code."
  (let ((name (name-at-cursor (current-buffer editor))))
    (loop for buffer in (code-buffers editor)
          for index from 0
          for line = (and name (definition-line buffer name))
          when line
            do (setf (current-index editor) index)
               (move editor #'set-cursor line 0)
               (return-from go-to-definition t))
    (setf (code-message editor) (msg :no-definition))
    (request-redraw)
    nil))
