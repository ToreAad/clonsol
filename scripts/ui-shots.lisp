;;; Drive an off-screen clonsol and write pictures of what it draws: for
;;; looking at the UI without a display (backlog items 168 to 185 came from
;;; a walk-through made with it).
;;;
;;; Inside `nix develop`, with a scenario file of your own:
;;;
;;;   sbcl --non-interactive --load scripts/ui-shots.lisp --load scenario.lisp
;;;
;;; A scenario is Lisp in the package UI-SHOTS, for example:
;;;
;;;   (key :o :ctrl) (key :return) (text "mitt-spill") (key :return)
;;;   (key :f7) (shot "noter")
;;;   (click-widget (clonsol::add-part-button (editor))) (shot "instrument")
;;;   (status)
;;;
;;; Pictures are written as PNG files into $CLONSOL_SHOTS_DIR (shots/ in the
;;; current directory when it is not set). Carts, settings and the cache
;;; are kept in a temporary directory, never in the user's own; the example
;;; carts are those of the source tree. Input goes through the same input
;;; model as the window's (INPUT-KEY-DOWN, INPUT-TEXT, the mouse) and
;;; HANDLE-KEYS, so the global keys, the shell and the editors act as they
;;; do in the window. The restart panel waits for the user inside the frame
;;; where the error happened, so a scenario says beforehand what the user
;;; does there:
;;;
;;;   (in-panel (shot "panel") (key :tab) (key :f1) (text "x") (key :return)
;;;             (shot "panel-console") (key :escape) (key :|1|))
;;;   (key :r :ctrl) (frame 3)
;;;
;;; It does not step the inspector's nested loop, and it does not draw a
;;; running game's screen (item 185).

(require :asdf)

