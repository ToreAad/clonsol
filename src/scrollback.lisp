(in-package #:clonsol.console)

;;; The console's model and its output (backlog item 110): the scrollback,
;;; the input line and its state, and writing lines into it. Loaded before
;;; the streams, the debugger and the carts, which all tell the user
;;; things in the console; the REPL itself (reading, evaluating, keys,
;;; drawing) is console.lisp.

(defparameter *scrollback-limit* 5000 "Lines kept in the scrollback.")

(defparameter *longest-line* 4000
  "Characters in one line of output, after which output goes on a new line.")

(defstruct console
  (lines (make-array 64 :adjustable t :fill-pointer 0))  ; each a list of runs (string role)
  (written 0)                       ; how many lines were ever added, for CONSOLE-MARK
  (partial '())                     ; runs of the unfinished output line, newest first
  (partial-length 0 :type fixnum)   ; characters in it
  (input "" :type string)
  (cursor 0 :type fixnum)
  (history (make-array 16 :adjustable t :fill-pointer 0))
  (history-index nil)
  (stashed-input "")
  (scroll 0 :type fixnum)           ; rows scrolled back from the bottom
  (package-name "CLONSOL-USER" :type string) ; by name: RESET-CART replaces the package
  (reading nil)                     ; true while user code waits for a typed line
  (typed-line nil)                  ; the line typed for it
  (streams nil)
  (line-source nil)                 ; for tests: a function giving typed lines
  (dribble nil)                     ; the file DRIBBLE records to, if it does
  (dribble-next nil)                ; a recording that starts after this evaluation
  (note nil))                       ; completions shown on the hint line until the input changes

(defun console-package (console)
  "The package the console reads and evaluates in: the live package of that
name (a cart's package is made anew by RESET-CART), else clonsol-user."
  (or (find-package (console-package-name console))
      (find-package '#:clonsol-user)))

(defun (setf console-package) (package console)
  "Work in PACKAGE from now on; a deleted package leaves the name as it was."
  (let ((name (package-name package)))
    (when name
      (setf (console-package-name console) name)))
  package)

;;; Output into the scrollback. A line written a character at a time grows
;;; one adjustable string per run, and a full scrollback drops its oldest
;;; lines a chunk at a time, so neither costs more per character or line
;;; the longer it gets (item 147).

(defun drop-oldest-lines (lines count)
  "Remove the COUNT oldest lines from the vector LINES."
  (replace lines lines :start2 count)
  (decf (fill-pointer lines) count))

(defun add-line (console runs)
  (let ((lines (console-lines console)))
    (when (>= (length lines) *scrollback-limit*)
      (drop-oldest-lines lines (min (length lines)
                                    (+ (- (length lines) *scrollback-limit*)
                                       (max 1 (floor *scrollback-limit* 10))))))
    (vector-push-extend runs lines)
    (incf (console-written console))
    (when (console-dribble console)
      (write-line (format nil "~{~A~}" (mapcar #'first runs)) (console-dribble console))
      (finish-output (console-dribble console)))
    (request-redraw)))

(defun run-buffer (size)
  (make-array (max 16 size) :element-type 'character :fill-pointer 0 :adjustable t))

(defun buffer-append (buffer text start end)
  "Add the characters START to END of TEXT to the adjustable string BUFFER,
growing it by doubling."
  (let* ((old (fill-pointer buffer))
         (new (+ old (- end start))))
    (when (> new (array-dimension buffer 0))
      (adjust-array buffer (max new (* 2 (array-dimension buffer 0)))))
    (setf (fill-pointer buffer) new)
    (replace buffer text :start1 old :start2 start :end2 end)
    buffer))

(defun partial-buffer (console role)
  "The adjustable string of the unfinished line's newest run if that is in
ROLE, else of a new run in ROLE; the caller adds to it."
  (when (>= (console-partial-length console) *longest-line*)
    (finish-partial-line console))
  (let ((last (first (console-partial console))))
    (cond ((not (and last (eq (second last) role)))
           (let ((buffer (run-buffer 16)))
             (push (list buffer role) (console-partial console))
             buffer))
          ((array-has-fill-pointer-p (first last)) (first last))
          (t (let ((text (first last)))  ; a run put there whole
               (setf (first last) (buffer-append (run-buffer (length text)) text 0 (length text))))))))

(defun add-partial-text (console text role &key (start 0) (end (length text)))
  "Append TEXT (no newlines) in ROLE to the unfinished output line; past
*LONGEST-LINE* characters the rest goes on a new line."
  (loop while (< start end)
        do (let* ((buffer (partial-buffer console role))
                  (count (min (- end start)
                              (- *longest-line* (console-partial-length console)))))
             (buffer-append buffer text start (+ start count))
             (incf (console-partial-length console) count)
             (incf start count))))

(defun finish-partial-line (console)
  (add-line console (mapcar (lambda (run) (list* (coerce (first run) 'simple-string) (rest run)))
                            (reverse (console-partial console))))
  (setf (console-partial console) '()
        (console-partial-length console) 0))

(defun console-write-string (console string &optional (role :text) (start 0) end)
  "Write STRING (from START to END) to the console in the colour of ROLE; newlines end lines."
  (critical-section (write-to-console console string role start (or end (length string)))))

(defun console-write-char (console char &optional (role :text))
  "Write CHAR to the console in the colour of ROLE; a newline ends the line."
  (critical-section
    (if (char= char #\Newline)
        (finish-partial-line console)
        (let ((buffer (partial-buffer console role)))
          (vector-push-extend char buffer (array-dimension buffer 0))
          (incf (console-partial-length console))))
    (request-redraw))
  char)

(defun write-to-console (console string role &optional (start 0) (end (length string)))
  (loop for newline = (position #\Newline string :start start :end end)
        do (add-partial-text console string role :start start :end (or newline end))
           (when newline
             (finish-partial-line console)
             (setf start (1+ newline)))
        while newline)
  (request-redraw)
  string)

(defun console-output-column (console)
  (console-partial-length console))

(defun console-fresh-line (console)
  (when (console-partial console)
    (finish-partial-line console)))

(defun console-say (console role control &rest arguments)
  "Write a whole line made with FORMAT in the colour of ROLE."
  (console-fresh-line console)
  (console-write-string console (format nil "~?~%" control arguments) role))
