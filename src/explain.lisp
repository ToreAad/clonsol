(in-package #:clonsol.console)

;;; Norwegian explanations of the errors a beginner meets most often
;;; (design.md, "Error model"). The texts are in the message table
;;; (messages.lisp); this file decides which one fits a condition and fills
;;; in the names involved.

;;; A call in a backtrace, and whether it is the user's own code: the
;;; debugger captures calls, the explanations read them (item 110).

(defstruct frame-info name args locals file line frame call)    ; FRAME: SBCL's, for evaluating in it; CALL: the function's name

(defparameter *system-package-names* '("COMMON-LISP" "CLONSOL" "CLONSOL-TOOLKIT" "DISSECT" "FIVEAM" "UIOP" "ASDF")
  "Packages whose functions are not the user's own code.")

(defun user-symbol-p (symbol)
  "True if SYMBOL is a name in the user's own packages (not Common Lisp's,
SBCL's or clonsol's, and not uninterned)."
  (let* ((package (and (symbolp symbol) symbol (symbol-package symbol)))
         (package-name (and package (package-name package))))
    (and package-name
         (not (member package-name *system-package-names* :test #'string=))
         (not (eql 0 (search "CLONSOL." package-name)))  ; clonsol's layers (item 111)
         (not (eql 0 (search "SB-" package-name))))))

;;; Which explanation fits.

(defparameter *explainers*
  '((user-interrupt . explain-user-interrupt)
    (undefined-function . explain-undefined-function)
    (unbound-variable . explain-unbound-variable)
    (division-by-zero . explain-division-by-zero)
    (file-error . explain-file-error)
    (sb-ext:package-lock-violation . explain-package-lock)
    (struct-redefinition . explain-struct-redefinition)
    (sb-kernel:layout-invalid . explain-old-structure)
    (sb-int:invalid-array-index-error . explain-index)
    (sb-kernel:index-too-large-error . explain-index)
    (sb-kernel:bounding-indices-bad-error . explain-bounding-indices)
    (type-error . explain-type-error)
    (program-error . explain-program-error)
    (sb-int:simple-reader-package-error . explain-reader-package)
    (reader-error . explain-reader-error)
    (sb-int:simple-parse-error . explain-parse-integer)
    (end-of-file . explain-end-of-file)
    (sb-int:stream-decoding-error . explain-decoding-error)
    (sb-posix:syscall-error . explain-system-error)
    (stream-error . explain-system-error)
    (sb-kernel::heap-exhausted-error . explain-heap-exhausted)
    (storage-condition . explain-stack-exhausted))
  "Condition types, most specific first, and the function that explains each.
Each function takes the condition and the backtrace frames and returns a
string or nil.")

(defun condition-explanation (condition &optional frames)
  "A Norwegian explanation of CONDITION, or nil when there is none."
  (let ((entry (find-if (lambda (entry) (typep condition (car entry))) *explainers*)))
    (when entry
      (ignore-errors (funcall (cdr entry) condition frames)))))

;;; Similar names, for spelling mistakes.

(defun next-distance-row (row char b i)
  "Update ROW, the distances for the first I-1 characters of the other
string, to those for the first I, whose last character is CHAR."
  (let ((diagonal (aref row 0)))
    (setf (aref row 0) i)
    (loop for j from 1 to (length b)
          for above = (aref row j)
          for cost = (if (char-equal char (char b (1- j))) 0 1)
          for left = (aref row (1- j))
          do (setf (aref row j) (min (1+ above) (1+ left) (+ diagonal cost))
                   diagonal above))))

(defun edit-distance (a b)
  "The Levenshtein distance between strings A and B."
  (let ((row (make-array (1+ (length b)))))
    (dotimes (j (length row)) (setf (aref row j) j))
    (loop for char across a
          for i from 1
          do (next-distance-row row char b i))
    (aref row (length b))))

(defun candidate-symbols (package)
  "The symbols PACKAGE can see, without duplicates."
  (let ((seen (make-hash-table :test #'eq)))
    (do-symbols (symbol package)
      (setf (gethash symbol seen) t))
    (loop for symbol being the hash-keys of seen collect symbol)))

(defun similar-names (name test)
  "Up to three symbols that pass TEST and are spelled almost like NAME."
  (let* ((string (symbol-name name))
         (package (or (symbol-package name) *package*))
         (limit (if (> (length string) 4) 2 1))
         (matches (loop for symbol in (candidate-symbols package)
                        for distance = (edit-distance string (symbol-name symbol))
                        when (and (<= 1 distance limit) (funcall test symbol))
                          collect (cons distance symbol))))
    (mapcar (lambda (match) (string-downcase (symbol-name (cdr match))))
            (subseq (sort matches #'< :key #'car) 0 (min 3 (length matches))))))

(defun with-suggestions (text suggestions)
  (if suggestions
      (format nil "~A ~A" text (msg :explain-did-you-mean suggestions))
      text))

(defun lower (symbol)
  (string-downcase (princ-to-string symbol)))

;;; The explainers.

(defun explain-undefined-function (condition frames)
  (declare (ignore frames))
  (let ((name (cell-error-name condition)))
    (with-suggestions (msg :explain-undefined-function (lower name))
                      (and (symbolp name) (similar-names name #'fboundp)))))

(defun explain-unbound-variable (condition frames)
  (declare (ignore frames))
  (let ((name (cell-error-name condition)))
    (with-suggestions (msg :explain-unbound-variable (lower name) (lower name))
                      (similar-names name #'boundp))))

(defun explain-division-by-zero (condition frames)
  (declare (ignore condition frames))
  (msg :explain-division-by-zero))

(defun type-description (type)
  "TYPE in words, as in \"et tall\"."
  (let ((key (case (normal-type-name type)
               ((number real float rational) :type-number)
               ((integer fixnum signed-byte) :type-integer)
               ((unsigned-byte bit) :type-natural)
               (list :type-list)
               (cons :type-cons)
               ((string simple-string base-string) :type-string)
               (symbol :type-symbol)
               ((character base-char) :type-character)
               (function :type-function)
               (sequence :type-sequence)
               ((vector simple-vector) :type-vector)
               ((array simple-array) :type-array)
               (:string-designator :type-string-designator))))
    (cond ((integer-range type) (multiple-value-call #'msg :type-integer-range (integer-range type)))
          (key (msg key))
          (t (msg :type-other (lower type))))))

(defun inclusive-bound (bound direction)
  "BOUND of an integer type made inclusive: (5) as an upper bound is 4."
  (if (consp bound) (+ (first bound) direction) bound))

(defun integer-range (type)
  "The lowest and highest integer of TYPE when it is (integer low high) with
both given, else nil."
  (when (and (consp type) (eq (first type) 'integer) (= 3 (length type))
             (integerp (inclusive-bound (second type) 1))
             (integerp (inclusive-bound (third type) -1)))
    (values (inclusive-bound (second type) 1) (inclusive-bound (third type) -1))))

(defun normal-type-name (type)
  "The head of TYPE; SBCL's internal designator types become keywords."
  (let ((head (if (consp type) (first type) type)))
    (if (and (symbolp head) (string= (symbol-name head) "STRING-DESIGNATOR"))
        :string-designator
        head)))

(defun short-datum (datum)
  (let ((*print-length* 5) (*print-level* 3) (*print-circle* t))
    (prin1-to-string datum)))

(defun list-type-p (type)
  (member (if (consp type) (first type) type) '(list cons)))

(defun numeric-type-p (type)
  (subtypep type 'number))

(defun first-frame-function (frames)
  "The name of the function where the error happened, from the backtrace."
  (let ((name (and frames (frame-info-name (first frames)))))
    (and name (string-trim "()" name))))

(defun explain-type-error (condition frames)
  (let ((datum (type-error-datum condition))
        (expected (type-error-expected-type condition)))
    (cond ((list-type-p expected)
           (msg :explain-list-expected (or (first-frame-function frames) "Funksjonen")
                (short-datum datum)))
          ((and (symbolp datum) (ignore-errors (numeric-type-p expected)))
           (format nil "~A ~A" (msg :explain-type-error (short-datum datum) (type-description expected))
                   (msg :explain-symbol-not-number)))
          (t (msg :explain-type-error (short-datum datum) (type-description expected))))))

(defun explain-index (condition frames)
  "An index outside a vector, string or list: SBCL expects (integer 0 (n))."
  (declare (ignore frames))
  (multiple-value-bind (low high) (integer-range (type-error-expected-type condition))
    (when low
      (let ((index (short-datum (type-error-datum condition)))
            (count (1+ high)))
        (if (zerop count)
            (msg :explain-index-empty index)
            (msg :explain-index index count high))))))

(defun explain-bounding-indices (condition frames)
  "SUBSEQ and the like with START and END outside the sequence."
  (declare (ignore frames))
  (let ((indices (type-error-datum condition))
        (length (ignore-errors (third (second (type-error-expected-type condition))))))
    (when (and (consp indices) (integerp length))
      (msg :explain-bounding-indices (car indices) (if (consp (cdr indices)) (cadr indices) (cdr indices))
           length))))

(defun explain-parse-integer (condition frames)
  (declare (ignore condition frames))
  (msg :explain-parse-integer))

(defparameter *reader-inside-form-frames* '("SB-IMPL::READ-OBJECT" "SB-IMPL::READ-LIST" "SB-IMPL::READ-STRING" "SB-IMPL::SHARP-")
  "Names of SBCL's reader functions that read the inside of a form.")

(defun inside-form-p (frames)
  "True if the backtrace FRAMES show the reader was inside a form."
  (some (lambda (frame)
          (let ((name (or (frame-info-name frame) "")))
            (some (lambda (prefix) (search prefix name)) *reader-inside-form-frames*)))
        frames))

(defun explain-end-of-file (condition frames)
  "Reading past the end: in the middle of a form it is a missing parenthesis
or quote; between forms or lines, simply the end of the file or text.
Without a backtrace (a cart's code file that cannot be read) it is the former."
  (let ((stream (stream-error-stream condition)))
    (cond ((or (null frames) (inside-form-p frames)) (msg :explain-reader-error))
          (t (msg :explain-end-of-file
                  (if (typep stream 'file-stream)
                      (msg :explain-the-file (file-namestring (pathname stream)))
                      (msg :explain-the-text)))))))

(defun argument-count (condition)
  "The number in SBCL's \"invalid number of arguments: N\", or nil."
  (let* ((text (princ-to-string condition))
         (start (search "invalid number of arguments" text)))
    (when start
      (let ((colon (position #\: text :start start)))
        (and colon (parse-integer text :start (1+ colon) :junk-allowed t))))))

(defun frame-function-name (frames)
  "The symbol naming the function in the first frame, if it is one."
  (let ((name (first-frame-function frames)))
    (and name (ignore-errors (let ((*read-eval* nil)) (read-from-string name))))))

(defun explain-file-error (condition frames)
  "A file that does not exist, or one that cannot be opened (often a directory
that does not exist, as in the book's /usr/dst/ examples, but also a full
disk or a file the user may not write)."
  (declare (ignore frames))
  (let ((path (file-error-pathname condition))
        (reason (errno-reason condition)))
    (if (and reason (not (eq reason :errno-missing)))
        (msg :explain-file-system-error (namestring path) (msg reason))
        (format nil "~A ~A"
                (msg (if (typep condition 'sb-ext:file-does-not-exist) :explain-file-missing :explain-file-error)
                     (namestring path))
                (msg :explain-file-hint (file-namestring path) (namestring (user-directory)))))))

;;; Errors from the operating system: a full disk, a file the user may not
;;; write, a directory where a file should be.

(defparameter *errno-reasons*
  (list (cons sb-posix:enospc :errno-no-space)
        (cons sb-posix:eacces :errno-access)
        (cons sb-posix:eperm :errno-access)
        (cons sb-posix:erofs :errno-read-only)
        (cons sb-posix:eisdir :errno-directory)
        (cons sb-posix:enoent :errno-missing)
        (cons sb-posix:enotdir :errno-missing))
  "Error numbers clonsol explains, and the message key of each.")

(defun errno-texts (errno)
  "What a stream or file error says for ERRNO. On Windows these errors give
the text of a Windows error, so it is the text of each that means ERRNO."
  #-win32 (list (sb-int:strerror errno))
  #+win32 (loop for code in '(2 3 5 19 32 33 39 112)
                when (eql (win32-errno code) errno) collect (sb-int:strerror code)))

(defun condition-errno (condition)
  "The error number behind CONDITION: a system call's, or one whose text a
stream or file error gives."
  (if (typep condition 'sb-posix:syscall-error)
      (sb-posix:syscall-errno condition)
      (let ((text (or (ignore-errors (princ-to-string condition)) "")))
        (car (find-if (lambda (entry)
                        (some (lambda (reason) (search reason text)) (errno-texts (car entry))))
                      *errno-reasons*)))))

(defun errno-reason (condition)
  "The message key that says why CONDITION happened, or nil."
  (let ((errno (condition-errno condition)))
    (and errno (cdr (assoc errno *errno-reasons*)))))

(defun explain-system-error (condition frames)
  (declare (ignore frames))
  (let ((reason (errno-reason condition))
        (errno (condition-errno condition)))
    (cond (reason (msg :explain-system-error (msg reason)))
          (errno (msg :explain-system-error (msg :errno-other (sb-int:strerror errno)))))))

(defun explain-decoding-error (condition frames)
  (declare (ignore condition frames))
  (msg :explain-decoding-error))

(defun failure-reason (condition)
  "CONDITION explained in Norwegian, or its own text when there is no explanation."
  (or (condition-explanation condition) (princ-to-string condition)))

(defun locked-package-text (package)
  (if (eq package (find-package :common-lisp)) "Common Lisp" (lower (package-name package))))

(defun explain-package-lock (condition frames)
  "Defining a name that belongs to Common Lisp (the book's own NTH, chapter 6)."
  (declare (ignore frames))
  (let ((package (package-error-package condition)))
    (if (typep condition 'sb-ext:symbol-package-locked-error)
        (let ((name (lower (sb-ext:package-locked-error-symbol condition))))
          (msg :explain-package-lock name (locked-package-text (find-package package))
               (format nil "min-~A" name)))
        (msg :explain-package-lock-other (locked-package-text (find-package package))))))

;;; Changing a DEFSTRUCT while the game runs (backlog item 083).

(defun explain-struct-redefinition (condition frames)
  "A DEFSTRUCT given other slots than the structure already had."
  (declare (ignore frames))
  (msg (if (cart-open-p) :explain-struct-redefinition-cart :explain-struct-redefinition)
       (lower (second (simple-condition-format-arguments condition)))))

(defun list-holds-p (list value)
  "True if VALUE is one of the first elements of LIST (which may be dotted or circular)."
  (ignore-errors
   (loop for rest = list then (cdr rest)
         repeat 1000
         while (consp rest)
         thereis (eq (car rest) value))))

(defun holds-value-p (place-value value)
  (or (eq place-value value) (and (consp place-value) (list-holds-p place-value value))))

(defun old-structure-holder (value frames)
  "The name of a local variable in FRAMES, or else of a global variable of the
cart's package, that holds VALUE or a list with VALUE in it; nil if none does."
  (or (loop for frame in (remove-if-not #'user-frame-p frames)
            thereis (loop for (name . local) in (frame-info-locals frame)
                          when (and (user-symbol-p name) (holds-value-p local value))
                            return name))
      (let ((package (or (game-package) *package*)))
        (do-symbols (symbol package)
          (when (and (eq (symbol-package symbol) package) (boundp symbol)
                     (not (constantp symbol))
                     (holds-value-p (symbol-value symbol) value))
            (return symbol))))))

(defun explain-old-structure (condition frames)
  "A structure made before its DEFSTRUCT was changed, used after it."
  (let ((value (type-error-datum condition)))
    (msg (if (cart-open-p) :explain-old-structure-cart :explain-old-structure)
         (lower (type-of value))
         (let ((holder (old-structure-holder value frames))) (and holder (lower holder))))))

(defun lambda-list-text (name)
  (let ((lambda-list (and (symbolp name) (fboundp name)
                          (sb-kernel:%fun-lambda-list (fdefinition name)))))
    (and lambda-list (lower lambda-list))))

(defun explain-program-error (condition frames)
  (let ((count (argument-count condition)))
    (when count
      (let* ((name (frame-function-name frames))
             (lambda-list (lambda-list-text name)))
        (format nil "~A~@[ ~A~]"
                (if (and name (symbolp name))
                    (msg :explain-argument-count (lower name) count)
                    (msg :explain-argument-count-unknown count))
                (and lambda-list (msg :explain-lambda-list lambda-list)))))))

(defun explain-reader-error (condition frames)
  (declare (ignore condition frames))
  (msg :explain-reader-error))

(defun explain-reader-package (condition frames)
  "A name with a colon, read when its package does not exist."
  (declare (ignore frames))
  (let ((name (package-error-package condition)))
    (msg :explain-reader-package (if (packagep name) (package-name name) name))))

(defun explain-stack-exhausted (condition frames)
  (declare (ignore condition frames))
  (msg :explain-stack-exhausted))

(defun explain-heap-exhausted (condition frames)
  (declare (ignore condition frames))
  (msg :explain-heap-exhausted))

(defun explain-user-interrupt (condition frames)
  (declare (ignore frames))
  (if (eq (interrupt-where condition) :read)
      (msg :explain-read-interrupt)
      (msg :explain-user-interrupt)))

;;; What the compiler says about new code (item 133): defining one's own
;;; function again is quiet, and each warning becomes one Norwegian line,
;;; with SBCL's own text after it when there is no better explanation.

(defun quiet-packages (&optional package)
  "The packages whose names are defined again without a warning: clonsol-user,
the open cart's and PACKAGE."
  (remove nil (list (find-package '#:clonsol-user) (and *cart* (cart-package)) package)))

(defun quiet-redefinition-p (condition packages)
  "True if CONDITION warns that a name of one of PACKAGES is defined again."
  (and (typep condition 'sb-kernel:redefinition-warning)
       (let* ((name (sb-kernel::redefinition-warning-name condition))
              (symbol (if (consp name) (second name) name)))  ; (setf name)
         (and symbol (symbolp symbol) (member (symbol-package symbol) packages)))))

(defun compiler-context ()
  "The compiler's account of the code it is warning about, or nil when the
warning does not come from the compiler."
  (ignore-errors (sb-c::find-error-context nil)))

(defun context-definition-name (context)
  "The name of the DEFUN, DEFMACRO or DEFMETHOD CONTEXT is in, or nil."
  (let ((form (first (sb-c::compiler-error-context-context context))))
    (and (consp form)
         (member (first form) '(defun defmacro defmethod defgeneric))
         (second form))))

(defun context-file (context)
  "The name of the file CONTEXT is in, or nil for code typed in."
  (let ((file (sb-c::compiler-error-context-file-name context)))
    (and (or (pathnamep file) (stringp file)) (file-namestring file))))

(defun undefined-reference (condition)
  "For the compiler's warning that a function or variable is not defined:
:function or :variable, and the name."
  (let ((arguments (and (typep condition 'simple-condition)
                        (simple-condition-format-arguments condition))))
    (when (and (= 2 (length arguments))
               (member (first arguments) '(:function :variable))
               (symbolp (second arguments))
               (eql 0 (search "undefined " (princ-to-string condition))))
      (values (first arguments) (second arguments)))))

(defun compiler-text (condition)
  "SBCL's text for CONDITION on one line, without its pointer to the manual."
  (let* ((text (princ-to-string condition))
         (text (subseq text 0 (search "See also:" text))))
    (format nil "~{~A~^ ~}" (remove "" (mapcar (lambda (line) (string-trim " " line))
                                               (uiop:split-string text :separator '(#\Newline)))
                                    :test #'string=))))

(defun compiler-note-text (condition context)
  "CONDITION, a warning from the compiler, as a Norwegian sentence and SBCL's
text, or nil instead of the text when the sentence says it all."
  (let ((caller (let ((name (context-definition-name context))) (and name (lower name)))))
    (multiple-value-bind (kind name) (undefined-reference condition)
      (case kind
        (:function (values (with-suggestions (msg :note-undefined-function caller (lower name))
                             (similar-names name #'fboundp))
                           nil))
        (:variable (values (with-suggestions (msg :note-undefined-variable caller (lower name))
                             (similar-names name #'boundp))
                           nil))
        (t (values (msg (if (typep condition 'style-warning) :note-style-warning :note-warning) caller)
                   (compiler-text condition)))))))

(defun compiler-note (condition context)
  "A note for CONDITION: a list of the Norwegian line (after its file's
name, if it is in a file) and SBCL's text or nil."
  (multiple-value-bind (text detail) (compiler-note-text condition context)
    (let ((file (context-file context)))
      (list (if file (msg :note-in-file file text) text) detail))))

(defun call-noting-compiler (function &key package)
  "Call FUNCTION. A name of the user's own (see QUIET-PACKAGES) defined
again says nothing, and what the compiler warns about is gathered instead
of printed. Return FUNCTION's value and the notes (see COMPILER-NOTE),
oldest first."
  (let ((notes '()) (packages (quiet-packages package)))
    (flet ((note (condition)
             (if (quiet-redefinition-p condition packages)
                 (muffle-warning condition)
                 (let* ((context (compiler-context))
                        (note (and context (ignore-errors (compiler-note condition context)))))
                   (when note
                     (pushnew note notes :test #'equal)
                     (muffle-warning condition))))))
      (values (handler-bind ((warning #'note)) (funcall function))
              (reverse notes)))))

(defun say-compiler-notes (notes &optional (stream *error-output*))
  "Write NOTES on STREAM: in the console the Norwegian line in the warning
colour and SBCL's text dim under it."
  (let ((console (console-of stream)))
    (loop for (text detail) in notes
          do (if console
                 (progn (console-say console :warning "~A" text)
                        (when detail (console-say console :dim "  ~A" detail)))
                 (format stream "~&~A~%~@[  ~A~%~]" text detail)))))
