(in-package #:clonsol-tests)

;;; The code editor, driven by scripts of keystrokes.

(def-suite editor-code-suite :in clonsol-suite)
(in-suite editor-code-suite)

(defmacro with-code-editor ((editor &optional (text "")) &body body)
  `(let ((clonsol::*cart* nil)
         (clonsol::*clipboard* ""))
     (let ((,editor (make-instance 'clonsol::code-editor)))
       (clonsol::sync-with-cart ,editor)
       (clonsol::insert-string (clonsol::current-buffer ,editor) ,text)
       (clonsol::set-cursor (clonsol::current-buffer ,editor) 0 0)
       ,@body)))

(defun press (editor &rest keys)
  "Send KEYS: a string is typed text, a keyword a key, a list (modifiers... key) a chord."
  (dolist (key keys)
    (cond ((stringp key) (clonsol::editor-text editor key))
          ((keywordp key) (clonsol::editor-event editor (clonsol::make-key-event key)))
          (t (clonsol::editor-event editor (clonsol::make-key-event (car (last key)) (butlast key)))))))

(defun text-of (editor) (clonsol::buffer-text (clonsol::current-buffer editor)))
(defun cursor-of (editor) (clonsol::cursor (clonsol::current-buffer editor)))

(test typing-and-moving
  (with-code-editor (editor)
    (press editor "(defun f ()" :return "1)")
    (is (equal (format nil "(defun f ()~%  1)") (text-of editor)) "indented as a body")
    (press editor :up :end " ;" :down :home)
    (is (equal (format nil "(defun f () ;~%  1)") (text-of editor)))
    (is (equal '(1 . 2) (cursor-of editor)) "Home goes to the first non-blank")
    (press editor :home)
    (is (equal '(1 . 0) (cursor-of editor)) "and then to the start")))

(test newline-lines-up-with-the-first-argument
  (with-code-editor (editor "  (list 1")
    (press editor :end :return "2")
    (is (equal (format nil "  (list 1~%        2") (text-of editor)))))

(test deleting
  (with-code-editor (editor (format nil "abc~%def"))
    (press editor :right :backspace)
    (is (equal (format nil "bc~%def") (text-of editor)))
    (press editor :end :delete)
    (is (equal "bcdef" (text-of editor)) "Delete at the end joins the lines")
    (press editor :backspace :backspace)
    (is (equal "def" (text-of editor)))))

(test selecting-copying-cutting-and-pasting
  (with-code-editor (editor (format nil "en to~%tre"))
    (press editor '(:shift :right) '(:shift :right) '(:ctrl :c) :end :space "" " " '(:ctrl :v))
    (is (equal (format nil "en to en~%tre") (text-of editor)))
    (press editor '(:ctrl :home) '(:shift :down) '(:ctrl :x))
    (is (equal "tre" (text-of editor)))
    (press editor '(:ctrl :end) '(:ctrl :v))
    (is (equal (format nil "treen to en~%") (text-of editor)) "cut whole line pasted at the end")
    (press editor '(:ctrl :a) "x")
    (is (equal "x" (text-of editor)) "select all, then type over it")))

(test undo-and-redo-group-typing
  (with-code-editor (editor)
    (press editor "a" "b" "c")
    (press editor :return)
    (press editor "d")
    (is (equal (format nil "abc~%d") (text-of editor)))
    (press editor '(:ctrl :z))
    (is (equal (format nil "abc~%") (text-of editor)))
    (press editor '(:ctrl :z))
    (is (equal "abc" (text-of editor)) "the newline was one step")
    (press editor '(:ctrl :z))
    (is (equal "" (text-of editor)) "typing abc was one step")
    (press editor '(:ctrl :y) '(:ctrl :y))
    (is (equal (format nil "abc~%") (text-of editor)))))

(test searching
  (with-code-editor (editor (format nil "(spr 1 0 0)~%(cls)~%(spr 2 8 8)"))
    (press editor '(:ctrl :f) "SPR" :return)
    (is (equal '(0 . 4) (cursor-of editor)))
    (press editor :return)
    (is (equal '(2 . 4) (cursor-of editor)))
    (press editor :return)
    (is (equal '(0 . 4) (cursor-of editor)) "wraps round")
    (press editor '(:ctrl :f) "x")
    (is (equal (format nil "(x 1 0 0)~%(cls)~%(spr 2 8 8)") (text-of editor))
        "Ctrl-F ends the search; typing replaces the match found")))

(test pages-and-the-buffer-ends
  (with-surface-ui (:width 600 :height 400)
    (with-code-editor (editor (format nil "~{~A~^~%~}" (loop for i below 200 collect (format nil "linje ~D" i))))
      (clonsol::layout-editor editor 0 30 600 370)
      (press editor :pagedown)
      (is (< 5 (car (cursor-of editor)) 30))
      (press editor '(:ctrl :end))
      (is (equal '(199 . 9) (cursor-of editor)))
      (press editor '(:ctrl :home))
      (is (equal '(0 . 0) (cursor-of editor))))))

(test a-big-file-stays-quick
  (with-surface-ui (:width 1200 :height 800)
    (with-code-editor (editor (format nil "~{~A~^~%~}"
                                      (loop for i below 4000
                                            collect (format nil "(defun f~D (x) (* x ~D)) ; linje ~D" i i i))))
      (clonsol::layout-editor editor 0 30 1200 770)
      (let ((start (get-internal-real-time)))
        (press editor '(:ctrl :end))
        (dotimes (i 100)
          (press editor "x" :left :up :return))
        (dotimes (i 10) (clonsol::draw-editor editor 0 30 1200 770))
        (let ((seconds (/ (- (get-internal-real-time) start) internal-time-units-per-second)))
          (format t "~&  400 edits and 10 redraws of a 4000-line file in ~D ms~%" (round (* 1000 seconds)))
          (is-in-time (< seconds 1)))))))

(test buffers-are-the-carts-code-files
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((editor (make-instance 'clonsol::code-editor)))
      (clonsol::sync-with-cart editor)
      (let ((buffer (clonsol::current-buffer editor)))
        (is (equal "main.lisp" (clonsol::buffer-file buffer)))
        (is (eql 0 (search "(defun init" (clonsol::buffer-text buffer))) "the in-package line is hidden")
        (press editor "(defvar *x* 1)" :return)
        (let ((code (cdr (assoc "main.lisp" (clonsol::cart-code clonsol::*cart*) :test #'string=))))
          (is (eql 0 (search "(in-package #:cart.test-a)" code)) "but kept in the cart")
          (is (search "(defvar *x* 1)" code)))
        (is (clonsol::autosave-cart) "autosave finds the unsaved change")
        (clonsol::handle-global-key (clonsol::make-key-event :s '(:ctrl)))
        (is (search "(defvar *x* 1)" (clonsol::file-text (cart-file "test-a" "main.lisp"))))
        (is (not (clonsol::changed-files clonsol::*cart*)) "saved")))))

(test clicking-and-dragging
  (with-surface-ui (:width 600 :height 400)
    (with-code-editor (editor (format nil "abcdef~%ghijkl"))
      (clonsol::layout-editor editor 0 30 600 370)
      (destructuring-bind (left top w h) (clonsol::text-rect editor)
        (declare (ignore w h))
        (let ((cell (clonsol::ui-cell-width clonsol::*ui*))
              (line (clonsol::ui-line-height clonsol::*ui*)))
          (clonsol::editor-press editor (+ left (* 2 cell)) (+ top 2))
          (clonsol::editor-drag editor (+ left (* 3 cell)) (+ top line 2))
          (clonsol::editor-release editor 0 0)
          (is (equal (format nil "cdef~%ghi") (clonsol::region-text (clonsol::current-buffer editor))))
          (finishes (clonsol::draw-editor editor 0 30 600 370)))))))

(test code-changed-outside-the-editor-is-shown
  ;; A file edited in Emacs, taken in by RELOAD-CART or the check for files
  ;; changed on disk: the editor shows it, and typing does not bring back the old text.
  (with-cart-home
    (let ((clonsol::*editors* '()))
      (clonsol:new-cart "test-a")
      (let ((editor (clonsol::tab-editor :code)))
        (clonsol::set-input-text editor (format nil "(defun init ()~%  1)"))
        (clonsol:save-cart)
        (write-text (cart-file "test-a" "main.lisp")
                    (format nil "(in-package #:cart.test-a)~%~%(defun init ()~%  2)~%"))
        (setf clonsol::*disk-checked* 0)
        (clonsol::take-disk-changes)
        (is (search "  2)" (text-of editor)) "~S" (text-of editor))
        (is (search "utenfra" (clonsol::code-message editor)))
        (press editor :end "; ny")
        (is (search "  2)" (cdr (assoc "main.lisp" (clonsol::cart-code clonsol::*cart*) :test #'string=))))))))

(test the-code-editors-status-takes-the-lines-it-needs
  (with-surface-ui (:width 2000 :height 700 :size 17)
    (let ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*)))
          (editor (make-instance 'clonsol::code-editor))
          (clonsol::*cart* nil))
      (clonsol::sync-with-cart editor)
      (clonsol::insert-string (clonsol::current-buffer editor) "(tilemap)")
      (clonsol::set-cursor (clonsol::current-buffer editor) 0 3)
      (with-surface-ui (:width width :height 700 :size 17)
       (let ((clonsol::*editors* (list (cons :code editor)))
            (clonsol::*tab* :code)
            (clonsol::*seat* (clonsol::make-seat)))
        ;; The shell draws the status row (item 130); the code gives it the rows it needs.
        (let ((one-line (clonsol::status-height)))
          (press editor '(:ctrl :h))
          (let ((lines (check-status-fits (clonsol::editor-status editor) (clonsol::status-width width))))
            (is (< 1 (length lines)) "the description of tilemap is longer than a line")
            (is (= (clonsol::status-height)
                   (+ one-line (* (1- (length lines)) (clonsol::ui-line-height clonsol::*ui*))))
                "the status row takes the lines the status needs")
            (clonsol::layout-editor editor 0 0 width 600)
            (finishes (clonsol::draw-editor editor 0 0 width 600)))))))))

(defmacro with-file-buffer ((editor text) &body body)
  "A code editor on a buffer made from TEXT as a file holds it (MAKE-BUFFER)."
  `(with-code-editor (,editor)
     (setf (clonsol::code-buffers ,editor) (list (clonsol::make-buffer ,text)))
     ,@body))

(test tabs-become-spaces-at-tab-stops
  (is (equal "        (print 1))" (clonsol::untabify (format nil "~C(print 1))" #\Tab))))
  (is (equal "ab      c" (clonsol::untabify (format nil "ab~Cc" #\Tab))))
  (with-file-buffer (editor (format nil "(defun f ()~%~C(print 1))" #\Tab))
    (press editor :down :end :home)
    (is (equal '(1 . 8) (cursor-of editor)) "Home goes to the first non-blank")
    (press editor :tab)
    (is (equal (format nil "(defun f ()~%  (print 1))") (text-of editor)) "Tab reindents"))
  (with-file-buffer (editor (format nil "(defun f ()~%~C(let ((a 1))" #\Tab))
    (press editor :down :end :return "a")
    (is (equal (format nil "(defun f ()~%        (let ((a 1))~%          a") (text-of editor))
        "Enter indents for the let's body")))

(test a-typed-tab-counts-as-indentation
  (is (equal (format nil "~C " #\Tab) (clonsol::line-indentation (format nil "~C x" #\Tab))))
  (with-code-editor (editor (format nil "(defun f ()~%~C(print 1))" #\Tab))
    (press editor :down :tab)
    (is (equal (format nil "(defun f ()~%  (print 1))") (text-of editor)) "the tab is replaced")))

(test windows-line-ends-are-dropped
  (with-file-buffer (editor (format nil "(print 1)~C~%(print 2)~C~%" #\Return #\Return))
    (press editor :end)
    (is (equal '(0 . 9) (cursor-of editor)) "End stops before the return")
    (is (equal (format nil "(print 1)~%(print 2)~%") (text-of editor)))))

(test a-cart-file-with-tabs-and-crlf-is-saved-plain
  (with-cart-home
    (let ((clonsol::*editors* '()))
      (clonsol:new-cart "test-a")
      (write-text (cart-file "test-a" "main.lisp")
                  (format nil "(in-package #:cart.test-a)~C~%~C~%(defun init ()~C~%~C1)~C~%"
                          #\Return #\Return #\Return #\Tab #\Return))
      (setf clonsol::*disk-checked* 0)
      (clonsol::take-disk-changes)
      (let ((editor (clonsol::tab-editor :code)))
        (is (equal (format nil "(defun init ()~%        1)~%") (text-of editor)) "~S" (text-of editor))
        (press editor :down :tab)
        (clonsol:save-cart)
        (is (equal (format nil "(in-package #:cart.test-a)~%~%(defun init ()~%  1)~%")
                   (clonsol::file-text (cart-file "test-a" "main.lisp"))))))))

(test editor-code-undo-never-reaches-another-cart
  ;; item 072: the other cart's text never comes back into this one's file
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((editor (make-instance 'clonsol::code-editor)))
      (clonsol::sync-with-cart editor)
      (press editor "(defun from-a () 1)" :return "(defun more () 2)")
      (clonsol::undo (clonsol::editor-undo editor))
      (clonsol:new-cart "test-b")
      (let ((before (cdr (first (clonsol::cart-code clonsol::*cart*)))))
        (press editor '(:ctrl :z) '(:ctrl :y))
        (is (undo-and-redo-do-nothing-p editor))
        (is (equal before (cdr (first (clonsol::cart-code clonsol::*cart*)))))
        (is (search "cart.test-b" before))))))

;;; Scrolling, the goal column and modified keys (item 077).

(defun click-at (editor line column)
  "Click the text at LINE, COLUMN of the view."
  (destructuring-bind (left top width height) (clonsol::text-rect editor)
    (declare (ignore width height))
    (clonsol::editor-press editor (+ left (* column (clonsol::ui-cell-width clonsol::*ui*)))
                           (+ top 2 (* line (clonsol::ui-line-height clonsol::*ui*))))
    (clonsol::editor-release editor 0 0)))

(test the-wheel-scrolls-away-from-the-cursor
  (with-surface-ui (:width 600 :height 400)
    (with-code-editor (editor (format nil "~{~A~^~%~}" (loop for i below 200 collect (format nil "(linje ~D)" i))))
      (clonsol::layout-editor editor 0 30 600 370)
      (clonsol::editor-update editor)       ; as a frame does before drawing (item 160)
      (clonsol::draw-editor editor 0 30 600 370)
      (clonsol::editor-wheel editor 100 100 -5)
      (clonsol::editor-update editor)       ; as a frame does before drawing (item 160)
      (clonsol::draw-editor editor 0 30 600 370)
      (is (= 15 (clonsol::code-top editor)) "the view stays where the wheel put it")
      (clonsol::editor-wheel editor 100 100 -1)
      (clonsol::editor-update editor)       ; as a frame does before drawing (item 160)
      (clonsol::draw-editor editor 0 30 600 370)
      (is (= 18 (clonsol::code-top editor)))
      (press editor :down)
      (clonsol::editor-update editor)       ; as a frame does before drawing (item 160)
      (clonsol::draw-editor editor 0 30 600 370)
      (is (= 1 (clonsol::code-top editor)) "moving the cursor brings it back into view")
      (clonsol::editor-wheel editor 100 100 -10)
      (press editor "x")
      (clonsol::editor-update editor)       ; as a frame does before drawing (item 160)
      (clonsol::draw-editor editor 0 30 600 370)
      (is (= 1 (clonsol::code-top editor)) "and so does typing"))))

(test up-and-down-forget-the-goal-after-a-jump
  (with-surface-ui (:width 640 :height 400)
    (with-code-editor (editor (format nil "~{~A~^~%~}" (make-list 3 :initial-element "aaaaaaaaaaaaaaaaaaaa")))
      (clonsol::layout-editor editor 0 0 640 400)
      (clonsol::draw-editor editor 0 0 640 400)
      (clonsol::set-cursor (clonsol::current-buffer editor) 0 15)
      (press editor :down)
      (is (equal '(1 . 15) (cursor-of editor)))
      (click-at editor 0 2)
      (is (equal '(0 . 2) (cursor-of editor)))
      (press editor :down)
      (is (equal '(1 . 2) (cursor-of editor)) "a click sets a new column")
      (press editor :end :down '(:ctrl :home) :down)
      (is (equal '(1 . 0) (cursor-of editor)) "so does Ctrl-Home")
      (press editor :end '(:ctrl :f) "aaa" :return '(:ctrl :f) :down)
      (is (equal '(2 . 3) (cursor-of editor)) "and finding text"))))

(test shift-does-not-stop-enter-backspace-delete-and-tab
  (with-code-editor (editor "(print 1)")
    (press editor :end '(:shift :return))
    (is (equal (format nil "(print 1)~%") (text-of editor)) "Shift-Enter")
    (press editor '(:shift :backspace))
    (is (equal "(print 1)" (text-of editor)) "Shift-Backspace")
    (press editor :home '(:shift :delete))
    (is (equal "print 1)" (text-of editor)) "Shift-Delete")
    (press editor "  " '(:shift :tab))
    (is (equal "print 1)" (text-of editor)) "Shift-Tab indents")
    (press editor :end '(:shift :keypad-enter))
    (is (equal (format nil "print 1)~%") (text-of editor)) "Shift with Keypad Enter")))

;;; The system clipboard (item 081).

(test pasting-text-from-another-program
  (let ((outside (format nil "(defun f (x)~C~%~C\"(\" (* x 2))~C~%" #\Return #\Tab #\Return)))
    (with-code-editor (editor "(list)")
      (with-fake-clipboard (outside)
        (press editor :end :left '(:ctrl :v))
        (is (equal (format nil "(list(defun f (x)~%        \"(\" (* x 2))~%)") (text-of editor))
            "lines, CRLF and tabs as they were meant, nothing closing itself: ~S" (text-of editor))
        (is (equal '(2 . 0) (cursor-of editor)))))))

(test copying-reaches-other-programs
  (let ((outside "noe annet"))
    (with-code-editor (editor (format nil "(cls 1)~%(spr 2 8 8)"))
      (with-fake-clipboard (outside)
        (press editor '(:ctrl :a) '(:ctrl :c))
        (is (equal (format nil "(cls 1)~%(spr 2 8 8)") outside) "Ctrl-C")
        (press editor '(:ctrl :home) '(:shift :end) '(:ctrl :x))
        (is (equal "(cls 1)" outside) "Ctrl-X")
        (is (equal (format nil "~%(spr 2 8 8)") (text-of editor)))
        (press editor '(:ctrl :v))
        (is (equal (format nil "(cls 1)~%(spr 2 8 8)") (text-of editor)) "and back")))))

(test without-a-system-clipboard-the-editor-keeps-its-own
  (with-code-editor (editor "abc")
    (let ((clonsol::*platform* nil))
      (press editor '(:shift :right) '(:ctrl :c) :end '(:ctrl :v))
      (is (equal "abca" (text-of editor))))))

;;; Undo in the file it belongs to (item 155): each buffer has its own stack.

(defmacro with-two-files ((editor) &body body)
  "A code editor with the files a.lisp and b.lisp, a.lisp shown, as the code editor tab."
  `(with-code-editor (,editor)
     (setf (clonsol::code-buffers ,editor)
           (list (clonsol::make-buffer "(a)" :file "a.lisp") (clonsol::make-buffer "(b)" :file "b.lisp")))
     (let ((clonsol::*editors* (list (cons :code ,editor)))
           (clonsol::*tab* :code))
       ,@body)))

(defun file-text-of (editor index)
  (clonsol::buffer-text (nth index (clonsol::code-buffers editor))))

(test undo-never-changes-a-file-that-is-not-shown
  (with-two-files (editor)
    (press editor :end "x" "y")
    (press editor '(:ctrl :pagedown))
    (is (= 1 (clonsol::current-index editor)))
    (press editor '(:ctrl :z))
    (is (= 1 (clonsol::current-index editor)))
    (is (equal "(b)" (file-text-of editor 1)) "b.lisp has nothing to undo")
    (is (equal "(a)xy" (file-text-of editor 0)) "and a.lisp, not shown, keeps its typing")
    (press editor '(:ctrl :pageup) '(:ctrl :z))
    (is (equal "(a)" (file-text-of editor 0)) "in a.lisp, Ctrl-Z undoes it")))

(test typing-after-a-jump-to-another-file-is-its-own-step
  (with-two-files (editor)
    (press editor :end "x")
    (is (clonsol::show-source "b.lisp" 0))
    (press editor :end "y")
    (is (equal "(b)y" (file-text-of editor 1)))
    (press editor '(:ctrl :z))
    (is (equal "(b)" (file-text-of editor 1)) "b.lisp's typing is undone")
    (is (equal "(a)x" (file-text-of editor 0)) "a.lisp's stays")))

(test typing-after-a-search-or-undo-is-a-new-step
  (with-code-editor (editor (format nil "abc~%abc"))
    (press editor "x" '(:ctrl :f) "abc" :return :return '(:ctrl :f) :end "y")
    (is (equal (format nil "xabc~%abcy") (text-of editor)))
    (press editor '(:ctrl :z))
    (is (equal (format nil "xabc~%abc") (text-of editor)) "only the typing after the search")
    (press editor '(:ctrl :y) "z" '(:ctrl :z))
    (is (equal (format nil "xabc~%abcy") (text-of editor)) "typing after redo is a step of its own")))

;;; The evaluation's note and the parenthesis mark go with their text (item 156).

(test undo-takes-the-evaluations-note-away
  (with-surface-ui (:width 600 :height 400)
    (with-code-editor (editor "(+ 1 2)")
      (let ((clonsol::*console* (clonsol::make-console)))
        (clonsol::layout-editor editor 0 30 600 370)
        (press editor :end :return '(:ctrl :shift :return))
        (is (eql 1 (car (clonsol::code-note editor))) "the note is on the new last line")
        (press editor '(:ctrl :z))
        (is (null (clonsol::code-note editor)))
        (finishes (clonsol::draw-editor editor 0 30 600 370))
        (setf (clonsol::code-note editor) (cons 5 "⇒ 3"))
        (finishes (clonsol::draw-editor editor 0 30 600 370) "a note past the end is not drawn")))))

(test another-file-shows-no-note
  (with-surface-ui (:width 600 :height 400)
    (with-two-files (editor)
      (setf (first (clonsol::code-buffers editor))
            (clonsol::make-buffer (format nil "~{~A~^~%~}" (loop for i below 30 collect (format nil "(+ ~D 1)" i)))
                                  :file "a.lisp"))
      (let ((clonsol::*console* (clonsol::make-console)))
        (clonsol::layout-editor editor 0 30 600 370)
        (press editor '(:ctrl :end) '(:ctrl :return))
        (is (eql 29 (car (clonsol::code-note editor))))
        (press editor '(:ctrl :pagedown))
        (is (null (clonsol::code-note editor)))
        (finishes (clonsol::draw-editor editor 0 30 600 370))))))

(test undo-takes-the-red-mark-away
  (with-surface-ui (:width 600 :height 400)
    (with-code-editor (editor "(list 1)")
      (clonsol::layout-editor editor 0 30 600 370)
      (flet ((problem () (clonsol::buffer-problem editor (clonsol::current-buffer editor)))
             (status () (clonsol::code-status editor (clonsol::current-buffer editor))))
        (press editor :end :backspace)
        (clonsol::draw-editor editor 0 30 600 370)
        (is (equal '(:open-paren 0 0) (problem)))
        (is (search (clonsol::problem-message (problem)) (status)))
        (press editor '(:ctrl :z))
        (finishes (clonsol::draw-editor editor 0 30 600 370))
        (is (null (problem)) "no red mark")
        (is (not (search "aldri lukket" (status))) "and no problem in the status line: ~A" (status))
        (press editor '(:ctrl :y))
        (is (equal '(:open-paren 0 0) (problem)) "redo brings it back")))))

;;; Typing in a long file (item 145).

(defmacro recording-calls ((name calls) &body body)
  "Run BODY with CALLS the list of first arguments FUNCTION NAME was called with."
  `(let ((,calls '()))
     (sb-int:encapsulate ',name 'record-calls
                         (lambda (function &rest arguments)
                           (push (first arguments) ,calls)
                           (apply function arguments)))
     (unwind-protect (progn ,@body)
       (sb-int:unencapsulate ',name 'record-calls))))

(test a-key-in-a-long-file-works-on-the-lines-it-changed
  (with-cart-home
    (clonsol:new-cart "test-a")
    (with-surface-ui (:width 1200 :height 800)
      (let ((editor (make-instance 'clonsol::code-editor))
            (lines (loop for i below 2000 collect (format nil "(defun f~D (x) (* x ~D)) ; linje ~D" i i i))))
        (clonsol::sync-with-cart editor)
        (clonsol::set-input-text editor (format nil "~{~A~^~%~}" lines))
        (clonsol::layout-editor editor 0 30 1200 770)
        (clonsol::move editor #'clonsol::set-cursor 1000 0)
        (clonsol::draw-editor editor 0 30 1200 770)
        (setf (clonsol::code-top editor) 990)
        (clonsol::draw-editor editor 0 30 1200 770)
        (let ((bottom (+ 990 (floor (fourth (clonsol::text-rect editor)) (clonsol::ui-line-height clonsol::*ui*)))))
          (recording-calls (clonsol::buffer-text joined)
            (press editor :end "x")
            (recording-calls (clonsol::scan-lisp scanned)
              (clonsol::layout-editor editor 0 30 1200 770)
              (clonsol::draw-editor editor 0 30 1200 770)
              (is (= 990 (clonsol::code-top editor)))
              (is (null joined) "the lines were not joined into one text")
              (is (plusp (length scanned)))
              (let ((shown (loop for n from 1000 below bottom
                                 collect (clonsol::buffer-line-text (clonsol::current-buffer editor) n))))
                (is (every (lambda (text) (find-if (lambda (line) (eql 0 (search text line))) shown)) scanned)
                    "only lines from the edit to the bottom of the screen were scanned: ~S"
                    (remove-if (lambda (text) (find text shown :test #'string=)) scanned)))))
          (let ((code (cdr (assoc "main.lisp" (clonsol::cart-stored-code clonsol::*cart*) :test #'string=))))
            (is (not (search "; linje 1000x" code)) "the cart's code is not made at every key"))
          (is (clonsol::cart-dirty clonsol::*cart*) "but the cart is marked unsaved at once")
          (is (search "; linje 1000x" (cdr (assoc "main.lisp" (clonsol::cart-code clonsol::*cart*) :test #'string=)))
              "reading the cart's code puts the typing in"))))))

(test the-red-mark-from-the-lines-scans-is-paren-problems
  ;; BUFFER-PAREN-PROBLEM finds from the lines' scans what PAREN-PROBLEM finds in the text.
  (dolist (text (list "(defun f ()~%  (+ 1 2)" "(+ 1 2))" "(f \"abc" "(f \"a)b\" #\\() ; ("
                      "(a)~%(b~%  (c))~%(d)" "(a)~%(b (c~%d)) (e)~%" "(a))~%(b" "(a~%\"x~%y" ")"
                      "(cls 1)~%#| gammel kode:~%(defun f ()" "(defun f ()~%  \"Lag en ( liste~%  her.\"~%  1)"
                      "" "(a (b) (c~%" "(print \"a\\\"\"~%)"))
    (let* ((text (format nil text))
           (expected (multiple-value-bind (kind offset) (clonsol::paren-problem text)
                       (and kind (multiple-value-call #'list kind (clonsol::offset-position text offset))))))
      (is (equal expected (clonsol::buffer-paren-problem (clonsol::make-buffer text))) "~S" text))))

;;; File tabs, words, the scroll bar and searching back (item 142).

(defun tab-y (editor)
  "A window pixel row in the row of file tabs."
  (+ 2 (clonsol::widget-y (clonsol::code-file-tabs editor))))

(defun tab-x (editor what)
  "The middle of the tab (a file index, :previous or :next) as the code editor shows it."
  (destructuring-bind (left top width) (clonsol::tab-row editor)
    (declare (ignore top))
    (let ((item (find what (clonsol::tab-items editor left width) :key #'first)))
      (and item (floor (+ (second item) (third item)) 2)))))

(test a-press-on-a-tab-shows-its-file
  (with-surface-ui (:width 800 :height 400)
    (with-two-files (editor)
      (clonsol::layout-editor editor 0 30 800 370)
      (clonsol::editor-press editor (tab-x editor 1) (tab-y editor))
      (clonsol::editor-release editor 0 0)
      (is (= 1 (clonsol::current-index editor)))
      (is (equal "(b)" (text-of editor)))
      (clonsol::editor-press editor (tab-x editor 0) (tab-y editor))
      (is (= 0 (clonsol::current-index editor)))
      (is (null (tab-x editor :previous)) "no arrows when the tabs fit")
      (finishes (clonsol::draw-editor editor 0 30 800 370)))))

(test the-current-tab-stays-in-view
  (with-surface-ui (:width 2000 :height 400)
    (let ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*))))
      (with-code-editor (editor)
        (setf (clonsol::code-buffers editor)
              (loop for i below 12 collect (clonsol::make-buffer "" :file (format nil "fil-nummer-~D.lisp" i))))
        (clonsol::layout-editor editor 0 30 width 370)
        (flet ((shown () (remove-if-not #'integerp
                                        (mapcar #'first (clonsol::tab-items editor 0 width))))
               (inside-p (what)
                 (let ((item (find what (clonsol::tab-items editor 0 width) :key #'first)))
                   (and item (<= 0 (second item)) (<= (third item) width)))))
          (is (< (length (shown)) 12) "not all twelve fit")
          (is (inside-p :previous))
          (is (inside-p :next))
          (dotimes (i 11) (press editor '(:ctrl :pagedown)))
          (is (= 11 (clonsol::current-index editor)))
          (is (member 11 (shown)) "the last file's tab is shown")
          (is (inside-p 11) "and whole")
          (is (not (member 0 (shown))))
          (clonsol::editor-press editor (tab-x editor :previous) (tab-y editor))
          (is (= 10 (clonsol::current-index editor)) "‹ shows the file before")
          (clonsol::editor-press editor (tab-x editor :next) (tab-y editor))
          (is (= 11 (clonsol::current-index editor)) "› the file after")
          (press editor '(:ctrl :pagedown))
          (is (= 0 (clonsol::current-index editor)))
          (is (member 0 (shown)) "back at the first, it is shown")
          (finishes (clonsol::draw-editor editor 0 30 width 370)))))))

(test moving-and-deleting-by-words
  (with-code-editor (editor (format nil "(defun ny-ball (retning)~%  (cls 1))"))
    (press editor '(:ctrl :right))
    (is (equal '(0 . 6) (cursor-of editor)) "past defun")
    (press editor '(:ctrl :right))
    (is (equal '(0 . 14) (cursor-of editor)) "ny-ball is one word")
    (press editor '(:ctrl :right) '(:ctrl :right))
    (is (equal '(0 . 24) (cursor-of editor)) "past retning, to the line's end")
    (press editor '(:ctrl :right))
    (is (equal '(1 . 0) (cursor-of editor)) "then to the next line")
    (press editor '(:ctrl :left) '(:ctrl :left))
    (is (equal '(0 . 16) (cursor-of editor)) "back to the start of retning")
    (press editor '(:ctrl :left))
    (is (equal '(0 . 7) (cursor-of editor)) "and of ny-ball")
    (press editor '(:ctrl :shift :right))
    (is (equal "ny-ball" (clonsol::region-text (clonsol::current-buffer editor))) "Shift selects")
    (press editor :right '(:ctrl :backspace))
    (is (equal (format nil "(defun (retning)~%  (cls 1))") (text-of editor)) "Ctrl-Backspace")
    (press editor '(:ctrl :delete))
    (is (equal (format nil "(defun )~%  (cls 1))") (text-of editor)) "Ctrl-Delete")
    (press editor '(:ctrl :z))
    (is (equal (format nil "(defun (retning)~%  (cls 1))") (text-of editor)) "each is one undo step")))

(test double-and-triple-clicks
  (with-surface-ui (:width 600 :height 400)
    (with-code-editor (editor (format nil "(defun ny-ball (retning)~%  (cls 1))"))
      (clonsol::layout-editor editor 0 30 600 370)
      (flet ((selected () (clonsol::region-text (clonsol::current-buffer editor))))
        (click-at editor 0 9)
        (is (null (selected)))
        (click-at editor 0 9)
        (is (equal "ny-ball" (selected)) "a double click selects the symbol")
        (click-at editor 0 9)
        (is (equal (format nil "(defun ny-ball (retning)~%") (selected)) "a triple click the line")
        (setf (clonsol::code-clicks editor) nil)
        (click-at editor 1 4)
        (click-at editor 1 4)
        (is (equal "cls" (selected)))))))

(test the-scroll-bar-shows-the-view-and-can-be-dragged
  (with-surface-ui (:width 600 :height 400)
    (with-code-editor (editor (format nil "~{~A~^~%~}" (loop for i below 200 collect (format nil "(linje ~D)" i))))
      (clonsol::layout-editor editor 0 30 600 370)
      (clonsol::draw-editor editor 0 30 600 370)
      (let ((rows (clonsol::view-rows editor)))
        (multiple-value-bind (x width top height thumb-top thumb) (clonsol::scroll-bar editor)
          (declare (ignore width))
          (is (= top thumb-top) "at the top of the file")
          (is (<= (abs (- thumb (round (* height rows) 200))) 1) "as long as the part shown: ~D" thumb)
          (setf (clonsol::code-top editor) (- 200 rows))
          (is (= (+ top height) (+ (nth-value 4 (clonsol::scroll-bar editor)) thumb)) "at the end")
          (setf (clonsol::code-top editor) 0)
          ;; Drag the thumb half way down.
          (clonsol::editor-press editor (1+ x) (+ thumb-top 2))
          (clonsol::editor-drag editor (1+ x) (+ thumb-top 2 (floor (- height thumb) 2)))
          (clonsol::editor-release editor 0 0)
          (is (<= (abs (- (clonsol::code-top editor) (floor (- 200 rows) 2))) 1)
              "half way: line ~D" (clonsol::code-top editor))
          (is (equal '(0 . 0) (cursor-of editor)) "the cursor stays")
          (clonsol::draw-editor editor 0 30 600 370)
          (is (<= (abs (- (clonsol::code-top editor) (floor (- 200 rows) 2))) 1) "and the view with it")
          ;; A press below the thumb jumps there.
          (clonsol::editor-press editor (1+ x) (+ top height -1))
          (clonsol::editor-release editor 0 0)
          (is (= (- 200 rows) (clonsol::code-top editor)) "a press at the bottom shows the end"))))))

(test a-click-on-the-last-pixel-column-of-the-text-places-the-cursor
  ;; Item 161: the text is a widget, whose far edge is outside it as every widget's is.
  (with-surface-ui (:width 600 :height 400)
    (with-code-editor (editor (make-string 200 :initial-element #\a))
      (clonsol::layout-editor editor 0 30 600 370)
      (destructuring-bind (left top width height) (clonsol::text-rect editor)
        (declare (ignore height))
        (let ((column (round (1- width) (clonsol::ui-cell-width clonsol::*ui*))))
          (clonsol::editor-press editor (+ left width -1) (+ top 2))
          (clonsol::editor-release editor (+ left width -1) (+ top 2))
          (is (equal (cons 0 column) (cursor-of editor)) "the cursor at column ~D" column)
          (clonsol::editor-press editor (+ left width) (+ top 2))
          (is (clonsol::scroll-dragging editor) "one pixel further is the scroll bar")
          (clonsol::editor-release editor (+ left width) (+ top 2))
          (is (equal (cons 0 column) (cursor-of editor)) "which leaves the cursor where it was"))))))

(test shift-enter-finds-the-match-before
  (with-surface-ui (:width 600 :height 400)
    (with-code-editor (editor (format nil "(spr 1 0 0)~%(cls)~%(spr 2 8 8) (spr 3)"))
      (clonsol::layout-editor editor 0 30 600 370)
      (press editor '(:ctrl :f) "spr" :return :return)
      (is (equal '(2 . 4) (cursor-of editor)))
      (press editor '(:shift :return))
      (is (equal '(0 . 4) (cursor-of editor)) "the match before")
      (press editor '(:shift :return))
      (is (equal '(2 . 16) (cursor-of editor)) "wrapping round to the last")
      (press editor '(:shift :keypad-enter))
      (is (equal '(2 . 4) (cursor-of editor)))
      (is (equal '(1 13) (clonsol::line-matches "(spr 2 8 8) (SPR 3)" "spr")) "every match on a line")
      (finishes (clonsol::draw-editor editor 0 30 600 370)))))

;;; The code editor's keys in its help (item 130).

(defun chord-label (chord)
  "The way the code editor's help writes CHORD, e.g. (:ctrl :shift :return) as Ctrl-Shift-Enter."
  (format nil "~{~A~^-~}"
          (mapcar (lambda (key)
                    (case key
                      (:ctrl "Ctrl") (:shift "Shift") (:return "Enter") (:space "mellomrom")
                      (:pageup "PageUp") (:pagedown "PageDown")
                      (t (string-upcase (string key)))))
                  chord)))

(defun command-key-chords ()
  "Every chord COMMAND-KEY tests for, read from its source."
  (with-open-file (in (asdf:system-relative-pathname "clonsol" "src/editor-code.lisp"))
    (let ((*package* (find-package '#:clonsol.editors)))
      (loop for form = (read in nil in)
            until (eq form in)
            when (and (consp form) (eq (first form) 'defun) (symbolp (second form))
                      (string= (second form) "COMMAND-KEY"))
              return (let ((chords '()))
                       (labels ((walk (x)
                                  (when (consp x)
                                    (if (and (symbolp (first x)) (string= (first x) "CHORD-P")
                                             (consp (third x)))
                                        (push (second (third x)) chords)
                                        (progn (walk (car x)) (walk (cdr x)))))))
                         (walk form))
                       (remove-if (lambda (chord) (member :keypad-enter chord)) chords))))))

(test the-code-help-lists-every-chord
  (let ((help (clonsol::msg :code-help))
        (chords (command-key-chords)))
    (is (< 10 (length chords)))
    (dolist (chord chords)
      (is (search (chord-label chord) help) "the help names ~A" (chord-label chord)))))

(test f12-shows-the-code-editors-keys-and-question-mark-is-typed
  (with-shell
    (clonsol::show-tab :code)
    (clonsol::handle-shell-input (list (clonsol::make-key-event :text-input '() nil "?")))
    (is (not (clonsol::tab-help-shown-p)) "? is typed")
    (clonsol::handle-shell-input (list (key :f12)))
    (is (clonsol::tab-help-shown-p) "F12 shows the keys")
    (finishes (clonsol::draw-shell))
    (is (search "F12" (clonsol::tab-status)))))

;;; The cart's code files from the code editor (item 169).

(defmacro with-cart-editor ((editor name) &body body)
  "A code editor on the new cart NAME, as the code tab of a shell 960 pixels wide."
  `(with-cart-home
     (with-surface-ui (:width 960 :height 400)
       (with-test-loop
         (let ((clonsol::*console* nil)
               (clonsol::*seat* (clonsol::make-seat)))
           (clonsol:new-cart ,name)
           (let* ((,editor (make-instance 'clonsol::code-editor))
                  (clonsol::*editors* (list (cons :code ,editor)))
                  (clonsol::*tab* :code))
             (clonsol::sync-with-cart ,editor)
             (clonsol::layout-editor ,editor 0 30 960 370)
             ,@body))))))

(defun editor-file-names (editor)
  (mapcar #'clonsol::buffer-file (clonsol::code-buffers editor)))

(defun cart-code-names ()
  (mapcar #'car (clonsol::cart-code clonsol::*cart*)))

(defun shown-file (editor)
  (clonsol::buffer-file (clonsol::current-buffer editor)))

(defun press-file-tab (editor what)
  (clonsol::editor-press editor (tab-x editor what) (tab-y editor))
  (clonsol::editor-release editor 0 0))

(defun choose-in-file-menu (editor message)
  "Open the menu of the file shown and make the choice labelled with MESSAGE."
  (press-file-tab editor (clonsol::current-index editor))
  (let* ((menu (clonsol::code-file-menu editor))
         (index (position (clonsol::msg message) (clonsol::menu-items menu) :key #'first :test #'string=)))
    (clonsol::choose-menu-item menu index)))

(test ctrl-n-makes-a-code-file-after-the-one-shown
  (with-cart-editor (editor "filer")
    (press editor '(:ctrl :n))
    (is (string= (clonsol::msg :file-naming-help) (clonsol::editor-status editor)))
    (press editor "Fiender")
    (finishes (clonsol::draw-editor editor 0 30 960 370))
    (press editor :return)
    (is (null (clonsol::file-naming editor)))
    (is (equal '("main.lisp" "fiender.lisp") (cart-code-names)))
    (is (equal (cart-code-names) (editor-file-names editor)))
    (is (string= "fiender.lisp" (shown-file editor)) "the new file is shown")
    (is (string= "" (text-of editor)) "empty: its in-package line is hidden")
    (is (search "fiender.lisp" (clonsol::notice)))
    (press editor "(defun fiende () 1)")
    (is (search "(in-package #:cart.filer)" (cdr (assoc "fiender.lisp" (clonsol::cart-code clonsol::*cart*)
                                                        :test #'string=))))
    (is (search "fiende" (cdr (assoc "fiender.lisp" (clonsol::cart-code clonsol::*cart*) :test #'string=)))
        "what is typed in it goes into the cart")
    (clonsol::editor-update editor)
    (is (string= "(defun fiende () 1)" (text-of editor)) "and is not taken for a change from outside")
    (is (null (clonsol::code-message editor)))
    (clonsol:save-cart)
    (is-true (probe-file (merge-pathnames "fiender.lisp" (clonsol::cart-directory-path clonsol::*cart*))))
    (clonsol:reload-cart)
    (is (fboundp (find-symbol "FIENDE" "CART.FILER")) "the cart loads it")))

(test the-button-after-the-tabs-begins-a-new-file
  (with-cart-editor (editor "filer")
    (is-true (tab-x editor :new) "shown with one file too")
    (press-file-tab editor :new)
    (is (equal '(:new . "") (clonsol::file-naming editor)))
    (press editor "a" :backspace "b" :return)
    (is (equal '("main.lisp" "b.lisp") (cart-code-names)))))

(test a-name-that-cannot-be-used-is-explained-and-esc-leaves
  (with-cart-editor (editor "filer")
    (press editor '(:ctrl :n) "main")
    (is (string= (clonsol::msg :file-exists "main.lisp") (clonsol::editor-status editor)))
    (press editor :return)
    (is-true (clonsol::file-naming editor) "Enter does nothing while the name cannot be used")
    (is (equal '("main.lisp") (cart-code-names)))
    (is-true (clonsol::editor-cancel editor))
    (is (null (clonsol::file-naming editor)))
    (press editor "zzz")
    (is (search "zzz" (text-of editor)) "typing goes to the code again")))

(test the-shown-files-tab-opens-its-menu
  (with-cart-editor (editor "filer")
    (press-file-tab editor 0)
    (is (eq (clonsol::code-file-menu editor) (clonsol::editor-overlay editor)))
    (finishes (clonsol::draw-editor editor 0 30 960 370))
    (is (null (second (assoc (clonsol::msg :file-menu-delete) (clonsol::menu-items (clonsol::code-file-menu editor))
                             :test #'string=)))
        "a cart's only file cannot be deleted")
    (let ((before (text-of editor)))
      (press editor "zzz" :down)
      (is (string= before (text-of editor)) "while it is open, keys go to it"))
    (is-true (clonsol::editor-cancel editor) "Esc closes it")
    (is (null (clonsol::editor-overlay editor)))))

(test a-file-is-renamed-with-its-undo-history
  (with-cart-editor (editor "filer")
    (press editor :end " ; ny")
    (choose-in-file-menu editor :file-menu-rename)
    (is (equal '(:rename . "") (clonsol::file-naming editor)))
    (press editor "start" :return)
    (is (equal '("start.lisp") (cart-code-names)))
    (is (equal '("start.lisp") (getf (clonsol::cart-metadata clonsol::*cart*) :code)))
    (is (string= "start.lisp" (shown-file editor)))
    (is (search "; ny" (text-of editor)))
    (clonsol::editor-update editor)
    (is (null (clonsol::code-message editor)) "not a change from outside")
    (press editor '(:ctrl :z))
    (is (not (search "; ny" (text-of editor))) "Ctrl-Z still undoes what was typed before")
    (choose-in-file-menu editor :file-menu-rename)
    (press editor "start" :return)
    (is (null (clonsol::file-naming editor)) "its own name is no problem")
    (is (equal '("start.lisp") (cart-code-names)))))

(test files-move-left-and-right
  (with-cart-editor (editor "filer")
    (press editor '(:ctrl :n) "to" :return)
    (is (equal '("main.lisp" "to.lisp") (cart-code-names)))
    (choose-in-file-menu editor :file-menu-left)
    (is (equal '("to.lisp" "main.lisp") (cart-code-names)))
    (is (equal (cart-code-names) (editor-file-names editor)))
    (is (string= "to.lisp" (shown-file editor)) "the file moved is still the one shown")
    (press-file-tab editor 0)
    (is (null (second (assoc (clonsol::msg :file-menu-left) (clonsol::menu-items (clonsol::code-file-menu editor))
                             :test #'string=)))
        "the first file cannot go further left")))

(test a-deleted-file-comes-back-with-ctrl-z
  (with-cart-editor (editor "filer")
    (press editor '(:ctrl :n) "ting" :return "(defvar *ting* 1)")
    (choose-in-file-menu editor :file-menu-delete)
    (is (equal '("main.lisp") (cart-code-names)))
    (is (equal '("main.lisp") (editor-file-names editor)))
    (is (string= "main.lisp" (shown-file editor)))
    (is (search "Ctrl-Z" (clonsol::notice)))
    (clonsol::undo-in-editor editor)
    (is (equal '("main.lisp" "ting.lisp") (cart-code-names)))
    (is (string= "ting.lisp" (shown-file editor)))
    (is (string= "(defvar *ting* 1)" (text-of editor)))
    (press editor '(:ctrl :z))
    (is (string= "" (text-of editor)) "with its own undo history")
    (is (search "*ting*" (progn (press editor '(:ctrl :y)) (text-of editor))))
    ;; Deleted again, and a new file takes its name: undoing gives it another.
    (choose-in-file-menu editor :file-menu-delete)
    (press editor '(:ctrl :n) "ting" :return)
    (press editor '(:ctrl :pageup))
    (is (string= "main.lisp" (shown-file editor)))
    (clonsol::undo-in-editor editor)
    (is (equal '("main.lisp" "ting-2.lisp" "ting.lisp") (cart-code-names)))
    (is (equal (cart-code-names) (editor-file-names editor)))))

(test without-a-game-there-are-no-files-to-make
  (with-surface-ui (:width 960 :height 400)
    (with-code-editor (editor)
      (let ((clonsol::*seat* (clonsol::make-seat)))
        (clonsol::layout-editor editor 0 30 960 370)
        (press editor '(:ctrl :n))
        (is (null (clonsol::file-naming editor)))
        (is (string= (clonsol::msg :no-cart) (clonsol::notice)))
        (finishes (clonsol::draw-editor editor 0 30 960 370))))))
