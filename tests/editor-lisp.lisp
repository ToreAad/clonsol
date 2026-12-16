(in-package #:clonsol-tests)

;;; Lisp-aware editing in the code editor.

(def-suite editor-lisp-suite :in clonsol-suite)
(in-suite editor-lisp-suite)

(defparameter *fact*
  "(defun fact (n)
  (cond ((zerop n) 1)
        (t (* n (fact (- n 1))))))"
  "A function from the book's chapter on recursion, as it should look.")

(defun type-like-a-person (editor text)
  "Type TEXT one character at a time, pressing Enter for each newline and
leaving the indentation to the editor."
  (loop with skipping = nil
        for char across text
        do (cond ((char= char #\Newline) (press editor :return) (setf skipping t))
                 ((and skipping (char= char #\Space)))
                 (t (setf skipping nil) (press editor (string char))))))

(test typing-a-defun-from-the-book
  (with-code-editor (editor)
    (type-like-a-person editor *fact*)
    (is (equal *fact* (text-of editor)) "~%~A" (text-of editor))
    (is (null (clonsol::paren-problem (text-of editor))))))

(test parentheses-and-quotes-look-after-themselves
  (with-code-editor (editor)
    (press editor "(")
    (is (equal "()" (text-of editor)))
    (press editor "list " "\"")
    (is (equal "(list \"\")" (text-of editor)))
    (press editor "a(b" "\"")
    (is (equal "(list \"a(b\")" (text-of editor)) "no closing paren inside a string; the quote steps over")
    (press editor ")")
    (is (equal "(list \"a(b\")" (text-of editor)) "the paren steps over")
    (press editor :backspace :backspace)
    (is (equal "(list \"a(b" (text-of editor)))
    (clonsol::set-input-text editor "(f )")
    (press editor :right :right :right "(" :backspace)
    (is (equal "(f )" (text-of editor)) "Backspace on an empty pair deletes both")))

(test escaped-quotes-and-character-literals-go-in-as-typed
  (with-code-editor (editor)
    (press editor "(" "print" " " "\"" "a" "\\" "\"" "b")
    (is (equal "(print \"a\\\"b\")" (text-of editor)) "\\\" stays inside the string")
    (is (null (clonsol::paren-problem (text-of editor))))
    (press editor "\\" "\\" "\"")
    (is (equal "(print \"a\\\"b\\\\\")" (text-of editor)) "after \\\\ the quote steps over")
    (clonsol::set-input-text editor "")
    (press editor "(" "list" " " "#" "\\" "(")
    (is (equal "(list #\\()" (text-of editor)) "#\\( is not closed")
    (press editor :backspace)
    (is (equal "(list #\\)" (text-of editor)) "Backspace after #\\( deletes only the (")
    (clonsol::set-input-text editor "")
    (press editor "(" "list" " " "#" "\\" "\"" " " "1")
    (is (equal "(list #\\\" 1)" (text-of editor)) "#\\\" opens no string")
    (clonsol::set-input-text editor "")
    (press editor "(" "list" " " "#" "\\" ")" " " "1")
    (is (equal "(list #\\) 1)" (text-of editor)) "#\\) does not step over the closing paren")
    (is (null (clonsol::paren-problem (text-of editor))))))

(test an-open-string-ending-in-an-escaped-quote-is-open
  (is (eq :open-string (clonsol::paren-problem "(print \"a\\\"")))
  (is (null (clonsol::paren-problem "(print \"a\\\\\")"))))

(test indentation
  (with-code-editor (editor (format nil "(let ((x 1))~%y)~%(foo a~%b)~%'(1~%2)"))
    (dolist (line '(1 3 5))
      (clonsol::move editor #'clonsol::set-cursor line 0)
      (press editor :tab))
    (is (equal (format nil "(let ((x 1))~%  y)~%(foo a~%     b)~%'(1~%  2)") (text-of editor)))
    (clonsol::set-input-text editor (format nil "(defun g (x)~%(when x~%(print x)~%x))"))
    (press editor '(:ctrl :i))
    (is (equal (format nil "(defun g (x)~%  (when x~%    (print x)~%    x))") (text-of editor)))))

(test unbalanced-code-shows-where
  (flet ((problem (text) (multiple-value-list (clonsol::paren-problem text))))
    (is (equal '(:open-paren 0) (problem (format nil "(defun f ()~%  (+ 1 2)"))))
    (is (equal '(:extra-paren 7) (problem "(+ 1 2))")))
    (is (equal '(:open-string 3) (problem "(f \"abc")))
    (is (equal '(nil) (problem "(f \"a)b\" #\\() ; ("))))
  (with-surface-ui (:width 600 :height 300)
    (with-code-editor (editor (format nil "(defun f ()~%  (+ 1 2)"))
      (clonsol::layout-editor editor 0 30 600 270)
      (is (equal '(:open-paren 0 0) (clonsol::buffer-problem editor (clonsol::current-buffer editor))))
      (is (search "linje 1, kolonne 1" (clonsol::code-status editor (clonsol::current-buffer editor))))
      (finishes (clonsol::draw-editor editor 0 30 600 270)))))

(test ctrl-enter-redefines-draw-in-the-running-game
  (with-test-loop
    (let ((clonsol::*cart* nil)
          (clonsol::*console* (clonsol::make-console)))
      (define-test-cart-function draw () (clonsol:cls 1))
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 1)
      (is (= 1 (clonsol:pget 0 0)))
      (let ((editor (make-instance 'clonsol::code-editor)))
        (clonsol::sync-with-cart editor)
        (clonsol::insert-string (clonsol::current-buffer editor)
                                (format nil "(+ 1 2)~%~%(defun clonsol-test-cart::draw ()~%  (clonsol:cls 12))"))
        (clonsol::move editor #'clonsol::set-cursor 3 4)
        (press editor '(:ctrl :return))
        (is (search "DRAW" (cdr (clonsol::code-note editor))) "the result shows beside the form")
        (is (= 3 (car (clonsol::code-note editor))) "on the form's last line"))
      (steps 1)
      (is (= 12 (clonsol:pget 0 0)) "the next frame uses the new draw"))))

(test an-error-in-ctrl-enter-opens-the-panel
  (with-code-editor (editor "(car 5)")
    (let ((clonsol::*panel-chooser* (choose-named 'abort))
          (clonsol::*console* (clonsol::make-console)))
      (press editor '(:ctrl :return))
      (is (search "avbrutt" (cdr (clonsol::code-note editor)))))))

(test ctrl-enter-says-only-the-value-when-a-function-is-defined-again
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code "(in-package #:cart.test-a)
(defun draw () (cls 1))
")
    (clonsol:reload-cart)
    (let* ((clonsol::*console* (clonsol::make-console))
           (note (multiple-value-bind (values notes) (clonsol::evaluate-text "(defun draw () (cls 3))")
                   (clonsol::result-note values notes))))
      (is (and (stringp note) (search "DRAW" note)) "only the value: ~S" note)
      (is (zerop (length (clonsol::console-lines clonsol::*console*))) "nothing in the console either"))))

(test ctrl-enter-shows-the-compiler-s-note-beside-the-result
  (with-code-editor (editor "(defun draw-e133 () (missing-e133 1))")
    (let ((clonsol::*console* (clonsol::make-console)))
      (press editor '(:ctrl :return))
      (destructuring-bind (result note) (cdr (clonsol::code-note editor))
        (is (search "DRAW-E133" (first result)))
        (is (eq :ok (second result)))
        (is (equal '("  draw-e133 kaller missing-e133, som ikke er definert ennå." :warning) note)))
      (is (search "kaller missing-e133"
                  (first (first (aref (clonsol::console-lines clonsol::*console*) 0))))
          "and the console says it too"))))

(test jumping-to-the-source-of-a-frame
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((clonsol::*editors* '())
          (clonsol::*tab* :console))
      (clonsol::set-input-text (clonsol::tab-editor :code) (format nil "(defun init ()~%  )~%~%(defun draw ()~%  (oops))"))
      (clonsol:save-cart)
      (is (not (clonsol::show-source (clonsol::cart-home "test-a") 0)) "an unknown file is refused")
      (is (clonsol::show-source (merge-pathnames "main.lisp" (clonsol::cart-home "test-a")) 5))
      (is (eq :code clonsol::*tab*))
      (is (= 3 (car (cursor-of (clonsol::tab-editor :code)))) "line 5 of the file is line 3 of the buffer"))))

(test ctrl-shift-enter-evaluates-the-whole-buffer
  (with-code-editor (editor (format nil "(defvar *a* 1)~%(defvar *b* 2)~%(+ *a* *b*)"))
    (let ((clonsol::*console* (clonsol::make-console)))
      (press editor '(:ctrl :shift :return))
      (is (equal "⇒ 3" (cdr (clonsol::code-note editor))))
      (setf (clonsol::code-note editor) nil)
      (press editor '(:ctrl :shift :keypad-enter))
      (is (equal "⇒ 3" (cdr (clonsol::code-note editor))) "with Keypad Enter too"))))

(test the-panel-jumps-to-the-failing-code
  (with-cart-home
    (with-test-loop
      (let ((clonsol::*editors* '())
            (clonsol::*tab* :console)
            (clonsol::*console* (clonsol::make-console))
            (where nil))
        (clonsol:new-cart "test-a")
        (setf (cdr (assoc "main.lisp" (clonsol::cart-code clonsol::*cart*) :test #'string=))
              (format nil "(in-package #:cart.test-a)~%~%(defun init ()~%  nil)~%~%(defun draw ()~%  (car 5))~%"))
        (clonsol:save-cart)
        (clonsol:load-cart "test-a")
        (let ((clonsol::*panel-chooser*
                (lambda (panel)
                  (setf (clonsol::panel-selected panel)
                        (+ (clonsol::panel-restart-count panel)
                           (position-if (lambda (frame) (search "DRAW" (clonsol::frame-info-name frame)))
                                        (clonsol::panel-frames panel))))
                  (clonsol::panel-key panel (clonsol::make-key-event :g))
                  (setf where (list clonsol::*tab* (clonsol::panel-focus panel)
                                    (cursor-of (clonsol::tab-editor :code))))
                  (funcall (choose-named 'clonsol::stop-cart) panel))))
          (clonsol:run-cart)
          (steps 1))
        (is (equal '(:code :console (3 . 0)) where)
            "the code editor shows (defun draw ...) below the panel: ~S" where)))))

;;; Highlighting across lines (item 076).

(defun shown-runs (text &key (scroll 0) (columns 80))
  "Each line of TEXT as the code editor colours it, scrolled SCROLL columns."
  (let* ((buffer (clonsol::make-buffer text))
         (states (clonsol::line-start-states buffer (clonsol::line-count buffer))))
    (loop for n below (clonsol::line-count buffer)
          collect (clonsol::visible-line-runs (clonsol::buffer-line-text buffer n) (aref states n)
                                              scroll columns))))

(defun role-of (runs piece)
  "The colour of the run in RUNS whose text is PIECE."
  (second (find piece runs :key #'first :test #'string=)))

(test a-docstring-over-several-lines-is-a-string
  (destructuring-bind (first second third last)
      (shown-runs (format nil "(defun tegn ()~%  \"Første linje~%andre (med parentes) og~%slutt.\"  (cls 1))"))
    (declare (ignore first))
    (is (equal '(:string) (remove-duplicates (mapcar #'second (rest second)))))
    (is (equal '(("andre (med parentes) og" :string)) third) "no rainbow parentheses inside the string")
    (is (eq :string (role-of last "slutt.\"")))
    (is (eq (clonsol::paren-role 1) (role-of last "(")) "(cls 1) is code, one level in")
    (is (eq :number (role-of last "1")))))

(test block-comments-are-comments
  (is (equal '("#| a | b (c |#" :comment) (first (clonsol::lisp-runs "#| a | b (c |# (cls 1)"))))
  (is (eq (clonsol::paren-role 0) (role-of (clonsol::lisp-runs "#| a | b (c |# (cls 1)") "(")))
  (destructuring-bind (first second third) (shown-runs (format nil "#| gammel kode:~%(defun f () |#~%(cls 1)"))
    (is (equal '(("#| gammel kode:" :comment)) first))
    (is (equal '(("(defun f () |#" :comment)) second))
    (is (eq (clonsol::paren-role 0) (role-of third "(")) "after the comment, code again"))
  (is (equal '("#| a #| b |# c |#" :comment) (first (clonsol::lisp-runs "#| a #| b |# c |# x")))
      "#| ... |# nest"))

(test rainbow-depth-goes-on-from-line-to-line
  (destructuring-bind (first second) (shown-runs (format nil "(defun f ()~%  (cls 1))"))
    (is (eq (clonsol::paren-role 0) (role-of first "(")))
    (is (eq (clonsol::paren-role 1) (role-of second "(")))
    (is (eq (clonsol::paren-role 0) (second (car (last second)))) "the last ) closes the defun"))
  (let ((text (format nil "(defun f ()~%  (list (a) (b)))")))
    (is (equal (clonsol::runs-slice (second (shown-runs text)) 9 80)
               (second (shown-runs text :scroll 9)))
        "scrolling sideways does not change the colours")))

(test unbalanced-code-knows-strings-and-block-comments
  (flet ((problem (text) (multiple-value-list (clonsol::paren-problem text))))
    (is (equal '(nil) (problem (format nil "(defun f ()~%  \"Lag en ( liste~%  her.\"~%  1)"))))
    (is (equal '(nil) (problem (format nil "#| gammel kode:~%(defun f () |#~%(cls 1)"))))
    (is (equal '(:open-comment 8) (problem (format nil "(cls 1)~%#| gammel kode:~%(defun f ()"))))
    (is (search "#|" (clonsol::problem-message '(:open-comment 1 0))))))

(test highlighting-a-long-file-stays-quick
  (let* ((buffer (clonsol::make-buffer
                  (format nil "~{~A~^~%~}" (loop for i below 3000
                                                 collect (format nil "(defun f~D (x) \"doc ~D\" (* x ~D)) ; ~D" i i i i)))))
         (start (get-internal-real-time)))
    (dotimes (i 20)
      ;; An open string on the first line changes the state of every line after it.
      (clonsol::set-line-text buffer 0 (if (evenp i) "(defun g \"" "(defun g ()"))
      (clonsol::line-start-states buffer 3000))
    (let ((seconds (/ (- (get-internal-real-time) start) internal-time-units-per-second 20)))
      (format t "~&  carrying the scan through 3000 lines: ~,1F ms~%" (* 1000 seconds))
      (is-in-time (< seconds 1/60) "within a frame"))
    (clonsol::set-line-text buffer 0 "(defun g \"")
    (is (equal '(1 :string 0) (aref (clonsol::line-start-states buffer 3000) 2999))
        "the string opened on line 1 turns every later line inside out")))

;;; Finding a form's end and indenting it in one pass (item 146).

(defmacro counting-scans ((count) &body body)
  "Run BODY with COUNT counting the lines SCAN-LISP is given."
  `(let ((,count 0))
     (sb-int:encapsulate 'clonsol::scan-lisp 'count-scans
                         (lambda (function text &rest arguments)
                           (incf ,count (1+ (count #\Newline text)))
                           (apply function text arguments)))
     (unwind-protect (progn ,@body)
       (sb-int:unencapsulate 'clonsol::scan-lisp 'count-scans))))

(defun unclosed-file ()
  "2,000 lines whose first form lacks its last parenthesis."
  (format nil "(defun f (x)~%~{~A~^~%~}"
          (loop for i below 1999 collect (format nil "(list ~D \"to\" ; tre" i))))

(test a-missing-parenthesis-is-found-in-one-pass
  (with-code-editor (editor (unclosed-file))
    (let ((buffer (clonsol::current-buffer editor)))
      (counting-scans (count)
        (is (= 1999 (clonsol::form-end-line buffer 0)) "the form runs to the end")
        (is (<= count 2000) "each line scanned once: ~D lines scanned" count))
      (let ((clonsol::*panel-chooser* (choose-named 'abort))
            (clonsol::*console* (clonsol::make-console)))
        (counting-scans (count)
          (press editor '(:ctrl :return))
          (is (<= count 2000) "Ctrl-Enter: ~D lines scanned" count)))
      (counting-scans (count)
        (press editor '(:ctrl :i))
        (is (<= count 2000) "Ctrl-I: ~D lines scanned" count))
      (is (equal "  (list 0 \"to\" ; tre" (clonsol::buffer-line-text buffer 1)))
      (is (equal "        (list 1 \"to\" ; tre" (clonsol::buffer-line-text buffer 2)) "under the first argument"))))

(test indenting-a-form-in-one-pass-matches-line-by-line
  ;; Ctrl-I gives each line what Tab would give it, line by line from the top.
  (dolist (text (list *fact*
                      (format nil "(defun g (x)~%(when x~%(print x)~%x))")
                      (format nil "(let ((a 1)~%(b '(1~%2)))~%(list a~%b \"x~%y\"))")
                      (format nil "(defun h ()~%  \"Doc (with a paren~%  over lines.\"~%(cond ((zerop 1)~%1)~%(t 2)))")
                      (format nil "(foo #| (~%|# a~%b)")))
    (let ((one-pass (clonsol::make-buffer text))
          (line-by-line (clonsol::make-buffer text)))
      (clonsol::indent-form one-pass)
      (loop for n from 1 below (clonsol::line-count line-by-line)
            do (clonsol::indent-line line-by-line n))
      (is (equal (clonsol::buffer-text line-by-line) (clonsol::buffer-text one-pass))
          "~%~A" (clonsol::buffer-text one-pass)))))

;;; Ctrl-Enter on a selection, and what the evaluation wrote (item 187).

(defun output-texts (editor)
  (mapcar (lambda (runs) (format nil "~{~A~}" (mapcar #'first runs))) (clonsol::code-output editor)))

(test ctrl-enter-shows-what-the-form-printed-under-the-code
  (with-surface-ui (:width 800 :height 600)
    (with-code-editor (editor (format nil "(progn (format t \"en~~%to~~%\") (princ \"tre\") 7)"))
      (let ((clonsol::*console* (clonsol::make-console)))
        (clonsol::console-say clonsol::*console* :text "fra før")
        (clonsol::layout-editor editor 0 30 800 570)
        (let ((rows-before (clonsol::view-rows editor)))
          (press editor '(:ctrl :return))
          (is (equal "⇒ 7" (cdr (clonsol::code-note editor))))
          (is (equal '("en" "to" "tre") (output-texts editor)) "what it wrote, and not what was there before")
          (is (member "to" (console-texts clonsol::*console*) :test #'string=) "it is in the console as before")
          (clonsol::layout-editor editor 0 30 800 570)
          (is (= (- rows-before 4) (clonsol::view-rows editor))
              "the strip takes a heading and three lines from the text, and covers none")
          (finishes (clonsol::draw-editor editor 0 30 800 570))
          (press editor :right)
          (is (equal '("en" "to" "tre") (output-texts editor)) "moving the cursor leaves it")
          (is-true (clonsol::editor-cancel editor) "Esc takes it away")
          (is (null (clonsol::code-output editor)))
          (is (null (clonsol::code-note editor)) "with the result")
          (clonsol::layout-editor editor 0 30 800 570)
          (is (= rows-before (clonsol::view-rows editor)))
          (is (null (clonsol::editor-cancel editor)) "then Esc has nothing more to close here"))))))

(test what-was-written-goes-at-the-next-edit-and-a-quiet-form-shows-none
  (with-code-editor (editor "(print 1)")
    (let ((clonsol::*console* (clonsol::make-console)))
      (press editor '(:ctrl :return))
      (is (equal '("" "1 ") (output-texts editor)))
      (press editor :end " ")
      (is (null (clonsol::code-output editor)) "an edit takes the note and the output away")
      (press editor '(:ctrl :a) "(+ 1 2)" '(:ctrl :return))
      (is (equal "⇒ 3" (cdr (clonsol::code-note editor))))
      (is (null (clonsol::code-output editor)) "nothing written, no strip: ~S" (clonsol::code-output editor)))))

(test only-the-newest-lines-are-shown-and-a-low-window-shows-none
  (with-surface-ui (:width 800 :height 600)
    (with-code-editor (editor "(dotimes (i 20) (print i))")
      (let ((clonsol::*console* (clonsol::make-console)))
        (press editor '(:ctrl :return))
        (multiple-value-bind (lines hidden) (clonsol::output-screen-lines editor 800)
          (is (= clonsol::*output-rows* (length lines)))
          (is (= (- 21 clonsol::*output-rows*) hidden) "20 numbers after PRINT's first empty line")
          (is (equal "19 " (first (first (car (last lines))))) "the last line written is the last shown"))
        (is (plusp (clonsol::output-strip-height editor 800 570)))
        (is (zerop (clonsol::output-strip-height editor 800 200)) "no room to spare in a low window")
        (clonsol::layout-editor editor 0 30 800 570)
        (finishes (clonsol::draw-editor editor 0 30 800 570))))))

(test ctrl-enter-evaluates-what-is-selected
  (with-code-editor (editor (format nil "(defun f-187 ()~%  (list (+ 1 2) (error \"ikke hit\")))"))
    (let ((clonsol::*console* (clonsol::make-console))
          (buffer (clonsol::current-buffer editor)))
      ;; (+ 1 2) on the second line: columns 8 to 15.
      (clonsol::set-cursor buffer 1 8)
      (clonsol::set-cursor buffer 1 15 :select t)
      (is (equal "(+ 1 2)" (clonsol::region-text buffer)))
      (press editor '(:ctrl :return))
      (is (equal '(1 . "⇒ 3") (clonsol::code-note editor)) "only the selection, beside its line")
      (is (not (fboundp (find-symbol "F-187" (clonsol::code-package)))) "the form around it was not evaluated")
      ;; A name alone.
      (clonsol::set-cursor buffer 1 3)
      (clonsol::set-cursor buffer 1 7 :select t)
      (is (equal "list" (clonsol::region-text buffer)))
      (press editor '(:ctrl :return))
      (is (search "⇒ " (cdr (clonsol::code-note editor)))))))

(test a-selection-that-is-not-whole-forms-is-not-evaluated
  (with-code-editor (editor "(setf *halv-187* (+ 1 2))")
    (let ((clonsol::*console* (clonsol::make-console))
          (buffer (clonsol::current-buffer editor)))
      (clonsol::set-cursor buffer 0 0)
      (clonsol::set-cursor buffer 0 16 :select t)
      (press editor '(:ctrl :return))
      (is (null (clonsol::code-note editor)) "nothing was evaluated")
      (is (string= (clonsol::msg :selection-not-whole) (clonsol::editor-status editor)))
      (is (zerop (length (clonsol::console-lines clonsol::*console*))) "and no panel or error"))))

(test a-selection-of-whole-lines-shows-its-result-on-its-last-line
  (with-code-editor (editor (format nil "(+ 1 1)~%(+ 2 2)~%(+ 3 3)"))
    (let ((clonsol::*console* (clonsol::make-console))
          (buffer (clonsol::current-buffer editor)))
      (clonsol::set-cursor buffer 0 0)
      (clonsol::set-cursor buffer 2 0 :select t)
      (press editor '(:ctrl :return))
      (is (equal '(1 . "⇒ 4") (clonsol::code-note editor)) "the two lines selected, the last value")
      ;; With nothing selected Ctrl-Enter is as before: the form at the cursor.
      (clonsol::set-cursor buffer 2 3)
      (press editor '(:ctrl :return))
      (is (equal '(2 . "⇒ 6") (clonsol::code-note editor))))))
