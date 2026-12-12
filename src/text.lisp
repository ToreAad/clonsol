(in-package #:clonsol.runtime)

;;; Small text helpers that several subsystems share (backlog item 109):
;;; splitting, breaking lines at spaces, cutting to a width, digit keys.
;;; Pure Lisp, loaded by the game runtime too (the font splits its text).

(defun split-at (string char)
  "The parts of STRING between occurrences of CHAR, as uiop:split-string
gives them (without uiop, which the browser's player does not have)."
  (unless (zerop (length string))
    (loop for start = 0 then (1+ end)
          for end = (position char string :start start)
          collect (subseq string start end)
          while end)))

(defun word-breaks (text columns)
  "Start and end positions of TEXT's screen lines of at most COLUMNS
characters, broken at spaces where a line has one after its indentation.
The spaces at a break belong to neither line."
  (let ((length (length text)) (start 0) (breaks '()))
    (loop while (> (- length start) columns)
          do (let* ((limit (+ start columns))
                    (body (or (position #\Space text :start start :end limit :test-not #'char=) limit))
                    (space (position #\Space text :start (1+ body) :end (1+ limit) :from-end t))
                    (end (if space
                             (1+ (position #\Space text :start start :end space :from-end t :test-not #'char=))
                             limit)))
               (push (cons start end) breaks)
               (setf start (or (position #\Space text :start end :test-not #'char=) length))))
    (push (cons start length) breaks)
    (nreverse breaks)))

(defun truncate-text (text columns)
  "TEXT cut to at most COLUMNS characters."
  (let ((columns (max 0 columns)))
    (if (> (length text) columns) (subseq text 0 columns) text)))

(defun digit-key (key)
  "The number 0-9 of a digit key, or nil."
  (let ((name (symbol-name key)))
    (when (and (= 1 (length name)) (digit-char-p (char name 0)))
      (digit-char-p (char name 0)))))

(defun text-lines (text)
  "TEXT split at newlines (an empty text is one empty line)."
  (or (split-at text #\Newline) (list "")))

(defparameter *tab-width* 8 "The columns between tab stops, when a tab in a file becomes spaces.")

(defun untabify (line)
  "LINE without a trailing return (Windows line ends), each tab turned into
spaces up to the next tab stop."
  (let ((line (string-right-trim '(#\Return) line)))
    (if (find #\Tab line)
        (with-output-to-string (out)
          (loop with column = 0
                for char across line
                do (if (char= char #\Tab)
                       (loop repeat (- *tab-width* (mod column *tab-width*))
                             do (write-char #\Space out) (incf column))
                       (progn (write-char char out) (incf column)))))
        line)))

(defun plain-code-text (text)
  "TEXT with tabs as spaces and Windows line ends as plain newlines."
  (format nil "~{~A~^~%~}" (mapcar #'untabify (text-lines text))))

(defun clamp (value low high)
  (max low (min high value)))
