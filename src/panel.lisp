(in-package #:clonsol.app)

;;; The restart panel's input, its loop and its drawing (design.md, "Error
;;; model"). The panel itself, the debugger hook and the restarts are in
;;; debugger.lisp; this file comes after the editors, whose tabs the panel
;;; shows below it.

;;; The panel's own input loop: the game stays paused, the console works.

(defun select-item (panel delta)
  (setf (panel-selected panel)
        (mod (+ (panel-selected panel) delta) (max 1 (panel-items panel))))
  (request-redraw))

(defun activate-item (panel index)
  "Choose restart INDEX, open or close the locals of a frame, or inspect a local."
  (destructuring-bind (&optional kind i j) (panel-item panel index)
    (case kind
      (:restart (setf (panel-choice panel) (nth i (panel-restarts panel))))
      (:frame (setf (panel-expanded panel)
                    (if (member i (panel-expanded panel))
                        (remove i (panel-expanded panel))
                        (cons i (panel-expanded panel))))
              (setf (panel-selected panel) (item-index panel (list :frame i))))
      (:local (inspect-local panel i j))
      (:more (setf (panel-all-frames panel) (not (panel-all-frames panel))
                   (panel-expanded panel) (if (panel-all-frames panel)
                                              (panel-expanded panel)
                                              (intersection (panel-expanded panel)
                                                            (shown-frame-indices panel)))
                   (panel-selected panel) (item-index panel (list :more)))))
    (request-redraw)))

(defun inspect-local (panel i j)
  "Open the inspector on local J of frame I; say so when its value is gone."
  (let ((value (cdr (nth j (shown-locals (nth i (panel-frames panel)))))))
    (if (eq value *unavailable-value*)
        (setf (panel-note panel) (msg :local-unavailable))
        (inspect-value value))))

(defun restart-selected-call (panel)
  "Choose to run the selected call again; say why not when it cannot be."
  (let* ((frame (panel-target-frame panel))
         (problem (frame-restart-problem frame)))
    (if problem
        (setf (panel-note panel) (msg problem))
        (setf (panel-choice panel) (lambda () (call-frame-again frame))))
    (request-redraw)))

(defun focus-below (panel)
  "Give the keyboard to the tab below the panel."
  (setf (panel-focus panel) :console)
  (request-redraw))

(defun focus-panel (panel)
  (setf (panel-focus panel) :panel)
  (request-redraw))

(defun panel-key (panel event)
  "Act on a key while the panel has the keyboard. F1 to F7 show their tab
below the panel and move the keyboard there: F1 the console, which
evaluates where the selected call is (item 189)."
  (let* ((key (key-event-key event))
         (digit (digit-key key)))
    (setf (panel-note panel) nil)
    (cond ((and digit (< 0 digit (1+ (panel-restart-count panel))))
           (activate-item panel (1- digit)))
          ((eq key :up) (select-item panel -1))
          ((eq key :down) (select-item panel 1))
          ((member key '(:return :keypad-enter)) (activate-item panel (panel-selected panel)))
          ((eq key :escape) (setf (panel-choice panel) (fallback-restart panel)))
          ((eq key :g) (go-to-frame-source panel))
          ((eq key :r) (restart-selected-call panel))
          ((eq key :tab) (focus-below panel))
          ((tab-for-key event) (show-tab (tab-for-key event)) (focus-below panel)))))

(defun panel-console-key (panel event)
  "Act on a key while the tab below has the keyboard. Esc first closes what
is open there (a search, the key help, what an evaluation wrote), as it does
without the panel; an Esc nothing used, and Tab in the console, go back to
the panel. Ctrl-S saves, as everywhere."
  (cond ((eq (key-event-key event) :escape)
         (unless (shell-escape) (focus-panel panel)))
        ((and (eq (key-event-key event) :tab) (eq *tab* :console))
         (focus-panel panel))
        ((chord-p event '(:ctrl :s)) (save-key))
        (t (shell-keys (list event)))))

(defun show-frame-definition (frame)
  "Show where FRAME's function is defined in the cart's code; true if it is."
  (let ((symbol (function-name-symbol (frame-info-call frame))))
    (and symbol (symbolp symbol) (user-frame-p frame)
         (show-definition (string-downcase (symbol-name symbol))))))

(defun go-to-frame-source (panel)
  "Show the selected frame's code in the code editor, below the panel, and
move the keyboard there: the line of the call, as the file the code was
loaded from has it; for code evaluated since, from the editor or the
console, which has no file, where the function is defined (item 189). Say so
when the cart's code has neither."
  (let ((frame (or (selected-frame panel) (find-if #'user-frame-p (panel-frames panel)))))
    (if (and frame
             (or (and (frame-info-file frame)
                      (show-source (frame-info-file frame) (frame-info-line frame)))
                 (show-frame-definition frame)))
        (focus-below panel)
        (setf (panel-note panel) (msg :no-frame-source)))
    (request-redraw)))

(defun panel-click (panel)
  "A click on a restart chooses it and one on a frame opens it; anywhere else
on the panel gives the panel the keyboard."
  (let ((down (mouse-button 1)))
    (when (and down (not (panel-mouse-was-down panel)))
      (let* ((y (in-window-y *input*))
             (row (find-if (lambda (row) (<= (first row) y (second row))) (panel-rows panel))))
        (setf (panel-focus panel) :panel)
        (when row
          (let ((index (item-index panel (third row))))
            (setf (panel-selected panel) index)
            (activate-item panel index)))
        (request-redraw)))
    (setf (panel-mouse-was-down panel) down)))

(defun below-panel-p (panel y)
  "True if window row Y is in the tab below PANEL, as last drawn."
  (let ((bottom (panel-bottom panel)))
    (and bottom (>= y bottom))))

(defun panel-mouse (panel)
  "This frame's pointer (item 189). A press on the panel is the panel's; one
below it gives the tab there the keyboard and is that tab's, with the drags
and the release that follow, wherever the pointer then is. With no button
down the tab below gets the pointer and the wheel, so the code scrolls and
tooltips show as they do without the panel."
  (let* ((down (some #'mouse-button '(1 2 3)))
         (was-down (panel-pointer-down panel))
         (below (below-panel-p panel (in-window-y *input*))))
    (when (and down (not was-down))
      (setf (panel-press-below panel) below)
      (when below (focus-below panel)))
    (setf (panel-pointer-down panel) down)
    (cond ((and (or down was-down) (not (panel-press-below panel)))
           (panel-click panel)
           (mouse-taken-elsewhere))
          (t (shell-mouse :bar nil)))))

(defun panel-event (panel event)
  "Typed text goes to the tab below when it has the keyboard; keys to
whichever has it. Esc held down counts once: its repeats would go on from
the tab to the panel and there stop the game (as item 058)."
  (let ((text (key-event-text event))
        (below (and *console* (eq (panel-focus panel) :console))))
    (cond ((and text below) (shell-keys (list event)))
          (text nil)
          ((and (eq (key-event-key event) :escape) (key-event-repeat event)) nil)
          (below (panel-console-key panel event))
          (t (panel-key panel event)))))

(defun handle-panel-input (panel)
  "A frame's keys and pointer for PANEL and the tab below it, which is kept
up as the shell keeps it (HANDLE-SHELL-INPUT): laid out where it is drawn,
its notice taken away in time, and its editor updated, so the code follows
its cursor (item 189)."
  (expire-notice)
  (when (panel-bottom panel) (layout-tab (panel-bottom panel)))
  (dolist (event (remove-if #'global-size-key (take-key-events)))
    (panel-event panel event))
  (when *ui*
    (panel-mouse panel)
    (unless (eq *tab* :console)
      (editor-update (tab-editor *tab*)))))

(defun global-size-key (event)
  "Ctrl-+ and Ctrl-- work everywhere."
  (let ((step (font-size-step event)))
    (when (and step *ui*)
      (set-ui-font-size (+ (ui-size *ui*) step))
      t)))

(defun panel-loop (panel)
  "Keep drawing the panel and the console until a restart is chosen. The
rounds are frames like the frame loop's (NESTED-FRAMES in loop.lisp), with
the panel's input in place of the game; a closed window chooses the fallback."
  (or (nested-frames (lambda () (handle-panel-input panel))
                     (lambda () (panel-choice panel)))
      (fallback-restart panel)))

(setf *panel-loop-function* 'panel-loop)

;;; Drawing: the panel at the top, the console below it.

(defmacro with-user-printing (() &body body)
  "Print in BODY as the user wrote: the names of the user's own package
without the package and in lowercase (item 132); other packages keep theirs."
  `(let ((*package* (user-package)) (*print-case* :downcase))
     ,@body))

(defun user-condition-text (condition)
  "CONDITION's own text, printed as the user wrote: SBCL's reports name some
symbols with their package whatever the current package, so the user's own
package is taken out of the text as well."
  (let ((text (with-user-printing () (condition-text condition)))
        (package (string-downcase (package-name (user-package)))))
    (dolist (prefix (list (format nil "~A::" package) (format nil "~A:" package)) text)
      (setf text (replace-all text prefix "")))))

(defun replace-all (text old new)
  "TEXT with every OLD replaced by NEW."
  (with-output-to-string (out)
    (loop with start = 0
          for at = (search old text :start2 start)
          do (write-string text out :start start :end (or at (length text)))
             (if at
                 (progn (write-string new out) (setf start (+ at (length old))))
                 (return)))))

(defun short-value (value)
  (let ((*print-length* 6) (*print-level* 3) (*print-circle* t) (*print-lines* 1))
    (or (ignore-errors (with-user-printing () (prin1-to-string value))) "?")))

(defun frame-call-name (frame condition)
  "The name FRAME's call is shown with: the function's name as the user
writes it; for SBCL's stand-in for a function that is not defined, its name."
  (let ((call (frame-info-call frame)))
    (cond ((and (stringp call) (typep condition 'undefined-function))
           (short-value (cell-error-name condition)))
          ((and call (not (stringp call))) (short-value call))
          (t (frame-info-name frame)))))

(defun frame-line (frame expanded &optional condition)
  (format nil " ~A (~A~{ ~A~})" (if expanded "▾" "▸") (frame-call-name frame condition)
          (mapcar #'short-value (frame-info-args frame))))

(defun local-text (value)
  (if (eq value *unavailable-value*) (msg :local-unavailable-short) (short-value value)))

(defun local-lines (frame i)
  "The lines of FRAME's locals (frame number I), each an item, and how many more there are."
  (let ((more (- (length (frame-info-locals frame)) *panel-locals*)))
    (append
     (loop for (name . value) in (shown-locals frame)
           for j from 0
           collect (list (format nil "      ~(~A~) = ~A" name (local-text value)) :dim (list :local i j)))
     (and (plusp more) (list (list (format nil "      ~A" (msg :locals-more more)) :dim))))))

(defun wrapped-lines (text role columns)
  "TEXT as panel lines of ROLE, split at its newlines and wrapped at word
boundaries to COLUMNS (item 131)."
  (loop for line in (text-lines text)
        append (loop for (start . end) in (word-breaks line (max 10 columns))
                     collect (list (subseq line start end) role))))

(defun restart-lines (panel condition)
  "A line for each restart, numbered; clonsol's own first, then the
condition's own under a heading of their own."
  (let ((own (panel-own-restart-count panel)))
    (loop for restart in (panel-restarts panel)
          for i from 0
          when (and (= i own) (plusp own))
            collect (list (msg :panel-more-restarts) :dim)
          collect (list (format nil " ~D  ~A" (1+ i) (restart-label restart condition))
                        :accent (list :restart i)))))

(defun frame-lines (panel condition)
  "The lines of the calls shown, the locals of the open ones, and the line
that shows or hides the rest."
  (append
   (loop for i in (shown-frame-indices panel)
         for frame = (nth i (panel-frames panel))
         for expanded = (member i (panel-expanded panel))
         collect (list (frame-line frame expanded condition) :text (list :frame i))
         when expanded append (local-lines frame i))
   (cond ((panel-all-frames panel)
          (list (list (format nil " ~A" (msg :panel-hide-frames)) :dim (list :more))))
         ((plusp (hidden-frame-count panel))
          (list (list (format nil " ~A" (msg :panel-more-frames (hidden-frame-count panel)))
                      :dim (list :more)))))))

(defun panel-lines (panel &optional (columns most-positive-fixnum))
  "The panel's lines, each (text role &optional item). The explanation, the
condition's own text and the note are wrapped to COLUMNS; the restarts and
calls are one line each."
  (let ((condition (panel-condition panel)))
    (append
     (list (list (format nil "[~D] ~A" (panel-level panel) (msg :panel-title)) :error))
     (let ((explanation (with-user-printing ()
                          (condition-explanation condition (panel-frames panel)))))
       (and explanation (wrapped-lines explanation :warning columns)))
     (wrapped-lines (user-condition-text condition) :text columns)
     (and (panel-note panel) (wrapped-lines (panel-note panel) :warning columns))
     (list (list "" :text) (list (msg :panel-restarts) :dim))
     (restart-lines panel condition)
     (list (list "" :text) (list (msg :panel-frames) :dim))
     (frame-lines panel condition))))

(defparameter *restart-labels*
  '((struct-redefinition (continue . :restart-new-struct)
                         (sb-kernel::recklessly-continue . :restart-reckless-struct))
    (undefined-function (continue . :restart-retry-call)
                        (use-value . :restart-use-function))
    (unbound-variable (continue . :restart-retry-variable)
                      (store-value . :restart-store-value))
    (t (use-value . :restart-use-value)
       (store-value . :restart-store-value)
       (sb-kernel::return-value . :restart-return-value)
       (sb-kernel::return-nothing . :restart-return-nothing)))
  "For conditions of each type, Norwegian labels of the restarts SBCL offers.
A label's message gets the name the condition is about, if it has one.")

(defun restart-label (restart &optional condition)
  "The text that describes RESTART in the panel for CONDITION: clonsol's own
report, a Norwegian label for one SBCL offers, or the restart's own report."
  (let ((key (and condition (not (own-restart-p restart))
                  (loop for (type . labels) in *restart-labels*
                        for label = (and (typep condition type)
                                         (cdr (assoc (restart-name restart) labels)))
                        when label return label))))
    (if key
        (msg key (with-user-printing ()
                   (or (ignore-errors (princ-to-string (cell-error-name condition))) "")))
        (or (ignore-errors (princ-to-string restart))
            (string (restart-name restart))))))

(defun draw-panel-line (panel line y columns)
  "Draw one panel LINE at Y; remember where items are for the mouse."
  (destructuring-bind (text role &optional item) line
    (let ((height (ui-line-height *ui*)))
      (when item
        (push (list y (+ y height -1) item) (panel-rows panel))
        (when (and (eq (panel-focus panel) :panel)
                   (= (item-index panel item) (panel-selected panel)))
          (ui-fill-rect 0 y (ui-width *ui*) height :selection)))
      (ui-text (truncate-text text columns) 0 y :color role))))

(defun panel-first-line (panel lines room)
  "The first of LINES to show in ROOM rows: the top, or further down when the
selected item would not show (open frames can have many locals)."
  (let ((selected (position-if (lambda (line)
                                 (let ((item (third line)))
                                   (and item (= (item-index panel item) (panel-selected panel)))))
                               lines)))
    (if (or (null selected) (< selected room))
        0
        (max 0 (min (- (length lines) room) (- selected (floor room 2)))))))

(defun panel-help-key (panel)
  "The message key of the key help PANEL shows in its last rows: the panel's
own keys, or those of what is below it while that has the keyboard."
  (cond ((eq (panel-focus panel) :panel) :panel-help-panel)
        ((console-waiting-p) :panel-help-value)
        ((eq *tab* :console) :panel-help-console)
        ((eq *tab* :code) :panel-help-code)
        (t :panel-help-editor)))

(defun draw-panel (panel)
  "Draw PANEL at the top of the UI; return the height it took. The key help,
wrapped, is always the last rows."
  (let* ((height (ui-line-height *ui*))
         (columns (ui-columns))
         (help (wrapped-lines (msg (panel-help-key panel)) :dim columns))
         (lines (append (panel-lines panel columns) (list (list "" :text))))
         (rows (ui-rows))
         (room (max (+ 3 (length help)) (floor rows 5/3)))
         (body (min (length lines) (- room (length help))))
         (first (panel-first-line panel lines body))
         (bottom (* height (+ body (length help)))))
    (setf (panel-rows panel) '())
    (ui-fill-rect 0 0 (ui-width *ui*) bottom :panel)
    (loop for line in (nthcdr first lines)
          for row below body
          do (draw-panel-line panel line (* row height) columns))
    (loop for line in help
          for row from body
          do (draw-panel-line panel line (* row height) columns))
    (ui-fill-rect 0 bottom (ui-width *ui*) 2 :error)
    (+ bottom 2)))

(defun draw-panel-screen (panel)
  "The panel, and below it the current tab as the shell shows it, without the
tab bar: the console or an editor, with its status row (item 189). The
pointer is drawn as in the shell, so it shows where a press will land; not
while a restart waits for a typed value, when only the keys are read."
  (ui-clear :background)
  (let ((top (draw-panel panel)))
    (setf (panel-bottom panel) top)
    (when (or *console* (not (eq *tab* :console)))
      (draw-tab top)))
  (unless (console-waiting-p)
    (draw-hover-tooltip)
    (draw-mouse-cursor)))
