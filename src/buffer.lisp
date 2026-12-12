(in-package #:clonsol.editors)

;;; The code editor's buffer (design.md, "Editors"; backlog item 110): a
;;; vector of lines that are never changed in place, so a snapshot for undo
;;; is a copy of the vector, with a cursor, a mark, moving, changing and
;;; searching. Pure Lisp; the editor around it is editor-code.lisp, and the
;;; code hints (hints.lisp) read it too.

;;; Buffers.

(defstruct (buffer (:constructor %make-buffer))
  (lines (make-array 1 :adjustable t :fill-pointer 1 :initial-element ""))
  (line 0)
  (column 0)
  (mark nil)                        ; (line . column) where the selection began, or nil
  (goal nil)                        ; the column Up and Down try to keep
  (file nil)
  (header "")                       ; the in-package line, hidden while editing
  (seen nil)                        ; the cart's text this buffer was made from or wrote
  (undo (make-undo-stack))          ; this buffer's own changes (item 155)
  (unstored nil)                    ; true when changed since its text was put in the cart
  (scans (make-hash-table :test 'eq :weakness :key)) ; line text -> its LINE-SCAN
  (line-scans (make-array 0 :adjustable t :fill-pointer 0)) ; the LINE-SCAN of each line, from the first
  (valid 0))                        ; how many of LINE-SCANS still hold (item 145)

(defun lines-changed-from (buffer n)
  "Line N and those after it changed (or moved): their scans no longer hold."
  (setf (buffer-valid buffer) (min (buffer-valid buffer) n)))

(defun make-buffer (text &key file)
  (let* ((lines (mapcar #'untabify (text-lines text)))
         (vector (make-array (length lines) :adjustable t :fill-pointer t)))
    (replace vector lines)
    (%make-buffer :lines vector :file file)))

(defun buffer-text (buffer)
  (format nil "~{~A~^~%~}" (coerce (buffer-lines buffer) 'list)))

(defun line-count (buffer) (length (buffer-lines buffer)))

(defun buffer-line-text (buffer n) (aref (buffer-lines buffer) n))

(defun line-length (buffer n) (length (buffer-line-text buffer n)))

(defun current-line-text (buffer) (buffer-line-text buffer (buffer-line buffer)))

(defun set-line-text (buffer n text)
  (lines-changed-from buffer n)
  (setf (aref (buffer-lines buffer) n) text))

(defun cursor (buffer) (cons (buffer-line buffer) (buffer-column buffer)))

(defun position< (a b)
  (or (< (car a) (car b)) (and (= (car a) (car b)) (< (cdr a) (cdr b)))))

(defun set-cursor (buffer line column &key select)
  "Move the cursor to LINE, COLUMN (clamped). With SELECT the selection grows
from where it was; without, it goes away. The goal column is forgotten
(MOVE-LINE sets it again)."
  (setf (buffer-goal buffer) nil)
  (let* ((line (max 0 (min (1- (line-count buffer)) line)))
         (longest (line-length buffer line))
         (column (max 0 (min longest column))))
    (cond ((and select (null (buffer-mark buffer))) (setf (buffer-mark buffer) (cursor buffer)))
          ((not select) (setf (buffer-mark buffer) nil)))
    (setf (buffer-line buffer) line (buffer-column buffer) column)
    (when (equal (buffer-mark buffer) (cursor buffer))
      (setf (buffer-mark buffer) nil))))

(defun region (buffer)
  "The selection's start and end as (line . column) pairs, or nil."
  (let ((mark (buffer-mark buffer)) (point (cursor buffer)))
    (when mark
      (if (position< mark point) (values mark point) (values point mark)))))

;;; Moving.

(defun move-char (buffer delta &key select)
  "Move DELTA characters, across line ends."
  (setf (buffer-goal buffer) nil)
  (let ((line (buffer-line buffer)) (column (+ (buffer-column buffer) delta)))
    (cond ((and (< column 0) (> line 0))
           (set-cursor buffer (1- line) (length (buffer-line-text buffer (1- line))) :select select))
          ((and (> column (length (current-line-text buffer))) (< line (1- (line-count buffer))))
           (set-cursor buffer (1+ line) 0 :select select))
          (t (set-cursor buffer line column :select select)))))

(defun move-line (buffer delta &key select)
  "Move DELTA lines, keeping the column as far as the lines allow."
  (let ((goal (or (buffer-goal buffer) (buffer-column buffer))))
    (set-cursor buffer (+ (buffer-line buffer) delta) goal :select select)
    (setf (buffer-goal buffer) goal)))

(defun move-line-edge (buffer edge &key select)
  "Home goes to the first non-blank character (or the start); End to the end."
  (setf (buffer-goal buffer) nil)
  (let* ((text (current-line-text buffer))
         (indent (or (position-if-not #'blank-char-p text) 0))
         (column (if (eq edge :end)
                     (length text)
                     (if (= (buffer-column buffer) indent) 0 indent))))
    (set-cursor buffer (buffer-line buffer) column :select select)))

(defun move-buffer-edge (buffer edge &key select)
  (if (eq edge :start)
      (set-cursor buffer 0 0 :select select)
      (let ((last (1- (line-count buffer))))
        (set-cursor buffer last (length (buffer-line-text buffer last)) :select select))))

(defun word-char-p (char)
  "True if CHAR is part of a word: a Lisp symbol with its hyphens is one word,
and blanks, parentheses, quotes, commas, semicolons and # are not words."
  (not (find char " 	()\"'`,;#")))

(defun word-position (buffer direction)
  "Where Ctrl-Right (DIRECTION 1) or Ctrl-Left (-1) goes from the cursor:
past what is not a word and then to the other end of the next word, within
the line; at the line's end (or start) to the next line's start (or the
previous line's end)."
  (let* ((line (buffer-line buffer))
         (column (buffer-column buffer))
         (text (buffer-line-text buffer line))
         (forward (plusp direction)))
    (flet ((at (i) (and (< -1 i (length text)) (word-char-p (char text i)))))
      (cond ((and forward (= column (length text)) (< line (1- (line-count buffer))))
             (values (1+ line) 0))
            ((and (not forward) (zerop column) (plusp line))
             (values (1- line) (line-length buffer (1- line))))
            (forward
             (loop while (and (< column (length text)) (not (at column))) do (incf column))
             (loop while (at column) do (incf column))
             (values line column))
            (t
             (loop while (and (plusp column) (not (at (1- column)))) do (decf column))
             (loop while (at (1- column)) do (decf column))
             (values line column))))))

(defun move-word (buffer direction &key select)
  (multiple-value-bind (line column) (word-position buffer direction)
    (set-cursor buffer line column :select select)))

(defun select-word-at (buffer line column)
  "Select the word (a symbol) at LINE, COLUMN, or just before it; else only place the cursor there."
  (let* ((line (max 0 (min (1- (line-count buffer)) line)))
         (text (buffer-line-text buffer line))
         (column (max 0 (min (length text) column))))
    (flet ((at (i) (and (< -1 i (length text)) (word-char-p (char text i)))))
      (let* ((inside (cond ((at column) column) ((at (1- column)) (1- column))))
             (start (and inside (1+ (or (position-if-not #'word-char-p text :end inside :from-end t) -1))))
             (end (and inside (or (position-if-not #'word-char-p text :start inside) (length text)))))
        (set-cursor buffer line (or start column))
        (when inside (set-cursor buffer line end :select t))))))

(defun select-line (buffer line)
  "Select LINE with its line end (the last line to its end)."
  (let ((line (max 0 (min (1- (line-count buffer)) line))))
    (set-cursor buffer line 0)
    (if (< line (1- (line-count buffer)))
        (set-cursor buffer (1+ line) 0 :select t)
        (set-cursor buffer line (line-length buffer line) :select t))))

(defun select-all (buffer)
  (set-cursor buffer 0 0)
  (move-buffer-edge buffer :end :select t))

;;; Changing the text.

(defun region-text (buffer)
  (multiple-value-bind (start end) (region buffer)
    (when start
      (let ((first (buffer-line-text buffer (car start)))
            (last (buffer-line-text buffer (car end))))
        (if (= (car start) (car end))
            (subseq first (cdr start) (cdr end))
            (format nil "~A~%~{~A~%~}~A" (subseq first (cdr start))
                    (lines-between buffer (car start) (car end))
                    (subseq last 0 (cdr end))))))))

(defun lines-between (buffer from to)
  "The lines after FROM and before TO."
  (loop for n from (1+ from) below to collect (buffer-line-text buffer n)))

(defun remove-lines (buffer from count)
  "Take COUNT lines out of BUFFER from line FROM."
  (lines-changed-from buffer from)
  (let ((lines (buffer-lines buffer)))
    (replace lines lines :start1 from :start2 (+ from count))
    (decf (fill-pointer lines) count)))

(defun insert-lines (buffer at new-lines)
  "Put NEW-LINES into BUFFER before line AT."
  (lines-changed-from buffer at)
  (let* ((lines (buffer-lines buffer))
         (count (length new-lines))
         (old-length (length lines)))
    (dotimes (i count) (vector-push-extend "" lines))
    (replace lines lines :start1 (+ at count) :start2 at :end2 old-length)
    (replace lines new-lines :start1 at)))

(defun delete-region (buffer)
  "Delete the selection; true if there was one."
  (multiple-value-bind (start end) (region buffer)
    (when start
      (let ((before (subseq (buffer-line-text buffer (car start)) 0 (cdr start)))
            (after (subseq (buffer-line-text buffer (car end)) (cdr end))))
        (set-line-text buffer (car start) (concatenate 'string before after))
        (remove-lines buffer (1+ (car start)) (- (car end) (car start)))
        (setf (buffer-mark buffer) nil)
        (set-cursor buffer (car start) (cdr start))
        t))))

(defun insert-string (buffer string)
  "Insert STRING at the cursor, replacing the selection."
  (delete-region buffer)
  (let* ((text (current-line-text buffer))
         (before (subseq text 0 (buffer-column buffer)))
         (after (subseq text (buffer-column buffer)))
         (pieces (text-lines string))
         (line (buffer-line buffer)))
    (if (rest pieces)
        (let* ((last (car (last pieces)))
               (last-line (concatenate 'string last after)))
          (set-line-text buffer line (concatenate 'string before (first pieces)))
          (insert-lines buffer (1+ line) (append (butlast (rest pieces)) (list last-line)))
          (set-cursor buffer (+ line (length pieces) -1) (length last)))
        (progn (set-line-text buffer line (concatenate 'string before string after))
               (set-cursor buffer line (+ (length before) (length string)))))
    (setf (buffer-goal buffer) nil)))

(defun buffer-delete-backward (buffer)
  "Delete the selection, or the character before the cursor (joining lines)."
  (unless (delete-region buffer)
    (move-char buffer -1 :select t)
    (delete-region buffer)))

(defun buffer-delete-forward (buffer)
  (unless (delete-region buffer)
    (move-char buffer 1 :select t)
    (delete-region buffer)))

(defun delete-word (buffer direction)
  "Ctrl-Backspace (DIRECTION -1) and Ctrl-Delete (1): delete the selection, or
up to where Ctrl-Left or Ctrl-Right would go."
  (unless (delete-region buffer)
    (move-word buffer direction :select t)
    (delete-region buffer)))

(defun blank-char-p (char)
  (member char '(#\Space #\Tab #\Return)))

(defun line-indentation (text)
  "The whitespace TEXT starts with."
  (subseq text 0 (or (position-if-not #'blank-char-p text) (length text))))

(defun newline (buffer)
  "Start a new line with the current line's indentation."
  (let ((indentation (line-indentation (current-line-text buffer))))
    (insert-string buffer (format nil "~%~A" indentation))))

;;; Snapshots for undo.

(defun buffer-snapshot (buffer)
  (list (copy-seq (buffer-lines buffer)) (buffer-line buffer) (buffer-column buffer)))

(defun restore-buffer (buffer snapshot)
  (destructuring-bind (lines line column) snapshot
    (let ((vector (make-array (length lines) :adjustable t :fill-pointer t)))
      (replace vector lines)
      (lines-changed-from buffer (or (mismatch vector (buffer-lines buffer) :test #'eq) (length vector)))
      (setf (buffer-lines buffer) vector (buffer-mark buffer) nil)
      (set-cursor buffer line column))))

;;; Searching.

(defun search-line (buffer n string from)
  "Where STRING is in line N from column FROM, ignoring case, or nil."
  (let ((text (buffer-line-text buffer n)))
    (search string text :start2 (min from (length text)) :test #'char-equal)))

(defun search-buffer-backward (buffer string)
  "Select the STRING before the selection (or the cursor), wrapping round; true if found."
  (unless (string= string "")
    (let* ((count (line-count buffer))
           (start (or (region buffer) (cursor buffer)))
           (start-line (car start)))
      (loop for step from 0 to count
            for n = (mod (- start-line step) count)
            for text = (buffer-line-text buffer n)
            for end = (if (= step 0) (min (length text) (+ (cdr start) (length string) -1)) (length text))
            for found = (search string text :end2 (max 0 end) :from-end t :test #'char-equal)
            when found
              do (set-cursor buffer n found)
                 (set-cursor buffer n (+ found (length string)) :select t)
                 (return t)))))

(defun line-matches (text string)
  "The columns where STRING is in TEXT, ignoring case."
  (unless (string= string "")
    (loop for from = 0 then (1+ found)
          for found = (search string text :start2 (min from (length text)) :test #'char-equal)
          while found collect found)))

(defun search-buffer (buffer string)
  "Select the next STRING after the cursor, wrapping round; true if found."
  (unless (string= string "")
    (let ((count (line-count buffer)) (start-line (buffer-line buffer)))
      (loop for step from 0 to count
            for n = (mod (+ start-line step) count)
            for from = (if (= step 0) (buffer-column buffer) 0)
            for found = (search-line buffer n string from)
            when found
              do (set-cursor buffer n found)
                 (set-cursor buffer n (+ found (length string)) :select t)
                 (return t)))))

;;; Scanning the lines as Lisp (item 145): each line's scan (see SCAN-LISP)
;;; is kept in LINE-SCANS, valid down to the first line changed since, and
;;; cached against the line's text and the state before it, so after a key
;;; only the changed line, and lines whose start it changed, are scanned
;;; again.

(defstruct (line-scan (:constructor make-line-scan (before after low)))
  before                                ; the scan state at the line's start
  after                                 ; and at its end
  low                                   ; the smallest depth of parentheses in the line
  (runs :none))                         ; its coloured runs, made when first drawn

(defun scan-line (text before)
  "The LINE-SCAN of line TEXT, starting in scan state BEFORE."
  (let ((low (if before (first before) 0)))
    (flet ((note (kind start end depth)
             (declare (ignore start end))
             (when (eq kind :close) (setf low (min low (1- depth))))))
      (make-line-scan before (nth-value 2 (scan-lisp text #'note before)) low))))

(defun line-scan (buffer n)
  "The LINE-SCAN of BUFFER's line N, carried from the first line, so strings,
comments and depth go on across lines."
  (let ((scans (buffer-line-scans buffer))
        (cache (buffer-scans buffer)))
    (loop for k from (buffer-valid buffer) to n
          do (let* ((before (and (plusp k) (line-scan-after (aref scans (1- k)))))
                    (text (buffer-line-text buffer k))
                    (cached (gethash text cache))
                    (scan (if (and cached (equal (line-scan-before cached) before))
                              cached
                              (setf (gethash text cache) (scan-line text before)))))
               (if (< k (fill-pointer scans))
                   (setf (aref scans k) scan)
                   (vector-push-extend scan scans))
               (setf (buffer-valid buffer) (1+ k))))
    (aref scans n)))

(defun line-runs (buffer n)
  "Line N as coloured runs (LISP-RUNS), kept with its scan."
  (let ((scan (line-scan buffer n)))
    (when (eq (line-scan-runs scan) :none)
      (setf (line-scan-runs scan) (lisp-runs (buffer-line-text buffer n) (line-scan-before scan))))
    (line-scan-runs scan)))
