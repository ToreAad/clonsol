(in-package #:clonsol.editors)

;;; Gentle code hints (design.md, "Editors"): when the cart is saved, clint
;;; looks at its code files in a thread of its own, and lines where code is
;;; getting hard to read get a mark in the code editor, with a Norwegian
;;; suggestion in the status line when the cursor is on them. Hints are off
;;; until Ctrl-T turns them on, and never hold up saving or running.

(defparameter *clint-arguments*
  '("--format" "json" "--fail-on" "none" "--profile" "advisory"
    "--max-function-lines" "25" "--max-inline-call-depth" "4")
  "Gentle thresholds for a beginner: the advisory profile (nesting from depth
6), functions up to 25 lines, and four calls inside each other.")

(defvar *code-hints* '()
  "(cart file file-line text) for each hint clint gave the open cart's code.")
(defvar *hint-runs* 0 "Counts clint runs, so only the newest one's hints are shown.")

(defun hints-on-p () (setting :code-hints nil))

(defun clint-program ()
  (let ((program (uiop:getenv "CLONSOL_CLINT")))
    (if (and program (plusp (length program))) program "clint")))

;;; Reading clint's JSON: objects become alists with string keys.

(defun json-whitespace-p (char)
  (member char '(#\Space #\Tab #\Newline #\Return)))

(defun skip-json-space (in)
  (loop while (json-whitespace-p (peek-char nil in nil)) do (read-char in)))

(defun read-json-value (in)
  (skip-json-space in)
  (case (peek-char nil in)
    (#\{ (read-json-sequence in #\} t))
    (#\[ (read-json-sequence in #\] nil))
    (#\" (read-json-string in))
    (t (read-json-atom in))))

(defun read-json-sequence (in close object)
  "The elements of a JSON array or (with OBJECT) the (key . value) pairs of an object."
  (read-char in)
  (loop initially (skip-json-space in)
        until (eql (peek-char nil in) close)
        collect (if object (read-json-pair in) (read-json-value in))
        do (skip-json-space in)
           (when (eql (peek-char nil in) #\,) (read-char in) (skip-json-space in))
        finally (read-char in)))

(defun read-json-pair (in)
  (let ((key (read-json-string in)))
    (skip-json-space in)
    (read-char in)                      ; the colon
    (cons key (read-json-value in))))

(defparameter *json-escapes* '((#\n . #\Newline) (#\t . #\Tab) (#\r . #\Return) (#\b . #\Backspace)
                               (#\f . #\Page)))

(defun read-json-string (in)
  (read-char in)
  (with-output-to-string (out)
    (loop for char = (read-char in)
          until (char= char #\")
          do (write-char (if (char= char #\\) (read-json-escape in) char) out))))

(defun read-json-escape (in)
  (let ((char (read-char in)))
    (if (char= char #\u)
        (read-json-code-point in)
        (or (cdr (assoc char *json-escapes*)) char))))

(defun read-json-code-point (in)
  "The character of a \\uXXXX escape, from its four hex digits."
  (let ((digits (make-string 4)))
    (read-sequence digits in)
    (code-char (parse-integer digits :radix 16))))

(defun read-json-atom (in)
  "A number, true, false or null."
  (let ((text (with-output-to-string (out)
                (loop for char = (peek-char nil in nil)
                      while (and char (or (alphanumericp char) (find char "+-.")))
                      do (write-char (read-char in) out)))))
    (cond ((string= text "true") t)
          ((member text '("false" "null") :test #'string=) nil)
          (t (let ((number (let ((*read-eval* nil)) (read-from-string text))))
               (if (numberp number) number (error "Not JSON: ~A" text)))))))

(defun read-json (text)
  "TEXT read as JSON, or nil if it is not."
  (ignore-errors (with-input-from-string (in text) (read-json-value in))))

(defun json-get (object &rest keys)
  "The value under KEYS, one key for each level of nested objects."
  (reduce #'json-member keys :initial-value object))

(defun json-member (object key)
  (and (listp object) (cdr (assoc key object :test #'equal))))

;;; Running clint.

(defun run-clint (files)
  "clint's diagnostics for FILES as a list, or :missing when clint cannot be run."
  (handler-case
      (let ((output (uiop:run-program (list* (clint-program)
                                             (append *clint-arguments* (mapcar #'uiop:native-namestring files)))
                                      :output :string :error-output nil :ignore-error-status t)))
        (let ((diagnostics (read-json output)))
          (if (listp diagnostics) diagnostics :missing)))
    (error () :missing)))

(defun hint-text (diagnostic)
  "The Norwegian suggestion for clint's DIAGNOSTIC, or nil for ones the editor shows itself."
  (let ((rule (json-get diagnostic "rule_id")))
    (cond ((equal rule "definition-length")
           (msg :hint-long-function (json-get diagnostic "measured" "lines")))
          ((equal rule "nesting-depth") (msg :hint-nesting (json-get diagnostic "measured" "depth")))
          ((equal rule "dense-branch") (msg :hint-dense-branch))
          ((equal rule "inline-call-chain") (msg :hint-call-chain))
          ((equal rule "duplicate-definition") (msg :hint-duplicate (json-get diagnostic "definition_name")))
          (t nil))))

(defun diagnostic-hints (cart diagnostics)
  "A hint (cart file file-line text) for each of DIAGNOSTICS that has one."
  (loop for diagnostic in diagnostics
        for text = (hint-text diagnostic)
        when text
          collect (list cart (file-namestring (json-get diagnostic "path"))
                        (json-get diagnostic "line") text)))

(defun cart-code-paths (cart)
  (mapcar (lambda (entry) (merge-pathnames (car entry) (cart-directory-path cart)))
          (cart-code cart)))

(defun show-hints (cart diagnostics)
  "Show DIAGNOSTICS, clint's result for CART, unless hints were turned off meanwhile."
  (if (eq diagnostics :missing)
      (note-in-code-editor (msg :hints-unavailable))
      (when (and (hints-on-p) (eq cart *cart*))
        (setf *code-hints* (diagnostic-hints cart diagnostics))))
  (request-redraw))

(defun refresh-hints (&key wait)
  "Let clint look at the open cart's code files; show its hints when it is
done. It runs in a thread of its own unless WAIT is true."
  (when (and (hints-on-p) *cart*)
    (let ((cart *cart*)
          (files (cart-code-paths *cart*))
          (run (incf *hint-runs*)))
      (flet ((work () (send-hints cart run (run-clint files))))
        (if wait
            (progn (work) (drain-work-queue 1))
            (sb-thread:make-thread #'work :name "clonsol code hints"))))))

(defun send-hints (cart run diagnostics)
  "Give the main thread DIAGNOSTICS, clint's result for run RUN, to show if no newer run has started."
  (flet ((show ()
           (when (= run *hint-runs*)
             (show-hints cart diagnostics))))
    (send-to-main-thread #'show)))

(defun set-hints (on)
  "Turn hints on (looking at the code at once) or off (removing every mark)."
  (setf (setting :code-hints) on)
  (incf *hint-runs*)
  (setf *code-hints* '())
  (when on (refresh-hints))
  (request-redraw)
  on)

(defun note-in-code-editor (text)
  (let ((editor (cdr (assoc :code *editors*))))
    (when editor (setf (code-message editor) text))))

(defun toggle-hints (editor)
  "Ctrl-T in the code editor."
  (let ((on (set-hints (not (hints-on-p)))))
    (setf (code-message editor) (msg (if on :hints-on :hints-off)))))

;;; What the code editor shows.

(defun line-hint (buffer n)
  "The hint for line N (0-based) of BUFFER, or nil."
  (let ((file-line (+ n 1 (count #\Newline (buffer-header buffer))))
        (file (buffer-file buffer)))
    (flet ((here-p (hint)
             (destructuring-bind (cart hint-file line text) hint
               (declare (ignore text))
               (and (eq cart *cart*) (equal hint-file file) (eql line file-line)))))
      (fourth (find-if #'here-p *code-hints*)))))

(defun cursor-line-hint (buffer)
  (line-hint buffer (buffer-line buffer)))

(pushnew 'refresh-hints *after-save-functions*)
