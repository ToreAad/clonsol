(in-package #:clonsol.console)

;;; The restart panel (design.md, "Error model"). An error that reaches
;;; the debugger in a cart callback or a console evaluation opens a panel
;;; inside the dynamic extent of the error: every restart is still live, the
;;; console still works, and choosing a restart continues from there.

(defvar *errors-to-sly* nil
  "When true and Emacs/SLY is connected, errors go to SLY's debugger instead of the panel.")

(defvar *debug-level* 0 "How many restart panels are open.")

(defparameter *max-debug-level* 8)
(defparameter *panel-frames* 40
  "Backtrace frames kept. The panel shows the user's own calls among them and
folds the rest into one line (item 132).")
(defparameter *panel-locals* 12 "Local variables shown per frame.")

(defvar *panels-opened* 0
  "How many times an error has reached the debugger hook, or code has waited
for a typed line; a callback that did either waited for the user, so its time
is not reported as slow.")

(defvar *panel-chooser* nil
  "For tests: a function given the panel that returns the restart to choose.")

(defstruct panel
  condition
  (restarts '())
  (frames '())
  (level 1)
  (selected 0)                ; restart (0..n-1) or frame (n..) under the keyboard
  (expanded '())              ; frame numbers showing their locals
  (choice nil)                ; the restart chosen
  (focus :panel)              ; :panel, or :console for the tab below (the console or an editor), takes the keys
  (rows '())                  ; (top bottom item) for mouse clicks, item = (:restart n) or (:frame n)
  (note nil)                  ; a Norwegian line about the last action, shown under the error
  (all-frames nil)            ; true: every call is shown, not only the user's own
  (mouse-was-down nil)
  (bottom nil)                ; the window row under the panel, where the tab below begins; nil until drawn
  (pointer-down nil)          ; a mouse button was down last frame
  (press-below nil))          ; the press under way began in the tab below, which gets its drags and release

(defvar *panel* nil "The innermost open panel.")

(defvar *panel-loop-function* nil
  "The function that shows a panel and returns the restart the user chose:
PANEL-LOOP, once panel.lisp is loaded (item 110). It loads after the editors
it shows, so the debugger cannot call it by name.")

;;; The items of a panel the keyboard can select: restarts, frames, locals.

(defun panel-restart-count (panel) (length (panel-restarts panel)))

(defun shown-locals (frame)
  "The locals of FRAME the panel shows."
  (let ((locals (frame-info-locals frame)))
    (subseq locals 0 (min *panel-locals* (length locals)))))

(defun failed-call-index (frames)
  "The index in FRAMES of the call that failed: the one the user's innermost
call made, or the innermost of all when the user's code is not on the stack."
  (let ((user (position-if #'user-frame-p frames)))
    (if (and user (plusp user)) (1- user) 0)))

(defun shown-frame-indices (panel)
  "The numbers of the frames PANEL lists: all of them once opened, else the
calls of the user's own functions and the call that failed."
  (let ((frames (panel-frames panel)))
    (if (panel-all-frames panel)
        (loop for i below (length frames) collect i)
        (let ((failed (failed-call-index frames)))
          (loop for frame in frames
                for i from 0
                when (or (= i failed) (user-frame-p frame)) collect i)))))

(defun hidden-frame-count (panel)
  "How many of PANEL's frames are folded away."
  (- (length (panel-frames panel)) (length (shown-frame-indices panel))))

(defun panel-item-list (panel)
  "Every item the keyboard can select, in order: (:restart i), the frames
shown as (:frame i) with (:local i j) under an open one, and (:more) for the
line that shows or hides clonsol's own calls."
  (append (loop for i below (panel-restart-count panel) collect (list :restart i))
          (loop for i in (shown-frame-indices panel)
                for frame = (nth i (panel-frames panel))
                collect (list :frame i)
                when (member i (panel-expanded panel))
                  append (loop for j below (length (shown-locals frame))
                               collect (list :local i j)))
          (and (or (panel-all-frames panel) (plusp (hidden-frame-count panel)))
               (list (list :more)))))

(defun panel-items (panel)
  (length (panel-item-list panel)))

(defun panel-item (panel index)
  (nth index (panel-item-list panel)))

(defun item-index (panel item)
  (or (position item (panel-item-list panel) :test #'equal) -1))

(defun selected-frame (panel)
  "The frame selected in PANEL, or whose local is selected; nil for a restart."
  (destructuring-bind (&optional kind i j) (panel-item panel (panel-selected panel))
    (declare (ignore j))
    (and (member kind '(:frame :local)) (nth i (panel-frames panel)))))

;;; Restarts that clonsol establishes, with Norwegian labels.

(defun struct-redefinition-p (condition)
  "True for SBCL's error when a DEFSTRUCT changes a structure's slots."
  (and (typep condition 'simple-error)
       (equal (ignore-errors (first (simple-condition-format-arguments condition)))
              'structure-object)
       (search "incompatibly" (or (ignore-errors (simple-condition-format-control condition)) ""))))

(deftype struct-redefinition ()
  '(and simple-error (satisfies struct-redefinition-p)))

(defmacro with-cart-restarts (() &body body)
  "Run BODY (a call of a cart callback) with retry, skip-frame and
stop-cart restarts; return :skip or :stop if those were chosen."
  (let ((block (gensym "CALLBACK")))
    `(block ,block
       (loop
         (restart-case (return-from ,block (progn ,@body))
           (retry ()
             :report (lambda (stream) (write-string (msg :restart-retry) stream))
             nil)
           (skip-frame ()
             :report (lambda (stream) (write-string (msg :restart-skip-frame) stream))
             (return-from ,block :skip))
           (restart-game ()
             :report (lambda (stream) (write-string (msg :restart-restart-game) stream))
             :test restart-game-helps-p
             (stop-game)
             (send-to-main-thread #'reset-cart)
             (return-from ,block :stop))
           (stop-cart ()
             :report (lambda (stream) (write-string (msg :restart-stop-cart) stream))
             (stop-game)
             (return-from ,block :stop)))
         (setf *last-error* nil)))))

(defmacro with-eval-restarts ((block) &body body)
  "Run BODY (one console evaluation) with retry and abort restarts; abort
leaves BLOCK, giving up the rest of the input."
  (let ((loop-block (gensym "EVAL")))
    `(block ,loop-block
       (loop
         (restart-case (return-from ,loop-block (progn ,@body))
           (retry ()
             :report (lambda (stream) (write-string (msg :restart-retry-form) stream))
             nil)
           (restart-game ()
             :report (lambda (stream) (write-string (msg :restart-restart-game) stream))
             :test restart-game-helps-p
             (send-to-main-thread #'reset-cart)
             (return-from ,block :abort))
           (abort ()
             :report (lambda (stream) (write-string (msg :restart-abort) stream))
             (return-from ,block :abort)))))))

(defun call-with-debugger (thunk)
  "Call THUNK so that errors it does not handle itself open the panel right
where they happened, before any handler further out sees them. Running out
of stack or heap is different: the stack is unwound to here first (SBCL
needs that to protect the stack again), then the panel opens."
  (let ((sb-ext:*invoke-debugger-hook* 'clonsol-debugger-hook))
    (let ((exhausted
            (block guard
              (handler-bind ((storage-condition (lambda (condition)
                                                 (return-from guard condition)))
                             (error #'invoke-debugger))
                (return-from call-with-debugger (funcall thunk))))))
      (invoke-debugger exhausted))))

(defmacro with-debugger (&body body)
  "Run BODY with the restart panel for its errors (see CALL-WITH-DEBUGGER).
Use it inside the restarts the panel should offer."
  `(call-with-debugger (lambda () ,@body)))

;;; The backtrace.

(defun frame-name (call)
  (let ((*print-length* 5) (*print-level* 3))
    (prin1-to-string (dissect:call call))))

(defun frame-args (call)
  (let ((args (dissect:args call)))
    (if (listp args) args '())))

(defvar *unavailable-value* (make-symbol "UNAVAILABLE")
  "Stands for a local variable whose value SBCL no longer has where the frame is.")

(defun sbcl-frame-locals (frame)
  "FRAME's local variables as (name . value), *UNAVAILABLE-VALUE* for a value
SBCL no longer has; the compiler's own variables (uninterned) are left out."
  (let ((location (sb-di:frame-code-location frame)))
    (loop for var across (or (sb-di::debug-fun-debug-vars (sb-di:frame-debug-fun frame)) #())
          for name = (sb-di:debug-var-symbol var)
          when (symbol-package name)
            collect (cons name
                          (if (eq :valid (sb-di:debug-var-validity var location))
                              (sb-di:debug-var-value var frame)
                              *unavailable-value*)))))

(defun make-frame-from-call (call frame)
  "A FRAME-INFO for dissect's CALL, which is SBCL's FRAME (or nil if unknown)."
  (make-frame-info :name (frame-name call)
                   :call (ignore-errors (dissect:call call))
                   :args (frame-args call)
                   :locals (or (and frame (ignore-errors (sbcl-frame-locals frame)))
                               (ignore-errors (dissect:locals call)))
                   :file (ignore-errors (let ((file (dissect:file call))) (and file (pathname file))))
                   :line (ignore-errors (dissect:line call))
                   :frame frame))

(defun sbcl-frames ()
  "SBCL's frames on the stack, from the top."
  (loop for frame = (sb-di:top-frame) then (sb-di:frame-down frame)
        while frame
        collect frame))

(defun matching-frames (stack)
  "SBCL's frame for each of dissect's calls in STACK (nil where they do not
match): dissect leaves out the frames above the error, so the two stacks
line up from the bottom."
  (let* ((frames (ignore-errors (sbcl-frames)))
         (offset (- (length frames) (length stack))))
    (loop for call in stack
          for frame in (if (minusp offset) '() (nthcdr offset frames))
          collect (and (same-call-p call frame) frame))))

(defun same-call-p (call frame)
  (ignore-errors
   (equal (dissect:call call) (sb-di:debug-fun-name (sb-di:frame-debug-fun frame)))))

(defun capture-frames ()
  "The top frames from where the error happened, as FRAME-INFO structures."
  (let* ((stack (ignore-errors (dissect:stack)))
         (frames (matching-frames stack)))
    (loop for call in stack
          for frame = (pop frames)
          repeat *panel-frames*
          collect (make-frame-from-call call frame))))

;;; Evaluating in a frame and returning from it (the book, chapter 8).

(defun panel-target-frame (panel)
  "SBCL's frame for the call selected in PANEL, or, with none selected, the
innermost call of the user's own code; nil if there is none."
  (let ((info (or (selected-frame panel)
                  (find-if #'user-frame-p (panel-frames panel)))))
    (and info (frame-info-frame info))))

(defun panel-frame ()
  "PANEL-TARGET-FRAME of the innermost restart panel; nil without a panel."
  (and *panel* (panel-target-frame *panel*)))

(defun user-frame-p (info)
  "True if INFO is a call of a function the user wrote."
  (if (frame-info-frame info)
      (user-sbcl-frame-p (frame-info-frame info))
      (user-name-p (frame-info-call info))))

(defun user-sbcl-frame-p (frame)
  "True if SBCL's FRAME is a call of a function the user wrote."
  (user-name-p (and frame (ignore-errors (sb-di:debug-fun-name (sb-di:frame-debug-fun frame))))))

(defun function-name-symbol (name)
  "The symbol that NAME, a function's name as SBCL gives it, is defined
under: for a local function or a lambda, that of the function it is in; for
(SETF X), X."
  (let ((name (if (and (consp name) (member (first name) '(flet labels lambda)))
                  (getf (cddr name) :in name)  ; a local function: whose it is
                  name)))
    (if (and (consp name) (eq (first name) 'setf)) (second name) name)))

(defun user-name-p (name)
  "True if NAME, a function's name as SBCL gives it, is one the user wrote."
  (user-symbol-p (function-name-symbol name)))

(defun eval-in-selected-frame (form)
  "Evaluate FORM where the call selected in the restart panel is, so its
variables can be used; without a panel or a selected call, as usual."
  (let ((frame (panel-frame)))
    (if frame
        (sb-di:eval-in-frame frame form)
        (eval form))))

(defun clonsol-toolkit:return-from-frame (value)
  "Return VALUE from the call selected in the restart panel; the program goes
on as if that call had returned it."
  (let ((frame (panel-frame)))
    (cond ((null frame) (error (msg :no-frame-selected)))
          ((not (sb-debug:frame-has-debug-tag-p frame)) (error (msg :cannot-return-from-frame)))
          (t (sb-debug:unwind-to-frame-and-call frame (lambda () value))))))

;;; Running a call again (SLY's restart frame, backlog item 082).

(defun unavailable-argument-p (argument)
  "True for SBCL's stand-in for an argument it no longer knows."
  (typep argument 'sb-debug::unprintable-object))

(defun frame-function-and-arguments (frame)
  "The function to call to run FRAME's call again and the arguments it was
called with, or nil when SBCL cannot tell. A named function is looked up
again, so a definition fixed while the panel was open is the one called."
  (ignore-errors
   (multiple-value-bind (name args) (sb-debug::frame-call frame)
     (let ((function (if (and (sb-int:legal-fun-name-p name) (fboundp name)
                              (not (and (symbolp name)
                                        (or (macro-function name) (special-operator-p name)))))
                         (fdefinition name)
                         (sb-di:debug-fun-fun (sb-di:frame-debug-fun frame)))))
       (when (and (functionp function) (listp args)
                  (notany #'unavailable-argument-p args))
         (values function args))))))

(defun frame-restart-problem (frame)
  "Why FRAME's call cannot be run again, as a message key, or nil if it can."
  (cond ((null frame) :no-frame-selected)
        ((not (user-sbcl-frame-p frame)) :cannot-restart-system-frame)
        ((not (ignore-errors (sb-debug:frame-has-debug-tag-p frame))) :cannot-restart-frame)
        ((not (frame-function-and-arguments frame)) :cannot-restart-frame-arguments)))

(defun call-frame-again (frame)
  "Leave everything FRAME's call has begun and make the call again, with
the arguments it had: what it returns goes to its caller, and the program
goes on from there."
  (let ((problem (frame-restart-problem frame)))
    (when problem (error (msg problem)))
    (multiple-value-bind (function args) (frame-function-and-arguments frame)
      (sb-debug:unwind-to-frame-and-call frame (lambda () (apply function args))))))

(defun clonsol-toolkit:restart-frame ()
  "Run the call selected in the restart panel again, with the arguments it
had, using the function's current definition."
  (call-frame-again (panel-frame)))

;;; The debugger hook.

(defun slynk-connected-p ()
  (and (find-package '#:slynk) (slynk::default-connection)))

(defun send-to-sly (condition hook)
  (slynk::with-connection ((slynk::default-connection))
    (slynk:slynk-debugger-hook condition hook)))

(defun clonsol-debugger-hook (condition hook)
  "SB-EXT:*INVOKE-DEBUGGER-HOOK* for the main thread: the restart panel."
  (setf *last-error* condition)
  (incf *panels-opened*)
  (cond ((and *errors-to-sly* (slynk-connected-p))
         (send-to-sly condition hook))
        ((>= *debug-level* *max-debug-level*)
         (minimal-panel condition))
        (t (open-panel condition))))

(defparameter *own-restart-order* '(retry continue skip-frame restart-game stop-cart abort)
  "clonsol's own restarts in the order the panel lists them, first of all:
\"Prøv igjen\" is always choice 1 (item 132).")

(defun own-restart-p (restart)
  "True for a restart clonsol itself offers. CONTINUE is clonsol's only when
it is the watchdog's or a typed line's \"Fortsett å kjøre\": SBCL names its
own retries CONTINUE as well."
  (case (restart-name restart)
    ((retry skip-frame restart-game stop-cart abort) t)
    (continue (equal (ignore-errors (princ-to-string restart)) (msg :restart-continue)))))

(defun panel-restarts-for (condition)
  "The restarts for CONDITION up to clonsol's own stop-cart or abort (the ones
beyond belong to whatever started clonsol): clonsol's own first, in
*OWN-RESTART-ORDER*, then the condition's own, innermost first."
  (let* ((restarts (compute-restarts condition))
         (boundary (position-if (lambda (restart)
                                  (member (restart-name restart) '(stop-cart abort)))
                                restarts))
         (restarts (if boundary (subseq restarts 0 (1+ boundary)) restarts))
         (own (remove-if-not #'own-restart-p restarts)))
    (append (stable-sort (copy-list own) #'<
                         :key (lambda (restart)
                                (position (restart-name restart) *own-restart-order*)))
            (remove-if #'own-restart-p restarts))))

(defun panel-own-restart-count (panel)
  "How many of PANEL's restarts, at the front, are clonsol's own."
  (or (position-if-not #'own-restart-p (panel-restarts panel))
      (panel-restart-count panel)))

(defun open-panel (condition)
  (let* ((*debug-level* (1+ *debug-level*))
         (panel (ignore-errors
                 (make-panel :condition condition
                             :restarts (panel-restarts-for condition)
                             :frames (capture-frames)
                             :level *debug-level*))))
    (if panel
        (let ((*panel* panel))
          (request-redraw)
          (pause-audio)
          (unwind-protect
               (loop (invoke-chosen-restart panel (choose-restart panel))
                     (setf (panel-choice panel) nil))
            (resume-audio)
            (request-redraw)))
        (minimal-panel condition))))

(defun invoke-chosen-restart (panel restart)
  "Invoke RESTART (or call it, when the panel chose an action such as
running a call again); if it returns, fall back to stopping. A restart that
needs a value asks for it in the console; return when Esc there went back
to the choices."
  (cond ((functionp restart) (funcall restart))
        ((value-restart-p restart)
         (multiple-value-bind (values typed) (read-restart-values panel restart)
           (if typed
               (apply #'invoke-restart restart values)
               (return-from invoke-chosen-restart nil))))
        (t (invoke-restart-interactively restart)))
  (invoke-restart (fallback-restart panel)))

;;; Restarts that need a value typed (USE-VALUE and the like).

(defvar *escape-ends-read* nil
  "While code waits for a typed line: a function for Esc to call instead of
opening the restart panel (a value asked for by a restart goes back to the
choices).")

(defun value-restart-p (restart)
  "True for SBCL's restarts that ask for a value before they go on."
  (member (restart-name restart) '(use-value store-value sb-kernel::return-value)))

(defun read-restart-values (panel restart)
  "Ask in the console, in Norwegian, for the value RESTART needs, and read
and evaluate it in the cart's package. Return the values and true; or nil
when Esc went back or nothing was typed."
  (setf (panel-note panel) (msg :restart-value-prompt)
        (panel-focus panel) :console)
  (when *console* (console-say *console* :warning "~A" (msg :restart-value-prompt)))
  (request-redraw)
  (unwind-protect
       (catch 'back-to-choices
         (let* ((*escape-ends-read* (lambda () (throw 'back-to-choices nil)))
                (line (read-line *query-io* nil nil))
                (*package* (user-package)))
           (when (and line (string/= "" (string-trim " " line)))
             (let ((form (read-from-string line)))
               (values (if (eq (restart-name restart) 'sb-kernel::return-value)
                           (multiple-value-list (eval form))
                           (list (eval form)))
                       t)))))
    (setf (panel-focus panel) :panel)
    (request-redraw)))

(defun user-package ()
  "The package the user's own code is in: the open cart's, else the running
game's, else CLONSOL-USER."
  (or (and *cart* (cart-package *cart*))
      *cart-package*
      (find-package '#:clonsol-user)
      *package*))

(defun fallback-restart (panel)
  "The restart to choose when no one can: stop the cart, or abort the evaluation."
  (let ((restarts (panel-restarts panel)))
    (or (find 'stop-cart restarts :key #'restart-name)
        (find 'abort restarts :key #'restart-name)
        (first restarts))))

(defun choose-restart (panel)
  "The restart chosen: by the test hook, by the user in the panel, or the fallback."
  (cond (*panel-chooser* (funcall *panel-chooser* panel))
        ((and *platform* *panel-loop-function*)
         (or (handler-case (funcall *panel-loop-function* panel)
               (error (condition) (panel-failed condition) nil))
             (fallback-restart panel)))
        (t (report-error-in-console (panel-condition panel))
           (fallback-restart panel))))

(defun panel-failed (condition)
  "The restart panel's own code failed with CONDITION: say so, in the
console and on standard error, before the fallback is chosen (item 166)."
  (let ((text (or (ignore-errors (princ-to-string condition)) (format nil "~S" (type-of condition)))))
    (format *error-output* "~&clonsol: error in the restart panel: ~A~%" text)
    (when *console*
      (ignore-errors (console-say *console* :error "~A" (msg :internal-error text))))))

(defun report-error-in-console (condition)
  "Without a window, say what happened where the user will see it. Never
fails: a report or an argument that cannot be printed shows as its type."
  (let ((text (format nil "~@[~A~%~]~A"
                      (condition-explanation condition (ignore-errors (capture-frames)))
                      (msg :callback-error nil (condition-text condition)))))
    (if *console*
        (console-say *console* :error "~A" text)
        (format *error-output* "~&~A~%" text))))

(defun minimal-panel (condition)
  "When panels nest too deep or the panel itself fails: say so in text and stop."
  (report-error-in-console condition)
  (let ((restart (or (find-restart 'stop-cart condition) (find-restart 'abort condition))))
    (when restart (invoke-restart restart))))
