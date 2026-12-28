(in-package #:clonsol-tests)

;;; Widgets and undo, driven by synthetic events; the shell's tabs.

(def-suite ui-suite :in clonsol-suite)
(in-suite ui-suite)

(defun undo-steps (editor-or-stack)
  "The changes an editor's undo stack (or the stack) holds, newest first; the
editors' tests count them through this, since only ui.lisp reads the stack
(item 162)."
  (clonsol::undo-stack-done (if (typep editor-or-stack 'clonsol::undo-stack)
                                editor-or-stack
                                (clonsol::editor-undo editor-or-stack))))


(test undo-and-redo
  (let ((stack (clonsol::make-undo-stack))
        (value 0))
    (flet ((set-to (new)
             (let ((old value))
               (clonsol::perform stack (format nil "sett ~D" new)
                                 (lambda () (setf value new))
                                 (lambda () (setf value old))))))
      (set-to 1) (set-to 2) (set-to 3)
      (is (equal "sett 3" (clonsol::undo stack)))
      (is (= 2 value))
      (clonsol::undo stack)
      (is (= 1 value))
      (is (equal "sett 2" (clonsol::redo stack)))
      (is (= 2 value))
      (set-to 9)
      (is (null (clonsol::redo stack)) "a new change forgets what was undone")
      (clonsol::undo stack) (clonsol::undo stack) (clonsol::undo stack)
      (is (= 0 value))
      (is (null (clonsol::undo stack))))))

(defun undo-and-redo-do-nothing-p (editor)
  "True if EDITOR's undo and redo find nothing to take back or do again."
  (let ((stack (clonsol::editor-undo editor)))
    (and (null (clonsol::undo stack)) (null (clonsol::redo stack)))))

(test undo-forgets-the-changes-made-to-another-cart
  ;; item 072
  (let ((stack (clonsol::make-undo-stack))
        (clonsol::*cart* (clonsol::make-cart :name "a"))
        (value 0))
    (clonsol::perform stack "en" (lambda () (setf value 1)) (lambda () (setf value 0)))
    (clonsol::perform stack "to" (lambda () (setf value 2)) (lambda () (setf value 1)))
    (clonsol::undo stack)
    (let ((clonsol::*cart* (clonsol::make-cart :name "b")))
      (is (null (clonsol::undo stack)) "nothing to undo in another cart")
      (is (null (clonsol::redo stack)) "nor to redo")
      (is (= 1 value))
      (clonsol::perform stack "tre" (lambda () (setf value 3)) (lambda () (setf value 1)))
      (is (equal "tre" (clonsol::undo stack)) "its own changes are undone as before"))
    (is (null (clonsol::undo stack)) "and the first cart's are gone when it comes back")))

;;; Item 162: one way to group changes into one undo step.

(test amending-the-last-change-makes-one-step
  (let ((stack (clonsol::make-undo-stack)) (value 0) (run (list :typing)))
    (clonsol::perform stack "før" (lambda () (setf value 1)) (lambda () (setf value 0)))
    (is (not (clonsol::amend-last-change stack run (lambda () (setf value 9))))
        "the newest change was not made under the token")
    (let ((clonsol::*gesture* run))
      (clonsol::perform stack "skriv" (lambda () (setf value 2)) (lambda () (setf value 1))))
    (setf value 3)
    (is (clonsol::amend-last-change stack run (lambda () (setf value 3))))
    (is (not (clonsol::amend-last-change stack nil (lambda () (setf value 4)))) "nil is no token")
    (is (equal "skriv" (clonsol::undo stack)) "the run is one step")
    (is (= 1 value))
    (is (equal "skriv" (clonsol::redo stack)))
    (is (= 3 value) "redone to where the run ended")
    (clonsol::undo stack)
    (clonsol::undo stack)
    (is (= 0 value))))

(test a-gesture-is-one-step
  (let ((stack (clonsol::make-undo-stack)) (value 0))
    (let ((clonsol::*gesture* (list :drag)))
      (dotimes (i 5)
        (let ((old value) (new (1+ i)))
          (clonsol::perform stack "dra" (lambda () (setf value new)) (lambda () (setf value old))))))
    (is (= 5 value))
    (is (equal "dra" (clonsol::undo stack)))
    (is (= 0 value) "back to before the gesture")
    (is (null (clonsol::undo stack)) "in one step")))

(test held-changes-are-performed-as-one-when-the-gesture-ends
  (let* ((stack (clonsol::make-undo-stack))
         (cells (vector 0 0 0 0))
         (held (clonsol::hold-changes stack (lambda () (copy-seq cells))
                                      (lambda (state) (replace cells state)))))
    (dotimes (i 4) (setf (aref cells i) 7))
    (is (null (clonsol::undo stack)) "nothing is performed while the gesture lasts")
    (is (equalp #(0 0 0 0) (clonsol::held-before held)))
    (is (equal "strek" (clonsol::finish-held held "strek")))
    (is (equalp #(7 7 7 7) cells))
    (clonsol::undo stack)
    (is (equalp #(0 0 0 0) cells) "one step")
    (clonsol::redo stack)
    (is (equalp #(7 7 7 7) cells))
    (let ((held (clonsol::hold-changes stack (lambda () (copy-seq cells))
                                       (lambda (state) (replace cells state)))))
      (is (null (clonsol::finish-held held "ingenting")) "no change, no step")
      (is (equal "strek" (clonsol::undo stack))))))

(test held-changes-can-keep-less-than-they-take
  ;; COMPACT keeps only the cells that changed, from the first.
  (let* ((stack (clonsol::make-undo-stack))
         (cells (vector 1 2 3 4))
         (kept '()))
    (flet ((compact (before after)
             (let ((from (mismatch before after)))
               (push (- (length before) from) kept)
               (values (cons from (subseq before from)) (cons from (subseq after from)))))
           (restore (state)
             (if (consp state) (replace cells (cdr state) :start1 (car state)) (replace cells state))))
      (clonsol::perform-changes stack "slutt" (lambda () (copy-seq cells)) #'restore
                                (lambda () (setf (aref cells 3) 9)) :compact #'compact)
      (is (equal '(1) kept) "only the last cell is kept")
      (clonsol::undo stack)
      (is (equalp #(1 2 3 4) cells))
      (clonsol::redo stack)
      (is (equalp #(1 2 3 9) cells)))))

(test reset-undo-forgets-everything
  (let ((stack (clonsol::make-undo-stack)) (value 0))
    (clonsol::perform stack "en" (lambda () (setf value 1)) (lambda () (setf value 0)))
    (clonsol::perform stack "to" (lambda () (setf value 2)) (lambda () (setf value 1)))
    (clonsol::undo stack)
    (clonsol::reset-undo stack)
    (is (null (clonsol::undo stack)))
    (is (null (clonsol::redo stack)))
    (is (= 1 value))))

(test undo-keys
  ;; Through EDITOR-UNDO-KEY, as the shell gives an editor its keys (item 166).
  (let* ((clonsol::*seat* (clonsol::make-seat))
         (editor (make-instance 'clonsol::editor))
         (stack (clonsol::editor-undo editor))
         (value 0))
    (clonsol::perform stack "x" (lambda () (setf value 1)) (lambda () (setf value 0)))
    (is (clonsol::editor-undo-key editor (clonsol::make-key-event :z '(:ctrl))))
    (is (= 0 value))
    (is (clonsol::editor-undo-key editor (clonsol::make-key-event :y '(:ctrl))))
    (is (= 1 value))
    (clonsol::editor-undo-key editor (clonsol::make-key-event :z '(:ctrl)))
    (is (clonsol::editor-undo-key editor (clonsol::make-key-event :z '(:ctrl :shift))))
    (is (= 1 value))
    (is (not (clonsol::editor-undo-key editor (clonsol::make-key-event :z))))))

(defun key (k &optional modifiers) (clonsol::make-key-event k modifiers))

(test button
  (let* ((clicks 0)
         (button (clonsol::place (clonsol::make-button :label "OK" :action (lambda () (incf clicks)))
                                 10 10 40 20)))
    (clonsol::widget-press button 15 15)
    (clonsol::widget-release button 15 15)
    (is (= 1 clicks))
    (clonsol::widget-press button 15 15)
    (clonsol::widget-release button 200 15)
    (is (= 1 clicks) "releasing outside cancels")
    (is (clonsol::widget-key button (key :return)))
    (is (= 2 clicks))
    (is (clonsol::widget-key button (key :keypad-enter)) "Keypad Enter too")
    (is (= 3 clicks))))

(test toggle
  (let* ((seen '())
         (toggle (clonsol::place (clonsol::make-toggle :label "Lyd" :on-change (lambda (v) (push v seen)))
                                 0 0 50 20)))
    (clonsol::widget-press toggle 5 5)
    (clonsol::widget-key toggle (key :space))
    (is (equal '(nil t) seen))
    (is (not (clonsol::toggle-value toggle)))
    (is (clonsol::widget-key toggle (key :keypad-enter)))
    (is (clonsol::toggle-value toggle) "Keypad Enter flips it")))

(test number-field
  (let* ((field (clonsol::place (clonsol::make-number-field :value 5 :minimum 0 :maximum 7)
                                0 0 100 20)))
    (clonsol::widget-press field 90 5)
    (is (= 6 (clonsol::number-field-value field)) "the right arrow adds")
    (clonsol::widget-press field 10 5)
    (is (= 5 (clonsol::number-field-value field)) "the left arrow takes away")
    (clonsol::widget-wheel field 10)
    (is (= 7 (clonsol::number-field-value field)) "kept within its range")
    (clonsol::widget-key field (key :down))
    (is (= 6 (clonsol::number-field-value field)))
    (is (not (clonsol::widget-key field (key :a))))))

(test palette-picker
  (let* ((picked nil)
         (picker (clonsol::place (clonsol::make-palette-picker :on-change (lambda (c) (setf picked c)))
                                 100 100 80 80)))
    (clonsol::widget-press picker 105 105)
    (is (eql 0 picked))
    (clonsol::widget-press picker 175 145)
    (is (eql 11 picked) "column 3, row 2")
    (clonsol::widget-key picker (key :down))
    (is (eql 15 picked))
    (clonsol::widget-key picker (key :right))
    (is (eql 0 picked) "wraps around")))

(test every-swatch-shows-on-the-panel
  (with-surface-ui (:width 200 :height 200)
    (let* ((picker (clonsol::place (clonsol::make-palette-picker :selected 9) 10 10 81 81))
           (panel (clonsol::ui-color-rgb :panel)))
      (is (= panel (clonsol::color-rgb 1)) "colour 1 is the panels'")
      (clonsol::draw-widget picker)
      (let ((pixels (clonsol::read-ui-pixels)))
        (is (equal '(30 10 20 20) (clonsol::swatch-rect picker 1)))
        (dolist (edge (list (list 30 20) (list 50 20) (list 40 10) (list 40 30)))
          (is (/= panel (apply #'ui-pixel pixels edge))
              "the edge of swatch 1 at ~A differs from the panel" edge))
        (is (= panel (ui-pixel pixels 40 20)) "swatch 1 itself is colour 1")
        ;; Swatch 9 is column 1, row 2.
        (is (= (clonsol::ui-color-rgb :text) (ui-pixel pixels 40 50)) "the selected swatch is framed")))))

(test a-palette-of-eight-columns
  (with-surface-ui (:width 400 :height 200)
    (let ((picker (clonsol::place (clonsol::make-palette-picker :columns 8) 10 10 321 61)))
      (is (equal '(130 40 40 30) (clonsol::swatch-rect picker 11)) "wider than high where the room is")
      (loop for colour below 16
            do (destructuring-bind (x y width height) (clonsol::swatch-rect picker colour)
                 (clonsol::widget-press picker (+ x (floor width 2)) (+ y (floor height 2)))
                 (is (= colour (clonsol::palette-picker-selected picker)) "a press on ~D picks it" colour))))))

(defun tap (widget x y)
  (clonsol::widget-press widget x y)
  (clonsol::widget-release widget x y))

(defun picker-centre (picker sprite)
  "The window pixel at the middle of SPRITE's cell in PICKER."
  (multiple-value-bind (x y size) (clonsol::sprite-cell picker sprite)
    (list (+ x (floor size 2)) (+ y (floor size 2)))))

(test sprite-picker
  ;; Item 137: the sheet as it is, 16 sprites a row; 26 pixels a sprite, 6 rows of 16.
  (let* ((picked nil)
         (picker (clonsol::place (clonsol::make-sprite-picker :on-change (lambda (n) (setf picked n)))
                                 0 0 (+ 416 (clonsol::picker-bar-width)) 160)))
    (is (= 26 (clonsol::sprite-cell-size picker)))
    (is (= 6 (clonsol::picker-rows picker)))
    (dolist (sprite '(0 1 15 17 18 80))
      (is (equal (list (* 26 (mod sprite 16)) (* 26 (floor sprite 16)) 26)
                 (multiple-value-list (clonsol::sprite-cell picker sprite)))
          "sprite ~D is in column ~D, row ~D" sprite (mod sprite 16) (floor sprite 16)))
    (is (null (clonsol::sprite-cell picker 96)) "row 6 is scrolled out of view")
    (apply #'tap picker (picker-centre picker 17))
    (is (eql 17 picked) "a press on a sprite chooses it")
    (clonsol::widget-wheel picker -100)
    (is (= 10 (clonsol::sprite-picker-scroll picker)) "the wheel reaches the sheet's last rows")
    (apply #'tap picker (picker-centre picker 255))
    (is (eql 255 picked) "the last sprite")
    (clonsol::widget-wheel picker 2)
    (is (= 8 (clonsol::sprite-picker-scroll picker)))
    (clonsol::widget-key picker (key :up))
    (is (eql 239 picked))
    (clonsol::widget-key picker (key :right))
    (is (eql 240 picked) "the arrows go along the sheet")
    (clonsol::widget-wheel picker 100)
    (clonsol::widget-key picker (key :down))
    (is (eql 0 picked) "past the last sprite to the first")
    (is (= 0 (clonsol::sprite-picker-scroll picker)) "and the view follows the choice")))

(test the-sprite-picker-s-scroll-bar
  (let* ((picker (clonsol::place (clonsol::make-sprite-picker) 0 0 (+ 416 (clonsol::picker-bar-width)) 160))
         (bar-x (+ 416 2)))
    (is (clonsol::on-scroll-bar-p picker bar-x))
    (is (equal '(0 58) (multiple-value-list (clonsol::scroll-thumb picker))) "the thumb shows 6 rows of 16")
    (clonsol::widget-press picker bar-x 10)
    (clonsol::widget-drag picker bar-x 400)
    (clonsol::widget-release picker bar-x 400)
    (is (= 10 (clonsol::sprite-picker-scroll picker)) "dragged to the end, the last rows show")
    (is (clonsol::sprite-cell picker 255))
    (is (equal '(97 58) (multiple-value-list (clonsol::scroll-thumb picker))) "the thumb at the bottom")
    (clonsol::widget-press picker bar-x 5)
    (is (= 0 (clonsol::sprite-picker-scroll picker)) "a press above the thumb takes it there")
    (clonsol::widget-release picker bar-x 5)))

(test dragging-the-sprites-scrolls-and-a-tap-chooses
  (let* ((picked nil)
         (picker (clonsol::place (clonsol::make-sprite-picker :on-change (lambda (n) (setf picked n)))
                                 0 0 (+ 416 (clonsol::picker-bar-width)) 160)))
    (clonsol::widget-press picker 30 150)
    (clonsol::widget-drag picker 30 100)
    (clonsol::widget-drag picker 30 20)
    (clonsol::widget-release picker 30 20)
    (is (= 5 (clonsol::sprite-picker-scroll picker)) "dragged up 130 pixels, 5 rows")
    (is (null picked) "a drag chooses nothing")
    (tap picker 30 10)
    (is (eql 81 picked) "a tap on row 0 of the view is row 5 of the sheet")))

(test the-sprite-picker-s-frame-covers-the-block
  (with-surface-ui (:width 500 :height 200)
    (let ((picker (clonsol::place (clonsol::make-sprite-picker :selected 17) 0 0 (+ 416 (clonsol::picker-bar-width)) 160)))
      (clonsol::set-picker-span picker 2 2)
      (clonsol::draw-widget picker)
      (let ((pixels (clonsol::read-ui-pixels))
            (cursor (clonsol::color-rgb 10)))
        (is (= cursor (ui-pixel pixels 26 26)) "the frame's top left is sprite 17's")
        (is (= cursor (ui-pixel pixels (+ 26 51) 26)) "its right edge is sprite 18's")
        (is (= cursor (ui-pixel pixels 26 (+ 26 51))) "its bottom edge is sprite 33's")
        (is (/= cursor (ui-pixel pixels (+ 26 77) 26)) "not sprite 19's")))))

(test colour-0-is-a-checker-in-the-picker
  (with-surface-ui (:width 500 :height 200)
    (let ((picker (clonsol::place (clonsol::make-sprite-picker :selected 255) 0 0 (+ 416 (clonsol::picker-bar-width)) 160))
          (clonsol::*sheet* (clonsol::make-sheet))
          (clonsol::*cart* nil))
      (dotimes (y 8) (dotimes (x 8) (clonsol:sset (+ 8 x) y 7)))
      (clonsol::draw-widget picker)
      (let ((pixels (clonsol::read-ui-pixels))
            (checker (mapcar (lambda (rgb) (logand #xffffff rgb)) clonsol::*checker-rgb*)))
        (is (equal checker (list (ui-pixel pixels 3 3) (ui-pixel pixels 16 3))) "sprite 0 is all colour 0")
        (is (= (clonsol::color-rgb 7) (ui-pixel pixels 30 6)) "sprite 1 is colour 7")))))

(test widgets-draw
  (with-surface-ui (:width 400 :height 300)
    (dolist (widget (list (clonsol::place (clonsol::make-button :label "Kjør") 0 0 80 24)
                          (clonsol::place (clonsol::make-toggle :label "Lyd" :value t) 0 30 80 24)
                          (clonsol::place (clonsol::make-number-field :label "Fart" :value 8) 0 60 120 24)
                          (clonsol::place (clonsol::make-palette-picker) 150 0 80 80)
                          (clonsol::place (clonsol::make-sprite-picker) 250 0 128 128)))
      (finishes (clonsol::draw-widget widget)))
    (finishes (clonsol::draw-tooltip "Dette er et hint" 390 290))
    (is (inked-box))))

;;; The shell.

(defmacro with-shell (&body body)
  `(with-surface-ui (:width 900 :height 500)
     (with-test-loop
       (let ((clonsol::*console* (clonsol::make-console))
             (clonsol::*tab* :console)
             (clonsol::*editors* '())
             (clonsol::*seat* (clonsol::make-seat)))
         (clonsol::draw-shell)
         ,@body))))

(test function-keys-reach-every-tab
  (with-shell
    (loop for (tab key) in clonsol::*tabs*
          do (clonsol::handle-shell-input (list (key key)))
             (is (eq tab clonsol::*tab*))
             (finishes (clonsol::draw-shell)))))

(test clicking-a-tab
  (with-shell
    (destructuring-bind (tab x0 x1 &rest row) (find :map (clonsol::seat-tab-rects clonsol::*seat*) :key #'first)
      (declare (ignore tab row))
      (clonsol::input-mouse-motion clonsol::*input* (floor (+ x0 x1) 2) 5)
      (clonsol::input-mouse-button clonsol::*input* 1 t)
      (clonsol::step-input clonsol::*input*)
      (clonsol::handle-shell-input '())
      (is (eq :map clonsol::*tab*)))))

(test running-the-cart-from-any-tab
  (with-cart-home
    (with-shell
      (clonsol:new-cart "test-a")
      (clonsol::show-tab :sprites)
      (clonsol::handle-global-key (key :r '(:ctrl)))
      (is (eq :game clonsol::*mode*) "Ctrl-R")
      (clonsol:stop-cart)
      (clonsol::show-tab :music)
      (clonsol::draw-shell)
      (destructuring-bind (name x0 x1 &rest row) (find :run (clonsol::seat-tab-rects clonsol::*seat*) :key #'first)
        (declare (ignore name row))
        (clonsol::input-mouse-motion clonsol::*input* (floor (+ x0 x1) 2) 5)
        (clonsol::input-mouse-button clonsol::*input* 1 t)
        (clonsol::step-input clonsol::*input*)
        (clonsol::handle-shell-input '())
        (is (eq :game clonsol::*mode*) "the run button")))))

(test held-ctrl-r-runs-init-once
  (with-cart-home
    (with-shell
      (clonsol:new-cart "test-repeat")
      (let ((inits 0))
        (setf (fdefinition (intern "INIT" (clonsol::ensure-cart-package "test-repeat")))
              (lambda () (incf inits)))
        (dolist (repeat '(nil t t t))
          (is (clonsol::handle-global-key (clonsol::make-key-event :r '(:ctrl) repeat))))
        (is (= 1 inits))
        (clonsol::handle-global-key (key :r '(:ctrl)))
        (is (= 2 inits) "a new press runs it again")))))

(test ctrl-s-saves-from-every-tab
  (with-cart-home
    (with-shell
      (let ((clonsol::*seat* (clonsol::make-seat)))
        (clonsol::handle-global-key (key :s '(:ctrl)))
        (is (search "Ingen spill" (clonsol::notice)) "no cart open: said why")
        (clonsol:new-cart "test-a")
        (loop for tab in '(:code :sprites :map :sfx :music :score :console)
              for i from 0
              do (clonsol::show-tab tab)
                 (clonsol::draw-shell)
                 (setf (aref (clonsol::cart-sheet clonsol::*cart*) i) 9
                       (clonsol::seat-notice clonsol::*seat*) nil)
                 (clonsol::input-key-down clonsol::*input* :s :modifiers '(:ctrl))
                 (clonsol::handle-keys)
                 (is (null (clonsol::changed-files clonsol::*cart*)) "~A saved" tab)
                 (is (equal "Lagret test-a." (clonsol::notice)) "~A says so" tab)
                 (finishes (clonsol::draw-shell))
                 (clonsol::input-key-down clonsol::*input* :left)
                 (clonsol::handle-keys)
                 (is (null (clonsol::notice)) "the next key hides the notice"))))))

(test a-failed-save-is-explained
  (with-cart-home
    (with-shell
      (let ((clonsol::*seat* (clonsol::make-seat)))
        (clonsol:new-cart "test-a")
        (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 9)
        (sb-int:encapsulate 'clonsol::write-cart 'fail
                            (lambda (function cart) (declare (ignore function cart))
                              (error "No space left on device")))
        (unwind-protect (clonsol::save-key)
          (sb-int:unencapsulate 'clonsol::write-cart 'fail))
        (is (search "Klarte ikke å lagre" (clonsol::notice)))
        (is (clonsol::changed-files clonsol::*cart*) "the change is still there to save")))))

(test a-shown-tooltip-leaves-clicks-alone
  ;; Once a tooltip showed, *HOVER* had three elements and TRACK-HOVER failed
  ;; every frame before the mouse state was kept: a held button pressed the
  ;; widget again each frame, and the tooltip stayed in every tab.
  (with-shell
    (let ((clonsol::*tooltip-delay* -1)
          (clonsol::*seat* (clonsol::make-seat)))
      (clonsol::show-tab :sprites)
      (clonsol::draw-shell)
      (let* ((field (clonsol::editor-block-field (clonsol::tab-editor :sprites)))
             (x (+ (clonsol::widget-x field) (clonsol::widget-width field) -10))
             (y (+ (clonsol::widget-y field) 5)))
        (clonsol::input-mouse-motion clonsol::*input* x y)
        (clonsol::handle-shell-input '())
        (clonsol::handle-shell-input '())
        (is (clonsol::hover-shown (clonsol::seat-hover clonsol::*seat*)) "the tooltip shows")
        (clonsol::input-mouse-button clonsol::*input* 1 t)
        (dotimes (i 5) (clonsol::handle-shell-input '()))
        (is (= 2 (clonsol::number-field-value field)) "one press, one step")
        (clonsol::input-mouse-button clonsol::*input* 1 nil)
        (clonsol::handle-shell-input '())
        (clonsol::show-tab :map)
        (clonsol::handle-shell-input '())
        (is (not (eq field (clonsol::hover-widget (clonsol::seat-hover clonsol::*seat*)))) "the tooltip goes with its tab")))))

(defclass counting-editor (clonsol::editor) ((value :initform 0 :accessor counted)))

(defmethod clonsol::editor-key ((editor counting-editor) event)
  (when (eq (clonsol::key-event-key event) :up)
    (let ((old (counted editor)))
      (clonsol::perform (clonsol::editor-undo editor) "opp"
                        (lambda () (setf (counted editor) (1+ old)))
                        (lambda () (setf (counted editor) old))))
    t))

(test undo-is-the-same-in-every-editor
  (with-shell
    (let ((clonsol::*editor-makers* '()))
      (clonsol::register-editor :sfx (lambda () (make-instance 'counting-editor)))
      (clonsol::show-tab :sfx)
      (let ((editor (clonsol::tab-editor :sfx)))
        (clonsol::handle-shell-input (list (key :up) (key :up)))
        (is (= 2 (counted editor)))
        (clonsol::handle-shell-input (list (key :z '(:ctrl))))
        (is (= 1 (counted editor)))
        (clonsol::handle-shell-input (list (key :y '(:ctrl))))
        (is (= 2 (counted editor)))))))

(defclass clicked-editor (clonsol::editor) ((log :initform '() :accessor click-log)))

(defmethod clonsol::editor-press ((editor clicked-editor) x y)
  (push :press (click-log editor)))

(defmethod clonsol::editor-release ((editor clicked-editor) x y)
  (push :release (click-log editor)))

(test a-tap-within-one-frame-clicks
  ;; A touchpad tap presses and releases between two frames (item 059).
  (with-shell
    (let ((clonsol::*editor-makers* '()))
      (clonsol::register-editor :sfx (lambda () (make-instance 'clicked-editor)))
      (clonsol::register-editor :map (lambda () (make-instance 'clicked-editor)))
      (clonsol::show-tab :sfx)
      (clonsol::input-mouse-motion clonsol::*input* 200 200)
      (flet ((tap ()
               (clonsol::input-mouse-button clonsol::*input* 1 t)
               (clonsol::input-mouse-button clonsol::*input* 1 nil)
               (clonsol::step-input clonsol::*input*)
               (clonsol::handle-shell-input '())
               (clonsol::step-input clonsol::*input*)
               (clonsol::handle-shell-input '())))
        (tap)
        (is (equal '(:press :release) (reverse (click-log (clonsol::tab-editor :sfx)))))
        (tap)
        (is (= 4 (length (click-log (clonsol::tab-editor :sfx)))) "every tap counts"))
      (destructuring-bind (tab x0 x1 &rest row) (find :map (clonsol::seat-tab-rects clonsol::*seat*) :key #'first)
        (declare (ignore tab row))
        (clonsol::input-mouse-motion clonsol::*input* (floor (+ x0 x1) 2) 5)
        (clonsol::input-mouse-button clonsol::*input* 1 t)
        (clonsol::input-mouse-button clonsol::*input* 1 nil)
        (clonsol::step-input clonsol::*input*)
        (clonsol::handle-shell-input '())
        (is (eq :map clonsol::*tab*) "a tapped tab")))))

(test altgr-keys-are-no-plain-key-shortcuts
  ;; Item 061: with AltGr as a modifier of its own, AltGr+7 types { and
  ;; AltGr+E types EUR, and neither is the plain key's shortcut.
  (with-shell
    (flet ((altgr (tab key)
             (clonsol::show-tab tab)
             (clonsol::draw-shell)
             (clonsol::editor-key (clonsol::tab-editor tab)
                                  (key key '(:altgr)))))
      (let ((sfx (clonsol::tab-editor :sfx)))
        (setf (clonsol::sfx-view sfx) :tracker (clonsol::sfx-field sfx) 2)
        (dolist (k '(:|7| :|2| :e :f :p :s :space))
          (is (not (altgr :score k)) "score ~S" k)
          (is (not (altgr :sfx k)) "sfx ~S" k)
          (is (not (altgr :sprites k)) "sprites ~S" k)
          (is (not (altgr :map k)) "map ~S" k))
        (is (eq :pencil (clonsol::editor-tool (clonsol::tab-editor :sprites))))
        (is (eq :place (clonsol::map-tool (clonsol::tab-editor :map))))
        (is (clonsol::editor-key (clonsol::tab-editor :map) (key :f)) "the plain key still works")
        (is (eq :fill (clonsol::map-tool (clonsol::tab-editor :map))))))))

(test every-tab-has-an-editor
  (dolist (tab (remove :console (mapcar #'first clonsol::*tabs*)))
    (is (assoc tab clonsol::*editor-makers*) "no editor for ~S" tab)))

;;; Status lines at the narrowest supported width (item 044).

(defun status-words (text)
  (remove "" (uiop:split-string text :separator " ") :test #'string=))

(defun check-status-fits (text width)
  (let ((lines (clonsol::status-lines text width))
        (columns (floor width (clonsol::ui-cell-width clonsol::*ui*))))
    (is (every (lambda (line) (<= (length line) columns)) lines)
        "a status line is wider than ~D columns: ~S" columns lines)
    (is (equal (status-words text) (status-words (format nil "~{~A~^ ~}" lines)))
        "nothing of ~S is lost" text)
    lines))

(test status-lines-fit-at-the-narrowest-width
  (with-surface-ui (:width 2000 :height 700 :size 17)
    (let* ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*)))
           (status-width (clonsol::status-width width)))
      (with-test-loop
        (let ((clonsol::*console* (clonsol::make-console))
              (clonsol::*editors* '()))
          (loop for (tab text-function) in '((:sprites clonsol::sprite-status-text)
                                             (:map clonsol::map-status-text)
                                             (:sfx clonsol::sfx-status-text)
                                             (:music clonsol::music-status))
                do (let ((editor (clonsol::tab-editor tab)))
                     (clonsol::layout-editor editor 0 30 width 650)
                     (finishes (clonsol::draw-editor editor 0 30 width 650))
                     (check-status-fits (funcall text-function editor) status-width)))
          (is (= 1 (length (check-status-fits (clonsol::music-status (clonsol::tab-editor :music))
                                              status-width)))
              "the music editor's status is one line now its key hints are in the help (item 130)"))))))

;;; Small windows (item 075).

(defun draw-error (thunk)
  "The first error THUNK signals, even one CALL-GUARDED would catch, or nil."
  (block nil
    (handler-bind ((error (lambda (condition) (return condition))))
      (funcall thunk)
      nil)))

(defparameter *small-sizes*
  '((1 1) (1 500) (900 1) (5 5) (20 20) (30 500) (40 300) (100 40) (200 500) (279 500) (900 39))
  "Window sizes, in pixels, at which every tab and the restart panel must still draw.")

(test every-tab-draws-in-a-small-window
  (with-cart-home
    (loop for (width height) in *small-sizes*
          do (with-surface-ui (:width width :height height)
               (with-test-loop
                 (let ((clonsol::*console* (clonsol::make-console))
                       (clonsol::*editors* '())
                       (clonsol::*seat* (clonsol::make-seat)))
                   (clonsol:new-cart (format nil "test-small-~D-~D" width height))
                   (loop for (tab) in clonsol::*tabs*
                         do (setf clonsol::*tab* tab)
                            (is (null (draw-error (lambda () (clonsol::draw-shell) (clonsol::draw-shell))))
                                "~A at ~Dx~D" tab width height))
                   (loop for tab in '(:console :code :score)
                         do (setf clonsol::*tab* tab)
                            (with-test-panel (panel)
                              (setf (clonsol::panel-expanded panel) '(0))
                              (is (null (draw-error (lambda () (clonsol::draw-panel-screen panel))))
                                  "the panel over ~A at ~Dx~D" tab width height)))))))))

;;; Undo and redo from the tab bar, and the key help ? shows.

(defun click-bar (name)
  "Click the tab bar's button or tab NAME."
  (destructuring-bind (hit x0 x1 &rest row) (find name (clonsol::seat-tab-rects clonsol::*seat*) :key #'first)
    (declare (ignore hit row))
    (clonsol::input-mouse-motion clonsol::*input* (floor (+ x0 x1) 2) 5)
    (clonsol::input-mouse-button clonsol::*input* 1 t)
    (clonsol::input-mouse-button clonsol::*input* 1 nil)
    (clonsol::step-input clonsol::*input*)
    (clonsol::handle-shell-input '())
    (clonsol::step-input clonsol::*input*)
    (clonsol::handle-shell-input '())))

(test the-tab-bar-undoes-and-redoes-in-every-editor
  (with-cart-home
    (with-shell
      (clonsol:new-cart "test-bar-undo")
      (clonsol::draw-shell)
      (is (null (find :undo (clonsol::seat-tab-rects clonsol::*seat*) :key #'first)) "the console has no undo button")
      (dolist (tab '(:code :sprites :map :sfx :music :score))
        (clonsol::show-tab tab)
        (clonsol::draw-shell)
        (is (find :undo (clonsol::seat-tab-rects clonsol::*seat*) :key #'first) "~A has an undo button" tab)
        (is (find :redo (clonsol::seat-tab-rects clonsol::*seat*) :key #'first) "~A has a redo button" tab)
        (is (eq :off (clonsol::bar-button-colour :undo)) "~A: nothing to undo yet" tab))
      (clonsol::show-tab :sprites)
      (let ((editor (clonsol::tab-editor :sprites)))
        (setf (clonsol::editor-tool editor) :pencil)
        (multiple-value-bind (ox oy) (clonsol::sprite-origin (clonsol::editor-sprite editor))
          (clonsol::change-sheet editor "speil"
                                 (lambda () (clonsol::apply-tool editor :pencil ox oy ox oy))))
        (clonsol::draw-shell)
        (is (eq :text (clonsol::bar-button-colour :undo)))
        (click-bar :undo)
        (is (null (clonsol::undo-stack-done (clonsol::editor-undo editor))) "the button undid it")
        (is (search "Angret «speil»" (clonsol::notice)))
        (clonsol::draw-shell)
        (click-bar :redo)
        (is (= 1 (length (clonsol::undo-stack-done (clonsol::editor-undo editor)))) "the button redid it")
        (is (search "Gjorde om «speil»" (clonsol::notice)))
        (clonsol::handle-shell-input (list (key :z '(:ctrl))))
        (is (search "Angret" (clonsol::notice)) "Ctrl-Z says what it undid")
        (clonsol::handle-shell-input (list (key :z '(:ctrl))))
        (is (search "ingenting å angre" (clonsol::notice)))))))

(test the-tab-bar-fits-at-the-narrowest-width
  (with-surface-ui (:width 2000 :height 300 :size 17)
    (let ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*))))
      (with-surface-ui (:width width :height 300 :size 17)
        (with-test-loop
          (let ((clonsol::*console* (clonsol::make-console))
                (clonsol::*editors* '()))
            (dolist (tab '(:console :sprites :score))
              (setf clonsol::*tab* tab)
              (clonsol::draw-shell)
              (let ((rects (sort (copy-list (clonsol::seat-tab-rects clonsol::*seat*)) #'< :key #'second)))
                (is (find :run rects :key #'first))
                (is (<= (third (car (last rects))) width) "~A: the buttons fit" tab)
                (is (loop for (a b) on rects while b always (<= (third a) (second b)))
                    "~A: nothing overlaps" tab)))))))))

(test question-mark-shows-the-keys-of-the-editor-it-is-pressed-in
  (with-shell
    (dolist (tab '(:sprites :map :sfx :music :score))
      (clonsol::show-tab tab)
      (let ((editor (clonsol::tab-editor tab)))
        (clonsol::handle-shell-input (list (clonsol::make-key-event :text-input '() nil "?")))
        (is (clonsol::editor-help-shown editor) "? opens the help in ~A" tab)
        (finishes (clonsol::draw-shell))
        (is (search "Ctrl-Z" (format nil "~{~A~%~}" (clonsol::editor-help-lines editor 800)))
            "~A's help tells how to undo" tab)
        (clonsol::handle-shell-input (list (clonsol::make-key-event :text-input '() nil "?")))
        (is (not (clonsol::editor-help-shown editor)) "? again closes it in ~A" tab)))
    (clonsol::show-tab :sprites)
    (let ((editor (clonsol::tab-editor :sprites)))
      (clonsol::handle-shell-input (list (clonsol::make-key-event :text-input '() nil "?")))
      (clonsol::draw-shell)
      (clonsol::input-mouse-motion clonsol::*input* 200 200)
      (clonsol::input-mouse-button clonsol::*input* 1 t)
      (clonsol::step-input clonsol::*input*)
      (clonsol::handle-shell-input '())
      (is (not (clonsol::editor-help-shown editor)) "a click closes it")
      (is (null (clonsol::undo-stack-done (clonsol::editor-undo editor))) "and draws nothing"))
    (clonsol::show-tab :code)
    (let ((editor (clonsol::tab-editor :code)))
      (clonsol::handle-shell-input (list (clonsol::make-key-event :text-input '() nil "?")))
      (is (not (clonsol::editor-help-shown editor)) "in the code editor ? is typed"))))

(test the-help-fits-a-narrow-window
  (with-surface-ui (:width 2000 :height 300 :size 17)
    (let ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*))))
      (with-test-loop
        (let ((clonsol::*editors* '()))
          (dolist (tab '(:sprites :map :sfx :music :score))
            (let ((lines (clonsol::editor-help-lines (clonsol::tab-editor tab) (- width 16))))
              (is (every (lambda (line) (<= (length line) (floor (- width 16) (clonsol::ui-cell-width clonsol::*ui*))))
                         lines)
                  "~A's help fits" tab))))))))

;;; A pointer alone: save and ? in the tab bar, a long press for a tooltip,
;;; a stop button over the game (item 092).

(defun click-bar-button (name)
  (let ((rect (find name (clonsol::seat-tab-rects clonsol::*seat*) :key #'first)))
    (clonsol::bar-click (floor (+ (second rect) (third rect)) 2) (fourth rect))))

(test the-save-button-saves-and-is-dim-with-nothing-to-save
  (with-cart-home
    (with-shell
      (let ((clonsol::*seat* (clonsol::make-seat)))
        (clonsol:new-cart "test-a")
        (dolist (tab '(:console :sprites :code))
          (clonsol::show-tab tab)
          (clonsol::draw-shell)
          (is (find :save (clonsol::seat-tab-rects clonsol::*seat*) :key #'first) "~A has a save button" tab))
        (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 9)
        (clonsol::check-unsaved)            ; a change outside the editors is found by looking
        (is (eq :text (clonsol::bar-button-colour :save)) "bright with something to save")
        (click-bar-button :save)
        (is (null (clonsol::changed-files clonsol::*cart*)))
        (is (equal "Lagret test-a." (clonsol::notice)))
        (is (eq :off (clonsol::bar-button-colour :save)) "dim once saved")))))

(defun sprite-change (value)
  "Change sprite pixel 0 to VALUE through the sprite editor's undo stack, as its tools do."
  (let ((sheet (clonsol::cart-sheet clonsol::*cart*))
        (old (aref (clonsol::cart-sheet clonsol::*cart*) 0)))
    (clonsol::perform (clonsol::editor-undo (clonsol::tab-editor :sprites)) "x"
                      (lambda () (setf (aref sheet 0) value))
                      (lambda () (setf (aref sheet 0) old)))))

(test the-save-button-knows-at-once-without-writing-the-cart-out
  ;; Item 113: no once-a-second comparison while drawing.
  (with-cart-home
    (with-shell
      (let ((clonsol::*seat* (clonsol::make-seat))
            (written 0))
        (clonsol:new-cart "test-a")
        (clonsol::show-tab :sprites)
        (is (eq :off (clonsol::bar-button-colour :save)) "a new cart has nothing to save")
        (sprite-change 9)
        (is (eq :text (clonsol::bar-button-colour :save)) "an editor's change shows at once")
        (sb-int:encapsulate 'clonsol::cart-files 'count
                            (lambda (function cart) (incf written) (funcall function cart)))
        (unwind-protect (dotimes (i 3) (clonsol::draw-shell))
          (sb-int:unencapsulate 'clonsol::cart-files 'count))
        (is (zerop written) "drawing the tab bar does not write the cart out")
        (clonsol::save-key)
        (is (eq :off (clonsol::bar-button-colour :save)) "saved")
        (sprite-change 5)
        (clonsol::undo (clonsol::editor-undo (clonsol::tab-editor :sprites)))
        (is (eq :text (clonsol::bar-button-colour :save))
            "undone back to the saved state still counts as a change, until a look finds otherwise")
        (clonsol::check-unsaved)
        (is (eq :off (clonsol::bar-button-colour :save)) "a look finds it saved")
        (eval-in-console "(setf (aref (clonsol::cart-sheet clonsol::*cart*) 1) 4)")
        (is (eq :text (clonsol::bar-button-colour :save)) "a change from the console is found")))))

(test the-help-button-shows-the-keys
  (with-shell
    (clonsol::show-tab :score)
    (clonsol::draw-shell)
    (click-bar-button :help)
    (is (clonsol::editor-help-shown (clonsol::tab-editor :score)))
    (is (eq :accent (clonsol::bar-button-colour :help)) "marked while it shows")
    (clonsol::draw-shell)
    (click-bar-button :help)
    (is (not (clonsol::editor-help-shown (clonsol::tab-editor :score))))
    (clonsol::show-tab :code)
    (clonsol::draw-shell)
    (is (find :help (clonsol::seat-tab-rects clonsol::*seat*) :key #'first)
        "the code editor, where ? is typed, has one too (item 130)")))

(defun finger (x y down)
  "A finger at X, Y, touching or lifted, and a frame of the shell."
  (clonsol::input-mouse-motion clonsol::*input* x y :kind :touch)
  (unless (eq down :move)
    (clonsol::input-mouse-button clonsol::*input* 1 down :kind :touch))
  (clonsol::step-input clonsol::*input*)
  (clonsol::handle-shell-input '()))

(defun age-pending-press ()
  "Make the press waiting as if it had been held for a second."
  (setf (clonsol::pending-press-time (clonsol::seat-pending clonsol::*seat*))
        (- (get-internal-real-time) internal-time-units-per-second)))

(defun insert-button-point ()
  "A point on the sheet music editor's button for Insert, one of those «Mer» shows."
  (let* ((editor (clonsol::tab-editor :score))
         (button (find :insert (clonsol::score-key-buttons editor) :key #'clonsol::key-button-key)))
    (clonsol::show-more editor t)
    (clonsol::layout-shell)
    (list (+ 3 (clonsol::widget-x button)) (+ 3 (clonsol::widget-y button)))))

(defmacro with-pointer-shell ((width height kind) &body body)
  "BODY in a shell WIDTH by HEIGHT with the phone's font for that width and
the pointer last used being KIND."
  `(with-surface-ui (:width ,width :height ,height :size (clonsol::web-font-size ,width ,height 100))
     (with-test-loop
       (let ((clonsol::*console* (clonsol::make-console))
             (clonsol::*editors* '())
             (clonsol::*input* (clonsol::make-input))
             (clonsol::*seat* (clonsol::make-seat)))
         (clonsol::input-mouse-motion clonsol::*input* 1 1 :kind ,kind)
         ,@body))))

(test a-finger-taps-drags-and-long-presses
  ;; At a phone's size: a finger's rows are two lines high (item 136), and
  ;; with «Mer» open a window of 900 by 500 leaves the staves little room.
  (with-pointer-shell (1500 700 :mouse)
    (let ((clonsol::*seat* (clonsol::make-seat))
          (clonsol::*cart* nil))
      (clonsol::show-tab :score)
      (clonsol::draw-shell)
      (let ((editor (clonsol::tab-editor :score)))
        (destructuring-bind (x y) (insert-button-point)
          (finger x y t)
          (is (null (clonsol::undo-stack-done (clonsol::editor-undo editor))) "a touch waits to see what it is")
          (finger x y nil)
          (is (= 1 (length (clonsol::undo-stack-done (clonsol::editor-undo editor)))) "a tap presses the button")
          (finger x y t)
          (age-pending-press)
          (finger x y :move)
          (is (clonsol::hover-shown (clonsol::seat-hover clonsol::*seat*)) "held still, it shows the tooltip")
          (is (search "Insert" (clonsol::widget-tooltip (clonsol::hover-widget (clonsol::seat-hover clonsol::*seat*)))))
          (finger x y nil)
          (is (equal 1 (length (clonsol::undo-stack-done (clonsol::editor-undo editor))))
              "and does not press the button"))
        (clonsol::draw-shell)
        (destructuring-bind (x0 y0) (staff-point editor 0 1 4 6)
          (destructuring-bind (x1 y1) (staff-point editor 0 1 4 4)
            (finger x0 y0 t)
            (finger x1 y1 :move)
            (finger x1 y1 nil)
            (is (equal "b4" (first (second (bar-names (clonsol::score-bar (clonsol::shown-score editor) 0 1)))))
                "a move presses where it began and drags: a note written on g and moved to b")))
        (clonsol::choose-tool editor :select)
        (clonsol::draw-shell)
        (destructuring-bind (x0 y0) (staff-point editor 0 0 4 6)
          (destructuring-bind (x1 y1) (staff-point editor 0 0 12 6)
            (finger x0 y0 t)
            (finger x1 y1 :move)
            (finger x1 y1 nil)
            (is (clonsol::notes-anchor editor) "and with the select tool, a selection")))))))

(test a-finger-shows-no-tooltip-where-it-was-lifted
  (with-shell
    (let ((clonsol::*seat* (clonsol::make-seat)))
      (clonsol::show-tab :score)
      (clonsol::draw-shell)
      (destructuring-bind (x y) (insert-button-point)
        (finger x y t)
        (finger x y nil)
        (setf (clonsol::hover-since (clonsol::seat-hover clonsol::*seat*)) (- (get-internal-real-time) internal-time-units-per-second))
        (finger x y :move)
        (is (not (clonsol::hover-shown (clonsol::seat-hover clonsol::*seat*))) "no tooltip after a tap")
        (clonsol::input-mouse-motion clonsol::*input* (1+ x) y :kind :pen)
        (clonsol::step-input clonsol::*input*)
        (clonsol::handle-shell-input '())
        (setf (clonsol::hover-since (clonsol::seat-hover clonsol::*seat*)) (- (get-internal-real-time) internal-time-units-per-second))
        (clonsol::handle-shell-input '())
        (is (clonsol::hover-shown (clonsol::seat-hover clonsol::*seat*)) "a pen hovering shows it, as a mouse does")))))

(test a-touch-screen-is-a-finger
  (let ((clonsol::*input* (clonsol::make-input)))
    (flet ((kind-after (&rest event)
             (clonsol::handle-event (clonsol::make-platform) clonsol::*input* event)
             (clonsol::in-pointer clonsol::*input*)))
      (is (eq :touch (kind-after :mouse-move 5 6 0 0 :touch)))
      (is (eq :mouse (kind-after :mouse-move 7 8 2 2 :mouse)))
      (is (eq :touch (kind-after :mouse-down :left 1 :touch))))))

;;; Number fields (item 134).

(defmacro with-field ((field &key (maximum 50) (value 10)) &body body)
  `(with-surface-ui (:width 640 :height 200)
     (let ((clonsol::*input* (clonsol::make-input))
           (,field (clonsol::make-number-field :label "Lyd" :value ,value :maximum ,maximum)))
       (clonsol::place ,field 10 10 200 24)
       ,@body)))

(defun right-arrow (field) (+ (clonsol::widget-x field) (clonsol::widget-width field) -3))
(defun left-arrow (field) (+ (clonsol::widget-x field) 2))
(defun middle-of (field) (+ (clonsol::widget-x field) (floor (clonsol::widget-width field) 2)))

(defun force-repeat (field)
  "Make FIELD's held arrow due to step now, and give it a frame."
  (setf (second (clonsol::number-field-held field)) 0)
  (clonsol::widget-hold field))

(test a-held-arrow-steps-again-and-stops-at-the-end
  (with-field (field :maximum 15 :value 10)
    (clonsol::widget-press field (right-arrow field) 15)
    (is (= 11 (clonsol::number-field-value field)) "the press steps once")
    (clonsol::widget-hold field)
    (is (= 11 (clonsol::number-field-value field)) "not again before the delay")
    (dotimes (i 20) (force-repeat field))
    (is (= 15 (clonsol::number-field-value field)) "held, it steps on to the end and stops there")
    (clonsol::widget-release field (right-arrow field) 15)
    (is (null (clonsol::number-field-held field)))
    (clonsol::widget-press field (left-arrow field) 15)
    (is (= 14 (clonsol::number-field-value field)) "the left arrow steps down")))

(test a-typed-number-is-taken-and-clamped
  (with-field (field :maximum 63 :value 10)
    (clonsol::widget-press field (middle-of field) 15)
    (is (equal "" (clonsol::number-field-typing field)))
    (dolist (digit '("9" "9"))
      (clonsol::field-typing-key field (clonsol::make-key-event :text-input '() nil digit)))
    (finishes (clonsol::draw-widget field))
    (clonsol::field-typing-key field (clonsol::make-key-event :return))
    (is (= 63 (clonsol::number-field-value field)) "99 is clamped to the highest")
    (clonsol::widget-key field (clonsol::make-key-event :return))
    (clonsol::field-typing-key field (clonsol::make-key-event :text-input '() nil "4"))
    (is-true (clonsol::field-cancel field) "Esc leaves the number typed")
    (is (= 63 (clonsol::number-field-value field)))
    (clonsol::widget-key field (clonsol::make-key-event :home))
    (is (= 0 (clonsol::number-field-value field)) "Home goes to the lowest")
    (clonsol::widget-key field (clonsol::make-key-event :end))
    (is (= 63 (clonsol::number-field-value field)) "End to the highest")))

(test shift-steps-by-ten
  (with-field (field :maximum 63 :value 10)
    (clonsol::input-key-down clonsol::*input* :left-shift)
    (clonsol::widget-press field (right-arrow field) 15)
    (is (= 20 (clonsol::number-field-value field)))
    (clonsol::widget-wheel field -1)
    (is (= 10 (clonsol::number-field-value field)))))

(test a-long-press-on-an-arrow-shows-no-tooltip
  (with-field (field)
    (setf (clonsol::widget-tooltip field) "Hvilken lyd")
    (is (null (clonsol::widget-tooltip-at field (right-arrow field) 15)))
    (is (equal "Hvilken lyd" (clonsol::widget-tooltip-at field (middle-of field) 15)))))

(test a-held-arrow-and-a-typed-value-are-one-undo-step-each
  (with-cart-home
    (with-shell
      (clonsol:new-cart "felt")
      (clonsol::show-tab :sfx)
      (clonsol::draw-shell)
      (let* ((editor (clonsol::tab-editor :sfx))
             (field (clonsol::speed-field editor))
             (stack (clonsol::editor-undo editor))
             (before (length (clonsol::undo-stack-done stack)))
             (speed (clonsol::field-value field)))
        (clonsol::editor-press editor (right-arrow field) (+ 2 (clonsol::widget-y field)))
        (dotimes (i 5) (force-repeat field))
        (clonsol::editor-release editor (right-arrow field) (+ 2 (clonsol::widget-y field)))
        (is (= (+ speed 6) (clonsol::field-value field)))
        (is (= (1+ before) (length (clonsol::undo-stack-done stack))) "one undo step for the held press")
        (clonsol::undo stack)
        (clonsol::draw-shell)
        (is (= speed (clonsol::field-value field)) "undone together")
        (clonsol::editor-press editor (middle-of field) (+ 2 (clonsol::widget-y field)))
        (clonsol::editor-release editor (middle-of field) (+ 2 (clonsol::widget-y field)))
        (clonsol::handle-shell-input (list (clonsol::make-key-event :text-input '() nil "4")
                                           (clonsol::make-key-event :text-input '() nil "0")
                                           (clonsol::make-key-event :return)))
        (is (= 40 (clonsol::field-value field)) "typed into the field, not the editor")
        (is (= (1+ before) (length (clonsol::undo-stack-done stack))) "one step for the typed value")))))

(test a-finger-tap-on-an-arrow-steps-once
  (with-cart-home
    (with-shell
      (clonsol:new-cart "tapp")
      (clonsol::show-tab :sfx)
      (clonsol::draw-shell)
      ;; A finger's rows and tab bar are higher than the mouse's: the tap
      ;; goes where the shell shows the field once a finger is in use.
      (clonsol::input-mouse-motion clonsol::*input* 1 1 :kind :touch)
      (clonsol::draw-shell)
      (let* ((field (clonsol::speed-field (clonsol::tab-editor :sfx)))
             (speed (clonsol::field-value field))
             (y (+ 2 (clonsol::widget-y field))))
        (finger (right-arrow field) y t)
        (finger (right-arrow field) y nil)
        (is (= (1+ speed) (clonsol::field-value field)))))))

;;; How widgets look (item 135).

(test a-toggles-box-is-filled-when-on
  (with-surface-ui (:width 200 :height 60)
    (let ((toggle (clonsol::place (clonsol::make-toggle :label "Gjenta") 10 10 120 24)))
      (flet ((box-top ()
               (clonsol::draw-widget toggle)
               (let ((size (clonsol::toggle-box-size toggle)))
                 (ui-pixel (clonsol::read-ui-pixels) (+ 14 (floor size 2)) (+ 10 12 2 (- (floor size 2)))))))
        (is (= (clonsol::ui-color-rgb :background) (box-top)) "empty when off")
        (setf (clonsol::toggle-value toggle) t)
        (is (= (clonsol::ui-color-rgb :accent) (box-top)) "filled when on")))))

(test a-chosen-button-is-drawn-filled
  (with-surface-ui (:width 200 :height 60)
    (let ((button (clonsol::place (clonsol::make-button :label "") 10 10 60 24)))
      (clonsol::draw-widget button)
      (is (= (clonsol::ui-color-rgb :control) (ui-pixel (clonsol::read-ui-pixels) 40 22)))
      (setf (clonsol::button-chosen button) t)
      (clonsol::draw-widget button)
      (is (= (clonsol::ui-color-rgb :selection) (ui-pixel (clonsol::read-ui-pixels) 40 22)))
      (is (= (clonsol::ui-color-rgb :accent) (ui-pixel (clonsol::read-ui-pixels) 10 22))
          "with a frame"))))

(test a-clicked-button-does-not-take-the-keyboard
  (with-shell
    (clonsol::show-tab :sfx)
    (clonsol::draw-shell)
    (let* ((editor (clonsol::tab-editor :sfx))
           (button (first (clonsol::wave-buttons editor)))
           (field (clonsol::speed-field editor)))
      (clonsol::editor-press editor (+ 3 (clonsol::widget-x button)) (+ 3 (clonsol::widget-y button)))
      (is (null (clonsol::editor-focus editor)))
      (clonsol::editor-press editor (middle-of field) (+ 3 (clonsol::widget-y field)))
      (is (eq field (clonsol::editor-focus editor)) "a field does"))))

(test the-chosen-tool-waveform-and-effect-are-drawn-filled
  (with-shell
    (flet ((chosen-filled-p (button &optional (color :selection))
             (and (clonsol::button-chosen-p button)
                  (= (clonsol::ui-color-rgb color)
                     (ui-pixel (clonsol::read-ui-pixels)
                               (+ (clonsol::widget-x button) (floor (clonsol::widget-width button) 2))
                               (+ (clonsol::widget-y button) 3))))))
      (clonsol::show-tab :sprites)
      (clonsol::editor-update (clonsol::tab-editor clonsol::*tab*))
      (clonsol::draw-shell)
      (let ((editor (clonsol::tab-editor :sprites)))
        (is (chosen-filled-p (nth (position (clonsol::editor-tool editor) clonsol::*sprite-tools*)
                                  (clonsol::editor-tool-buttons editor))
                             :accent)
            "a button with an icon in the accent colour"))
      (clonsol::show-tab :map)
      (clonsol::editor-update (clonsol::tab-editor clonsol::*tab*))
      (clonsol::draw-shell)
      (let ((editor (clonsol::tab-editor :map)))
        (is (chosen-filled-p (nth (position (clonsol::map-tool editor) clonsol::*map-tools*)
                                  (clonsol::map-tool-buttons editor))
                             :accent)))
      (clonsol::show-tab :sfx)
      (clonsol::editor-update (clonsol::tab-editor clonsol::*tab*))
      (clonsol::draw-shell)
      (let ((editor (clonsol::tab-editor :sfx)))
        (is (chosen-filled-p (nth (clonsol::brush-wave editor) (clonsol::wave-buttons editor))))
        (is (chosen-filled-p (nth (clonsol::brush-effect editor) (clonsol::effect-buttons editor))))
        (is (= 1 (count-if #'clonsol::button-chosen-p (clonsol::wave-buttons editor))) "only one")))))

(test groups-have-headings-at-the-default-size
  (with-surface-ui (:width 1280 :height 800)
    (with-test-loop
      (let ((clonsol::*console* (clonsol::make-console))
            (clonsol::*editors* '())
            (clonsol::*seat* (clonsol::make-seat)))
        (flet ((labels-in (tab)
                 (setf clonsol::*tab* tab)
                 (clonsol::draw-shell)
                 (mapcar #'clonsol::heading-label
                         (remove-if-not #'clonsol::heading-p
                                        (clonsol::editor-widgets (clonsol::tab-editor tab))))))
          (is (equal '("Flagg" "Alle figurene" "Ved siden av hverandre") (labels-in :sprites)))
          (is (equal '("Hele kartet" "Alle figurene") (labels-in :map)))
          (is (equal '("Lyder" "Bølgeform" "Effekt") (labels-in :sfx))))))))

;;; Rows of widgets (item 164).

(test a-row-is-as-wide-as-its-cells-or-its-room
  (with-surface-ui (:width 400 :height 200)
    (let* ((cell (clonsol::ui-cell-width clonsol::*ui*))
           (a (clonsol::make-button)) (b (clonsol::make-button))
           (items (list (list a 10) (list nil 5) (list b 5))))
      (flet ((widths (width &rest keys)
               (apply #'clonsol::place-row items 7 3 width keys)
               (is (<= 7 (clonsol::widget-x a) (+ (clonsol::widget-x a) (clonsol::widget-width a))
                       (clonsol::widget-x b) (+ (clonsol::widget-x b) (clonsol::widget-width b)) (+ 7 width)))
               (list (clonsol::widget-width a) (clonsol::widget-width b))))
        (is (equal (list (* 10 cell) (* 5 cell)) (widths 400)) "no wider than its cells")
        (is (equal '(98 49) (widths 200 :most nil)) "or as wide as there is room")
        (is (equal '(48 24) (widths 100)) "and narrower where there is less")
        (is (= (+ 3 40 2) (clonsol::place-row items 7 3 100 :height 40))))
      (is (= 21 (clonsol::row-cells items))))))

(test groups-of-widgets-wrap-whole
  (with-surface-ui (:width 400 :height 200)
    (let* ((cell (clonsol::ui-cell-width clonsol::*ui*))
           (widgets (loop repeat 5 collect (clonsol::make-button)))
           (groups (list (list (list (first widgets) 10) (list (second widgets) 10))
                         (list (list (third widgets) 10) (list (fourth widgets) 10))
                         (list (list (fifth widgets) 60))))
           (below (clonsol::place-groups groups 0 0 (* 35 cell) 20)))
      (is (= 0 (clonsol::widget-y (second widgets))))
      (is (< (+ (clonsol::widget-x (first widgets)) (clonsol::widget-width (first widgets)))
             (clonsol::widget-x (second widgets))))
      (is (= 22 (clonsol::widget-y (third widgets))) "a group that does not fit goes on the next line whole")
      (is (= 0 (clonsol::widget-x (third widgets))))
      (is (= 22 (clonsol::widget-y (fourth widgets))))
      (is (= 44 (clonsol::widget-y (fifth widgets))) "and one wider than the line starts a line of its own")
      (is (= 66 below)))))

;;; Widgets bound to their editor, and key buttons made from a list (item 164).

(test a-bound-field-shows-and-changes-its-editor
  (let* ((value 3) (maximum 5)
         (field (clonsol::bind-widget (clonsol::make-number-field :label "Lyd" :maximum (lambda () maximum))
                                      (lambda () value) (lambda (new) (setf value new)))))
    (is (= 3 (clonsol::field-value field)))
    (clonsol::bump-number field 1)
    (is (= 4 value) "a step changes the editor")
    (setf value 1)
    (is (= 1 (clonsol::field-value field)) "the field shows what the editor has now")
    (is (equal "Lyd 1" (clonsol::field-text field)))
    (clonsol::set-number field 9)
    (is (= 5 value) "kept to the maximum as it is now")
    (setf maximum 8)
    (clonsol::set-number field 9)
    (is (= 8 value))))

(test a-bound-toggle-and-button-show-their-editor
  (let* ((on nil)
         (toggle (clonsol::bind-widget (clonsol::make-toggle :label "Følg") (lambda () on)
                                       (lambda (new) (setf on new))))
         (button (clonsol::make-button :label (lambda () (if on "Stopp" "Spill"))
                                       :chosen (lambda () on))))
    (clonsol::flip toggle)
    (is (eq t on) "a press changes the editor")
    (is (equal "Stopp" (clonsol::button-text button)))
    (is (clonsol::button-chosen-p button))
    (setf on nil)
    (is (not (clonsol::toggle-on-p toggle)) "the toggle shows what the editor has now")
    (is (not (clonsol::button-chosen-p button)))
    (with-surface-ui (:width 200 :height 60)
      (clonsol::place toggle 0 0 100 24)
      (clonsol::place button 0 30 100 24)
      (finishes (clonsol::draw-widget toggle))
      (finishes (clonsol::draw-widget button)))))

(test key-buttons-are-made-from-a-list
  (let* ((active nil)
         (buttons (clonsol::make-key-buttons '((:sfx-button-delete :delete) (:sfx-button-paste (:ctrl :v))))))
    (is (equal (list (clonsol::msg :sfx-button-delete) (clonsol::msg :sfx-button-paste))
               (mapcar #'clonsol::button-label buttons)))
    (is (equal (clonsol::msg :sfx-button-paste-tooltip) (clonsol::widget-tooltip (second buttons))))
    (is (equal '(:delete (:ctrl :v)) (mapcar #'clonsol::key-button-key buttons)))
    (clonsol::mark-active buttons '(:ctrl :v) (lambda () active))
    (is (not (clonsol::key-button-active-p (second buttons))) "dim while it would do nothing")
    (setf active t)
    (is (clonsol::key-button-active-p (second buttons)))
    (is (clonsol::key-button-active-p (first buttons)) "the others are always active")))

;;; Targets for a pen and a finger (item 136).

(defun editor-targets (tab)
  "TAB's editor's widgets other than its content areas and scroll bars."
  (remove-if (lambda (widget) (typep widget '(or clonsol::content-area clonsol::scroller)))
             (clonsol::editor-widgets (clonsol::tab-editor tab))))

(test a-finger-gets-rows-two-lines-high-and-the-mouse-one
  (dolist (size '((1500 700) (2000 900)))
    (dolist (kind '(:touch :pen :mouse))
      (with-pointer-shell ((first size) (second size) kind)
        (let ((line (clonsol::ui-line-height clonsol::*ui*)))
          (dolist (tab '(:sprites :map :sfx :music :score))
            (setf clonsol::*tab* tab)
            (clonsol::draw-shell)
            (dolist (widget (editor-targets tab))
              (if (eq kind :mouse)
                  ;; Rows of buttons, toggles and fields; the pickers, the
                  ;; piano, the score's palette and the buttons with icons
                  ;; are larger by their nature.
                  (when (and (typep widget '(and (or clonsol::button clonsol::toggle clonsol::number-field)
                                             (not clonsol::pick) (not clonsol::picture-button)))
                             (not (clonsol::wave-button-p widget))
                             (not (and (clonsol::button-p widget) (clonsol::button-icon widget))))
                    (is (<= (clonsol::widget-height widget) (+ 6 line))
                        "~A ~A with the mouse: ~A is one row" size tab (type-of widget)))
                  (is (<= (* 2 line) (clonsol::widget-height widget))
                      "~A ~A with a ~A: ~A is ~D high" size tab kind (type-of widget) (clonsol::widget-height widget)))
              (is (<= (+ (clonsol::widget-y widget) (clonsol::widget-height widget)) (clonsol::ui-height clonsol::*ui*))
                  "~A ~A ~A: ~A inside the window" size tab kind (type-of widget))
              (is (<= (+ (clonsol::widget-x widget) (clonsol::widget-width widget)) (clonsol::ui-width clonsol::*ui*))
                  "~A ~A ~A: ~A inside the window" size tab kind (type-of widget)))))))))

(test the-flags-numbers-show-at-every-font-size
  (loop for size from 8 to 24 by 2
        do (with-surface-ui (:width 1280 :height 800 :size size)
             (with-test-loop
               (let ((clonsol::*console* (clonsol::make-console))
                     (clonsol::*editors* '())
                     (clonsol::*seat* (clonsol::make-seat)))
                 (setf clonsol::*tab* :sprites)
                 (clonsol::draw-shell)
                 (dolist (toggle (clonsol::editor-flag-toggles (clonsol::tab-editor :sprites)))
                   (is (<= (+ 4 (clonsol::label-pixels (clonsol::toggle-label toggle)))
                           (clonsol::widget-width toggle))
                       "at size ~D the flag ~A has room for its number" size (clonsol::toggle-label toggle))))))))

;;; The menu (item 169): a short list of choices over an editor.

(defun menu-row-y (menu index)
  "A window pixel row inside choice INDEX of MENU."
  (+ (clonsol::widget-y menu) 2 (clonsol::menu-title-height menu)
     (* index (clonsol::menu-item-height)) 3))

(test a-menu-makes-the-choice-pressed-and-skips-what-cannot-be-chosen
  (with-surface-ui (:width 400 :height 300)
    (let* ((log '())
           (menu (clonsol::make-menu :on-close (lambda () (push :closed log)))))
      (clonsol::open-menu menu (list (list "Første" nil)
                                     (list "Andre" (lambda () (push :second log)))
                                     (list "Tredje" nil)
                                     (list "Fjerde" (lambda () (push :fourth log))))
                          10 20 :title "Tittel")
      (is (= 1 (clonsol::menu-selected menu)) "the first choice that can be made is marked")
      (is (clonsol::widget-key menu (key :down)))
      (is (= 3 (clonsol::menu-selected menu)) "Down skips the dim one")
      (clonsol::widget-key menu (key :down))
      (is (= 1 (clonsol::menu-selected menu)) "and goes round")
      (clonsol::widget-key menu (key :up))
      (is (= 3 (clonsol::menu-selected menu)))
      (clonsol::widget-key menu (key :return))
      (is (equal '(:fourth :closed) log) "Enter closes the menu, then makes the choice")
      (setf log '())
      (clonsol::widget-press menu 15 (menu-row-y menu 0))
      (is (null log) "a press on a dim choice does nothing")
      (clonsol::widget-press menu 15 (menu-row-y menu 1))
      (is (equal '(:second :closed) log))
      (clonsol::widget-hover menu 15 (menu-row-y menu 3))
      (is (= 3 (clonsol::menu-selected menu)) "the choice under the pointer is marked")
      (clonsol::widget-hover menu 15 (menu-row-y menu 2))
      (is (= 3 (clonsol::menu-selected menu)) "but not a dim one")
      (finishes (clonsol::draw-widget menu))
      (is (inked-box)))))

(test a-menu-stays-inside-the-window
  (with-surface-ui (:width 400 :height 300)
    (let ((menu (clonsol::make-menu)))
      (clonsol::open-menu menu (loop for i below 5 collect (list (format nil "Et ganske langt valg ~D" i) #'list))
                          390 290)
      (is (<= (+ (clonsol::widget-x menu) (clonsol::widget-width menu)) 400))
      (is (<= (+ (clonsol::widget-y menu) (clonsol::widget-height menu)) 300))
      (is (>= (clonsol::widget-width menu) (* 23 (clonsol::ui-cell-width clonsol::*ui*)))
          "wide enough for its longest choice"))))

;;; Larger targets for a pen and a finger (item 190).

(test a-finger-steps-a-field-from-a-third-of-it
  (with-surface-ui (:width 400 :height 100)
    (let* ((clonsol::*input* (clonsol::make-input))
           (field (clonsol::place (clonsol::make-number-field :label "Fart" :value 8) 10 10 240 40))
           (inside (+ 10 60)))               ; 60 pixels in: past the arrow, within a third
      (is (eq :middle (clonsol::field-part field inside)) "the mouse steps on the arrow alone")
      (clonsol::input-mouse-motion clonsol::*input* 1 1 :kind :pen)
      (is (eq :down (clonsol::field-part field inside)) "a pen from the field's first third")
      (is (eq :up (clonsol::field-part field (- (+ 10 240) 60))) "and its last")
      (is (eq :middle (clonsol::field-part field (+ 10 120))) "the middle still types"))))

(test a-long-tooltip-takes-more-lines-in-a-narrow-window
  (with-surface-ui (:width 200 :height 120)
    (let* ((line (clonsol::ui-line-height clonsol::*ui*))
           (cell (clonsol::ui-cell-width clonsol::*ui*))
           (text "Et langt hint som ikke får plass på en linje i et smalt vindu"))
      (is (> (* cell (length text)) 200))
      (clonsol::draw-tooltip text 0 0)
      (let ((box (inked-box)))
        (is (<= (third box) 200) "inside the window")
        (is (>= (- (fourth box) (second box)) (* 3 line)) "on several lines"))
      (clonsol::ui-clear :background)
      (clonsol::draw-tooltip "Kort" 0 0)
      (let ((box (inked-box)))
        (is (<= (- (fourth box) (second box)) (+ 6 line)) "a short one on one line, as wide as its text")
        (is (<= (- (third box) (first box)) (* 6 cell)))))))

(test a-pixel-is-larger-at-a-phones-font
  (with-surface-ui (:width 400 :height 100 :size 17)
    (is (= 1 (clonsol::pixel-scale)) "one at the user's font"))
  (with-surface-ui (:width 400 :height 100 :size 24)
    (is (= 1 (clonsol::pixel-scale)) "and at a larger window's"))
  (with-surface-ui (:width 400 :height 200 :size 47)
    (is (= 3 (clonsol::pixel-scale)) "three at 18 CSS pixels on a phone at 2.625")))
