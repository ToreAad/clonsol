(in-package #:clonsol-tests)

;;; The editor shell (src/editors.lisp) driven directly: the pen and finger
;;; state machine and the tab bar's buttons; backlog item 115.

(def-suite editors-suite :in clonsol-suite)
(in-suite editors-suite)

(defclass recording-editor (clonsol::editor) ((log :initform '() :accessor editor-log)))

(defmethod clonsol::editor-press ((editor recording-editor) x y) (push (list :press x y) (editor-log editor)))
(defmethod clonsol::editor-release ((editor recording-editor) x y) (push (list :release x y) (editor-log editor)))
(defmethod clonsol::editor-drag ((editor recording-editor) x y) (push (list :drag x y) (editor-log editor)))

(defmacro with-touch ((editor) &body body)
  `(with-surface-ui (:width 640 :height 400)
     (let ((clonsol::*seat* (clonsol::make-seat))
           (,editor (make-instance 'recording-editor)))
       (flet ((touch (press down was-down x y)
                (clonsol::touch-mouse ,editor press down was-down x y))
              (log-of () (reverse (editor-log ,editor))))
         (declare (ignorable #'touch #'log-of))
         ,@body))))

(defun age-press ()
  (setf (clonsol::pending-press-time (clonsol::seat-pending clonsol::*seat*))
        (- (get-internal-real-time) internal-time-units-per-second)))

(test a-short-tap-presses-and-releases
  (with-touch (editor)
    (touch t t nil 10 10)
    (is (null (log-of)) "a touch waits to see what it is")
    (touch nil nil t 11 10)
    (is (equal '((:press 10 10) (:release 11 10)) (log-of)))
    (is (null (clonsol::seat-pending clonsol::*seat*)))))

(test a-move-presses-where-it-began-and-drags
  (with-touch (editor)
    (touch t t nil 10 10)
    (touch nil t t 60 40)
    (touch nil t t 80 40)
    (touch nil nil t 80 40)
    (is (equal '((:press 10 10) (:drag 60 40) (:drag 80 40) (:release 80 40)) (log-of)))))

(test held-still-with-no-tooltip-it-presses
  (with-touch (editor)
    (touch t t nil 10 10)
    (age-press)
    (touch nil t t 10 10)
    (is (equal '((:press 10 10)) (log-of)) "no widget, so no tooltip: the press goes through")
    (touch nil nil t 10 10)
    (is (equal '((:press 10 10) (:release 10 10)) (log-of)))))

(test held-still-on-a-tooltip-it-only-shows-it
  (with-touch (editor)
    (let ((button (clonsol::make-button :label "x" :tooltip "en hjelp" :action (lambda ()))))
      (clonsol::place button 0 0 100 40)
      (setf (clonsol::editor-widgets editor) (list button))
      (touch t t nil 10 10)
      (age-press)
      (touch nil t t 10 10)
      (is (clonsol::hover-shown (clonsol::seat-hover clonsol::*seat*)) "the tooltip shows")
      (touch nil nil t 10 10)
      (is (null (log-of)) "and nothing is pressed"))))

;;; Content areas (item 161): an editor's own part, taking the pointer as a widget.

(defstruct (recording-area (:include clonsol::content-area))
  (log '()))

(defclass area-editor (clonsol::editor)
  ((area :initform (make-recording-area) :reader editor-area-of)))

(defmethod clonsol::editor-areas ((editor area-editor)) (list (editor-area-of editor)))
(defmethod clonsol::editor-buttons ((editor area-editor)) '(1 3))

(defun log-area (area &rest event)
  (push (cons clonsol::*pointer-button* event) (recording-area-log area)))

(defmethod clonsol::widget-press ((area recording-area) x y) (log-area area :press x y))
(defmethod clonsol::widget-drag ((area recording-area) x y) (log-area area :drag x y))
(defmethod clonsol::widget-release ((area recording-area) x y) (log-area area :release x y))
(defmethod clonsol::widget-wheel ((area recording-area) steps) (log-area area :wheel steps))
(defmethod clonsol::widget-hover ((area recording-area) x y) (log-area area :hover x y))

(defmacro with-area-editor ((editor area) &body body)
  `(let* ((,editor (make-instance 'area-editor))
          (,area (editor-area-of ,editor)))
     (clonsol::place ,area 10 10 100 50)
     (flet ((area-log () (prog1 (reverse (recording-area-log ,area))
                           (setf (recording-area-log ,area) '()))))
       ,@body)))

(test a-content-area-knows-its-editor
  (with-area-editor (editor area)
    (is (eq editor (clonsol::content-area-editor area)))))

(test a-stroke-on-a-content-area-ends-where-the-pointer-is
  (with-area-editor (editor area)
    (clonsol::editor-press editor 109 59)
    (clonsol::editor-drag editor 300 300)
    (clonsol::editor-release editor 400 300)
    (is (equal '((1 :press 109 59) (1 :drag 300 300) (1 :release 400 300)) (area-log))
        "the press on its last pixel, and the drag and the release outside it")
    (clonsol::editor-press editor 110 59)
    (clonsol::editor-release editor 110 59)
    (is (null (area-log)) "one pixel further is outside")))

(test a-content-area-takes-its-editors-buttons
  (with-area-editor (editor area)
    (let ((clonsol::*pointer-button* 3))
      (clonsol::editor-press editor 20 20)
      (clonsol::editor-release editor 20 20))
    (let ((clonsol::*pointer-button* 2))
      (clonsol::editor-press editor 20 20)
      (clonsol::editor-release editor 20 20))
    (is (equal '((3 :press 20 20) (3 :release 20 20)) (area-log)) "the right button, not the middle one")
    (let ((button (clonsol::make-button :label "x")))
      (clonsol::place button 0 0 30 30)
      (setf (clonsol::editor-widgets editor) (list button))
      (let ((clonsol::*pointer-button* 3))
        (clonsol::editor-press editor 20 20))
      (is (null (area-log)) "the editor's other widgets come first, and take the left button alone")
      (is (null (clonsol::editor-pressed editor))))))

(test a-content-area-is-told-where-the-pointer-is-and-when-it-leaves
  (with-area-editor (editor area)
    (clonsol::editor-hover editor 20 20)
    (clonsol::editor-hover editor 21 20)
    (clonsol::editor-hover editor 200 200)
    (clonsol::editor-hover editor 300 200)
    (clonsol::editor-wheel editor 20 20 -2)
    (clonsol::editor-wheel editor 200 20 -2)
    (is (equal '((1 :hover 20 20) (1 :hover 21 20) (1 :hover nil nil) (1 :wheel -2)) (area-log)))))

(test the-tab-bar-buttons-shorten-to-fit
  (with-surface-ui (:width 640 :height 400)
    (let ((clonsol::*tab* :console))
      (flet ((labels-in (room) (mapcar #'second (clonsol::bar-buttons room))))
        (is (equal '(:save :help :run) (mapcar #'first (clonsol::bar-buttons 80)))
            "the console has the ? button too (item 130)")
        (is (search "Ctrl-R" (third (labels-in 80))) "room for the long run button")
        (is (not (search "Ctrl-R" (third (labels-in 12)))) "the run button drops Ctrl-R first")
        (is (<= (length (first (labels-in 3))) 3) "then the save button its word")))))

(test ctrl-plus-and-minus-step-the-font
  (is (= 1 (clonsol::font-size-step (clonsol::make-key-event :+ '(:ctrl)))))
  (is (= -1 (clonsol::font-size-step (clonsol::make-key-event :- '(:ctrl)))))
  (is (null (clonsol::font-size-step (clonsol::make-key-event :+)))))

;;; The open game in the tab bar and the window's title (item 127).

(defun bar-rect (name)
  (find name (clonsol::seat-tab-rects clonsol::*seat*) :key #'first))

(test the-bar-names-the-open-game
  (with-cart-home
    (with-surface-ui (:width 1600 :height 400)
     (with-test-loop
      (let ((clonsol::*console* (clonsol::make-console))
            (clonsol::*tab* :console)
            (clonsol::*editors* '())
            (clonsol::*seat* (clonsol::make-seat)))
      (is (string= " ingen spill ▾ " (clonsol::open-game-label)))
      (is (string= "clonsol" (clonsol::window-title)))
      (clonsol:new-cart "baren")
      (is (string= " baren ▾ " (clonsol::open-game-label)) "with the ▾ of the list it opens")
      (is (string= "clonsol – baren" (clonsol::window-title)))
      (setf (clonsol::cart-dirty clonsol::*cart*) t)
      (is (string= " baren • ▾ " (clonsol::open-game-label)) "marked while unsaved")
      (is (string= "clonsol – baren •" (clonsol::window-title)))
      (clonsol::draw-shell)
      (let ((games (bar-rect :games))
            (tabs (remove-if-not (lambda (rect) (assoc (first rect) clonsol::*tabs*))
                                 (clonsol::seat-tab-rects clonsol::*seat*))))
        (is-true games)
        (is (<= (reduce #'max tabs :key #'third) (second games)) "after the tabs")
        (is (<= (third games) (second (bar-rect :save))) "before the buttons")))))))

(test ctrl-r-without-a-game-says-so
  (with-cart-home
    (with-shell
      (clonsol::run-key)
      (is (string= (clonsol::msg :no-cart) (clonsol::notice))))))

(test the-name-gives-way-in-a-narrow-window
  (with-surface-ui (:width 2000 :height 300 :size 17)
    (let ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*))))
      (with-surface-ui (:width width :height 300 :size 17)
        (with-cart-home
          (with-test-loop
            (let ((clonsol::*console* (clonsol::make-console))
                  (clonsol::*editors* '())
                  (clonsol::*seat* (clonsol::make-seat)))
              (clonsol:new-cart "et-spill-med-et-langt-navn")
              (dolist (tab '(:console :sprites :score))
                (setf clonsol::*tab* tab)
                (clonsol::draw-shell)
                (let ((rects (sort (copy-list (clonsol::seat-tab-rects clonsol::*seat*)) #'< :key #'second)))
                  (is (find :run rects :key #'first))
                  (is (<= (third (car (last rects))) width) "~A: the buttons fit" tab)
                  (is (loop for (a b) on rects while b always (<= (third a) (second b)))
                      "~A: nothing overlaps" tab))))))))))

;;; The name before the buttons' words and the tabs' keys (item 171).

(defun plan-labels (plan)
  "The tabs' and the buttons' labels of a BAR-PLAN, and the name."
  (destructuring-bind (tabs buttons name) plan
    (list (mapcar #'second tabs) (mapcar #'second buttons) name)))

(test the-games-name-gets-its-room-before-the-tabs-keys
  (with-cart-home
    (with-shell
      (clonsol:new-cart "mitt-spill")
      (setf clonsol::*tab* :sprites)
      (destructuring-bind (tabs buttons name) (plan-labels (clonsol::bar-plan 160))
        (is (string= " F1 Konsoll " (first tabs)) "in a wide window everything is whole")
        (is (search "Ctrl-R" (car (last buttons))))
        (is (search "Angre" (first buttons)))
        (is (string= " mitt-spill ▾ " name)))
      ;; 96 columns: the user's window, 960 pixels at the 17-point font.
      (destructuring-bind (tabs buttons name) (plan-labels (clonsol::bar-plan 96))
        (is (string= " mitt-spill ▾ " name) "at 96 columns the name is whole")
        (is (string= " Konsoll " (first tabs)) "and the tabs have dropped their keys for it")
        (is (= 7 (length tabs)))
        (is (<= (+ (reduce #'+ tabs :key #'length) (reduce #'+ buttons :key #'length) (length name)) 96)
            "it all fits"))
      (setf (clonsol::cart-dirty clonsol::*cart*) t)
      (is (string= " mitt-spill • ▾ " (third (plan-labels (clonsol::bar-plan 96)))) "also while unsaved")
      (setf clonsol::*tab* :console)
      (destructuring-bind (tabs buttons name) (plan-labels (clonsol::bar-plan 96))
        (declare (ignore buttons))
        (is (string= " mitt-spill • ▾ " name) "in the console too")
        (is (string= " Konsoll " (first tabs))))
      ;; A name too long for its room is cut, and in a very narrow window left out.
      (clonsol:new-cart "et-spill-med-et-veldig-langt-navn")
      (let ((name (third (plan-labels (clonsol::bar-plan 96)))))
        (is (search "…" name))
        (is (<= (length name) 30)))
      (is (null (third (plan-labels (clonsol::bar-plan 50))))))))

(test the-name-in-the-bar-opens-the-list-at-the-users-width
  (with-cart-home
    (with-surface-ui (:width 960 :height 400 :size 17)
      (with-test-loop
        (let ((clonsol::*console* (clonsol::make-console))
              (clonsol::*tab* :sprites)
              (clonsol::*editors* '())
              (clonsol::*seat* (clonsol::make-seat)))
          (clonsol:new-cart "pong")
          (clonsol::draw-shell)
          (is-true (bar-rect :games) "the name is in the bar of a window 960 pixels wide")
          (click-bar :games)
          (is-true (clonsol::seat-games clonsol::*seat*) "and a click on it opens the list of games")
          (loop for (tab key) in clonsol::*tabs*
                do (clonsol::handle-shell-input (list (key key)))
                   (clonsol::draw-shell)
                   (is (eq tab clonsol::*tab*) "the function keys still choose the tabs")))))))

(defun bar-picture ()
  "The tab bar's pixels as text: a hex digit of brightness for each pixel, a line per row."
  (let ((pixels (clonsol::read-ui-pixels))
        (width (clonsol::ui-width clonsol::*ui*)))
    (with-output-to-string (out)
      (dotimes (y (clonsol::tab-bar-height))
        (dotimes (x width)
          (let ((rgb (aref pixels (+ x (* y width)))))
            (write-char (char "0123456789abcdef"
                              (floor (+ (ldb (byte 8 16) rgb) (ldb (byte 8 8) rgb) (ldb (byte 8 0) rgb))
                                     48))
                        out)))
        (terpri out)))))

(defun check-bar-golden (name)
  "Compare the tab bar with tests/golden/NAME.hex, writing it the first time."
  (let ((path (golden-path name))
        (picture (bar-picture)))
    (if (probe-file path)
        (is (string= (uiop:read-file-string path) picture) "the tab bar matches ~A" name)
        (with-open-file (out path :direction :output)
          (write-string picture out)))))

(test golden-tab-bars-with-a-games-name
  ;; The SDL2_ttf of the Windows and Linux release builds brings its own
  ;; FreeType (linux/init.lisp pushes :clonsol-own-freetype), whose
  ;; antialiasing differs from nixpkgs' by a shade in a few pixels.
  (if (uiop:featurep '(:or :win32 :clonsol-own-freetype))
      (skip "The goldens are drawn with nixpkgs' FreeType.")
      (dolist (columns (list 140 clonsol::*narrowest-columns*))
        (with-surface-ui (:width 2000 :height 100 :size 17)
          (let ((width (* columns (clonsol::ui-cell-width clonsol::*ui*))))
            (with-surface-ui (:width width :height 100 :size 17)
              (with-cart-home
                (with-test-loop
                  (let ((clonsol::*console* (clonsol::make-console))
                        (clonsol::*editors* '())
                        (clonsol::*tab* :sprites)
                        (clonsol::*seat* (clonsol::make-seat)))
                    (clonsol:new-cart "pong")
                    (clonsol::draw-tab-bar)
                    (check-bar-golden (format nil "tab-bar-~D" columns)))))))))))

;;; Notices that go away (item 129) and the status row (item 130).

(defun age-notice (seconds)
  "Make the notice look SECONDS old."
  (decf (clonsol::seat-notice-since clonsol::*seat*) (* seconds internal-time-units-per-second)))

(test a-notice-goes-after-its-time
  (with-shell
    (clonsol::show-notice "Lagret pong.")
    (clonsol::handle-shell-input '())
    (is (equal "Lagret pong." (clonsol::notice)) "still there at once")
    (age-notice 5)
    (clonsol::handle-shell-input '())
    (is (null (clonsol::notice)) "gone after its time, with no input")))

(test a-failure-notice-stays-until-a-key
  (with-shell
    (clonsol::show-notice "Kunne ikke lagre." :sticky t)
    (age-notice 60)
    (clonsol::handle-shell-input '())
    (is (equal "Kunne ikke lagre." (clonsol::notice)))
    (clonsol::handle-shell-input (list (key :a)))
    (is (null (clonsol::notice)))))

(test a-press-elsewhere-takes-the-notice-away
  (with-shell
    (clonsol::show-tab :sprites)
    (clonsol::draw-shell)
    (clonsol::show-notice "Angret «blyant».")
    (clonsol::draw-shell)
    (clonsol::input-mouse-motion clonsol::*input* 5 (- (clonsol::ui-height clonsol::*ui*) 3))
    (clonsol::input-mouse-button clonsol::*input* 1 t)
    (clonsol::step-input clonsol::*input*)
    (clonsol::handle-shell-input '())
    (clonsol::input-mouse-button clonsol::*input* 1 nil)
    (clonsol::step-input clonsol::*input*)
    (clonsol::handle-shell-input '())
    (is (equal "Angret «blyant»." (clonsol::notice)) "a press on it leaves it")
    (clonsol::input-mouse-motion clonsol::*input* 400 200)
    (clonsol::input-mouse-button clonsol::*input* 1 t)
    (clonsol::step-input clonsol::*input*)
    (clonsol::handle-shell-input '())
    (is (null (clonsol::notice)) "a press elsewhere takes it away")))

(defun widgets-above-status-p (tab)
  "True if every widget of TAB's editor ends above the status row, as drawn."
  (let ((top (clonsol::seat-status-top clonsol::*seat*)))
    (or (eq tab :console)
        (every (lambda (widget) (<= (+ (clonsol::widget-y widget) (clonsol::widget-height widget)) top))
               (clonsol::editor-widgets (clonsol::tab-editor tab))))))

(test no-widget-is-under-the-notice-or-the-status
  (dolist (width (list 1280 nil))
    (with-surface-ui (:width 2000 :height 300 :size 17)
      (let ((width (or width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*)))))
        (with-surface-ui (:width width :height 800 :size 17)
          (with-test-loop
            (let ((clonsol::*console* (clonsol::make-console))
                  (clonsol::*editors* '())
                  (clonsol::*seat* (clonsol::make-seat)))
              (dolist (tab '(:console :sprites :map :sfx :music :score))
                (setf clonsol::*tab* tab)
                (clonsol::show-notice "Lagret et-spill-med-et-langt-navn. Ctrl-Y gjør det om igjen.")
                (clonsol::draw-shell)
                (let ((top (clonsol::seat-status-top clonsol::*seat*)))
                  (is (< (- (clonsol::ui-height clonsol::*ui*) top) 200) "~A: the status row is at the bottom" tab)
                  (is (widgets-above-status-p tab) "~A at ~D: no widget under the notice" tab width))
                (setf (clonsol::seat-notice clonsol::*seat*) nil)
                (clonsol::draw-shell)
                (is (widgets-above-status-p tab) "~A at ~D: no widget under the status" tab width)))))))))

(test the-help-button-and-f12-in-every-tab
  (with-shell
    (dolist (tab '(:console :sprites :map :sfx :music :score))
      (clonsol::show-tab tab)
      (clonsol::draw-shell)
      (is (bar-rect :help) "~A has a ? button" tab)
      (clonsol::bar-click (floor (+ (second (bar-rect :help)) (third (bar-rect :help))) 2)
                          (fourth (bar-rect :help)))
      (is (clonsol::tab-help-shown-p) "~A: the button opens its help" tab)
      (finishes (clonsol::draw-shell))
      (clonsol::handle-shell-input (list (key :f12)))
      (is (not (clonsol::tab-help-shown-p)) "~A: F12 closes it" tab))
    (clonsol::show-tab :console)
    (clonsol::handle-shell-input (list (key :f12)))
    (is (clonsol::tab-help-shown-p) "F12 opens the console's keys")
    (is (search "Ctrl-L" (format nil "~{~A~%~}" (clonsol::help-lines :console-help 800))))
    (clonsol::handle-shell-input (list (clonsol::make-key-event :text-input '() nil "?")))
    (is (search "?" (clonsol::console-input clonsol::*console*)) "? is typed in the console")
    (clonsol::shell-escape)
    (is (not (clonsol::tab-help-shown-p)) "Esc closes it")))

(test every-status-line-ends-with-where-the-keys-are
  (with-shell
    (dolist (tab '(:console :sprites :map :sfx :music :score))
      (clonsol::show-tab tab)
      (let ((text (clonsol::tab-status)))
        (is (search "viser tastene" text) "~A: ~A" tab text)
        (unless (eq tab :score)         ; its brackets hold a note's length and a call, not keys
          (is (not (search "(" text)) "~A: no key hints in brackets: ~A" tab text))))))

;;; Item 160: editors update once a frame, before they are laid out and drawn.

(test music-that-ended-under-another-tab-is-noticed-before-the-tab-is-drawn
  (with-shell
    (with-test-audio
      (clonsol::show-tab :score)
      (let ((editor (clonsol::tab-editor :score)))
        (clonsol::handle-shell-input (list (key :c) (key :d) (key :space)))
        (is (clonsol::music-playing editor))
        (clonsol::show-tab :code)
        (clonsol::handle-shell-input '())
        (clonsol:music-stop)
        (is (clonsol::music-playing editor) "not noticed while another tab shows")
        (clonsol::show-tab :score)
        (let ((drawn-playing :never))
          (sb-int:encapsulate 'clonsol::draw-editor 'watch
                              (lambda (function ed &rest args)
                                (when (eq ed editor)
                                  (setf drawn-playing (clonsol::music-playing ed)))
                                (apply function ed args)))
          (unwind-protect
               (progn (clonsol::handle-shell-input '())
                      (clonsol::draw-shell))
            (sb-int:unencapsulate 'clonsol::draw-editor 'watch))
          (is (null drawn-playing) "the frame that shows the tab draws it stopped"))))))

(test drawing-an-editor-twice-changes-nothing-and-asks-for-no-redraw
  (with-shell
    (dolist (tab '(:code :sprites :map :sfx :music :score))
      (clonsol::show-tab tab)
      (clonsol::handle-shell-input '())
      (clonsol::draw-shell)
      (let* ((editor (clonsol::tab-editor tab))
             (snapshot (lambda ()
                         (loop for slot in (sb-mop:class-slots (class-of editor))
                               for name = (sb-mop:slot-definition-name slot)
                               when (slot-boundp editor name)
                                 collect (let ((value (slot-value editor name)))
                                           (or (ignore-errors (copy-seq value)) value)))))
             (before (funcall snapshot))
             (count clonsol::*redraw-count*))
        (clonsol::draw-shell)
        (clonsol::draw-shell)
        (is (equalp before (funcall snapshot)) "~A: drawing changed the editor" tab)
        (is (= count clonsol::*redraw-count*) "~A: drawing asked for a redraw" tab)))))

;;; The tab bar in a narrow window and under a finger (item 190).

(defun press-shell-at (x y)
  "A click of the mouse at X, Y, and the shell's frames for it."
  (clonsol::input-mouse-motion clonsol::*input* x y)
  (clonsol::input-mouse-button clonsol::*input* 1 t)
  (clonsol::input-mouse-button clonsol::*input* 1 nil)
  (dotimes (i 2)
    (clonsol::step-input clonsol::*input*)
    (clonsol::handle-shell-input '())))

(test a-narrow-window-gets-a-tab-bar-of-two-rows
  (with-cart-home
    ;; 70 columns at the 17-point font: too few for the tabs, the buttons
    ;; and the name in one row.
    (with-surface-ui (:width 700 :height 400 :size 17)
      (with-test-loop
        (let ((clonsol::*console* (clonsol::make-console))
              (clonsol::*tab* :sprites)
              (clonsol::*editors* '())
              (clonsol::*seat* (clonsol::make-seat)))
          (clonsol:new-cart "et-spill")
          (clonsol::draw-shell)
          (let ((row (clonsol::bar-row-height))
                (rects (clonsol::seat-tab-rects clonsol::*seat*)))
            (is (= 1 (clonsol::bar-rows 96)) "the user's window keeps its one row")
            (is (= 1 (clonsol::bar-rows (clonsol::bar-one-row-columns))))
            (is (= 2 (clonsol::bar-rows (1- (clonsol::bar-one-row-columns)))))
            (is (= 2 (clonsol::bar-rows 70)))
            (is (= (* 2 row) (clonsol::tab-bar-height)))
            (dolist (rect rects)
              (destructuring-bind (name x0 x1 y0 y1) rect
                (is (<= 0 x0 x1 700) "~A is inside the window" name)
                (is (equal (if (assoc name clonsol::*tabs*) (list 0 row) (list row (* 2 row)))
                           (list y0 y1))
                    "~A: the tabs in the first row, the name and the buttons in the second" name)))
            (dolist (first-row '(t nil))
              (let ((rects (sort (copy-list (remove first-row rects :key (lambda (rect) (zerop (fourth rect)))
                                                              :test-not #'eq))
                                 #'< :key #'second)))
                (is (loop for (a b) on rects while b always (<= (third a) (second b))) "nothing overlaps")))
            (is (= 7 (count-if (lambda (rect) (assoc (first rect) clonsol::*tabs*)) rects)) "every tab")
            (destructuring-bind (tabs buttons name) (plan-labels (clonsol::two-row-bar-plan 70))
              (is (string= " Konsoll " (first tabs)) "the tabs without their keys, which do not fit")
              (is (string= " et-spill ▾ " name) "the name whole")
              (is (search "Angre" (first buttons)) "and the buttons with their words"))
            (is (string= " F1 Konsoll " (first (first (plan-labels (clonsol::two-row-bar-plan 76)))))
                "with their keys where a row holds them")
            ;; The editor begins under both rows.
            (is (>= (reduce #'min (clonsol::editor-widgets (clonsol::tab-editor :sprites))
                            :key #'clonsol::widget-y)
                    (* 2 row)))
            ;; A press goes to the row it is in.
            (destructuring-bind (x0 x1 y0 y1) (rest (bar-rect :games))
              (press-shell-at (floor (+ x0 x1) 2) (- y0 3))
              (is (null (clonsol::seat-games clonsol::*seat*)) "above the name is a tab")
              (clonsol::show-tab :sprites)
              (clonsol::draw-shell)
              (press-shell-at (floor (+ x0 x1) 2) (floor (+ y0 y1) 2))
              (is-true (clonsol::seat-games clonsol::*seat*) "the name opens the list of games")
              (clonsol::close-games-list))
            (clonsol::draw-shell)
            (destructuring-bind (x0 x1 y0 y1) (rest (bar-rect :map))
              (press-shell-at (floor (+ x0 x1) 2) (floor (+ y0 y1) 2))
              (is (eq :map clonsol::*tab*) "a tab in the first row is chosen"))))))))

(test the-bar-is-as-high-in-every-tab-and-for-every-name
  (with-cart-home
    (with-surface-ui (:width 900 :height 400 :size 17)
      (with-test-loop
        (let ((clonsol::*console* (clonsol::make-console))
              (clonsol::*editors* '())
              (clonsol::*seat* (clonsol::make-seat)))
          (dolist (name '("a" "et-spill-med-et-veldig-langt-navn"))
            (clonsol:new-cart name)
            (dolist (dirty '(nil t))
              (setf (clonsol::cart-dirty clonsol::*cart*) dirty)
              (dolist (tab '(:console :code :sprites :score))
                (setf clonsol::*tab* tab)
                (is (= (clonsol::bar-row-height) (clonsol::tab-bar-height))
                    "one row at 90 columns for ~A in ~A" name tab)))))))))

(test a-finger-gets-a-tab-bar-two-lines-high
  (with-shell
    (let ((line (clonsol::ui-line-height clonsol::*ui*)))
      (is (= (+ 6 line) (clonsol::tab-bar-height)) "a line and a little room for the mouse")
      (clonsol::input-mouse-motion clonsol::*input* 10 100 :kind :pen)
      (is (= (* 2 line) (clonsol::tab-bar-height)) "two lines for a pen")
      (clonsol::draw-shell)
      (destructuring-bind (x0 x1 y0 y1) (rest (bar-rect :map))
        (is (equal (list 0 (* 2 line)) (list y0 y1)))
        ;; Low in the bar, where the mouse's bar has ended.
        (clonsol::input-mouse-motion clonsol::*input* (floor (+ x0 x1) 2) (- y1 3) :kind :pen)
        (clonsol::input-mouse-button clonsol::*input* 1 t :kind :pen)
        (clonsol::input-mouse-button clonsol::*input* 1 nil :kind :pen)
        (dotimes (i 2)
          (clonsol::step-input clonsol::*input*)
          (clonsol::handle-shell-input '()))
        (is (eq :map clonsol::*tab*) "and all of it takes the tap")))))

(test the-bars-width-is-kept-while-what-it-is-made-from-stays
  (with-shell
    (let ((columns (clonsol::bar-one-row-columns))
          (kept (clonsol::seat-bar-columns clonsol::*seat*)))
      (is (= columns (clonsol::bar-one-row-columns)))
      (is (eq kept (clonsol::seat-bar-columns clonsol::*seat*)) "kept, not worked out again")
      (let ((clonsol::*name-columns* (+ 4 clonsol::*name-columns*)))
        (is (= (+ 4 columns) (clonsol::bar-one-row-columns)) "more room for the name"))
      (let ((clonsol::*messages* (list* :run-button "Kjør spillet nå" clonsol::*messages*)))
        (is (< columns (clonsol::bar-one-row-columns)) "a longer text on a button"))
      (is (= columns (clonsol::bar-one-row-columns)) "and as before with the texts of before"))))

(test a-seat-leaves-out-of-its-bar-what-it-may-not-use
  (with-shell
    (clonsol::show-tab :sprites)
    (setf (clonsol::seat-hidden clonsol::*seat*) '(:run :console :code))
    (clonsol::draw-shell)
    (is (equal '(:sprites :map :sfx :music :score :games :undo :redo :save :help)
               (mapcar #'first (reverse (clonsol::seat-tab-rects clonsol::*seat*)))))
    (is (string= " Figurer " (second (first (clonsol::tab-labels t))))
        "and writes no function keys, which such a seat does not send")
    (is (< (clonsol::bar-one-row-columns)
           (let ((clonsol::*seat* (clonsol::make-seat))) (clonsol::bar-one-row-columns)))
        "so one row fits in a narrower screen")
    (clonsol::show-tab :console)
    (clonsol::draw-shell)
    (is (equal '(:save :help) (mapcar #'first (clonsol::bar-buttons 80))) "the console's buttons without run")))

;;; Items 173 and 191: the sound editors begin where a cart has something,
;;; and do not keep what was chosen in the cart open before.

(test the-sound-editors-begin-where-another-cart-has-something
  (with-surface-ui (:width 800 :height 400)
    (with-test-audio                    ; sound effects 0-5
      (let ((clonsol::*editors* '())
            (clonsol::*pattern-bank* (make-array 64 :initial-element nil))
            (clonsol::*cart* (clonsol::make-cart :name "en")))
        (flet ((sound () (clonsol::sfx-editor-id (clonsol::tab-editor :sfx)))
               (pattern () (clonsol::music-pattern (clonsol::tab-editor :music))))
          (is (= 0 (sound)))
          (is (= 0 (pattern)) "a cart with no pattern: the first")
          (clonsol::show-sfx (clonsol::tab-editor :sfx) 4)
          (clonsol::move-note-cursor (clonsol::tab-editor :sfx) 5)
          (clonsol::select-pattern (clonsol::tab-editor :music) 7)
          (clonsol::select-channel (clonsol::tab-editor :music) 2)
          (is (= 4 (sound)) "a later visit keeps what was chosen")
          (is (= 7 (pattern)))
          ;; Another cart, whose sounds all have high numbers, as those
          ;; written as notes or in code do.
          (setf clonsol::*cart* (clonsol::make-cart :name "to"))
          (fill clonsol::*sfx-bank* nil)
          (loop for id from 60 to 63
                do (clonsol::install-sfx (clonsol::make-sfx :id id :notes '((24 :square 5)))))
          (clonsol::install-sfx (clonsol::make-sfx :id 59 :notes '()))
          (clonsol::install-pattern (clonsol::make-pattern :id 61 :channels '(nil nil nil nil)))
          (clonsol::install-pattern (clonsol::make-pattern :id 62 :channels '(60 61)))
          (clonsol::install-pattern (clonsol::make-pattern :id 63 :channels '(62 63)))
          (is (= 60 (sound)) "the lowest sound effect that has notes")
          (is (= 0 (clonsol::sfx-cursor (clonsol::tab-editor :sfx))) "from its first note")
          (is (= 62 (pattern)) "the first pattern that plays something")
          (is (= 0 (clonsol::music-channel (clonsol::tab-editor :music))))
          (let ((music (clonsol::tab-editor :music)))
            (clonsol::layout-editor music 0 30 800 370)
            (clonsol::editor-update music)
            (is (plusp (clonsol::list-top music)) "scrolled into view")
            (is (<= (clonsol::list-top music) 62)))
          (clonsol::show-sfx (clonsol::tab-editor :sfx) 61)
          (setf clonsol::*cart* (clonsol::make-cart :name "to"))
          (is (= 61 (sound)) "the same cart read again keeps what was chosen")
          (setf clonsol::*cart* (clonsol::make-cart :name "tre"))
          (fill clonsol::*sfx-bank* nil)
          (fill clonsol::*pattern-bank* nil)
          (is (= 0 (sound)) "an empty cart: the first of each")
          (is (= 0 (pattern))))))))