(defpackage #:ui-shots
  (:use #:cl)
  (:export #:bar #:centre #:click #:click-widget #:drag #:draw #:editor #:frame #:in-panel #:key #:move
           #:open-ui #:shot #:status #:text #:wheel #:widgets))

(in-package #:ui-shots)

;;; Everything clonsol reads and writes goes to a directory of its own.

(defparameter *home*
  (uiop:ensure-directory-pathname
   (format nil "~Aclonsol-ui-shots-~D/" (uiop:temporary-directory) (get-universal-time))))

(defparameter *shots*
  (uiop:ensure-directory-pathname (or (uiop:getenvp "CLONSOL_SHOTS_DIR") "shots/")))

(setf (uiop:getenv "SDL_VIDEODRIVER") "dummy"
      (uiop:getenv "SDL_AUDIODRIVER") "dummy"
      (uiop:getenv "XDG_DATA_HOME") (namestring (uiop:subpathname *home* "data/"))
      (uiop:getenv "XDG_CONFIG_HOME") (namestring (uiop:subpathname *home* "config/"))
      (uiop:getenv "XDG_CACHE_HOME") (namestring (uiop:subpathname *home* "cache/"))
      (uiop:getenv "HOME") (namestring (ensure-directories-exist (uiop:subpathname *home* "home/"))))

(asdf:load-system "clonsol")

(setf (uiop:getenv "CLONSOL_EXAMPLES_DIR")
      (namestring (asdf:system-relative-pathname "clonsol" "carts/")))

(defvar *target* nil "The surface the UI is drawn on.")

(defun open-ui (width height &optional size)
  "Draw on a surface WIDTH by HEIGHT from now on, with the font a window of
that height gets, or SIZE."
  (when clonsol::*ui* (clonsol::free-surface-ui clonsol::*ui* *target*))
  (multiple-value-bind (ui target)
      (clonsol::make-surface-ui width height :size (or size (clonsol::default-font-size height)))
    (setf clonsol::*ui* ui *target* target))
  (clonsol::request-redraw))

(defun draw ()
  "Draw what the window would show now: the inspector, the restart panel or the shell."
  (cond (clonsol::*inspector* (clonsol::draw-inspector clonsol::*inspector*))
        (clonsol::*panel* (clonsol::draw-panel-screen clonsol::*panel*))
        (t (clonsol::draw-shell))))

(defun frame (&optional (n 1))
  "N frames of input, queued work, keys and a running game, each drawn when
something asked for a redraw, as the window's frames are: an editor is laid
out by its drawing, and the next frame's keys and pointer meet that layout."
  (dotimes (i n)
    (clonsol::step-input clonsol::*input*)
    (clonsol::drain-work-queue)
    (cond (clonsol::*panel* (clonsol::handle-panel-input clonsol::*panel*))
          (t (clonsol::handle-keys)
             (when (eq clonsol::*mode* :game) (clonsol::run-game-frame))))
    (when (clonsol::ui-dirty clonsol::*ui*)
      (setf (clonsol::ui-dirty clonsol::*ui*) nil)
      (draw))))

(defun shot (name)
  "A frame, then the screen as NAME.png among the pictures."
  (frame)
  (draw)
  (let* ((ui clonsol::*ui*)
         (width (clonsol::ui-width ui))
         (height (clonsol::ui-height ui))
         (png (clonsol::band-png (clonsol::read-ui-pixels) width 0 0 width height))
         (path (merge-pathnames (format nil "~A.png" name) (ensure-directories-exist *shots*))))
    (with-open-file (out path :direction :output :if-exists :supersede :element-type '(unsigned-byte 8))
      (write-sequence png out))
    ;; To the terminal: inside a game's frame, standard output is clonsol's console.
    (format *terminal-io* "~&~A (~Dx~D, tab ~(~A~), mode ~(~A~))~%" (namestring path) width height
            clonsol::*tab* clonsol::*mode*)
    path))

;;; The keyboard.

(defun key (key &rest modifiers)
  "Press and let go of KEY with MODIFIERS, as (key :s :ctrl)."
  (clonsol::input-key-down clonsol::*input* key :modifiers modifiers)
  (frame)
  (clonsol::input-key-up clonsol::*input* key)
  (frame))

(defun text (string)
  "Type STRING, a character a frame."
  (loop for char across string
        do (clonsol::input-text clonsol::*input* (string char))
           (frame)))

;;; The pointer.

(defun move (x y &key (kind :mouse))
  (clonsol::input-mouse-motion clonsol::*input* x y :kind kind)
  (frame))

(defun click (x y &key (button 1) (kind :mouse))
  (move x y :kind kind)
  (clonsol::input-mouse-button clonsol::*input* button t :kind kind)
  (frame)
  (clonsol::input-mouse-button clonsol::*input* button nil :kind kind)
  (frame 2))

(defun drag (x0 y0 x1 y1 &key (button 1) (steps 6) (kind :mouse))
  (move x0 y0 :kind kind)
  (clonsol::input-mouse-button clonsol::*input* button t :kind kind)
  (frame)
  (loop for i from 1 to steps
        do (move (round (+ x0 (* (- x1 x0) (/ i steps)))) (round (+ y0 (* (- y1 y0) (/ i steps)))) :kind kind))
  (clonsol::input-mouse-button clonsol::*input* button nil :kind kind)
  (frame 2))

;;; The restart panel: what the user does in the next one that opens.

(defvar *in-panel* nil "What to do in the next restart panel: a function of no arguments.")

(defmacro in-panel (&body body)
  "When the restart panel next opens, do BODY in it: FRAME then gives the
keys and the pointer to the panel, as its own loop does. The choice BODY
makes there is taken; with none made, the panel's fallback (stop the game)."
  `(setf *in-panel* (lambda () ,@body)))

(defun choose-in-panel (panel)
  "For *PANEL-CHOOSER*: run what IN-PANEL left, then return the restart chosen."
  (let ((script (shiftf *in-panel* nil)))
    ;; An error in the scenario itself must not open a panel of its own,
    ;; which would stop the game and hide what went wrong.
    (when script
      (handler-case (funcall script)
        (error (condition)
          (format *terminal-io* "~&in-panel: ~A~%" condition)))))
  (or (clonsol::panel-choice panel) (clonsol::fallback-restart panel)))

(defun wheel (x y steps)
  "Turn the wheel STEPS at X, Y, positive away from the user."
  (move x y)
  (clonsol::input-mouse-wheel clonsol::*input* steps)
  (frame))

(defun bar (name)
  "Click the tab bar's tab or button NAME: a tab, :games, :undo, :redo, :save, :help or :run."
  (draw)
  (let ((rect (or (find name (clonsol::seat-tab-rects clonsol::*seat*) :key #'first)
                  (error "The tab bar does not show ~S." name))))
    ;; In the rect's own row: a narrow window's bar has two.
    (click (floor (+ (second rect) (third rect)) 2) (+ 5 (fourth rect)))))

;;; The tab shown.

(defun editor ()
  "The editor of the tab shown; nil in the console."
  (clonsol::tab-editor clonsol::*tab*))

(defun centre (widget)
  (values (+ (clonsol::widget-x widget) (floor (clonsol::widget-width widget) 2))
          (+ (clonsol::widget-y widget) (floor (clonsol::widget-height widget) 2))))

(defun click-widget (widget)
  "Click WIDGET's middle, where the layout now has it."
  (draw)
  (multiple-value-call #'click (centre widget)))

(defun widgets ()
  "Print every widget of the tab shown: its type, its tooltip and its rectangle."
  (draw)
  (dolist (widget (clonsol::editor-widgets (editor)))
    (format t "~&~(~A~) ~S ~S~%" (type-of widget) (clonsol::widget-tooltip widget)
            (clonsol::widget-rect widget))))

(defun status ()
  "Print the status line and the notice of the tab shown."
  (format t "~&status: ~A~%notice: ~A~%" (clonsol::tab-status) (clonsol::notice)))

;;; Start: no window, no sound, no Slynk; the console as it greets a first start.

(clonsol::with-sdl (sdl2:init* '(:video)))
(setf clonsol::*main-thread* sb-thread:*current-thread*
      clonsol::*frame-stats* (clonsol::make-frame-stats)
      clonsol::*input* (clonsol::make-input))
(open-ui 960 1011)
(setf clonsol::*panel-chooser* 'choose-in-panel)
(setf clonsol::*console*
      (clonsol::make-greeting-console :first-start (clonsol::start-for-the-first-time)))
