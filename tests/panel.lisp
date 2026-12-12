(in-package #:clonsol-tests)

;;; The restart panel's keys and drawing (src/panel.lisp), on a panel made
;;; by WITH-TEST-PANEL (tests/debugger.lisp); backlog item 115.

(def-suite panel-suite :in clonsol-suite)
(in-suite panel-suite)

(test panel-keys
  (with-test-panel (panel)
    (flet ((key (k) (clonsol::panel-key panel (clonsol::make-key-event k))))
      (key :|2|)
      (is (eq 'abort (restart-name (clonsol::panel-choice panel))))
      (setf (clonsol::panel-choice panel) nil)
      (key :down)
      (key :up)
      (key :up)
      (is (= (1- (clonsol::panel-items panel)) (clonsol::panel-selected panel)) "wraps around")
      (is (equal '(:more) (clonsol::panel-item panel (clonsol::panel-selected panel)))
          "the last item opens clonsol's own calls")
      (key :up)
      (key :return)
      (is (member 0 (clonsol::panel-expanded panel)) "Enter on a frame shows its locals")
      (key :tab)
      (is (eq :console (clonsol::panel-focus panel)))
      (key :escape)
      (is (clonsol::panel-choice panel) "Esc chooses the fallback"))))

(test the-panel-draws
  (with-surface-ui (:width 640 :height 400)
    (let ((clonsol::*console* (clonsol::make-console)))
     (with-test-panel (panel)
      (setf (clonsol::panel-expanded panel) '(0))
      (finishes (clonsol::draw-panel-screen panel))
      (is (inked-box))
      (is (find '(:restart 0) (clonsol::panel-rows panel) :key #'third :test #'equal)
          "restart rows are recorded for the mouse")))))

(test the-panel-shows-its-note
  (with-test-panel (panel)
    (setf (clonsol::panel-note panel) "en liten beskjed")
    (is (find "en liten beskjed" (clonsol::panel-lines panel) :key #'first :test #'equal))
    (clonsol::panel-key panel (clonsol::make-key-event :down))
    (is (null (clonsol::panel-note panel)) "the next key clears it")))

(test the-panel-scrolls-to-the-selected-local
  (with-surface-ui (:width 640 :height 300)
    (let ((clonsol::*console* (clonsol::make-console)))
      (with-test-panel (panel)
        (setf (clonsol::panel-frames panel)
              (list (clonsol::make-frame-info :name "F" :args '()
                                              :locals (loop for i below 12 collect (cons i i))))
              (clonsol::panel-expanded panel) '(0)
              (clonsol::panel-selected panel) (clonsol::item-index panel '(:local 0 11)))
        (clonsol::draw-panel-screen panel)
        (is (find '(:local 0 11) (clonsol::panel-rows panel) :key #'third :test #'equal)
            "the selected local is drawn")))))

;;; Wrapping (item 131).

(defun rejoined (lines)
  (format nil "~{~A~^ ~}" (mapcar #'first lines)))

(defun squeezed (text)
  "TEXT with each run of spaces and newlines one space."
  (format nil "~{~A~^ ~}" (remove "" (clonsol::split-at (substitute #\Space #\Newline text) #\Space)
                               :test #'string=)))

(test the-key-help-wraps-whole
  (dolist (key '(:panel-help-panel :panel-help-console :panel-help-code :panel-help-editor
                 :panel-help-value))
    (let* ((text (clonsol::msg key))
           (lines (clonsol::wrapped-lines text :dim 94)))
      (is (every (lambda (line) (<= (length (first line)) 94)) lines))
      (is (string= (squeezed text) (rejoined lines))))))

(test a-click-chooses-a-restart-below-wrapped-lines
  (with-surface-ui (:width 400 :height 600)
    (let ((clonsol::*console* (clonsol::make-console))
          (clonsol::*input* (clonsol::make-input)))
      (with-test-panel (panel)
        (setf (clonsol::panel-note panel)
              (format nil "~{~A ~}" (loop repeat 40 collect "ord")))
        (clonsol::draw-panel-screen panel)
        (let ((row (find '(:restart 1) (clonsol::panel-rows panel) :key #'third :test #'equal)))
          (is-true row)
          (setf (clonsol::in-window-y clonsol::*input*) (first row))
          (clonsol::input-mouse-button clonsol::*input* 1 t)
          (clonsol::step-input clonsol::*input*)
          (clonsol::panel-click panel)
          (is (eq (nth 1 (clonsol::panel-restarts panel)) (clonsol::panel-choice panel))))))))

;;; Own choices and calls first (item 132).

(defun call-with-cart-panel (thunk test)
  "Call TEST with the panel the debugger would make for the error THUNK
signals in a cart callback of the test cart's package, and with its lines,
inside the error's dynamic extent (its restarts live on the stack); then
stop the cart."
  (let ((clonsol::*cart* nil)
        (clonsol::*cart-package* (find-package '#:clonsol-test-cart)))
    (handler-bind ((error (lambda (condition)
                            (let ((panel (clonsol::make-panel
                                          :condition condition
                                          :restarts (clonsol::panel-restarts-for condition)
                                          :frames (clonsol::capture-frames))))
                              (funcall test panel (clonsol::panel-lines panel 200))
                              (invoke-restart 'clonsol::stop-cart)))))
      (clonsol::with-cart-restarts () (funcall thunk)))))

(defmacro with-cart-panel ((panel lines) thunk &body body)
  `(call-with-cart-panel ,thunk (lambda (,panel ,lines)
                                  (declare (ignorable ,panel ,lines))
                                  ,@body)))

(defun draw-calling (body)
  "Make the test cart's DRAW, compiled, with BODY; FOO is left undefined."
  (let ((draw (intern "DRAW" '#:clonsol-test-cart))
        (foo (intern "FOO" '#:clonsol-test-cart))
        (zero (intern "ZERO" '#:clonsol-test-cart)))
    (fmakunbound foo)
    (setf (fdefinition zero) (lambda () 0))
    (let ((*error-output* (make-broadcast-stream)))
      (compile draw `(lambda () ,(sublis (list (cons 'foo foo) (cons 'zero zero)) body))))
    draw))

(test retry-is-the-first-choice
  (dolist (body '((foo 3) (car (zero)) (/ 1 (zero))))
    (with-cart-panel (panel lines) (draw-calling body)
      (is (eq 'clonsol:retry (restart-name (first (clonsol::panel-restarts panel)))) "~S" body)
      (is (= 0 (clonsol::panel-selected panel)))
      (is (find " 1  Prøv igjen" lines :key #'first :test #'string=) "~S" body))))

(test sbcls-choices-come-after-with-norwegian-labels
  (with-cart-panel (panel lines) (draw-calling '(foo 3))
    (let ((own (clonsol::panel-own-restart-count panel))
          (labels (mapcar (lambda (restart) (clonsol::restart-label restart (clonsol::panel-condition panel)))
                          (clonsol::panel-restarts panel))))
      (is (= 3 own) "retry, skip-frame, stop-cart")
      (is (equal '(clonsol:retry clonsol:skip-frame clonsol::stop-cart)
                 (mapcar #'restart-name (subseq (clonsol::panel-restarts panel) 0 own))))
      (is (member 'use-value (mapcar #'restart-name (nthcdr own (clonsol::panel-restarts panel)))))
      (is (< (position "Flere valg:" lines :key #'first :test #'string=)
             (position-if (lambda (line) (equal (third line) (list :restart own))) lines)))
      (is (member "Kall foo på nytt (når du har definert den)" labels :test #'string=) "~S" labels)
      (is (member "Kall en annen funksjon i stedet (du skriver hvilken)" labels :test #'string=))
      (is (notany (lambda (label) (search "Retry" label)) labels)))))

(test the-calls-shown-are-the-users-own
  (with-cart-panel (panel lines) (draw-calling '(progn (foo 3) nil))
    (let ((calls (remove-if-not (lambda (line) (eq :frame (first (third line)))) lines)))
      (is (search "(foo 3)" (first (first calls))) "~S" (mapcar #'first calls))
      (is (search "(draw)" (first (second calls))))
      (is (notany (lambda (line) (search "with-cart-restarts" (first line))) calls))
      (is (plusp (clonsol::hidden-frame-count panel)))
      (let ((more (find '(:more) lines :key #'third :test #'equal)))
        (is (search "kall til i clonsol" (first more))))
      (clonsol::activate-item panel (clonsol::item-index panel '(:more)))
      (is (= (length (clonsol::panel-frames panel))
             (length (clonsol::shown-frame-indices panel)))
          "Enter on the last line shows every call"))))

(test the-carts-names-are-lowercase-without-the-package
  (with-cart-panel (panel lines) (draw-calling '(foo 3))
    (is (notany (lambda (line) (search "CLONSOL-TEST-CART" (string-upcase (first line)))) lines)
        "~S" (mapcar #'first lines))
    (is (some (lambda (line) (search "foo" (first line))) lines))))

(test esc-while-typing-a-value-goes-back-to-the-choices
  (with-quiet-console
    (let* ((chosen '())
           (console (clonsol::make-console
                     :line-source (lambda () (funcall clonsol::*escape-ends-read*))))
           (clonsol::*panel-chooser*
             (lambda (panel)
               (let ((name (if chosen 'abort 'use-value)))
                 (push name chosen)
                 (find name (clonsol::panel-restarts panel) :key #'restart-name)))))
      (eval-in-console "(1+ udefinert-variabel)" console)
      (is (equal '(use-value abort) (reverse chosen)) "back to the choices after Esc"))))

(test the-explanation-wraps-whole-at-94-columns
  (let ((done nil))
    (with-cart-panel (panel lines) (draw-calling '(foo '(1 2 3)))
      (let* ((condition (clonsol::panel-condition panel))
             (explanation (clonsol::with-user-printing ()
                            (clonsol::condition-explanation condition (clonsol::panel-frames panel))))
             (lines (clonsol::panel-lines panel 94))
             (warnings (remove :warning lines :key #'second :test-not #'eq)))
        (is (< 94 (length explanation)) "a long explanation: ~A" explanation)
        (is (every (lambda (line) (<= (length (first line)) 94)) warnings))
        (is (string= (squeezed explanation) (rejoined warnings))
            "every word of the explanation is shown")
        (setf done t)))
    (is-true done)))
;;; The tab below the panel: the code editor and the console (item 189).

(defmacro with-code-under-panel ((panel editor) &body body)
  "Run BODY with PANEL open over the code editor EDITOR on a 640 by 700
surface, drawn once. The code is 60 lines, the 31st the start of DRAW, the
test panel's first call; the panel has two restarts and the keyboard."
  `(with-surface-ui (:width 640 :height 700)
     (with-test-loop
       (let ((clonsol::*console* (clonsol::make-console))
             (clonsol::*cart* nil)
             (clonsol::*clipboard* "")
             (clonsol::*editors* '())
             (clonsol::*tab* :code)
             (clonsol::*seat* (clonsol::make-seat)))
         (let ((,editor (clonsol::tab-editor :code)))
           (clonsol::insert-string
            (clonsol::current-buffer ,editor)
            (format nil "~{~A~^~%~}"
                    (loop for i below 60
                          collect (if (= i 30) "(defun draw ()" (format nil "(linje ~D)" i)))))
           (clonsol::set-cursor (clonsol::current-buffer ,editor) 0 0)
           (with-test-panel (,panel)
             (setf (clonsol::panel-restarts ,panel) (subseq (clonsol::panel-restarts ,panel) 0 2))
             (clonsol::draw-panel-screen ,panel)
             ,@body))))))

(defun panel-frame (panel)
  "A frame of the panel's loop: its keys and pointer, then the screen."
  (clonsol::step-input clonsol::*input*)
  (clonsol::handle-panel-input panel)
  (clonsol::draw-panel-screen panel))

(defun panel-type (panel key &rest modifiers)
  "Press and let go of KEY with MODIFIERS while PANEL is open."
  (clonsol::input-key-down clonsol::*input* key :modifiers modifiers)
  (panel-frame panel)
  (clonsol::input-key-up clonsol::*input* key)
  (panel-frame panel))

(defun panel-point (panel x y)
  (clonsol::input-mouse-motion clonsol::*input* x y)
  (panel-frame panel))

(defun panel-press (panel x y)
  "Move the pointer to X, Y and press the left button there."
  (panel-point panel x y)
  (clonsol::input-mouse-button clonsol::*input* 1 t)
  (panel-frame panel))

(defun panel-release (panel)
  (clonsol::input-mouse-button clonsol::*input* 1 nil)
  (panel-frame panel))

(defun code-row-y (editor row)
  "The window row in the middle of line ROW of the code EDITOR shows."
  (destructuring-bind (left top width height) (clonsol::text-rect editor)
    (declare (ignore left width height))
    (+ top (* row (clonsol::ui-line-height clonsol::*ui*))
       (floor (clonsol::ui-line-height clonsol::*ui*) 2))))

(defun cursor-shown-p (editor)
  "True if the line of EDITOR's cursor is among the lines it shows."
  (let ((line (car (cursor-of editor))))
    (< (1- (clonsol::code-top editor)) line (+ (clonsol::code-top editor) (clonsol::view-rows editor)))))

(test the-code-under-the-panel-follows-its-cursor
  (with-code-under-panel (panel editor)
    (panel-type panel :tab)
    (is (eq :console (clonsol::panel-focus panel)))
    (dotimes (i 40) (panel-type panel :down))
    (is (= 40 (car (cursor-of editor))))
    (is (plusp (clonsol::code-top editor)) "the code scrolled")
    (is (cursor-shown-p editor)
        "line 40 is among the ~D lines from ~D" (clonsol::view-rows editor) (clonsol::code-top editor))
    (panel-type panel :home :ctrl)
    (is (= 0 (clonsol::code-top editor)) "and back up again")))

(test the-tab-under-the-panel-has-its-status-row
  (with-code-under-panel (panel editor)
    (let ((status (clonsol::seat-status-top clonsol::*seat*)))
      (is (< (clonsol::panel-bottom panel) status (clonsol::ui-height clonsol::*ui*)))
      (destructuring-bind (left top width height) (clonsol::text-rect editor)
        (declare (ignore left width))
        (is (<= (clonsol::panel-bottom panel) top))
        (is (<= (+ top height) status) "the code ends where its status row begins")))
    (panel-type panel :tab)
    (panel-type panel :s :ctrl)
    (is-true (clonsol::notice) "Ctrl-S answers in the status row (here: no game to save)")))

(test the-wheel-scrolls-the-code-under-the-panel
  (with-code-under-panel (panel editor)
    (panel-point panel 300 (code-row-y editor 2))
    (clonsol::input-mouse-wheel clonsol::*input* -2)
    (panel-frame panel)
    (is (= 6 (clonsol::code-top editor)) "three lines a step, with the keyboard still in the panel")
    (is (eq :panel (clonsol::panel-focus panel)))
    (panel-point panel 300 5)
    (clonsol::input-mouse-wheel clonsol::*input* -2)
    (panel-frame panel)
    (is (= 6 (clonsol::code-top editor)) "the wheel over the panel leaves the code")))

(test a-click-under-the-panel-places-the-cursor
  (with-code-under-panel (panel editor)
    (panel-press panel 300 (code-row-y editor 3))
    (is (eq :console (clonsol::panel-focus panel)) "the tab below gets the keyboard")
    (is (= 3 (car (cursor-of editor))))
    (is (null (clonsol::panel-choice panel)))
    ;; The drag that follows is the code's too, also over the panel.
    (panel-point panel 300 (code-row-y editor 5))
    (is (= 5 (car (cursor-of editor))) "dragging selects")
    (is-true (clonsol::region (clonsol::current-buffer editor)))
    (panel-point panel 300 5)
    (is (eq :console (clonsol::panel-focus panel)) "a drag onto the panel is still the code's")
    (is (equal '() (clonsol::panel-expanded panel)))
    (panel-release panel)
    (is (null (clonsol::mouse-selecting editor)) "the release reaches the code")))

(test a-click-on-the-panel-is-not-the-tabs
  (with-code-under-panel (panel editor)
    (panel-type panel :tab)
    (let ((frame (find '(:frame 0) (clonsol::panel-rows panel) :key #'third :test #'equal)))
      (panel-press panel 300 (first frame))
      (is (eq :panel (clonsol::panel-focus panel)) "the panel has the keyboard again")
      (is (member 0 (clonsol::panel-expanded panel)) "the call opened")
      (is (equal '(0 . 0) (cursor-of editor)))
      ;; Dragged down over the code, it is still the panel's press.
      (panel-point panel 300 (code-row-y editor 4))
      (is (equal '(0 . 0) (cursor-of editor)))
      (panel-release panel))
    ;; A click that chooses is not a press in the shell when the panel has
    ;; gone and the button is still down.
    (let ((restart (find '(:restart 0) (clonsol::panel-rows panel) :key #'third :test #'equal)))
      (panel-press panel 300 (first restart))
      (is-true (clonsol::panel-choice panel))
      (clonsol::step-input clonsol::*input*)
      (clonsol::draw-shell)
      (clonsol::handle-shell-input '())
      (is (equal '(0 . 0) (cursor-of editor)) "the press did not go through to the code")
      (is (eq :code clonsol::*tab*)))))

(defun text-of-first-line (editor)
  "What was typed before the first line's own text, if anything."
  (let ((line (clonsol::buffer-line-text (clonsol::current-buffer editor) 0)))
    (subseq line 0 (search "(linje 0)" line))))

(test f1-brings-the-console-under-the-panel
  (with-code-under-panel (panel editor)
    (is (eq :panel-help-panel (clonsol::panel-help-key panel)))
    (panel-type panel :f1)
    (is (eq :console clonsol::*tab*))
    (is (eq :console (clonsol::panel-focus panel)) "and the keyboard is the console's")
    (is (eq :panel-help-console (clonsol::panel-help-key panel)))
    (clonsol::input-text clonsol::*input* "x")
    (panel-frame panel)
    (is (equal "x" (clonsol::console-input clonsol::*console*)))
    (panel-type panel :f2)
    (is (eq :code clonsol::*tab*))
    (is (eq :console (clonsol::panel-focus panel)) "F2 from the console shows the code, still below")
    (is (eq :panel-help-code (clonsol::panel-help-key panel)))
    (panel-type panel :f3)
    (is (eq :panel-help-editor (clonsol::panel-help-key panel)))
    (setf (clonsol::console-reading clonsol::*console*) t)
    (is (eq :panel-help-value (clonsol::panel-help-key panel)) "while a restart waits for a value")
    (setf (clonsol::console-reading clonsol::*console*) nil)
    (is (null (clonsol::panel-choice panel)))
    (is (equal "" (text-of-first-line editor)) "the keys did not reach the code")))

(test esc-under-the-panel-closes-what-is-open-first
  (with-code-under-panel (panel editor)
    (panel-type panel :tab)
    (panel-type panel :f :ctrl)
    (is-true (clonsol::code-search editor))
    (panel-type panel :escape)
    (is (null (clonsol::code-search editor)) "Esc ends the search")
    (is (eq :console (clonsol::panel-focus panel)) "and stays in the code")
    (panel-type panel :escape)
    (is (eq :panel (clonsol::panel-focus panel)) "the next goes back to the choices")
    (is (null (clonsol::panel-choice panel)))))

(test esc-held-down-does-not-stop-the-game
  (with-code-under-panel (panel editor)
    (panel-type panel :tab)
    (clonsol::panel-event panel (clonsol::make-key-event :escape))
    (dotimes (i 5) (clonsol::panel-event panel (clonsol::make-key-event :escape '() t)))
    (is (eq :panel (clonsol::panel-focus panel)))
    (is (equal '(0 . 0) (cursor-of editor)))
    (is (null (clonsol::panel-choice panel)) "the repeats are not Esc in the panel")
    (clonsol::panel-event panel (clonsol::make-key-event :escape))
    (is-true (clonsol::panel-choice panel) "a new Esc is")))

(test g-finds-code-that-has-no-file
  (with-code-under-panel (panel editor)
    (clonsol::panel-key panel (clonsol::make-key-event :g))
    (is (equal '(30 . 0) (cursor-of editor)) "DRAW, evaluated from the editor, is found where it is defined")
    (is (eq :console (clonsol::panel-focus panel)))
    (panel-frame panel)
    (is (cursor-shown-p editor) "and the code is scrolled there")
    (clonsol::panel-key panel (clonsol::make-key-event :escape))
    (setf (clonsol::panel-choice panel) nil
          (clonsol::panel-focus panel) :panel
          (clonsol::panel-all-frames panel) t
          (clonsol::panel-selected panel) (clonsol::item-index panel '(:frame 1)))
    (clonsol::panel-key panel (clonsol::make-key-event :g))
    (is (equal (clonsol::msg :no-frame-source) (clonsol::panel-note panel))
        "a call of clonsol's own says that its code is not the game's")
    (is (eq :panel (clonsol::panel-focus panel)))))
