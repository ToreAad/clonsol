(in-package #:clonsol.console)

;;; DTRACE and DUNTRACE (the book, chapter 7, "Lisp Toolkit: TRACE og
;;; DTRACE"), written anew with the book's output: each call shows the
;;; function's parameters with their values, nested calls are indented with
;;; bars, and macros show the form and its expansion. Functions are wrapped
;;; with SBCL's encapsulation, so built-in functions such as ODDP can be
;;; traced too; macros get a new macro function.

(defvar *dtraced* '() "Names traced by DTRACE, newest first.")
(defvar *dtraced-macros* '() "(name . original macro function) for traced macros.")
(defvar *dtrace-depth* 0 "How many traced calls are under way.")
(defvar *dtrace-printing* nil "True while DTRACE prints, so traced functions it uses are not traced.")

(defparameter *dtrace-line-width* 52
  "A return value that would make the line longer than this goes on the next line, as in the book.")

(defparameter *traceable-built-ins*
  '(oddp evenp zerop plusp minusp numberp integerp symbolp stringp listp consp)
  "Built-in functions that code compiled in the running image calls through
their names, so DTRACE sees the calls, as in the book's (dtrace find-first-odd oddp).
SBCL calls other built-in functions directly, and tracing them shows only calls
made through FUNCALL or APPLY of their names.")

;; At load time, not compile time: clonsol itself is already compiled, so
;; this only changes code compiled later, the user's.
(proclaim `(notinline ,@*traceable-built-ins*))

(defparameter *book-parameter-names* '((oddp number) (evenp number))
  "Parameters of built-in functions named as the book shows them; SBCL calls them INTEGER.")

(defun shown-lambda-list (name function)
  (let ((book (assoc name *book-parameter-names*)))
    (if book (rest book) (sb-kernel:%fun-lambda-list function))))

(defun bars (depth)
  "The \"| \" for each traced call under way."
  (with-output-to-string (out)
    (dotimes (i depth) (write-string "| " out))))

(defun dtrace-name (name)
  (symbol-name name))

;;; Matching arguments to the parameters they are bound to.

(defun parameter-name (item)
  "The variable an item of a lambda list binds: X, (X 1), ((:KEY X) 1)."
  (let ((head (if (consp item) (first item) item)))
    (if (consp head) (second head) head)))

(defun parameter-bindings (lambda-list arguments)
  "(name value) for each parameter of LAMBDA-LIST that ARGUMENTS give a value."
  (let ((mode :required) (rest arguments) (bindings '()))
    (dolist (item lambda-list)
      (if (member item lambda-list-keywords)
          (setf mode item)
          (multiple-value-bind (binding remaining) (bind-parameter mode (parameter-name item) rest)
            (when binding (push binding bindings))
            (setf rest remaining))))
    (append (nreverse bindings) (unnamed-arguments mode rest (length bindings)))))

(defun bind-parameter (mode name arguments)
  "The (name value) that MODE (:required, &optional, &rest, &key) gives NAME
from ARGUMENTS, or nil; and the arguments left for the next parameter."
  (case mode
    ((:required &optional) (if arguments
                               (values (list name (first arguments)) (rest arguments))
                               (values nil nil)))
    ((&rest &body) (values (list name arguments) arguments))
    (&key (let ((tail (member name arguments :test #'keyword-for-p)))
            (values (and tail (list name (second tail))) arguments)))
    (t (values nil arguments))))

(defun unnamed-arguments (mode arguments count)
  "ARG-n bindings for arguments left after the required and optional parameters."
  (and (member mode '(:required &optional))
       (loop for value in arguments
             for n from (1+ count)
             collect (list (format nil "ARG-~D" n) value))))

(defun keyword-for-p (name item)
  (and (keywordp item) (string= name item)))

;;; Printing.

(defun dtrace-say (control &rest arguments)
  (let ((*dtrace-printing* t))
    (format *trace-output* "~&~?~%" control arguments)))

(defun show-entry (name lambda-list arguments)
  (let ((bars (bars *dtrace-depth*)))
    (dtrace-say "~A~A" bars (msg :dtrace-enter (dtrace-name name)))
    (loop for (parameter value) in (parameter-bindings lambda-list arguments)
          do (dtrace-say "~A| ~A = ~S" bars (string parameter) value))))

(defun show-result (heading values)
  "HEADING (\"\\--NAME returnerte\") and VALUES, on the next line if they do not fit."
  (let* ((bars (bars *dtrace-depth*))
         (text (let ((*dtrace-printing* t)) (format nil "~{~S~^ ~}" values)))
         (line (format nil "~A~A ~A" bars heading text)))
    (if (<= (length line) *dtrace-line-width*)
        (dtrace-say "~A" line)
        (dtrace-say "~A~A~%~A~A" bars heading (if (zerop *dtrace-depth*) "       " bars) text))))

;;; Tracing functions.

(defun traced-call (name function arguments)
  "Call FUNCTION, the traced function NAME, with ARGUMENTS, showing the call and its values."
  (if *dtrace-printing*
      (apply function arguments)
      (progn
        (show-entry name (shown-lambda-list name function) arguments)
        (let ((values (let ((*dtrace-depth* (1+ *dtrace-depth*)))
                        (multiple-value-list (apply function arguments)))))
          (show-result (msg :dtrace-returned (dtrace-name name)) values)
          (values-list values)))))

(defun trace-function (name)
  (unless (sb-int:encapsulated-p name 'dtrace)
    (sb-int:encapsulate name 'dtrace
                        (lambda (function &rest arguments)
                          (traced-call name function arguments)))))

;;; Tracing macros: the form and what it expands to.

(defun traced-expansion (name original form environment)
  (if *dtrace-printing*
      (funcall original form environment)
      (let ((bars (bars *dtrace-depth*)))
        (dtrace-say "~A~A" bars (msg :dtrace-macro-enter (dtrace-name name)))
        (dtrace-say "~A| ~A = ~S" bars (msg :dtrace-form) form)
        (let ((expansion (funcall original form environment)))
          (show-result (msg :dtrace-expanded (dtrace-name name)) (list expansion))
          expansion))))

(defun trace-macro (name)
  (unless (assoc name *dtraced-macros*)
    (let ((original (macro-function name)))
      (push (cons name original) *dtraced-macros*)
      (setf (macro-function name)
            (lambda (form environment) (traced-expansion name original form environment))))))

(defun untrace-name (name)
  (let ((macro (assoc name *dtraced-macros*)))
    (cond (macro (setf (macro-function name) (cdr macro)
                       *dtraced-macros* (remove macro *dtraced-macros*)))
          ((sb-int:encapsulated-p name 'dtrace) (sb-int:unencapsulate name 'dtrace))))
  (setf *dtraced* (remove name *dtraced*))
  name)

(defun dtrace-names (names)
  "Trace NAMES; return the names traced, or with none given, all that are."
  (dolist (name names)
    (cond ((special-operator-p name) (dtrace-say "~A" (msg :dtrace-special name)))
          ((macro-function name) (trace-macro name) (pushnew name *dtraced*))
          ((fboundp name) (trace-function name) (pushnew name *dtraced*))
          (t (dtrace-say "~A" (msg :dtrace-undefined name)))))
  (if names
      (remove-if-not (lambda (name) (member name *dtraced*)) names)
      (reverse *dtraced*)))

(defun duntrace-names (names)
  "Stop tracing NAMES, or every traced name; return the names."
  (mapcar #'untrace-name (or names (reverse *dtraced*))))

(defmacro clonsol-toolkit:dtrace (&rest names)
  "Trace the functions and macros NAMES in detail: each call shows the
parameters and their values, and each return the values."
  `(dtrace-names ',names))

(defmacro clonsol-toolkit:duntrace (&rest names)
  "Stop tracing NAMES, or with no names, everything DTRACE traces."
  `(duntrace-names ',names))
