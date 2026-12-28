(in-package #:clonsol.editors)

;;; The code editor (design.md, "Editors"): a plain, dependable text editor
;;; for the cart's code files with ordinary keys, on the pure-Lisp buffers
;;; of buffer.lisp.

;;; Where the pointer works (item 161): the text, the line numbers beside
;;; it, the scroll bar and the row of file tabs, each a widget the editor
;;; draws itself.

(defstruct (text-view (:include content-area)))
(defstruct (gutter-view (:include content-area)))
(defstruct (text-bar (:include content-area)))
(defstruct (file-tabs (:include content-area)))

;;; The editor: one buffer per code file of the open cart.

(defclass code-editor (editor)
  ((buffers :initform '() :accessor code-buffers)
   (current :initform 0 :accessor current-index)
   (cart :initform :none :accessor code-cart)        ; the cart the buffers came from
   (top :initform 0 :accessor code-top)               ; the first line shown
   (left :initform 0 :accessor code-left)             ; the first column shown
   (search :initform nil :accessor code-search)       ; the text being searched for, while searching
   (message :initform nil :accessor code-message)
   (typing :initform nil :accessor typing-change)     ; while typing in a row: the run's token (AMEND-LAST-CHANGE)
   (text-view :initform (make-text-view) :reader code-text-view)
   (gutter-view :initform (make-gutter-view) :reader code-gutter-view)
   (text-bar :initform (make-text-bar) :reader code-text-bar)
   (file-tabs :initform (make-file-tabs) :reader code-file-tabs)
   (beside :initform (make-beside) :reader editor-beside) ; the game and the console, in a wide window
   (selecting :initform nil :accessor mouse-selecting)
   (note :initform nil :accessor code-note)            ; (line . text) shown after a line
   (output :initform '() :accessor code-output)        ; what the last evaluation wrote: lines of runs
   (tick :initform 0 :accessor code-tick)              ; counts edits
   (followed :initform nil :accessor code-followed)    ; what the view last followed the cursor for
   (problem :initform nil :accessor code-problem)      ; ((buffer lines tick) . problem) cached
   (operator :initform nil :accessor code-operator-cache) ; ((buffer lines tick cursor) . symbol) cached
   (status :initform nil :accessor code-status-memo)    ; (key . text) from the layout, for the draw
   (area :initform (list 0 0 0 0) :accessor code-area)  ; the code's panel, from the layout
   (tab-first :initform 0 :accessor code-tab-first)     ; the first file tab shown when not all fit
   (naming :initform nil :accessor file-naming)         ; (kind . text) while a file's name is typed: :new or :rename
   (menu :initform (make-menu) :reader code-file-menu)  ; what can be done with the file shown (item 169)
   (menu-shown :initform nil :accessor file-menu-shown)
   (clicks :initform nil :accessor code-clicks)         ; (time line column count) of the last press
   (scrolling :initform nil :accessor scroll-dragging))) ; the thumb's offset from the mouse, while dragged

(defmethod editor-areas ((editor code-editor))
  ;; The text before the tabs: with one file, the tabs are not shown and
  ;; the text begins where they would be.
  (list (code-text-view editor) (code-gutter-view editor) (code-text-bar editor) (code-file-tabs editor)))

(defmethod editor-overlay ((editor code-editor))
  "The file menu, while it is open."
  (and (file-menu-shown editor) (code-file-menu editor)))

(defun text-rect (editor)
  "The text's rectangle: left, top, width and height."
  (widget-rect (code-text-view editor)))

(defun (setf text-rect) (rect editor)
  "Place the text at RECT, its line numbers left of it to the editor's edge
and its scroll bar right of it, a cell wide."
  (destructuring-bind (left top width height) rect
    (let ((edge (first (code-area editor))))
      (place (code-text-view editor) left top width height)
      (place (code-gutter-view editor) edge top (- left edge) height)
      (place (code-text-bar editor) (+ left width) top (ui-cell-width *ui*) height)))
  rect)

(defmethod (setf code-area) :after (area (editor code-editor))
  "The file tabs take the top row of the code's panel."
  (destructuring-bind (x y width height) area
    (declare (ignore height))
    (place (code-file-tabs editor) x y width (row-height))))

(defmethod editor-undo ((editor code-editor))
  "Each buffer has its own undo stack, so Ctrl-Z only ever changes the file
that is shown (item 155)."
  (buffer-undo (current-buffer editor)))

(defmethod (setf current-index) :after (index (editor code-editor))
  "Another file shown, or a jump within one: typing there is a new undo step,
and the note of the last evaluation belonged to the text before (item 156)."
  (declare (ignore index))
  (setf (typing-change editor) nil
        (code-note editor) nil))

(defmethod (setf code-note) :after (note (editor code-editor))
  "What the evaluation wrote goes when its result does (item 187)."
  (unless note
    (setf (code-output editor) '())))

(defun split-header (text)
  "The in-package line (with the blank line after it) and the rest of TEXT."
  (if (and (>= (length text) 12) (string-equal "(in-package " text :end2 12))
      (let* ((newline (or (position #\Newline text) (length text)))
             (next (1+ newline))
             (blank (and (< next (length text)) (char= #\Newline (char text next))))
             (end (if blank (1+ next) (min (length text) next))))
        (values (subseq text 0 end) (subseq text end)))
      (values "" text)))

(defun buffer-for-file (file text)
  "A buffer for the code file FILE of a cart, which holds TEXT."
  (multiple-value-bind (header body) (split-header (plain-code-text text))
    (let ((buffer (make-buffer body :file file)))
      (setf (buffer-header buffer) header
            (buffer-seen buffer) text)
      buffer)))

(defun buffers-for-cart (cart)
  (if cart
      (loop for (file . text) in (cart-code cart)
            collect (buffer-for-file file text))
      (list (make-buffer "" :file nil))))

(defun sync-with-cart (editor)
  "Take the open cart's code files as buffers if the cart has changed, or if
its code was changed outside the editor (a file edited in Emacs or by
spectacl, taken in from disk)."
  (cond ((not (eq (code-cart editor) *cart*))
         (setf (code-cart editor) *cart*
               (code-buffers editor) (buffers-for-cart *cart*)
               (current-index editor) 0
               (code-top editor) 0
               (file-naming editor) nil
               (file-menu-shown editor) nil))
        ((code-changed-outside-p editor)
         (take-outside-change editor))))

(defun code-changed-outside-p (editor)
  "True if the cart's code is no longer the text the buffers were made from
or wrote. Text typed but not yet put into the cart does not count, so this
does not write it in."
  (let ((cart (code-cart editor)))
    (flet ((stale-p (buffer)
             (let ((entry (assoc (buffer-file buffer) (cart-stored-code cart) :test #'equal)))
               (not (and entry (eq (cdr entry) (buffer-seen buffer)))))))
      (and cart
           (or (/= (length (cart-stored-code cart)) (length (code-buffers editor)))
               (some #'stale-p (code-buffers editor)))))))

(defun take-outside-change (editor)
  "Show the cart's code as it now is, at the same file and line; the undo
history belonged to the old text, so it starts afresh (the new buffers have
empty undo stacks)."
  (let* ((old (nth (current-index editor) (code-buffers editor)))
         (buffers (buffers-for-cart (code-cart editor)))
         (index (or (position (buffer-file old) buffers :key #'buffer-file :test #'equal) 0)))
    (setf (code-buffers editor) buffers
          (current-index editor) index
          (code-message editor) (msg :code-changed-outside))
    (set-cursor (nth index buffers) (buffer-line old) 0)
    (request-redraw)))

(defun current-buffer (editor)
  (sync-with-cart editor)
  (nth (current-index editor) (code-buffers editor)))

(defun shown-buffer (editor)
  "The buffer shown, as it is: laying out and drawing read it without taking
in the cart (item 160); EDITOR-UPDATE does that once a frame."
  (or (nth (current-index editor) (code-buffers editor))
      (current-buffer editor)))

(defmethod editor-update ((editor code-editor))
  "Take in the cart's code, and keep the cursor in view (item 160)."
  (current-buffer editor)
  (let ((rect (text-rect editor)))
    (when rect
      (destructuring-bind (left top width height) rect
        (declare (ignore left top))
        (let ((before (list (code-top editor) (code-left editor))))
          (follow-cursor editor (max 1 (floor height (ui-line-height *ui*)))
                         (max 1 (floor width (ui-cell-width *ui*))))
          (unless (equal before (list (code-top editor) (code-left editor)))
            (request-redraw)))))))

(defun buffer-full-text (buffer)
  (concatenate 'string (buffer-header buffer) (buffer-text buffer)))

(defun store-buffer (cart buffer)
  "Put BUFFER's text into CART's code, where saving and autosave find it."
  (let ((entry (and cart (buffer-file buffer)
                    (assoc (buffer-file buffer) (cart-stored-code cart) :test #'string=))))
    (setf (buffer-unstored buffer) nil)
    (when entry
      (setf (cdr entry) (setf (buffer-seen buffer) (buffer-full-text buffer))))))

(defun mark-unstored (editor buffer)
  "BUFFER changed. Its text is put into the cart's code only when that is
next read (saving, autosave, running, the bundle; CART-CODE), not at every
key (item 145)."
  (setf (buffer-unstored buffer) t)
  (let ((cart (code-cart editor)))
    (when (and cart (not (cart-code-writer cart)))
      (let ((buffers (code-buffers editor)))
        (setf (cart-code-writer cart)
              (lambda ()
                (dolist (each buffers)
                  (when (buffer-unstored each) (store-buffer cart each)))))))))

(defun edit (editor label function &key typing)
  "Change the current buffer with FUNCTION as one undoable change on the
buffer's own undo stack; typing in a row is one change."
  (let* ((buffer (current-buffer editor))
         (before (buffer-snapshot buffer)))
    (funcall function buffer)
    (let ((after (buffer-snapshot buffer))
          (stack (buffer-undo buffer)))
      (flet ((redo () (restore-buffer buffer after) (after-restore editor buffer))
             (undo () (restore-buffer buffer before) (after-restore editor buffer)))
        (let ((typing-run (and typing (or (typing-change editor) (list :typing)))))
          (unless (amend-last-change stack typing-run #'redo)
            (let ((*gesture* typing-run))
              (perform stack label #'redo #'undo)))
          ;; After PERFORM: its redo ended the run before.
          (setf (typing-change editor) typing-run))))
    (mark-unstored editor buffer)
    (incf (code-tick editor))
    (setf (code-note editor) nil)
    (request-redraw)))

(defun after-restore (editor buffer)
  "After BUFFER was set back or forward by undo or redo: keep it in the cart,
let the next typing be a step of its own, and forget what was worked out
from the text before (the evaluation's note, the parenthesis problem)."
  (mark-unstored editor buffer)
  (incf (code-tick editor))
  (setf (typing-change editor) nil
        (code-note editor) nil))

(defun move (editor function &rest arguments)
  "Move the cursor; this ends a run of typing."
  (setf (typing-change editor) nil)
  (apply function (current-buffer editor) arguments)
  (request-redraw))

;;; Clipboard, search, save.

(defun copy-region-text (editor &key cut)
  (let* ((buffer (current-buffer editor))
         (text (region-text buffer)))
    (when text
      (set-clipboard-text text)
      (when cut (edit editor (msg :change-cut) #'delete-region)))))

(defun paste-text (editor)
  "Ctrl-V: insert the clipboard's text as it is (no parentheses or quotes
close themselves), with tabs as spaces and Windows line ends as newlines."
  (let ((text (plain-code-text (clipboard-text))))
    (unless (string= text "")
      (edit editor (msg :change-paste) (lambda (buffer) (insert-string buffer text))))))

(defun drop-last-char (text)
  (let ((end (max 0 (1- (length text)))))
    (subseq text 0 end)))

(defun search-key (editor event)
  "Keys while searching: Enter finds the next, Shift-Enter the one before,
Backspace edits, Ctrl-F stops."
  (case (key-event-key event)
    ((:return :keypad-enter)
     (setf (code-message editor)
           (unless (funcall (if (member :shift (key-event-modifiers event)) #'search-buffer-backward #'search-buffer)
                            (current-buffer editor) (code-search editor))
             (msg :not-found (code-search editor)))))
    (:backspace (let ((text (code-search editor)))
                  (setf (code-search editor) (drop-last-char text))))
    (t (when (chord-p event '(:ctrl :f)) (setf (code-search editor) nil))))
  (request-redraw)
  t)

;;; Evaluating from the editor: Ctrl-Enter and Ctrl-Shift-Enter. What is
;;; evaluated and how its result reads is in editor-lisp.lisp
;;; (EVALUATE-TEXT, RESULT-NOTE).

(defun show-evaluation (editor line text)
  "Evaluate TEXT; show the result beside LINE, and under the code what the
evaluation wrote to the console (item 187)."
  (multiple-value-bind (values notes written) (evaluate-text text)
    (setf (code-note editor) (cons line (result-note values notes))
          (code-output editor) written)
    (request-redraw)))

(defun blank-text-p (text)
  (every (lambda (char) (member char '(#\Space #\Newline #\Tab))) text))

(defun evaluate-selection (editor buffer)
  "Evaluate what is selected in BUFFER, when it is whole forms: the result is
shown beside the selection's last line. A selection with a parenthesis or a
quote missing is not evaluated, and the status line says why."
  (let ((text (region-text buffer)))
    (if (paren-problem text)
        (setf (code-message editor) (msg :selection-not-whole))
        (multiple-value-bind (start end) (region buffer)
          ;; A selection that ends at the start of a line ends on the line before.
          (show-evaluation editor
                           (if (and (zerop (cdr end)) (> (car end) (car start))) (1- (car end)) (car end))
                           text)))
    (request-redraw)))

(defun evaluate-top-level-form (editor)
  "Ctrl-Enter: evaluate what is selected, or with nothing selected the
top-level form at the cursor; show the result beside its last line."
  (let* ((buffer (current-buffer editor))
         (selected (region-text buffer)))
    (if (and selected (not (blank-text-p selected)))
        (evaluate-selection editor buffer)
        (let* ((start (form-start-line buffer (buffer-line buffer)))
               (end (form-end-line buffer start)))
          (show-evaluation editor end (text-from buffer start end (line-length buffer end)))))))

(defun evaluate-buffer (editor)
  "Ctrl-Shift-Enter: evaluate the whole buffer."
  (let ((buffer (current-buffer editor)))
    (show-evaluation editor (1- (line-count buffer)) (buffer-text buffer))))

;;; Keys.

(defparameter *code-movement-keys*
  '((:left move-char -1) (:right move-char 1) (:up move-line -1) (:down move-line 1)
    (:home move-line-edge :start) (:end move-line-edge :end)))

(defun page-rows (editor)
  (max 1 (floor (fourth (text-rect editor)) (ui-line-height *ui*))))

(defun movement-key (editor event)
  "Arrows, Home, End, Page Up and Page Down, with Shift to select, Ctrl for
the start and end of the buffer and, with the left and right arrows, words."
  (let* ((key (key-event-key event))
         (modifiers (key-event-modifiers event))
         (select (and (member :shift modifiers) t))
         (entry (assoc key *code-movement-keys*)))
    (cond ((and (member :ctrl modifiers) (member key '(:home :end)))
           (move editor #'move-buffer-edge (if (eq key :home) :start :end) :select select) t)
          ((and (member :ctrl modifiers) (member key '(:left :right)))
           (move editor #'move-word (if (eq key :left) -1 1) :select select) t)
          ((member :ctrl modifiers) nil)
          (entry (move editor (fdefinition (second entry)) (third entry) :select select) t)
          ((eq key :pageup) (move editor #'move-line (- (page-rows editor)) :select select) t)
          ((eq key :pagedown) (move editor #'move-line (page-rows editor) :select select) t))))

(defun editing-key (editor event)
  "Enter, Backspace, Delete and Tab, also with Shift held (on a Norwegian
keyboard Shift is often still down after typing ( ) or \"); with Ctrl,
Backspace and Delete delete a word."
  (let ((key (key-event-key event))
        (modifiers (remove :shift (key-event-modifiers event))))
    (cond ((and (equal modifiers '(:ctrl)) (member key '(:backspace :delete)))
           (edit editor (msg :change-delete) (lambda (b) (delete-word b (if (eq key :backspace) -1 1))))
           t)
          (modifiers nil)
          ((member key '(:return :keypad-enter)) (edit editor (msg :change-newline) #'lisp-newline) t)
          ((eq key :backspace) (edit editor (msg :change-delete) #'lisp-delete-backward :typing t) t)
          ((eq key :delete) (edit editor (msg :change-delete) #'buffer-delete-forward :typing t) t)
          ((eq key :tab) (edit editor (msg :change-indent)
                               (lambda (b) (indent-line b (buffer-line b))))
           t))))

(defun command-key (editor event)
  (cond ((chord-p event '(:ctrl :c)) (copy-region-text editor) t)
        ((chord-p event '(:ctrl :x)) (copy-region-text editor :cut t) t)
        ((chord-p event '(:ctrl :v)) (paste-text editor) t)
        ((chord-p event '(:ctrl :a)) (move editor #'select-all) t)
        ((chord-p event '(:ctrl :t)) (toggle-hints editor) t)
        ((chord-p event '(:ctrl :f))     ; finding moves the cursor, so typing after it is a new step
         (setf (code-search editor) "" (code-message editor) nil (typing-change editor) nil)
         (request-redraw) t)
        ((or (chord-p event '(:ctrl :return)) (chord-p event '(:ctrl :keypad-enter)))
         (evaluate-top-level-form editor) t)
        ((or (chord-p event '(:ctrl :shift :return)) (chord-p event '(:ctrl :shift :keypad-enter)))
         (evaluate-buffer editor) t)
        ((chord-p event '(:ctrl :i)) (edit editor (msg :change-indent) #'indent-form) t)
        ((chord-p event '(:ctrl :space)) (complete-at-cursor editor) t)
        ((chord-p event '(:ctrl :h)) (show-documentation editor) t)
        ((chord-p event '(:ctrl :d)) (go-to-definition editor) t)
        ((chord-p event '(:ctrl :n)) (begin-file-naming editor :new) t)
        ((chord-p event '(:ctrl :pagedown)) (switch-buffer editor 1) t)
        ((chord-p event '(:ctrl :pageup)) (switch-buffer editor -1) t)))

(defun switch-buffer (editor delta)
  (let ((count (length (code-buffers editor))))
    (setf (current-index editor) (mod (+ (current-index editor) delta) count))
    (request-redraw)))

(defmethod editor-key ((editor code-editor) event)
  "A key for what is beside the code, or for the code: its open menu, the name or the search typed, or the text."
  (current-buffer editor)
  (setf (code-message editor) nil)
  (cond ((beside-key (editor-beside editor) event))
        ((file-menu-shown editor) (or (widget-key (code-file-menu editor) event) t))
        ((file-naming editor) (file-naming-key editor event))
        ((code-search editor) (search-key editor event))
        (t (or (command-key editor event)
               (movement-key editor event)
               (editing-key editor event)))))

(defmethod editor-text ((editor code-editor) text)
  (cond ((beside-text (editor-beside editor) text))
        ((file-menu-shown editor))
        ((file-naming editor) (file-naming-text editor text))
        ((code-search editor)
         (setf (code-search editor) (concatenate 'string (code-search editor) text))
         (request-redraw))
        (t (edit editor (msg :change-type) (lambda (buffer) (lisp-type buffer text)) :typing t)))
  t)

;;; Mouse.

(defun pixel-position (editor x y)
  "The buffer line and column at window pixel X, Y."
  (destructuring-bind (left top width height) (text-rect editor)
    (declare (ignore width height))
    (values (+ (code-top editor) (floor (- y top) (ui-line-height *ui*)))
            (max 0 (+ (code-left editor) (round (- x left) (ui-cell-width *ui*)))))))

(defparameter *multi-click-seconds* 0.4
  "How soon a press must follow the one before, at the same place, to count as a double or triple click.")

(defun click-count (editor line column)
  "1, 2 or 3 for a single, double or triple click at LINE, COLUMN."
  (let ((now (get-internal-real-time)))
    (destructuring-bind (&optional time last-line last-column (count 0)) (code-clicks editor)
      (let ((count (if (and time (= line last-line) (<= (abs (- column last-column)) 1)
                            (< (- now time) (* *multi-click-seconds* internal-time-units-per-second)))
                       (1+ (mod count 3))
                       1)))
        (setf (code-clicks editor) (list now line column count))
        count))))

(defun text-press (editor x y)
  "A click places the cursor, a double click selects the symbol under it, a triple click the line."
  (setf (file-naming editor) nil)        ; a press on the text leaves a name being typed
  (multiple-value-bind (line column) (pixel-position editor x y)
    (let ((char-column (+ (code-left editor)
                          (max 0 (floor (- x (first (text-rect editor))) (ui-cell-width *ui*))))))
      (case (click-count editor line column)
        (1 (move editor #'set-cursor line column)
           (setf (mouse-selecting editor) t))
        (2 (move editor #'select-word-at line char-column))
        (3 (move editor #'select-line line))))))

(defmethod widget-press ((view text-view) x y)
  "A press in the text places the cursor there, and gives the code the keys."
  (give-keys (editor-beside (content-area-editor view)) :code)
  (text-press (content-area-editor view) x y))

(defmethod widget-drag ((view text-view) x y)
  (let ((editor (content-area-editor view)))
    (when (mouse-selecting editor)
      (multiple-value-bind (line column) (pixel-position editor x y)
        (move editor #'set-cursor line column :select t)))))

(defmethod widget-release ((view text-view) x y)
  (declare (ignore x y))
  (setf (mouse-selecting (content-area-editor view)) nil))

;;; The cart's code files (item 169): a new file, a new name for the file
;;; shown, another place for it in the order the files are loaded in, and
;;; taking it out of the cart. The cart's code and the buffers are changed
;;; together, so the buffers, with their undo histories, stay as they are.

(defun file-change-begins (editor)
  "Before the cart's files change: what is typed goes into the cart, and the
writer that knew the buffers as they were is gone with it; a run of typing ends."
  (cart-code (code-cart editor))
  (setf (typing-change editor) nil
        (code-message editor) nil))

(defun show-file (editor index)
  "Show the file at INDEX from its cursor's line."
  (setf (current-index editor) index)
  (request-redraw))

(defun insert-file-buffer (editor buffer index)
  "Put BUFFER's file into the cart at INDEX among the files, and show it."
  (let* ((cart (code-cart editor))
         (entry (insert-code-file cart (buffer-file buffer) (buffer-full-text buffer) index)))
    (setf (buffer-seen buffer) (cdr entry)
          (buffer-unstored buffer) nil
          (code-buffers editor) (let ((buffers (remove buffer (code-buffers editor))))
                                  (append (subseq buffers 0 (min index (length buffers))) (list buffer)
                                          (nthcdr index buffers))))
    (show-file editor (position buffer (code-buffers editor)))))

(defun add-file (editor name)
  "Make the code file NAME, after the file shown, and show it."
  (file-change-begins editor)
  (let ((buffer (buffer-for-file name (new-code-file-text (code-cart editor)))))
    (insert-file-buffer editor buffer (1+ (current-index editor)))
    (show-notice (msg :file-added name))))

(defun rename-shown-file (editor name)
  "Call the file shown NAME."
  (let* ((buffer (current-buffer editor))
         (old (buffer-file buffer)))
    (unless (string= old name)
      (file-change-begins editor)
      (let ((entry (rename-code-file (code-cart editor) old name)))
        (setf (buffer-file buffer) name
              (buffer-seen buffer) (cdr entry)))
      (show-notice (msg :file-renamed old name)))))

(defun move-shown-file (editor delta)
  "Move the file shown DELTA places later among the files (earlier when negative)."
  (let ((buffer (current-buffer editor))
        (cart (code-cart editor)))
    (file-change-begins editor)
    (when (move-code-file cart (buffer-file buffer) delta)
      (setf (code-buffers editor)
            (loop for (file) in (cart-code cart)
                  collect (find file (code-buffers editor) :key #'buffer-file :test #'string=)))
      (show-file editor (position buffer (code-buffers editor)))
      (show-notice (msg :file-moved (buffer-file buffer))))))

(defun free-file-name (cart name)
  "NAME, or NAME with a number, so that no code file of CART is called it."
  (let ((base (subseq name 0 (- (length name) 5))))
    (loop for n from 1
          for candidate = name then (format nil "~A-~D.lisp" base n)
          unless (assoc candidate (cart-code cart) :test #'string=) return candidate)))

(defun delete-file-shown (editor)
  "Take the file shown out of the cart, as one undoable change: the file
shown afterwards keeps the step, so Ctrl-Z there brings the file back, with
its text and its own undo history."
  (let* ((cart (code-cart editor))
         (buffers (code-buffers editor))
         (buffer (current-buffer editor))
         (index (position buffer buffers))
         (neighbour (or (nth (1+ index) buffers) (and (plusp index) (nth (1- index) buffers)))))
    (when neighbour
      (file-change-begins editor)
      (flet ((take-out ()
               (file-change-begins editor)
               (remove-code-file cart (buffer-file buffer))
               (setf (code-buffers editor) (remove buffer (code-buffers editor)))
               (show-file editor (or (position neighbour (code-buffers editor)) 0)))
             (put-back ()
               (file-change-begins editor)
               (setf (buffer-file buffer) (free-file-name cart (buffer-file buffer)))
               (insert-file-buffer editor buffer index)))
        (let ((name (buffer-file buffer)))
          (perform (buffer-undo neighbour) (msg :change-delete-file name) #'take-out #'put-back)
          (show-notice (msg :file-deleted name)))))))

;;; Typing a file's name, in the row of tabs: Enter makes the file or gives
;;; the name, Esc leaves; the status line says why a name cannot be used.

(defun begin-file-naming (editor kind)
  "Begin typing the name of a new file (KIND :new) or a new name for the
file shown (:rename); without a game open there are no files, and a notice says so."
  (cond ((null (code-cart editor)) (show-notice (msg :no-cart)))
        (t (setf (file-naming editor) (cons kind "")
                 (code-search editor) nil
                 (code-message editor) nil)
           (request-redraw))))

(defun file-naming-problem (editor)
  "Why the name typed cannot be used, in Norwegian, or nil."
  (destructuring-bind (kind . text) (file-naming editor)
    (unless (string= text "")
      (code-file-problem (code-cart editor) text
                         :except (and (eq kind :rename) (buffer-file (current-buffer editor)))))))

(defun finish-file-naming (editor)
  "Enter: make the file, or give the name, if the name typed can be used."
  (destructuring-bind (kind . text) (file-naming editor)
    (unless (or (string= text "") (file-naming-problem editor))
      (setf (file-naming editor) nil)
      (if (eq kind :new)
          (add-file editor (code-file-name text))
          (rename-shown-file editor (code-file-name text))))
    (request-redraw)))

(defun file-naming-key (editor event)
  "Keys while a file's name is typed."
  (let ((text (cdr (file-naming editor))))
    (case (key-event-key event)
      ((:return :keypad-enter) (finish-file-naming editor))
      (:backspace (setf (file-naming editor) (cons (car (file-naming editor)) (drop-last-char text)))))
    (request-redraw)
    t))

(defun file-naming-text (editor typed)
  "TYPED goes into the name, in lowercase."
  (destructuring-bind (kind . text) (file-naming editor)
    (let ((name (concatenate 'string text (string-downcase typed))))
      (setf (file-naming editor) (cons kind (subseq name 0 (min 40 (length name)))))))
  (request-redraw)
  t)

(defun file-naming-prompt (editor)
  "What the row of tabs shows while a name is typed."
  (destructuring-bind (kind . text) (file-naming editor)
    (if (eq kind :new)
        (msg :file-naming-new text)
        (msg :file-naming-rename (buffer-file (shown-buffer editor)) text))))

;;; The file menu: what can be done with the file shown, opened by a press
;;; on its tab, which has a ▾.

(defun close-file-menu (editor)
  (setf (file-menu-shown editor) nil)
  (request-redraw))

(defun file-menu-items (editor)
  (let* ((index (current-index editor))
         (count (length (code-buffers editor))))
    (list (list (msg :file-menu-rename) (lambda () (begin-file-naming editor :rename)))
          (list (msg :file-menu-left) (and (plusp index) (lambda () (move-shown-file editor -1))))
          (list (msg :file-menu-right) (and (< index (1- count)) (lambda () (move-shown-file editor 1))))
          (list (msg :file-menu-delete) (and (> count 1) (lambda () (delete-file-shown editor))))
          (list (msg :file-menu-new) (lambda () (begin-file-naming editor :new))))))

(defun open-file-menu (editor x y)
  "Open the menu of the file shown with its corner at X, Y."
  (let ((menu (code-file-menu editor)))
    (setf (menu-on-close menu) (lambda () (close-file-menu editor))
          (file-naming editor) nil
          (file-menu-shown editor) t)
    (open-menu menu (file-menu-items editor) x y :title (buffer-file (current-buffer editor)))))

;;; The file tabs (items 142 and 169): a tab for each code file, in the
;;; order they are loaded in, and a button for a new file. A click on a tab
;;; shows the file; one on the tab of the file shown, which has a ▾, opens
;;; its menu. When the tabs do not all fit, the row scrolls to keep the
;;; current one in view, with arrows at its ends that show the file before
;;; and after. With no game open the row says that nothing typed is kept.

(defun file-tab-label (buffer &optional current)
  (format nil " ~A~:[~; ▾~] " (buffer-file buffer) current))

(defun label-width (label)
  "Pixels LABEL takes in the UI font, with a space after it."
  (* (ui-cell-width *ui*) (1+ (length label))))

(defun tab-items (editor x width)
  "The file tabs shown in WIDTH pixels from X, as (what left right label):
WHAT is a buffer's index, :new for the new file button after them, or
:previous and :next for the arrows at the ends when not all the tabs fit."
  (let* ((current (current-index editor))
         (labels (loop for buffer in (code-buffers editor)
                       for index from 0
                       collect (file-tab-label buffer (= index current))))
         (widths (mapcar #'label-width labels))
         (total (reduce #'+ widths))
         (new (find-if (lambda (label) (<= (+ total (label-width label)) width))
                       (list (msg :code-tab-new) (msg :code-tab-new-short)))))
    (flet ((tabs-from (first left right)
             (loop for index from first below (length labels)
                   for label = (nth index labels)
                   for width = (nth index widths)
                   while (or (= index first) (<= (+ left width) right))
                   collect (list index left (+ left width) label)
                   do (incf left width))))
      (if new
          (let ((tabs (tabs-from 0 x (+ x width))))
            (append tabs (list (list :new (+ x total) (+ x total (label-width new)) new))))
          (let* ((previous (msg :code-tab-previous))
                 (next (msg :code-tab-next))
                 (new (msg :code-tab-new-short))
                 (arrow (label-width previous))
                 (end (- (+ x width) (label-width new)))
                 (room (- width (* 2 arrow) (label-width new)))
                 (first (min (code-tab-first editor) current)))
            (loop while (and (< first current)
                             (> (reduce #'+ (subseq widths first (1+ current))) room))
                  do (incf first))
            (setf (code-tab-first editor) first)
            (append (list (list :previous x (+ x arrow) previous))
                    (tabs-from first (+ x arrow) (+ x arrow room))
                    (list (list :next (- end arrow) end next)
                          (list :new end (+ x width) new))))))))

(defun tab-row (editor)
  "The tab row's left, top and width."
  (destructuring-bind (x y width height) (code-area editor)
    (declare (ignore height))
    (list x y width)))

(defmethod widget-press ((tabs file-tabs) x y)
  "A press on the tab row shows the file pressed, or the one before or
after; on the tab of the file shown it opens the file's menu, and on the
button after the tabs it begins a new file."
  (declare (ignore y))
  (let ((editor (content-area-editor tabs)))
    (give-keys (editor-beside editor) :code)
    (destructuring-bind (left top width) (tab-row editor)
      (unless (file-naming editor)
        (let ((item (find-if (lambda (item) (and (<= (second item) x) (< x (third item))))
                             (tab-items editor left width))))
          (case (first item)
            (:previous (switch-buffer editor -1))
            (:next (switch-buffer editor 1))
            (:new (begin-file-naming editor :new))
            ((nil))
            (t (cond ((/= (first item) (current-index editor)) (show-file editor (first item)))
                     ((code-cart editor)
                      (open-file-menu editor (second item) (+ top (row-height))))))))))))

(defun draw-file-tab (label x width top &key current (color :text))
  "One of the tab row's tabs or buttons; the file shown is on the code's own ground, under a bright line."
  (when current
    (ui-fill-rect x top width (row-height) :panel)
    (ui-fill-rect x top width 2 :accent))
  (let ((name (string-trim " " label)))
    (ui-label name (+ x (max 0 (floor (- width (label-pixels name)) 2))) (+ top 3) :color color)))

(defun draw-code-tabs (editor)
  (destructuring-bind (left top width) (tab-row editor)
    (let ((x (+ left (ui-cell-width *ui*))) (y (+ top 3)))
      (with-ui-clip (left top width (row-height))
        (ui-fill-rect left top width (row-height) :well)
        (cond ((null (buffer-file (shown-buffer editor)))
               (ui-label (msg :code-scratch-row) x y :color :dim))
              ((file-naming editor)
               (ui-text (file-naming-prompt editor) x y :color :accent))
              (t (loop for (what x0 x1 label) in (tab-items editor left width)
                       for current = (eql what (current-index editor))
                       do (draw-file-tab label x0 (- x1 x0) top
                                         :current current
                                         :color (if (or current (keywordp what)) :text :dim)))))))))

;;; The scroll bar (item 142): a thin bar at the text's right edge shows
;;; where the view is in the file and how much of it is shown; its thumb can
;;; be dragged, and a press beside the thumb moves it there.

(defun view-rows (editor)
  (max 1 (floor (fourth (text-rect editor)) (ui-line-height *ui*))))

(defun thumb-height (editor total)
  "The thumb's height for a file of TOTAL lines (at least one line's height)."
  (let ((height (fourth (text-rect editor))))
    (min height (max (ui-line-height *ui*) (round (* height (view-rows editor)) (max 1 total))))))

(defun scroll-bar (editor)
  "The bar's left, width, top and height, and the thumb's top and height, in pixels."
  (destructuring-bind (left top width height) (text-rect editor)
    (let* ((cell (ui-cell-width *ui*))
           (bar-width (max 3 (floor cell 2)))
           (rows (view-rows editor))
           (total (max (line-count (current-buffer editor)) (+ (code-top editor) rows)))
           (thumb (thumb-height editor total))
           (thumb-top (+ top (round (* (- height thumb) (code-top editor)) (max 1 (- total rows))))))
      (values (+ left width (floor (- cell bar-width) 2)) bar-width top height thumb-top thumb))))

(defmethod widget-press ((bar text-bar) x y)
  "A press on the scroll bar: on the thumb it starts a drag; beside it, the
thumb jumps there first."
  (declare (ignore x))
  (let ((editor (content-area-editor bar)))
    (multiple-value-bind (bar-x bar-width bar-top bar-height thumb-top thumb) (scroll-bar editor)
      (declare (ignore bar-x bar-width bar-top bar-height))
      (if (<= thumb-top y (+ thumb-top thumb))
          (setf (scroll-dragging editor) (- y thumb-top))
          (progn (setf (scroll-dragging editor) (floor thumb 2))
                 (drag-scroll-bar editor y))))))

(defmethod widget-drag ((bar text-bar) x y)
  (declare (ignore x))
  (let ((editor (content-area-editor bar)))
    (when (scroll-dragging editor)
      (drag-scroll-bar editor y))))

(defmethod widget-release ((bar text-bar) x y)
  (declare (ignore x y))
  (setf (scroll-dragging (content-area-editor bar)) nil)
  (request-redraw))

(defun drag-scroll-bar (editor y)
  "Scroll so the thumb's top is where the mouse at Y holds it."
  (destructuring-bind (left top width height) (text-rect editor)
    (declare (ignore left width))
    (let* ((lines (line-count (current-buffer editor)))
           (range (max 0 (- lines (view-rows editor))))
           (thumb (thumb-height editor (max lines (view-rows editor))))
           (place (- y (scroll-dragging editor) top)))
      (setf (code-top editor)
            (max 0 (min range (round (* place range) (max 1 (- height thumb))))))
      (request-redraw))))

(defun draw-scroll-bar (editor)
  (multiple-value-bind (x width top height thumb-top thumb) (scroll-bar editor)
    (ui-fill-rect x top width height :well)
    (ui-fill-rect x thumb-top width thumb (if (scroll-dragging editor) :accent :border))))

(defun scroll-text (editor steps)
  "The wheel turned STEPS over the text, its line numbers, its scroll bar or
the file tabs: three lines a step."
  (let ((last (1- (line-count (current-buffer editor))))
        (top (- (code-top editor) (* 3 steps))))
    (setf (code-top editor) (max 0 (min last top))))
  (request-redraw))

(defmethod widget-wheel ((view text-view) steps)
  (scroll-text (content-area-editor view) steps))

(defmethod widget-wheel ((view gutter-view) steps)
  (scroll-text (content-area-editor view) steps))

(defmethod widget-wheel ((bar text-bar) steps)
  (scroll-text (content-area-editor bar) steps))

(defmethod widget-wheel ((tabs file-tabs) steps)
  (scroll-text (content-area-editor tabs) steps))

;;; Drawing.

(defun gutter-columns (buffer)
  (let ((digits (princ-to-string (line-count buffer))))
    (+ 2 (length digits))))

(defun follow-cursor (editor rows columns)
  "Scroll to keep the cursor in view, but only when the cursor, the text or
the view's size changed since it was last kept there, so the mouse wheel
can scroll away from the cursor."
  (let* ((buffer (current-buffer editor))
         (now (list buffer (buffer-lines buffer) (cursor buffer) (code-tick editor) rows columns)))
    (unless (equal now (code-followed editor))
      (keep-cursor-visible editor rows columns)
      (setf (code-followed editor) now))))

(defun keep-cursor-visible (editor rows columns)
  (let ((buffer (current-buffer editor)))
    (setf (code-top editor) (max (min (code-top editor) (buffer-line buffer))
                                 (- (buffer-line buffer) rows -1))
          (code-left editor) (max (min (code-left editor) (buffer-column buffer))
                                  (- (buffer-column buffer) columns -1)))))

;;; What the last evaluation wrote (item 187): Ctrl-Enter shows the value
;;; beside the form, and what the form printed, which goes to the console,
;;; is shown here as well, in a strip under the code, so a PRINT or a trace
;;; is seen without leaving the code. The strip takes its lines from the
;;; text's room, so it covers no code; it goes when the result's note goes
;;; (the next edit, undo, another file) and with Esc.

(defparameter *output-rows* 6 "The most lines of what an evaluation wrote that are shown under the code.")

(defun output-screen-lines (editor width)
  "What the last evaluation wrote as lines of runs that fit WIDTH pixels,
the newest *OUTPUT-ROWS* of them, and how many older ones are left out."
  (let* ((columns (max 10 (- (floor width (ui-cell-width *ui*)) 2)))
         (lines (loop for runs in (code-output editor)
                      append (word-wrap-runs runs columns)))
         (hidden (max 0 (- (length lines) *output-rows*))))
    (values (nthcdr hidden lines) hidden)))

(defun output-strip-height (editor width height)
  "The height of the strip under the code: a heading and the lines shown;
0 with nothing written, with the console beside the code, which shows the
same, or in a window too low to spare the lines."
  (let ((line (ui-line-height *ui*))
        (rows (length (output-screen-lines editor width))))
    (if (and (plusp rows) (>= height (* line (+ rows 6)))
             (not (beside-shown (editor-beside editor))))
        (+ 4 (* line (1+ rows)))
        0)))

(defun draw-output-strip (editor)
  "What the last evaluation wrote, between the code and the status row."
  (destructuring-bind (x y width height) (code-area editor)
    (let ((strip (output-strip-height editor width (- height (ui-line-height *ui*))))
          (line (ui-line-height *ui*))
          (cell (ui-cell-width *ui*)))
      (when (plusp strip)
        (let ((top (- (+ y height) strip)))
          (multiple-value-bind (lines hidden) (output-screen-lines editor width)
            (ui-fill-rect x top width strip :well)
            (ui-rect x top width strip :border)
            (with-ui-clip (x top width strip)
              (ui-text (if (plusp hidden) (msg :code-output-more hidden) (msg :code-output-title))
                       (+ x cell) (+ top 2) :color :dim)
              (loop for runs in lines
                    for row-y from (+ top 2 line) by line
                    do (ui-text-runs runs (+ x cell) row-y)))))))))

(defmethod layout-editor ((editor code-editor) x y width height)
  "The code in a panel, and in a wide window the game and the console beside it."
  (forget-panels editor)
  (let* ((gap (editor-gap))
         (beside (editor-beside editor))
         (taken (lay-out-beside beside editor x y width height))
         (wide (max 1 (- width gap gap taken))) (high (max 1 (- height gap gap))))
    (setf (editor-widgets editor) (and (plusp taken) (beside-widgets beside)))
    (add-panel editor (+ x gap) (+ y gap) wide high)
    (lay-out-code editor (+ x gap) (+ y gap) wide high)))

(defun lay-out-code (editor x y width height)
  "The file tabs, the text and what an evaluation wrote, in the code's panel."
  (setf (code-area editor) (list x y width height))
  (let* ((cell (ui-cell-width *ui*))
         (tabs (row-height))
         (buffer (shown-buffer editor))
         (gutter (* cell (gutter-columns buffer)))
         (strip (output-strip-height editor width (- height tabs))))
    (setf (text-rect editor)
          (list (+ x gutter) (+ y tabs 2) (max 1 (- width gutter cell)) (max 1 (- height tabs 4 strip))))))

(defun selection-columns (buffer n)
  "The selected columns of line N as (start end), or nil."
  (multiple-value-bind (start end) (region buffer)
    (when (and start (<= (car start) n (car end)))
      (list (if (= n (car start)) (cdr start) 0)
            (if (= n (car end)) (cdr end) (1+ (line-length buffer n)))))))

(defun line-start-states (buffer end)
  "The scan state (see SCAN-LISP) at the start of each of BUFFER's first END lines."
  (let ((states (make-array end)))
    (dotimes (n end states)
      (setf (aref states n) (line-scan-before (line-scan buffer n))))))

(defun draw-code-line (editor buffer n y)
  "Line N at Y, coloured as it reads after the lines above; the cursor's line has a lighter ground."
  (destructuring-bind (left top width height) (text-rect editor)
    (declare (ignore top height))
    (let* ((cell (ui-cell-width *ui*))
           (gutter (* cell (gutter-columns buffer)))
           (selected (selection-columns buffer n)))
      (when (and (= n (buffer-line buffer)) (null (region buffer)))
        (ui-fill-rect (- left gutter) y (+ width gutter) (ui-line-height *ui*) :control))
      (draw-line-number buffer n (- left gutter) y)
      (when selected
        (destructuring-bind (from to) selected
          (let* ((scroll (code-left editor))
                 (from (max 0 (- from scroll)))
                 (to (max 0 (- to scroll))))
            (ui-fill-rect (+ left (* cell from)) y (* cell (- to from)) (ui-line-height *ui*) :selection))))
      (draw-search-matches editor buffer n y)
      (ui-text-runs (runs-slice (line-runs buffer n) (code-left editor) (+ (code-left editor) (ceiling width cell)))
                    left y))))

(defun draw-search-matches (editor buffer n y)
  "While searching, a frame round every match in line N (item 142); the one
found is also selected."
  (let ((string (code-search editor)))
    (when string
      (let ((cell (ui-cell-width *ui*))
            (left (first (text-rect editor))))
        (dolist (column (line-matches (buffer-line-text buffer n) string))
          (ui-rect (+ left (* cell (- column (code-left editor)))) y
                   (* cell (length string)) (ui-line-height *ui*) :accent))))))

(defun visible-line-runs (text state scroll columns)
  "The coloured runs of line TEXT (starting in scan STATE) from column SCROLL, at most COLUMNS wide."
  (runs-slice (lisp-runs text state) scroll (+ scroll (max 0 columns))))

(defun draw-line-number (buffer n x y)
  "Line N's number in the gutter, brighter for the cursor's line; a line with a code hint gets a mark after it."
  (let ((hinted (line-hint buffer n))
        (width (- (gutter-columns buffer) 1)))
    (ui-text (format nil "~vD" width (1+ n)) x y :color (cond (hinted :warning)
                                                            ((= n (buffer-line buffer)) :text)
                                                            (t :dim)))
    (when hinted
      (let ((cell (ui-cell-width *ui*))
            (line (ui-line-height *ui*)))
        (ui-fill-rect (+ x (* cell width) 1) (+ y (floor line 4)) (max 2 (floor cell 3)) (floor line 2)
                      :warning)))))


(defun code-package-name ()
  "The package the code is read in, in lowercase."
  (if *cart*
      (string-downcase (cart-package-name (cart-name *cart*)))
      "clonsol-user"))

(defun problem-message (problem)
  (destructuring-bind (kind line column) problem
    (case kind
      (:extra-paren (msg :problem-extra-paren (1+ line)))
      (:open-paren (msg :problem-open-paren (1+ line) (1+ column)))
      (:open-string (msg :problem-open-string (1+ line) (1+ column)))
      (:open-comment (msg :problem-open-comment (1+ line) (1+ column))))))

(defun status-key (editor buffer)
  (list buffer (buffer-lines buffer) (code-tick editor) (cursor buffer)
        (code-search editor) (code-message editor) (code-hint editor)
        (file-naming editor) (file-menu-shown editor) (buffer-file buffer)))

(defmethod editor-status ((editor code-editor))
  "The status line, worked out once while the buffer, its tick and the
cursor stay the same: the shell asks for it to size the status row and to
draw it (item 130)."
  (let ((buffer (current-buffer editor)))
    (destructuring-bind (&optional key . text) (code-status-memo editor)
      (if (and key (equal key (status-key editor buffer)))
          text
          (let ((text (code-status editor buffer)))
            (setf (code-status-memo editor) (cons (status-key editor buffer) text))
            text)))))

(defmethod editor-help ((editor code-editor))
  "The code editor's keys, shown by F12 and the ? button; ? itself is typed."
  :code-help)

(defun code-status (editor buffer)
  (cond ((file-menu-shown editor) (msg :file-menu-status))
        ((file-naming editor) (or (file-naming-problem editor) (msg :file-naming-help)))
        ((code-search editor) (msg :search-prompt (code-search editor)))
        ((code-message editor))
        ((buffer-problem editor buffer) (problem-message (buffer-problem editor buffer)))
        ((cursor-line-hint buffer))
        ((code-hint editor))
        (t (msg :code-status (or (buffer-file buffer) (msg :scratch))
                (code-package-name)
                (1+ (buffer-line buffer)) (1+ (buffer-column buffer))))))

(defmethod draw-editor ((editor code-editor) x y width height)
  (declare (ignore x y width height))
  (draw-panels editor)
  (let ((buffer (shown-buffer editor))
        (line (ui-line-height *ui*)))
    (draw-code-tabs editor)
    (destructuring-bind (left top text-width text-height) (text-rect editor)
      (let* ((rows (max 1 (floor text-height line)))
            (cell (ui-cell-width *ui*))
            (columns (max 1 (floor text-width cell))))
        (declare (ignorable columns))
        (with-ui-clip ((first (code-area editor)) top (third (code-area editor)) text-height)
          (loop for n from (code-top editor) below (min (line-count buffer) (+ (code-top editor) rows))
                for row-y from top by line
                do (draw-code-line editor buffer n row-y))
          (draw-code-marks editor buffer rows)
          (let* ((column (- (buffer-column buffer) (code-left editor)))
                 (row (- (buffer-line buffer) (code-top editor)))
                 (cursor-x (+ left (* cell column)))
                 (cursor-y (+ top (* line row))))
            (ui-fill-rect cursor-x cursor-y 2 line
                          (if (eq (keys-of (editor-beside editor)) :code) :cursor :dim))))
        (draw-scroll-bar editor)))
    (draw-output-strip editor)
    (draw-beside (editor-beside editor))
    (when (file-menu-shown editor)
      (draw-widget (code-file-menu editor)))))

(register-editor :code (lambda () (make-instance 'code-editor)))

;;; The editor's side of the Lisp help in editor-lisp.lisp, which loads
;;; before it: the argument hint for the status line, the buffers as the
;;; cart has them, and replacing the text.

(defun code-buffers-now (editor)
  (sync-with-cart editor)
  (code-buffers editor))

(defun cursor-operator (editor buffer)
  "The operator of the form the cursor is in, if the package has it; worked
out again only when the buffer, its text or the cursor changes (item 145)."
  (let ((key (list buffer (buffer-lines buffer) (code-tick editor) (cursor buffer))))
    (destructuring-bind (&optional cached-key . operator) (code-operator-cache editor)
      (if (equal key cached-key)
          operator
          (let ((operator (unless (cursor-context buffer)
                            (operator-before (text-from buffer (form-start-line buffer (buffer-line buffer)))
                                             (code-package)))))
            (setf (code-operator-cache editor) (cons key operator))
            operator)))))

(defun code-hint (editor)
  "The argument list of the function whose form the cursor is in, or nil.
The hint itself is read from the live image each time, so a function just
defined shows."
  (symbol-hint (cursor-operator editor (current-buffer editor))))

(defun set-input-text (editor text)
  "Replace the current buffer's text with TEXT, as one undoable change (for tests and tools)."
  (edit editor (msg :change-type)
        (lambda (buffer) (select-all buffer) (insert-string buffer text) (set-cursor buffer 0 0))))

(defmethod editor-cancel ((editor code-editor))
  "Esc closes the file menu, leaves a file's name being typed (item 169),
ends a search (item 128), and takes away what the last evaluation wrote
with its result (item 187); in the console beside the code it goes back to
the code."
  (cond ((beside-escape (editor-beside editor)))
        ((file-menu-shown editor) (close-file-menu editor) t)
        ((file-naming editor) (setf (file-naming editor) nil) t)
        ((code-search editor) (setf (code-search editor) nil) t)
        ((code-output editor) (setf (code-note editor) nil) t)))
