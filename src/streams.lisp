(in-package #:clonsol.console)

;;; Console streams (design.md, "Console and streams"): Gray streams that
;;; write to the console's scrollback and read lines typed into the console.
;;; The console itself is in console.lisp; these call CONSOLE-WRITE-STRING,
;;; CONSOLE-OUTPUT-COLUMN and CONSOLE-READ-LINE there.


(defclass console-output-stream (sb-gray:fundamental-character-output-stream)
  ((console :initarg :console :reader stream-console)
   (role :initarg :role :initform :text :reader stream-role))
  (:documentation "Characters written here appear in the console in the colour of ROLE."))

(defmethod sb-gray:stream-write-char ((stream console-output-stream) char)
  (console-write-char (stream-console stream) char (stream-role stream)))

(defmethod sb-gray:stream-write-string ((stream console-output-stream) string &optional (start 0) end)
  (console-write-string (stream-console stream) string (stream-role stream) start end)
  string)

(defmethod sb-gray:stream-line-column ((stream console-output-stream))
  (console-output-column (stream-console stream)))

(defmethod sb-gray:stream-finish-output ((stream console-output-stream))
  (request-redraw)
  nil)

(defmethod sb-gray:stream-force-output ((stream console-output-stream))
  (request-redraw)
  nil)

(defclass console-input-stream (sb-gray:fundamental-character-input-stream)
  ((console :initarg :console :reader stream-console)
   (buffer :initform "" :accessor input-buffer)
   (position :initform 0 :accessor input-position))
  (:documentation "Reads lines typed into the console, waiting for one when it has none."))

(defun fill-input-buffer (stream)
  "Wait for a line typed into the console; return nil at end of input."
  (let ((line (console-read-line (stream-console stream))))
    (when line
      (setf (input-buffer stream) (format nil "~A~%" line)
            (input-position stream) 0)
      t)))

(defmethod sb-gray:stream-read-char ((stream console-input-stream))
  (if (or (< (input-position stream) (length (input-buffer stream)))
          (fill-input-buffer stream))
      (prog1 (char (input-buffer stream) (input-position stream))
        (incf (input-position stream)))
      :eof))

(defmethod sb-gray:stream-unread-char ((stream console-input-stream) char)
  (declare (ignore char))
  (decf (input-position stream))
  nil)

(defmethod sb-gray:stream-listen ((stream console-input-stream))
  (< (input-position stream) (length (input-buffer stream))))

(defmethod sb-gray:stream-clear-input ((stream console-input-stream))
  (setf (input-buffer stream) "" (input-position stream) 0)
  nil)

(defstruct (console-streams (:conc-name streams-)) output errors input query)

(defun make-streams-for (console)
  (let ((output (make-instance 'console-output-stream :console console))
        (input (make-instance 'console-input-stream :console console)))
    (make-console-streams
     :output output
     :errors (make-instance 'console-output-stream :console console :role :warning)
     :input input
     :query (make-two-way-stream input output))))

(defmacro with-console-io ((streams) &body body)
  "Run BODY with standard input and output, tracing, errors and queries in the console,
with printing bounded so that huge or circular values cannot hang it, and
with relative file names leading to the user's directory (USER-DIRECTORY)."
  (let ((s (gensym "STREAMS")))
    `(let* ((,s ,streams)
            (*default-pathname-defaults* (user-directory))
            (*standard-output* (streams-output ,s))
            (*trace-output* (streams-output ,s))
            (*error-output* (streams-errors ,s))
            (*standard-input* (streams-input ,s))
            (*query-io* (streams-query ,s))
            (*print-length* 50)
            (*print-level* 10)
            (*print-circle* t)
            (*print-right-margin* (if *ui* (max 40 (ui-columns)) 80))
            (sb-impl::*inspect-fun* 'console-inspect))
       ,@body)))

(defun console-io (console)
  "CONSOLE's streams, made the first time they are asked for."
  (or (console-streams console)
      (setf (console-streams console) (make-streams-for console))))
