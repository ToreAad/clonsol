(in-package #:clonsol.console)

;;; The console (design.md, "Console and streams"): a REPL on the UI layer.
;;; The model (input, history, evaluation; the scrollback is in
;;; scrollback.lisp) is pure Lisp and tested without a window; DRAW-CONSOLE
;;; draws it.

(defparameter *history-limit* 500 "Inputs kept in the history.")

;;; Editing the input.

(defun set-input (console text &optional (cursor (length text)))
  (setf (console-input console) text
        (console-cursor console) (max 0 (min cursor (length text)))
        (console-scroll console) 0
        (console-note console) nil)
  (request-redraw))

(defun insert-text (console text)
  (let ((input (console-input console)) (cursor (console-cursor console)))
    (set-input console (concatenate 'string (subseq input 0 cursor) text (subseq input cursor))
               (+ cursor (length text)))))

(defun delete-backward (console)
  (let ((input (console-input console)) (cursor (console-cursor console)))
    (when (plusp cursor)
      (set-input console (concatenate 'string (subseq input 0 (1- cursor)) (subseq input cursor))
                 (1- cursor)))))

(defun delete-forward (console)
  (let ((input (console-input console)) (cursor (console-cursor console)))
    (when (< cursor (length input))
      (set-input console (concatenate 'string (subseq input 0 cursor) (subseq input (1+ cursor)))
                 cursor))))

(defun move-cursor (console delta)
  (set-input console (console-input console) (+ (console-cursor console) delta)))

(defun input-text-lines (text)
  "The lines of TEXT; an empty text is one empty line."
  (or (uiop:split-string text :separator '(#\Newline)) (list "")))

(defun line-bounds (text cursor)
  "Start and end of the line of TEXT holding CURSOR."
  (values (let ((newline (position #\Newline text :end cursor :from-end t)))
            (if newline (1+ newline) 0))
          (or (position #\Newline text :start cursor) (length text))))

(defun move-to-line-edge (console edge)
  (multiple-value-bind (start end) (line-bounds (console-input console) (console-cursor console))
    (set-input console (console-input console) (if (eq edge :start) start end))))

(defun indentation-for (text)
  "Spaces to indent a new line after TEXT: two per open parenthesis."
  (let ((depth (scan-lisp text (constantly nil))))
    (make-string (* 2 (max 0 depth)) :initial-element #\Space)))

(defun newline-and-indent (console)
  (let ((before (subseq (console-input console) 0 (console-cursor console))))
    (insert-text console (format nil "~%~A" (indentation-for before)))))

;;; History.

(defun remember-input (console text)
  (let* ((history (console-history console))
         (count (length history))
         (last (and (plusp count) (aref history (1- count)))))
    (unless (equal text last)
      (when (>= (length history) *history-limit*)
        (replace history history :start2 1)
        (decf (fill-pointer history)))
      (vector-push-extend text history)))
  (setf (console-history-index console) nil))

(defun history-step (console delta)
  "Show the input DELTA steps back (-1) or forward (+1) in the history."
  (let* ((history (console-history console))
         (index (console-history-index console))
         (new (if index (+ index delta) (and (minusp delta) (1- (length history))))))
    (cond ((null new))
          ((< new 0))
          ((>= new (length history))
           (setf (console-history-index console) nil)
           (set-input console (console-stashed-input console)))
          (t
           (unless index (setf (console-stashed-input console) (console-input console)))
           (setf (console-history-index console) new)
           (show-history-entry console (aref history new) delta)))))

(defun show-history-entry (console text delta)
  "Put TEXT in the input: going back, the cursor ends its first line, so the
next Up steps on; going forward, it ends the text, so the next Down does."
  (set-input console text (if (minusp delta)
                              (or (position #\Newline text) (length text))
                              (length text))))

;;; Evaluation.

(defun prompt-string (console)
  "The prompt: the package, after the panel level when restart panels are open."
  (let ((name (package-name (console-package console))))
    (cond ((console-reading console) "")
          ((plusp *debug-level*) (format nil "[~D] ~(~A~)> " *debug-level* name))
          (t (format nil "~(~A~)> " name)))))

(defun echo-typed-line (console text)
  "A line typed for user code continues the line it asked on, as in a terminal."
  (setf (console-partial console)
        (append (reverse (lisp-runs text)) (console-partial console)))
  (finish-partial-line console))

(defun echo-input (console text)
  "Copy the prompt and TEXT into the scrollback, as typed."
  (when (console-reading console)
    (return-from echo-input (echo-typed-line console text)))
  (console-fresh-line console)
  (let* ((prompt (prompt-string console))
         (indent (make-string (length prompt) :initial-element #\Space)))
    (loop for runs in (lisp-lines-runs (input-text-lines text))
          for first = t then nil
          do (add-line console (cons (list (if first prompt indent) :dim) runs)))))

(defun set-repl-variables (form values)
  (shiftf +++ ++ + form)
  (shiftf /// // / values)
  (shiftf *** ** * (first values)))

(defun print-values (console values)
  (if values
      (dolist (value values)
        (console-say console :accent "~S" value))
      (console-say console :dim "~A" (msg :no-values))))

(defun eval-form (console form)
  "Evaluate FORM in the console's package and print its values."
  (let ((*package* (console-package console)))
    (let ((values (multiple-value-list (eval-in-selected-frame form))))
      (setf (console-package console) *package*)
      (set-repl-variables form values)
      (console-fresh-line console)
      (print-values console values))))

(defvar *console-definitions* (make-hash-table)
  "The text of each DEFUN, DEFMACRO, DEFVAR and DEFPARAMETER typed in the console, by name, for ED.")

(defun note-definition (form text)
  (when (and (consp form) (member (first form) '(defun defmacro defvar defparameter))
             (consp (rest form)) (symbolp (second form)))
    (setf (gethash (second form) *console-definitions*) (string-trim '(#\Space #\Newline #\Tab) text))))

(defun read-forms (console text)
  "The forms in TEXT, read in the console's package; definitions are remembered for ED."
  (let ((*package* (console-package console))
        (*read-eval* t))
    (with-input-from-string (in text)
      (loop for start = (file-position in)
            for form = (read in nil in)
            until (eq form in)
            do (note-definition form (subseq text start (file-position in)))
            collect form))))

(defun cart-opened-hook (console cart-before)
  "If the evaluation opened another cart, work in its package from now on."
  (when (and *cart* (not (eq *cart* cart-before)))
    (setf (console-package console) (ensure-cart-package (cart-name *cart*)))))

(defun evaluate-input (console text)
  "Read and evaluate every form in TEXT, printing values and output, and
after them what the compiler noted (item 133). An error opens the restart
panel; its abort gives up the rest of the input."
  (let ((cart-before *cart*))
    (with-console-io ((console-io console))
      (say-compiler-notes
       (nth-value 1 (call-noting-compiler
                     (lambda ()
                       (with-compilation-unit (:policy *cart-policy* :override t)
                         (block evaluation
                           (dolist (form (with-eval-restarts (evaluation)
                                           (with-debugger (read-forms console text))))
                             (with-eval-restarts (evaluation)
                               (with-debugger (eval-form console form)))))))))))
    (cart-opened-hook console cart-before)
    (ignore-errors (check-unsaved))     ; the input may have changed the cart's data
    (console-fresh-line console)
    (start-pending-dribble console)))

(defun start-pending-dribble (console)
  "Start a recording DRIBBLE asked for, now that its own evaluation has printed what it prints."
  (let ((stream (console-dribble-next console)))
    (when stream
      (setf (console-dribble console) stream
            (console-dribble-next console) nil))))

(defun submit-input (console)
  "Enter: a line for code that is reading, or forms to evaluate."
  (let ((text (console-input console)))
    (cond ((console-reading console)
           (echo-input console text)
           (setf (console-typed-line console) text)
           (set-input console ""))
          ((input-complete-p text)
           (echo-input console text)
           (remember-input console text)
           (set-input console "")
           (evaluate-input console text))
          ((string= "" (string-trim '(#\Space #\Newline) text))
           (echo-input console text)
           (set-input console ""))
          (t (newline-and-indent console)))))

;;; Reading a typed line for user code (read, read-line, y-or-n-p).

(defun console-read-line (console)
  "A line typed into the console, waiting for it; nil if none will come."
  (let ((source (console-line-source console)))
    (cond (source
           (let ((line (funcall source)))
             (when line
               (let ((*print-pretty* nil))
                 (setf (console-reading console) t)
                 (unwind-protect (echo-input console line)
                   (setf (console-reading console) nil))))
             line))
          (*platform* (wait-for-typed-line console))
          (t nil))))

(defun wait-for-typed-line (console)
  "Run frames like the frame loop's (NESTED-FRAMES) that show the console,
over a running game too, until a line is typed; nil if the window closes.
Esc opens the restart panel. The time waited is the user's, so the callback
is not reported as slow."
  (setf (console-reading console) t (console-typed-line console) nil)
  (incf *panels-opened*)
  (let ((*tab* :console))
    (request-redraw)
    (unwind-protect
         (nested-frames (lambda () (read-keys console))
                        (lambda () (console-typed-line console)))
      (setf (console-reading console) nil)
      (request-redraw))))

(defun console-waiting-p ()
  "True while code waits for a line typed into the console: it is shown then,
over a running game too."
  (and *console* (console-reading *console*)))

(defun read-keys (console)
  "This frame's keys while code waits for a typed line: Esc stops the code
there, in the restart panel (or goes back to the panel's choices when a
restart asked for the line); the rest go to the console."
  (let ((events (take-key-events)))
    (when (find-if #'fresh-escape-p events)
      (if *escape-ends-read*
          (funcall *escape-ends-read*)
          (interrupt-read)))
    (handle-console-keys console :events (remove :escape events :key #'key-event-key))))

(defun fresh-escape-p (event)
  (and (eq (key-event-key event) :escape) (not (key-event-repeat event))))

(defun interrupt-read ()
  "Open the restart panel for code waiting for a typed line; «Fortsett å
kjøre» goes on waiting."
  (when (our-debugger-p)
    (with-simple-restart (continue (msg :restart-continue))
      (invoke-debugger (make-condition 'user-interrupt :where :read)))
    (beat)
    (request-redraw)))

;;; Keys.

(defun scroll-console (console rows)
  (setf (console-scroll console) (max 0 (+ (console-scroll console) rows)))
  (request-redraw))

(defun up-or-down (console delta)
  "Up and Down move between the input's lines; on its first line Up, and on
its last line Down, step through the history."
  (unless (move-cursor-line console delta)
    (history-step console delta)))

(defun move-cursor-line (console delta)
  "Move the cursor DELTA lines in the input; false if there is no such line."
  (let ((text (console-input console)) (cursor (console-cursor console)))
    (multiple-value-bind (start) (line-bounds text cursor)
      (let* ((column (- cursor start))
             (target (if (minusp delta)
                         (and (plusp start) (line-bounds text (1- start)))
                         (let ((end (nth-value 1 (line-bounds text cursor))))
                           (and (< end (length text)) (1+ end))))))
        (when target
          (let ((target-end (nth-value 1 (line-bounds text target))))
            (set-input console text (min target-end (+ target column)))
            t))))))

(defparameter *console-keys*
  '((:return . submit-input) (:keypad-enter . submit-input)
    (:backspace . delete-backward) (:delete . delete-forward)
    (:left . cursor-left) (:right . cursor-right)
    (:home . cursor-home) (:end . cursor-end)
    (:up . cursor-up) (:down . cursor-down)
    (:pageup . page-up) (:pagedown . page-down)
    (:tab . complete-input))
  "Keys the console answers to, and the function each calls with the console.")

(defun input-prefix (console)
  "The part of a symbol just before the cursor in the input, or nil if there
is none or the cursor is inside a string."
  (let* ((before (subseq (console-input console) 0 (console-cursor console)))
         (start (position-if-not #'symbol-chars-p before :from-end t))
         (prefix (subseq before (if start (1+ start) 0))))
    (unless (or (string= prefix "") (nth-value 1 (scan-lisp before (constantly nil))))
      prefix)))

(defun complete-input (console)
  "Tab and Ctrl-Space: complete the symbol before the cursor from what the
console's package can see; several matches are listed on the hint line."
  (let* ((prefix (input-prefix console))
         (names (and prefix (completions prefix (console-package console)))))
    (cond (names
           (let ((common (common-prefix names)))
             (insert-text console (subseq common (min (length common) (length prefix))))
             (setf (console-note console) (and (rest names) (completion-list names)))))
          (prefix (setf (console-note console) (msg :no-completions prefix))))
    (request-redraw)))

(defun cursor-left (console) (move-cursor console -1))
(defun cursor-right (console) (move-cursor console 1))
(defun cursor-home (console) (move-to-line-edge console :start))
(defun cursor-end (console) (move-to-line-edge console :end))
(defun cursor-up (console) (up-or-down console -1))
(defun cursor-down (console) (up-or-down console 1))
(defun page-up (console) (scroll-console console 10))
(defun page-down (console) (scroll-console console -10))

(defparameter *console-chords*
  '(((:ctrl :space) . complete-input) ((:ctrl :v) . paste-input) ((:ctrl :l) . clear-console))
  "Ctrl chords the console answers to, and the function each calls with the console.")

(defun paste-input (console)
  "Ctrl-V: the clipboard's text into the input at the cursor, tabs as spaces
and Windows line ends as newlines (item 081)."
  (insert-text console (plain-code-text (clipboard-text))))

(defun clear-console (console)
  "Ctrl-L: empty the scrollback; the input stays."
  (setf (fill-pointer (console-lines console)) 0
        (console-scroll console) 0)
  (request-redraw))

(defun console-key (console event)
  "Act on the key EVENT; return true if the console used it."
  (let ((command (or (cdr (assoc-if (lambda (chord) (chord-p event chord)) *console-chords*))
                     (and (not (intersection '(:ctrl :alt :gui) (key-event-modifiers event)))
                          (cdr (assoc (key-event-key event) *console-keys*))))))
    (when command
      (funcall command console)
      t)))

(defun console-event (console event)
  "Typed text or a key for the console; true if the console used it."
  (let ((text (key-event-text event)))
    (if text
        (progn (insert-text console text) t)
        (console-key console event))))

(defun handle-console-keys (console &key (events (take-key-events)))
  "Give the console this frame's key and text EVENTS, in order; return the ones it did not use."
  (take-text)
  (prog1 (remove-if (lambda (event) (console-event console event)) events)
    (let ((wheel (mouse-wheel)))
      (unless (zerop wheel) (scroll-console console (* 3 wheel))))))

;;; Starting.

(defun make-greeting-console (&key first-start)
  "A console with the greeting in its scrollback, and a welcome the first time clonsol starts."
  (let ((console (make-console)))
    (console-say console :accent "~A" (msg :welcome-title *version*))
    (when first-start
      (console-say console :ok "~A" (msg :welcome-first-start)))
    (console-say console :text "~A" (msg :console-hello))
    (console-say console :dim "~A" (if *slynk-port*
                                       (msg :welcome-line-2 *slynk-port*)
                                       (msg :welcome-no-slynk)))
    console))
