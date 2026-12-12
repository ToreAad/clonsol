(in-package #:clonsol-tests)

;;; The console's screens and keys (src/screens.lisp); backlog item 115.

(def-suite screens-suite :in clonsol-suite)
(in-suite screens-suite)

(test a-running-game-has-a-stop-button-for-a-finger
  (with-surface-ui (:width 600 :height 400)
    (with-test-loop
      (let ((clonsol::*seat* (clonsol::make-seat))
            (clonsol::*watches* '()))
        (setf clonsol::*mode* :game)
        (clonsol::draw-game-extras)
        (is (null (clonsol::seat-stop-rect clonsol::*seat*)) "not with a mouse: Esc stops the game")
        (clonsol::input-mouse-motion clonsol::*input* 5 5 :kind :touch)
        (clonsol::draw-game-extras)
        (is (not (null (clonsol::seat-stop-rect clonsol::*seat*))))
        (clonsol::input-mouse-button clonsol::*input* 1 t :kind :touch)
        (clonsol::step-input clonsol::*input*)
        (is (clonsol::stop-button-click))
        (is (eq :idle clonsol::*mode*) "pressing it stops the game")))))

(test esc-switches-between-the-game-and-the-console
  (with-test-loop
    (let ((clonsol::*cart* nil))
      (setf clonsol::*mode* :game)
      (is (clonsol::escape-key (clonsol::make-key-event :escape)))
      (is (eq :idle clonsol::*mode*) "Esc stops the game")
      (is (null (clonsol::escape-key (clonsol::make-key-event :a))) "other keys are not Esc's")
      (setf clonsol::*mode* :game)
      (clonsol::escape-key (clonsol::make-key-event :escape nil t))
      (is (eq :game clonsol::*mode*) "its key repeat is taken and ignored"))))

(test the-frame-loop-gets-the-consoles-parts
  (is (equal '(:keys :web :game) (mapcar #'first clonsol::*frame-parts*)))
  (is (equal '(:screen :autosave :unsaved :disk :settings) (mapcar #'first clonsol::*finish-parts*)))
  (is (equal '(:web) (mapcar #'first (remove-if-not #'clonsol::nested-part-p clonsol::*frame-parts*)))
      "a loop that waits inside a frame serves the phone, not the console's keys or the game")
  (is (every #'fboundp (mapcar #'second (append clonsol::*frame-parts* clonsol::*finish-parts*)))))

;;; Esc closes what is open before it goes back to the game (item 128).

(defun esc ()
  (clonsol::escape-key (clonsol::make-key-event :escape)))

(defmacro with-stopped-game (() &body body)
  "Run BODY in a shell with a game of the open cart stopped, as after Esc in it."
  `(with-cart-home
     (with-shell
       (clonsol:new-cart "esc-proeve")
       (clonsol::run-key)
       (clonsol::stop-game)
       (is (clonsol::game-of-open-cart-p))
       ,@body)))

(test esc-closes-the-key-help-first
  (with-stopped-game ()
    (clonsol::show-tab :sprites)
    (let ((editor (clonsol::tab-editor :sprites)))
      (clonsol::toggle-editor-help editor)
      (esc)
      (is (not (clonsol::editor-help-shown editor)))
      (is (not (eq :game clonsol::*mode*)) "the game was not resumed")
      (esc)
      (is (eq :game clonsol::*mode*) "a second Esc resumes it")
      (esc)
      (is (not (eq :game clonsol::*mode*)) "Esc in a running game stops it"))))

(test esc-drops-selections-and-ends-what-is-typed
  (with-stopped-game ()
    (flet ((check (tab open-it open-p)
             (clonsol::show-tab tab)
             (let ((editor (clonsol::tab-editor tab)))
               (funcall open-it editor)
               (esc)
               (is (not (funcall open-p editor)) "~A: Esc closed it" tab)
               (is (not (eq :game clonsol::*mode*)) "~A: the game was not resumed" tab))))
      (check :sprites
             (lambda (e) (setf (clonsol::editor-selection e) (clonsol::make-selection :x 0 :y 0 :width 2 :height 2)))
             #'clonsol::editor-selection)
      (check :map
             (lambda (e) (setf (clonsol::map-selection e) (clonsol::make-selection :x 0 :y 0 :width 2 :height 2)))
             #'clonsol::map-selection)
      (check :score (lambda (e) (setf (clonsol::notes-naming e) "sang")) #'clonsol::notes-naming)
      (check :score (lambda (e) (setf (clonsol::notes-anchor e) (list 0 0))) #'clonsol::notes-anchor)
      (check :code (lambda (e) (setf (clonsol::code-search e) "defun")) #'clonsol::code-search))))

;;; Errors that are heard (item 166).

(test a-failed-install-of-the-examples-is-reported-and-not-welcomed
  (with-cart-home
    (let ((clonsol::*console* (clonsol::make-console))
          (clonsol::*internal-errors* '())
          (*error-output* (make-broadcast-stream)))
      (sb-int:encapsulate 'clonsol::install-example-carts 'fail
                          (lambda (function) (declare (ignore function)) (error "full disk")))
      (unwind-protect
           (is (null (clonsol::start-for-the-first-time)) "no welcome that says they are there")
        (sb-int:unencapsulate 'clonsol::install-example-carts 'fail))
      (is (some (lambda (line) (search "full disk" line)) (console-texts clonsol::*console*))))))

(test a-failed-autosave-is-said-in-the-console
  (with-cart-home
    (clonsol:new-cart "autolagring")
    (let ((clonsol::*console* (clonsol::make-console))
          (*error-output* (make-broadcast-stream)))
      (sb-int:encapsulate 'clonsol::autosave-cart 'fail
                          (lambda (function &rest args) (declare (ignore function args)) (error "full disk")))
      (unwind-protect (is (null (clonsol::safe-autosave)))
        (sb-int:unencapsulate 'clonsol::autosave-cart 'fail))
      (is (some (lambda (line) (search "Autolagring feilet" line)) (console-texts clonsol::*console*))))))

(test a-font-that-does-not-open-leaves-the-ui-as-it-was
  (with-surface-ui (:size 16)
    (sb-int:encapsulate 'clonsol::open-ui-font 'fail
                        (lambda (function size &optional (style :regular))
                          (if (eq style :bold) (error "no font") (funcall function size style))))
    (unwind-protect
         (signals error (clonsol::load-fonts clonsol::*ui* 20))
      (sb-int:unencapsulate 'clonsol::open-ui-font 'fail))
    (is (= 16 (clonsol::ui-size clonsol::*ui*)))
    (finishes (clonsol::ui-text "æøå" 0 0))))
