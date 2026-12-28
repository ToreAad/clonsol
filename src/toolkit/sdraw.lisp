(in-package #:clonsol.console)

;;; SDRAW, SDRAW-LOOP and SCRAWL (the book, chapter 6, "Lisp Toolkit:
;;; SDRAW"), written anew with the book's behaviour. A list is laid out as
;;; cons cells on a grid of characters, exactly as the book prints it: each
;;; cell is [*|*], its cdr goes right with an arrow, its car three rows down.
;;; In the console the same grid is drawn as boxes and arrows.

(defparameter *sdraw-width* 79 "Columns a diagram may use outside the console.")
(defparameter *sdraw-cell-limit* 200 "Cells drawn before the rest is shown as etc.")

(defparameter *diagram-roles* '(:diagram-cell :diagram-arrow :diagram-bar :diagram-head :diagram-atom)
  "Console roles of the parts of a cons-cell diagram.")

;;; The grid: rows of characters, each with the kind of part it belongs to.

(defstruct (diagram (:constructor make-diagram (width)))
  (rows (make-array 8 :adjustable t :fill-pointer 0))
  (width 79)
  (cells 0)
  (layouts (make-hash-table :test #'eq)))          ; object -> its rows' extents drawn alone

(defun diagram-row (diagram row)
  "Row ROW of DIAGRAM: an adjustable vector of (char . kind), made if needed."
  (let ((rows (diagram-rows diagram)))
    (loop while (<= (length rows) row)
          do (vector-push-extend (make-array 16 :adjustable t :fill-pointer 0) rows))
    (aref rows row)))

(defun put-text (diagram row column text kind)
  (let ((line (diagram-row diagram row)))
    (loop while (< (length line) (+ column (length text)))
          do (vector-push-extend (cons #\Space nil) line))
    (loop for char across text
          for i from column
          do (setf (aref line i) (cons char kind)))))

(defun row-end (diagram row)
  "The column after the last thing drawn on ROW, or 0."
  (if (< row (length (diagram-rows diagram)))
      (let ((line (aref (diagram-rows diagram) row)))
        (1+ (or (position-if #'cdr line :from-end t) -1)))
      0))

;;; Layout.

(defun atom-text (object)
  (let ((text (let ((*print-pretty* nil)) (prin1-to-string object))))
    (substitute #\Space #\Newline text)))

(defun draw-object (diagram object row column)
  (if (consp object)
      (draw-cell diagram object row column)
      (put-text diagram row column (atom-text object) :diagram-atom)))

(defun draw-cell (diagram cell row column)
  "Draw CELL at ROW, COLUMN: the box, its car below and its cdr to the right."
  (cond ((> (incf (diagram-cells diagram)) *sdraw-cell-limit*)
         (put-text diagram row column "etc." :diagram-atom))
        (t (put-text diagram row column "[*|*]" :diagram-cell)
           (put-text diagram (+ row 1) (1+ column) "|" :diagram-bar)
           (put-text diagram (+ row 2) (1+ column) "v" :diagram-head)
           (draw-object diagram (car cell) (+ row 3) column)
           (draw-cdr diagram (cdr cell) row (+ column 5)))))

(defun draw-cdr (diagram next row start)
  "The arrow from the cell ending before START to NEXT, and NEXT; etc. when
NEXT and an arrow after it would not fit in the diagram's width."
  (if (atom next)
      (progn (put-text diagram row start "--->" :diagram-arrow)
             (draw-object diagram next row (+ start 4)))
      (let ((column (max (+ start 4) (room-for diagram (car next) (+ row 3)))))
        (if (> (+ column 13) (diagram-width diagram))
            (progn (put-text diagram row start "--->" :diagram-arrow)
                   (put-text diagram row (+ start 4) "etc." :diagram-atom))
            (progn (put-text diagram row start (arrow-text (- column start)) :diagram-arrow)
                   (draw-cell diagram next row column))))))

(defun arrow-text (length)
  (concatenate 'string (make-string (1- length) :initial-element #\-) ">"))

(defun room-for (diagram object row)
  "The first column where OBJECT, drawn from ROW, keeps three columns from
everything already on the rows it uses."
  (loop for (offset start) in (object-extents diagram object)
        for end = (row-end diagram (+ row offset))
        maximize (if (plusp end) (- (+ end 3) start) 0)))

(defun object-extents (diagram object)
  "For each row OBJECT uses when drawn alone at row 0, column 0: (row first-column)."
  (or (gethash object (diagram-layouts diagram))
      (setf (gethash object (diagram-layouts diagram))
            (let ((alone (make-diagram most-positive-fixnum)))
              (draw-object alone object 0 0)
              (loop for line across (diagram-rows alone)
                    for row from 0
                    for start = (position-if #'cdr line)
                    when start collect (list row start))))))

;;; The result: lines of text, or lines of runs for the console.

(defun diagram-runs (line)
  "LINE as runs (text role): one for each part, atoms and spaces together."
  (let ((runs (reduce #'add-diagram-char line :initial-value '())))
    (or (reverse runs) (list (list "" :diagram-atom)))))

(defun add-diagram-char (runs entry)
  "RUNS (newest first) with ENTRY, a (char . kind), joined to the last run of
the same role; each [*|*] is a run of its own."
  (let ((role (or (cdr entry) :diagram-atom))
        (text (string (car entry)))
        (last (first runs)))
    (if (and last (eq (second last) role) (joins-p role (first last)))
        (cons (list (concatenate 'string (first last) text) role) (rest runs))
        (cons (list text role) runs))))

(defun joins-p (role text)
  (or (not (eq role :diagram-cell)) (< (length text) 5)))

(defun diagram-lines (object width)
  "OBJECT's cons-cell diagram as lines of runs."
  (let ((diagram (make-diagram width)))
    (draw-object diagram object 0 0)
    (map 'list #'diagram-runs (diagram-rows diagram))))

(defun runs-text (runs)
  (format nil "~{~A~}" (mapcar #'first runs)))

(defun console-diagram-width ()
  (if *ui* (max 40 (ui-columns)) *sdraw-width*))

(defun console-of (stream)
  (and (typep stream 'console-output-stream) (stream-console stream)))

(defun clonsol-toolkit:sdraw (object)
  "Draw OBJECT as a cons-cell diagram: in the console as boxes and arrows,
elsewhere in characters as the book shows it."
  (let ((console (console-of *standard-output*)))
    (if console
        (progn (console-fresh-line console)
               (dolist (runs (diagram-lines object (console-diagram-width)))
                 (add-line console runs)))
        (dolist (runs (diagram-lines object *sdraw-width*))
          (format t "~&~A~%" (string-right-trim " " (runs-text runs))))))
  (values))

(defun diagram-line-p (runs)
  (some (lambda (run) (member (second run) *diagram-roles*)) runs))

;;; Drawing a diagram line in the console.

(defun draw-arrow-head (x y dx dy)
  "Two short strokes back from the point X, Y, pointing along DX, DY."
  (let ((size (max 3 (floor (ui-cell-width *ui*) 2))))
    (ui-line x y (- x (* size dx) (* size dy)) (- y (* size dy) (* size dx)) :text)
    (ui-line x y (- x (* size dx) (- (* size dy))) (- y (* size dy) (- (* size dx))) :text)))

(defun draw-diagram-run (text role x y)
  "One part of a cons-cell diagram line; return the x after it."
  (let* ((cell (ui-cell-width *ui*))
         (line (ui-line-height *ui*))
         (width (* cell (length text)))
         (middle (+ y (floor line 2)))
         (car-x (+ x (floor cell 4))))
    (case role
      (:diagram-cell (draw-cons-box x y width line))
      (:diagram-arrow (ui-line (- x (floor (* 5 cell) 4)) middle (+ x width -1) middle :text)
                      (draw-arrow-head (+ x width -1) middle 1 0))
      (:diagram-bar (ui-line car-x (- y (floor line 2)) car-x (+ y line) :text))
      (:diagram-head (ui-line car-x y car-x (+ y line -2) :text)
                     (draw-arrow-head car-x (+ y line -2) 0 1))
      (t (ui-text text x y :color :text)))
    (+ x width)))

(defun draw-cons-box (x y width height)
  "A cons cell: a box split in two, with a dot in each half."
  (let* ((top (+ y 2))
         (box-height (- height 4))
         (bottom (+ top box-height -1))
         (half (floor width 2))
         (middle (+ x half))
         (cell (ui-cell-width *ui*))
         (dot (max 3 (floor cell 2)))
         (dot-room (- height dot))
         (dot-y (+ y (floor dot-room 2))))
    (ui-rect x top width box-height :accent)
    (ui-line middle top middle bottom :accent)
    (dolist (centre (list (floor width 4) (floor (* 3 width) 4)))
      (let ((left (- (+ x centre) (floor dot 2))))
        (ui-fill-rect left dot-y dot dot :text)))))

(defun draw-line-runs (runs x y)
  "Draw a console line's RUNS from X, Y: text, or a cons-cell diagram's parts."
  (if (diagram-line-p runs)
      (loop for (text role) in runs
            do (setf x (draw-diagram-run text role x y)))
      (ui-text-runs runs x y)))

;;; SDRAW-LOOP and SCRAWL.

(defun abort-form-p (form)
  "True of (abort), or (avbryt) as the Norwegian translation of the book has it."
  (and (consp form) (symbolp (car form))
       (member (symbol-name (car form)) '("ABORT" "AVBRYT") :test #'string=)))

(defun clonsol-toolkit:sdraw-loop ()
  "A read-eval-print loop that also draws each result; (abort) or (avbryt) ends it."
  (format t "~&~A~%" (msg :sdraw-loop-intro))
  (loop (format t "S> ")
        (finish-output)
        (let ((form (read)))
          (when (abort-form-p form) (return (values)))
          (let ((result (eval form)))
            (clonsol-toolkit:sdraw result)
            (format t "~&~A~%" (msg :sdraw-result result))))))

(defun clonsol-toolkit:scrawl (object)
  "Crawl around OBJECT: take its car or cdr again and again, back up, or start over."
  (let ((here object) (path '()))
    (format t "~&~A~%" (msg :scrawl-help))
    (loop (clonsol-toolkit:sdraw here)
          (format t "~&SCRAWL> ")
          (finish-output)
          (let ((command (read-scrawl-command)))
            (multiple-value-bind (next next-path done) (scrawl-step command object here path)
              (when done (return (values)))
              (setf here next path next-path))))))

(defun read-scrawl-command ()
  "The first letter of the line typed, in upper case: Q at the end of input, ? for none."
  (let* ((line (or (read-line *standard-input* nil) "Q"))
         (letter (find-if #'alpha-char-p line)))
    (if letter (char-upcase letter) #\?)))

(defun scrawl-step (command start here path)
  "The object and path after COMMAND; true third value to stop."
  (case command
    (#\A (if (consp here) (values (car here) (cons here path)) (scrawl-refuse here path)))
    (#\D (if (consp here) (values (cdr here) (cons here path)) (scrawl-refuse here path)))
    (#\B (if path (values (first path) (rest path)) (values here path)))
    (#\S (values start '()))
    (#\Q (values here path t))
    (t (format t "~&~A~%" (msg :scrawl-help)) (values here path))))

(defun scrawl-refuse (here path)
  (format t "~&~A~%" (msg :scrawl-atom (atom-text here)))
  (values here path))
