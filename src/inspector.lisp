(in-package #:clonsol.console)

;;; Describing and inspecting values from the console (design.md, "Console
;;; and streams"). INSPECT opens an inspector panel: the value, its parts,
;;; and the parts' parts, one step at a time and back again. The model is
;;; pure; the panel is drawn on the UI layer.

(defparameter *inspector-part-limit* 500 "Parts shown at a time; PageDown shows the next ones.")

(defvar *part-start* 0 "The first part to show (the inspector's page).")

(defun part-end ()
  (+ *part-start* *inspector-part-limit*))

;;; The parts of a value: a title and (label value) pairs.

(defstruct (inspector-note (:constructor make-inspector-note (text)))
  "A part that is only a text, such as \"(ingen verdi)\": shown, not entered."
  text)

(defun note (key &rest arguments)
  (make-inspector-note (apply #'msg key arguments)))

(defun short-print (value &optional (length 8) (level 3))
  (if (inspector-note-p value)
      (inspector-note-text value)
      (let ((*print-length* length) (*print-level* level) (*print-circle* t) (*print-lines* 1))
        (or (ignore-errors (prin1-to-string value)) "?"))))

(defun cons-parts (cons)
  (values (msg :inspect-cons (short-print cons))
          (list (list "car" (car cons) (lambda (new) (setf (car cons) new)))
                (list "cdr" (cdr cons) (lambda (new) (setf (cdr cons) new))))))

(defun symbol-parts (symbol)
  (values (msg :inspect-symbol (short-print symbol))
          (list (list (msg :inspect-name) (symbol-name symbol))
                (list (msg :inspect-package) (symbol-package symbol))
                (list (msg :inspect-value)
                      (if (boundp symbol) (symbol-value symbol) (note :inspect-no-value))
                      (lambda (new) (setf (symbol-value symbol) new)))
                (list (msg :inspect-function)
                      (if (fboundp symbol) (fdefinition symbol) (note :inspect-no-function)))
                (list (msg :inspect-plist) (symbol-plist symbol)
                      (lambda (new) (setf (symbol-plist symbol) new))))))

(defun hash-table-parts (table)
  (values (msg :inspect-hash-table (hash-table-count table) (hash-table-test table))
          (loop for key being the hash-keys of table using (hash-value value)
                for i from 0
                while (< i (part-end))
                when (>= i *part-start*)
                  collect (let ((key key))
                            (list (short-print key) value
                                  (lambda (new) (setf (gethash key table) new)))))
          (hash-table-count table)))

(defun indexed-parts (sequence)
  "The elements of the vector or string SEQUENCE on this page, numbered from 0."
  (loop for i from *part-start* below (min (length sequence) (part-end))
        collect (let ((i i))
                  (list (princ-to-string i) (aref sequence i)
                        (lambda (new) (setf (aref sequence i) new))))))

(defun vector-parts (vector)
  (values (msg :inspect-vector (length vector)) (indexed-parts vector) (length vector)))

(defun slot-parts (object)
  "The slots of a structure or CLOS OBJECT, by name; an unbound slot is a note."
  (loop for slot in (ignore-errors (sb-mop:class-slots (class-of object)))
        for name = (sb-mop:slot-definition-name slot)
        repeat *inspector-part-limit*
        collect (list (lower name)
                      (handler-case (if (slot-boundp object name)
                                        (slot-value object name)
                                        (note :inspect-no-value))
                        (error () (note :inspect-unreadable)))
                      (lambda (new) (setf (slot-value object name) new)))))

(defun structure-parts (object)
  (values (msg :inspect-structure (lower (type-of object))) (slot-parts object)))

(defun instance-parts (object)
  (values (msg :inspect-instance (lower (class-name (class-of object)))) (slot-parts object)))

(defun array-parts (array)
  "An array of more than one dimension: its cells as [i,j]."
  (values (msg :inspect-array (format nil "~{~D~^ × ~}" (array-dimensions array)))
          (loop for index from *part-start* below (min (array-total-size array) (part-end))
                collect (let ((index index))
                          (list (format nil "[~{~D~^,~}]" (array-subscripts array index))
                                (row-major-aref array index)
                                (lambda (new) (setf (row-major-aref array index) new)))))
          (array-total-size array)))

(defun array-subscripts (array index)
  "The subscripts of ARRAY's cell at row-major INDEX."
  (let ((subscripts '()))
    (dolist (dimension (reverse (array-dimensions array)) subscripts)
      (multiple-value-bind (rest subscript) (floor index dimension)
        (push subscript subscripts)
        (setf index rest)))))

(defun value-cell-value (value)
  "VALUE, or what it holds when it is the cell SBCL keeps a closed-over variable in."
  (if (= (sb-kernel:widetag-of value) sb-vm:value-cell-widetag)
      (sb-kernel:value-cell-ref value)
      value))

(defun closed-over-values (function)
  (let ((parts (ignore-errors (nth-value 2 (sb-impl::inspected-parts function)))))
    (mapcar #'value-cell-value
            (cdr (assoc "Closed over values" parts :test #'equal)))))

(defun function-name-text (function)
  (let ((name (ignore-errors (sb-kernel:%fun-name function))))
    (if (and name (or (symbolp name) (and (consp name) (eq (first name) 'setf))))
        (lower name)
        (msg :inspect-anonymous))))

(defun function-parts (function)
  "A function's name, argument list and, for a closure, the values it closed over."
  (let ((lambda-list (if (typep function 'generic-function)
                         (ignore-errors (sb-mop:generic-function-lambda-list function))
                         (ignore-errors (sb-kernel:%fun-lambda-list function)))))
    (values (msg :inspect-function-title (function-name-text function))
            (append (list (list (msg :inspect-arguments)
                                (if lambda-list lambda-list (note :inspect-no-arguments))))
                    (loop for value in (closed-over-values function)
                          for i from 1
                          collect (list (msg :inspect-closed-over i) value))))))

(defun number-title (number)
  (typecase number
    (integer (msg :inspect-integer))
    (ratio (msg :inspect-ratio (numerator number) (denominator number)))
    (float (msg :inspect-float))
    (t (msg :inspect-number))))

(defun atom-parts (object)
  "A number or a character: what it is, and no parts."
  (values (if (characterp object)
              (msg :inspect-character (string object) (char-code object))
              (number-title object))
          '()))

(defun other-parts (object)
  "Parts from SBCL's own inspector, for anything clonsol has no view of."
  (multiple-value-bind (description named parts) (sb-impl::inspected-parts object)
    (declare (ignore description))
    (values (msg :inspect-other (lower (type-of object)))
            (loop for part in (nthcdr *part-start* parts)
                  for i from *part-start* below (part-end)
                  collect (labelled-part part i named))
            (length parts))))

(defun labelled-part (part i named)
  "PART as (label value): named parts are (name . value), others are numbered."
  (if named
      (list (lower (car part)) (cdr part))
      (list (princ-to-string i) part)))

(defun string-parts (string)
  "A string's characters, numbered from 0."
  (values (msg :inspect-string (length string)) (indexed-parts string) (length string)))

(defun inspect-parts (object)
  "A title for OBJECT and its parts as (label value) lists."
  (typecase object
    (cons (cons-parts object))
    (symbol (symbol-parts object))
    (hash-table (hash-table-parts object))
    (string (string-parts object))
    (vector (vector-parts object))
    (array (array-parts object))
    (function (function-parts object))
    (structure-object (structure-parts object))
    (standard-object (instance-parts object))
    ((or number character) (atom-parts object))
    (t (other-parts object))))

;;; The inspector: a stack of values, the newest on top.

(defvar clonsol-toolkit:*inspected* nil
  "The value the inspector shows, or showed last: (setf (punkt-x *inspected*) 3) changes it.")

(defstruct inspector
  (stack '())          ; the values visited, current first
  (input nil)          ; while the user types a form: :set (a new value for the part) or :eval
  (text "")            ; the form typed so far
  (skip-text nil)      ; the typed letter that started the input, not to be added to it
  (message nil)        ; a line about the last change or evaluation
  (result nil)         ; the value of the last evaluation, opened with i
  (list-view :conses)  ; how proper lists show: :conses (car and cdr) or :elements
  (start 0)            ; the first part shown: PageDown and PageUp move it
  (selected 0)
  (done nil)
  (rows '()))          ; (top bottom part) for the mouse

(defun current-value (inspector)
  (first (inspector-stack inspector)))

(defun note-inspected (inspector)
  "Keep *INSPECTED* the value the inspector shows."
  (when (inspector-stack inspector)
    (setf clonsol-toolkit:*inspected* (current-value inspector))))

(defun proper-list-length (object)
  "The length of OBJECT if it is a proper list, else nil (dotted or circular)."
  (and (listp object) (ignore-errors (list-length object))))

(defun element-parts (list length)
  (values (msg :inspect-list length)
          (loop for tail on (nthcdr *part-start* list)
                for i from *part-start* below (part-end)
                collect (let ((tail tail))
                          (list (princ-to-string i) (car tail)
                                (lambda (new) (setf (car tail) new)))))
          length))

(defun inspector-parts (inspector)
  "The title and parts of the current value, in the list view the user chose,
on the page the user is at; third, how many parts there are in all, when the
value has more than fit on a page."
  (let* ((*part-start* (inspector-start inspector))
         (value (current-value inspector))
         (length (and (consp value) (eq (inspector-list-view inspector) :elements)
                      (proper-list-length value))))
    (if length
        (element-parts value length)
        (inspect-parts value))))

(defun current-parts (inspector)
  (nth-value 1 (inspector-parts inspector)))

(defun inspector-toggle-list-view (inspector)
  "Switch between showing lists cons by cons and element by element."
  (setf (inspector-list-view inspector)
        (if (eq (inspector-list-view inspector) :conses) :elements :conses)
        (inspector-selected inspector) 0
        (inspector-start inspector) 0)
  (request-redraw))

(defun inspector-page (inspector direction)
  "Show the next (DIRECTION 1) or the previous (-1) page of parts."
  (let* ((total (or (nth-value 2 (inspector-parts inspector)) 0))
         (start (+ (inspector-start inspector) (* direction *inspector-part-limit*))))
    (when (and (>= start 0) (< start total))
      (setf (inspector-start inspector) start
            (inspector-selected inspector) 0)
      (request-redraw))))

(defun inspector-enter (inspector n)
  "Go into part N of the current value."
  (let ((part (nth n (current-parts inspector))))
    (when (and part (not (inspector-note-p (second part))))
      (push (second part) (inspector-stack inspector))
      (setf (inspector-selected inspector) 0
            (inspector-start inspector) 0)
      (note-inspected inspector)
      (request-redraw))))

(defun inspector-back (inspector)
  "Go back to the value this one is a part of; at the first value, close."
  (if (rest (inspector-stack inspector))
      (progn (pop (inspector-stack inspector))
             (setf (inspector-selected inspector) 0
                   (inspector-start inspector) 0)
             (note-inspected inspector))
      (setf (inspector-done inspector) t))
  (request-redraw))

(defun inspector-select (inspector delta)
  (let ((count (length (current-parts inspector))))
    (when (plusp count)
      (setf (inspector-selected inspector) (mod (+ (inspector-selected inspector) delta) count))
      (request-redraw))))

;;; Changing a part and evaluating with the value at hand (backlog item 087).

(defun start-input (inspector mode letter)
  "Begin reading a form: for a new value of the selected part (:set) or to evaluate (:eval)."
  (setf (inspector-input inspector) mode
        (inspector-text inspector) ""
        (inspector-skip-text inspector) letter
        (inspector-message inspector) nil)
  (request-redraw))

(defun selected-part (inspector)
  (nth (inspector-selected inspector) (current-parts inspector)))

(defun start-setting (inspector)
  (let ((part (selected-part inspector)))
    (cond ((null part) nil)
          ((third part) (start-input inspector :set "s"))
          (t (setf (inspector-message inspector) (msg :inspect-cannot-set (first part)))
             (request-redraw)))))

(defun inspector-package ()
  (if *console* (console-package *console*) *package*))

(defun evaluate-typed (inspector)
  "Read and evaluate the typed form with *INSPECTED* the value shown, where the
restart panel's selected call is when one is open. Return :ok and the value,
or :failed when it could not be read or the evaluation was abandoned."
  (let* ((*package* (inspector-package))
         (form (handler-case (values (read-from-string (inspector-text inspector)))
                 (error () (return-from evaluate-typed (values :failed (msg :inspect-unreadable-form))))))
         (clonsol-toolkit:*inspected* (current-value inspector))
         (*inspector* nil)            ; so a restart panel shows over the inspector
         (outcome (block evaluation
                    (with-eval-restarts (evaluation)
                      (with-debugger (list :ok (eval-in-selected-frame form)))))))
    (if (and (consp outcome) (eq (first outcome) :ok))
        (values :ok (second outcome))
        (values :failed (msg :inspect-abandoned)))))

(defun finish-input (inspector)
  "Do what the typed form was for: set the selected part to its value, or show it."
  (let ((mode (inspector-input inspector))
        (part (selected-part inspector)))
    (setf (inspector-input inspector) nil)
    (multiple-value-bind (outcome value) (evaluate-typed inspector)
      (setf (inspector-message inspector)
            (cond ((eq outcome :failed) value)
                  ((eq mode :set)
                   (funcall (third part) value)
                   (msg :inspect-was-set (first part) (short-print value)))
                  (t (setf (inspector-result inspector) value)
                     (msg :inspect-result (short-print value))))))
    (setf (inspector-skip-text inspector) nil)
    (request-redraw)))

(defun input-key (inspector event)
  "A key while a form is being typed: text goes into it, Enter finishes, Esc cancels."
  (let ((key (key-event-key event))
        (text (key-event-text event)))
    (cond (text
           (if (and (inspector-skip-text inspector) (string-equal text (inspector-skip-text inspector)))
               (setf (inspector-skip-text inspector) nil)
               (setf (inspector-text inspector) (concatenate 'string (inspector-text inspector) text))))
          ((member key '(:return :keypad-enter)) (finish-input inspector))
          ((eq key :backspace)
           (let ((typed (inspector-text inspector)))
             (setf (inspector-text inspector) (subseq typed 0 (max 0 (1- (length typed)))))))
          ((eq key :escape) (setf (inspector-input inspector) nil)))
    (request-redraw)))

(defun open-result (inspector)
  "Go into the value of the last evaluation."
  (when (inspector-result inspector)
    (push (inspector-result inspector) (inspector-stack inspector))
    (setf (inspector-result inspector) nil
          (inspector-selected inspector) 0
          (inspector-start inspector) 0)
    (note-inspected inspector)
    (request-redraw)))

(defun inspector-key (inspector event)
  (if (inspector-input inspector)
      (input-key inspector event)
      (let* ((key (key-event-key event))
             (digit (and key (digit-key key))))
        (unless (eq key :text-input) (setf (inspector-message inspector) nil))
        (cond ((and digit (plusp digit)) (inspector-enter inspector (1- digit)))
              ((eq key :up) (inspector-select inspector -1))
              ((eq key :down) (inspector-select inspector 1))
              ((member key '(:return :keypad-enter :right))
               (inspector-enter inspector (inspector-selected inspector)))
              ((member key '(:backspace :left)) (inspector-back inspector))
              ((eq key :e) (inspector-toggle-list-view inspector))
              ((eq key :s) (start-setting inspector))
              ((eq key :x) (start-input inspector :eval "x"))
              ((eq key :i) (open-result inspector))
              ((eq key :pagedown) (inspector-page inspector 1))
              ((eq key :pageup) (inspector-page inspector -1))
              ((eq key :escape) (setf (inspector-done inspector) t))))))

;;; Showing it.

(defun inspector-heading (inspector)
  (let ((depth (length (inspector-stack inspector))))
    (msg :inspect-heading depth)))

(defparameter *value-lines* 3 "Screen lines the inspected value may take.")

(defun value-lines (value columns)
  "VALUE printed, wrapped to COLUMNS (when given) in at most *VALUE-LINES* lines."
  (let ((text (let ((*print-length* 20) (*print-level* 4) (*print-circle* t) (*print-lines* nil)
                    (*print-right-margin* most-positive-fixnum))
                (substitute #\Space #\Newline (short-print-unlimited value)))))
    (if (null columns)
        (list text)
        (cut-value-lines (wrap-words text (max 1 columns)) columns))))

(defun cut-value-lines (lines columns)
  "LINES cut to *VALUE-LINES*, the last ending in … (within COLUMNS) when some are left out."
  (if (> (length lines) *value-lines*)
      (let ((last (nth (1- *value-lines*) lines)))
        (append (subseq lines 0 (1- *value-lines*))
                (list (concatenate 'string (truncate-text last (max 0 (1- columns))) "…"))))
      lines))

(defun short-print-unlimited (value)
  (if (inspector-note-p value)
      (inspector-note-text value)
      (or (ignore-errors (prin1-to-string value)) "?")))

(defun wrap-line (line columns)
  "LINE, (TEXT ROLE PART), as the lines it takes at COLUMNS: a part keeps its
one line, cut when drawn, so a click finds it by its row; other text wraps."
  (destructuring-bind (text role part) line
    (if part
        (list line)
        (loop for piece in (wrap-words text (max 1 columns))
              collect (list piece role nil)))))

(defun wrap-prose (lines columns)
  "LINES with each line that is not a part's wrapped to COLUMNS (when given)."
  (if columns
      (loop for line in lines append (wrap-line line columns))
      lines))

(defun inspector-prompt (inspector)
  "The line where the user types a new value or a form, with what is typed."
  (let ((prompt (if (eq (inspector-input inspector) :set) :inspect-set-prompt :inspect-eval-prompt)))
    (format nil "~A~A_" (msg prompt (first (selected-part inspector))) (inspector-text inspector))))

(defun inspector-footer (inspector)
  "The last lines: the message, if any, then the prompt while typing, else the help."
  (append
   (and (inspector-message inspector) (list (list (inspector-message inspector) :warning nil)))
   (if (inspector-input inspector)
       (list (list (inspector-prompt inspector) :accent nil))
       (list (list (msg :inspect-help) :dim nil)))))

(defun inspector-lines (inspector &optional columns)
  "The lines to show: the path, the value (wrapped to COLUMNS), its title,
then the parts on this page with their values, and what is before and after.
Given COLUMNS, every line but a part's is wrapped to them."
  (multiple-value-bind (title parts total) (inspector-parts inspector)
    (let* ((start (inspector-start inspector))
           (after (and total (- total start (length parts)))))
      (wrap-prose
       (append
        (list (list (inspector-heading inspector) :accent nil))
        (mapcar (lambda (line) (list line :text nil)) (value-lines (current-value inspector) columns))
        (list (list title :dim nil)
              (list "" :text nil))
        (and (plusp start) (list (list (msg :inspect-before start) :dim nil)))
        (loop for (label value) in parts
              for i from 0
              collect (list (format nil "~3D  ~A = ~A" (1+ i) label (short-print value))
                            :text i))
        (and after (plusp after) (list (list (msg :inspect-after after) :dim nil)))
        (list (list "" :text nil))
        (inspector-footer inspector))
       columns))))

(defun draw-inspector (inspector)
  "Draw INSPECTOR over the whole UI, scrolled so the selected part shows."
  (ui-clear :panel)
  (setf (inspector-rows inspector) '())
  (let* ((height (ui-line-height *ui*))
         (lines (inspector-lines inspector (ui-columns)))
         (rows (ui-rows))
         (selected (or (position (inspector-selected inspector) lines :key #'third) 0))
         (first (max 0 (min (- (length lines) rows)
                            (- selected (floor rows 2))))))
    (loop for (text role part) in (nthcdr first lines)
          for y from 0 by height
          repeat rows
          do (when (and part (= part (inspector-selected inspector)))
               (ui-fill-rect 0 y (ui-width *ui*) height :selection))
             (when part (push (list y (+ y height -1) part) (inspector-rows inspector)))
             (ui-text (truncate-text text (ui-columns)) 0 y :color role))))

(defun print-inspection (object stream)
  "Without a window: describe OBJECT and its parts as text."
  (multiple-value-bind (title parts) (inspect-parts object)
    (format stream "~&~A~%~A~%" (short-print object 20 4) title)
    (loop for (label value) in parts
          for i from 1
          do (format stream "~3D  ~A = ~A~%" i label (short-print value)))))

(defun inspector-click (inspector was-down)
  "A click on a part goes into it; return whether the button is down."
  (let ((down (mouse-button 1)))
    (when (and down (not was-down))
      (let* ((y (in-window-y *input*))
             (row (find-if (lambda (row) (<= (first row) y (second row)))
                           (inspector-rows inspector))))
        (when row (inspector-enter inspector (third row)))))
    down))

(defun inspector-loop (inspector)
  "Show the inspector until the user closes it, in frames like the frame
loop's (NESTED-FRAMES)."
  (let ((*inspector* inspector) (was-down nil))
    (request-redraw)
    (unwind-protect
         (nested-frames (lambda ()
                          (dolist (event (take-key-events))
                            (inspector-key inspector event))
                          (setf was-down (inspector-click inspector was-down)))
                        (lambda () (inspector-done inspector)))
      (request-redraw))))

(defun inspect-value (object &optional (output *standard-output*))
  "Open the inspector on OBJECT, or describe it as text on OUTPUT without a window."
  (setf clonsol-toolkit:*inspected* object)
  (if (and *platform* *ui*)
      (inspector-loop (make-inspector :stack (list object)))
      (print-inspection object output))
  (values))

(defun console-inspect (object input output)
  "CL:INSPECT in clonsol (SB-IMPL::*INSPECT-FUN*)."
  (declare (ignore input))
  (inspect-value object output))
