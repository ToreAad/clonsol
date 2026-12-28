(in-package #:clonsol-tests)

;;; The game and the console beside the code (src/beside.lisp).

(def-suite beside-suite :in clonsol-suite)
(in-suite beside-suite)

(defmacro with-beside ((beside &key (width 1280) (height 800)) &body body)
  "Run BODY in the code tab of a shell WIDTH by HEIGHT, with a cart open whose
game counts its frames in X and is steered with the right button."
  `(with-cart-home
     (with-shell
       (with-surface-ui (:width ,width :height ,height)
         (clonsol:new-cart "ved-siden")
         (setf (clonsol::cart-code clonsol::*cart*)
               (list (cons "main.lisp" "(defvar *x* 0) (defvar *steps* 0)
(defun init () (setf *x* 0 *steps* 0))
(defun update () (incf *x*) (when (btn :right) (incf *steps*)))
(defun draw () (cls 8))")))
         (clonsol::show-tab :code)
         (clonsol::draw-shell)
         (let ((,beside (clonsol::editor-beside (clonsol::tab-editor :code))))
           ,@body)))))

(defun game-value (name)
  (symbol-value (find-symbol name (clonsol::cart-package clonsol::*cart*))))

(defun global-key (key &rest modifiers)
  "KEY as the frame loop gives it: a key of the whole console, else the current tab's."
  (let ((event (clonsol::make-key-event key modifiers)))
    (unless (clonsol::handle-global-key event)
      (clonsol::shell-keys (list event)))))

(test a-wide-window-has-the-game-and-the-console-beside-the-code
  (loop for (width height scale) in '((1920 1080 4) (1280 800 2))
        do (with-beside (beside :width width :height height)
             (is-true (clonsol::beside-shown beside))
             (let ((game (clonsol::beside-game beside)) (console (clonsol::beside-console beside)))
               (is (= (* scale 128) (clonsol::widget-width game) (clonsol::widget-height game)) "~Dx~D" width height)
               (is (> (clonsol::widget-height console) (* 4 (clonsol::ui-line-height clonsol::*ui*))))
               (destructuring-bind (left top text-width text-height)
                   (clonsol::text-rect (clonsol::tab-editor :code))
                 (declare (ignore top text-height))
                 (is (< (+ left text-width) (clonsol::widget-x game)) "the code does not reach under it"))))))

(test a-narrow-window-and-the-phone-show-only-the-code
  (with-beside (beside :width 960)
    (is (not (clonsol::beside-shown beside)))
    (is (null (clonsol::shown-beside)))
    (global-key :f9)
    (is (eq :idle clonsol::*mode*) "and its keys do nothing"))
  (with-beside (beside)
    (setf (clonsol::seat-hidden clonsol::*seat*) '(:console :code :run))
    (clonsol::draw-shell)
    (is (not (clonsol::beside-shown beside)) "a phone may not use the console")))

(test f9-plays-beside-the-code-and-stops
  (with-beside (beside)
    (global-key :f9)
    (is (clonsol::game-beside-p))
    (is (eq :game (clonsol::keys-of beside)))
    (is (not (clonsol::game-fills-window-p)))
    (clonsol::game-part)
    (clonsol::game-part)
    (is (= 2 (game-value "*X*")))
    (clonsol::draw-shell)
    (let ((game (clonsol::beside-game beside)))
      (is (= (clonsol::color-rgb 8)
             (ui-pixel (clonsol::read-ui-pixels) (+ 9 (clonsol::widget-x game)) (+ 9 (clonsol::widget-y game))))
          "its picture is beside the code"))
    (global-key :f9)
    (is (eq :idle clonsol::*mode*))
    (is (eq :code (clonsol::keys-of beside)) "a stopped game gives the keys back")
    (global-key :f9)
    (clonsol::game-part)
    (is (= 3 (game-value "*X*")) "and it goes on where it was")))

(test the-game-hears-the-buttons-only-when-it-has-the-keys
  (with-beside (beside)
    (global-key :f9)
    (clonsol::input-key-down clonsol::*input* :right)
    (clonsol::step-input clonsol::*input*)
    (clonsol::game-part)
    (is (= 1 (game-value "*STEPS*")))
    (clonsol::give-keys beside :code)
    (clonsol::game-part)
    (is (= 2 (game-value "*X*")) "it runs on")
    (is (= 1 (game-value "*STEPS*")) "but is not steered by what is typed in the code")
    (is (clonsol:btn :right) "outside the game nothing is changed")))

(test a-loop-inside-a-deaf-game-hears-the-mouse
  (with-test-loop
    (let ((clonsol::*game-deaf* t) (heard :none))
      (setf clonsol::*loop-state* :running)
      (clonsol::nested-frames (lambda () (setf heard clonsol::*game-deaf*)) (lambda () t))
      (is (null heard) "or the restart panel could not be pressed"))))

(test a-press-gives-the-keys-to-what-is-pressed
  (with-beside (beside)
    (let ((editor (clonsol::tab-editor :code)))
      (press-middle-of editor (clonsol::beside-console beside))
      (is (eq :console (clonsol::keys-of beside)))
      (let ((before (text-of editor)))
        (clonsol::editor-event editor (clonsol::make-key-event :text-input '() nil "(+ 1 2)"))
        (is (string= "(+ 1 2)" (clonsol::console-input clonsol::*console*)))
        (is (string= before (text-of editor)) "the code is as it was"))
      (press-middle-of editor (clonsol::beside-game beside))
      (is (clonsol::game-beside-p) "a press on a stopped game starts it")
      (is (eq :game (clonsol::keys-of beside)))
      (press-middle-of editor (clonsol::code-text-view editor))
      (is (eq :code (clonsol::keys-of beside)))
      (is (clonsol::game-beside-p) "and it runs on while the code is written"))))

(test f8-gives-the-keys-to-the-next
  (with-beside (beside)
    (flet ((after-f8 () (global-key :f8) (clonsol::keys-of beside)))
      (is (equal '(:console :code) (list (after-f8) (after-f8))) "no game to give them to")
      (clonsol::play-beside beside)
      (is (equal '(:code :console :game) (list (after-f8) (after-f8) (after-f8)))))))

(test esc-beside-the-code
  (with-beside (beside)
    (clonsol::give-keys beside :console)
    (esc)
    (is (eq :code (clonsol::keys-of beside)) "from the console back to the code")
    (clonsol::play-beside beside)
    (esc)
    (is (eq :idle clonsol::*mode*) "stops the game")
    (esc)
    (is (clonsol::game-beside-p) "and lets it go on where it was, still beside the code")
    (esc)
    (clonsol::show-tab :console)
    (esc)
    (is (clonsol::game-fills-window-p) "from another tab, in the whole window")))

(test f10-runs-one-frame
  (with-beside (beside)
    (clonsol::play-beside beside)
    (clonsol::stop-game)
    (global-key :f10)
    (global-key :f10)
    (is (= 2 (game-value "*X*")))
    (is (eq :idle clonsol::*mode*))))

(test a-game-stops-when-the-code-is-no-longer-shown
  (with-beside (beside)
    (clonsol::play-beside beside)
    (clonsol::show-tab :sprites)
    (clonsol::game-part)
    (is (eq :idle clonsol::*mode*))))

(test running-the-cart-again-keeps-its-place
  (with-beside (beside)
    (clonsol::run-key)
    (is (clonsol::game-fills-window-p) "Ctrl-R plays in the whole window")
    (clonsol::stop-game)
    (clonsol::play-beside beside)
    (clonsol::game-part)
    (clonsol::run-key)
    (is (clonsol::game-beside-p) "but starts a game beside its code again there")
    (is (= 0 (game-value "*X*")))
    (clonsol::leave-beside beside)
    (is (clonsol::game-fills-window-p))))

(test what-an-evaluation-wrote-is-in-the-console-beside-the-code
  (with-beside (beside)
    (let ((editor (clonsol::tab-editor :code)))
      (setf (clonsol::code-output editor) (list '(("hei" :text))))
      (is (zerop (clonsol::output-strip-height editor 800 700)))
      (clonsol::hide-beside beside)
      (is (plusp (clonsol::output-strip-height editor 800 700)) "and under the code without it"))))
