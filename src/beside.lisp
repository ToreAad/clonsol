(in-package #:clonsol.editors)

;;; What is beside the code when the window is wide (design.md, "Code
;;; editor"): the game, running while its code is changed, and the console.
;;; One of the three has the keys: the code, the console or the game. The
;;; game hears the buttons and the mouse only while it is the one, so what is
;;; typed in the code does not steer it. It loads before the code editor,
;;; which has a BESIDE and gives it its room, its keys and its turn to draw.

(defparameter *code-columns* 88 "Columns the code keeps when there is something beside it.")

(defstruct (game-pane (:include widget))
  "The picture of the game."
  (beside nil))

(defstruct (roomyane (:include widget))
  "The console, under the game."
  (beside nil))

(defstruct (beside (:constructor %make-beside))
  (shown nil)                           ; true while the layout has room for it
  (keys :code)                          ; who was last given the keys: :code, :console or :game
  (buttons '())
  (game (make-game-pane))
  (console (make-roomyane))
  (heading (make-heading :label (msg :beside-console-label))))

(defgeneric editor-beside (editor)
  (:documentation "The BESIDE of EDITOR, or nil.")
  (:method ((editor editor)) nil))

(defun make-beside ()
  (let ((beside (%make-beside)))
    (setf (game-pane-beside (beside-game beside)) beside
          (roomyane-beside (beside-console beside)) beside
          (beside-buttons beside)
          (loop for (icon tooltip action) in '((:run :beside-play-tooltip play-beside)
                                               (:next-frame :beside-step-tooltip step-beside)
                                               (:turn :beside-restart-tooltip restart-beside)
                                               (:full-window :beside-full-tooltip leave-beside))
                collect (let ((action action))
                          (make-button :icon icon :tooltip (msg tooltip) :action (lambda () (funcall action beside))))))
    beside))

;;; Who has the keys.

(defun game-beside-p ()
  "True while the game runs beside the code."
  (and *game-beside* (eq *mode* :game)))

(defun keys-of (beside)
  "Who has the keys now: a game that has stopped, or a console there is no room for, gives them back to the code."
  (let ((keys (beside-keys beside)))
    (if (and (beside-shown beside)
             (case keys
               (:game (game-beside-p))
               (:console (plusp (widget-height (beside-console beside))))))
        keys
        :code)))

(defun give-keys (beside keys)
  (setf (beside-keys beside) keys)
  (request-redraw))

(defun next-with-keys (beside)
  "F8: the keys go from the code to the console, to the game if it runs, and to the code again."
  (let ((order (remove nil (list :code
                                 (and (plusp (widget-height (beside-console beside))) :console)
                                 (and (game-beside-p) :game)))))
    (give-keys beside (or (second (member (keys-of beside) order)) :code))))

(defun beside-key (beside event)
  "EVENT, if it is for what is beside the code; true if it was."
  (when (beside-shown beside)
    (let ((command (and (null (key-event-modifiers event))
                        (assoc (key-event-key event)
                               '((:f8 . next-with-keys) (:f9 . play-beside) (:f10 . step-beside))))))
      (cond (command (funcall (cdr command) beside) t)
            ((eq (keys-of beside) :console) (console-event *console* event) t)
            ((eq (keys-of beside) :game))))))

(defun beside-text (beside text)
  "TEXT typed, if it is not for the code; true if it was not."
  (case (keys-of beside)
    (:console (insert-text *console* text) t)
    (:game t)))

(defun beside-escape (beside)
  "Esc in the console beside the code goes back to the code; true if it did."
  (when (eq (keys-of beside) :console)
    (give-keys beside :code)
    t))

;;; The game: played, stopped, stepped and started again beside the code.

(defun play-beside (beside)
  "Let the game run beside the code from where it was, or from the start; stop it if it runs."
  (cond ((game-beside-p) (stop-game))
        ((game-of-open-cart-p)
         (setf *mode* :game *game-beside* t)
         (give-keys beside :game))
        (t (restart-beside beside))))

(defun restart-beside (beside)
  "Run the open cart from the start, beside the code."
  (run-key)
  (when (eq *mode* :game)
    (setf *game-beside* t)
    (give-keys beside :game)))

(defun step-beside (beside)
  "Run one frame of the game, and stop it there."
  (if (game-of-open-cart-p)
      (progn (setf *mode* :game *game-beside* t)
             (run-beside-frame beside)
             (stop-game))
      (progn (restart-beside beside)
             (stop-game))))

(defun leave-beside (beside)
  "Go on with the game in the whole window."
  (unless (game-of-open-cart-p)
    (restart-beside beside))
  (when (game-of-open-cart-p)
    (setf *mode* :game *game-beside* nil)))

(defun run-beside-frame (beside)
  "One frame of the game beside the code. It hears what is pressed only when it has the keys."
  (let ((pane (beside-game beside)))
    (set-game-view *input* (widget-x pane) (widget-y pane)
                   (max 1 (floor (widget-width pane) +screen-width+))))
  (let ((*game-deaf* (not (eq (keys-of beside) :game))))
    (with-cart-output (run-cart-callbacks)))
  (when *watches* (update-watches))
  (request-redraw))

;;; Layout: the game as large as leaves the code its columns, and the
;;; console in what is left under it.

(defun beside-scale (width height)
  "Pixels for each of the game's, in an editor of WIDTH by HEIGHT."
  (let ((across (- width (* *code-columns* (ui-cell-width *ui*)) (* 4 (editor-gap))))
        (down (* 55/100 height)))
    (floor (min across down) +screen-width+)))

(defun beside-widgets (beside)
  (list* (beside-heading beside) (beside-game beside) (beside-console beside) (beside-buttons beside)))

(defun hide-beside (beside)
  (setf (beside-shown beside) nil)
  (dolist (widget (beside-widgets beside))
    (place widget 0 0 0 0)))

(defun lay-out-beside (beside editor x y width height)
  "Place the game and the console at the right of EDITOR's rectangle, when
there is room and the seat may use them; return the width they take."
  (let ((scale (beside-scale width height)))
    (cond ((or (< scale 2) (null *console*) (seat-hidden *seat*))
           (hide-beside beside)
           0)
          (t (setf (beside-shown beside) t)
             (place-beside beside editor (+ x width) (+ y (editor-gap)) (- height (* 2 (editor-gap)))
                           (* scale +screen-width+))))))

(defun place-beside (beside editor right y height size)
  "The panels of the game, SIZE pixels wide, and the console, to the left of
RIGHT; return the width they take, with the gap at the window's edge."
  (let* ((gap (editor-gap))
         (width (+ size gap gap))
         (x (- right gap width))
         (left (+ x gap))
         (picture (+ gap (place-icons (beside-buttons beside) left (+ y gap) 4)))
         (bottom (+ picture size gap))
         (top (+ bottom gap))
         (room (- (+ y height) top))
         (text-top (+ top (row-height)))
         (roomy (>= room (+ (row-height) gap (* 4 (ui-line-height *ui*))))))
    (add-panel editor x y width (- bottom y))
    (place (beside-game beside) left picture size size)
    (when roomy
      (add-panel editor x top width room))
    (place (beside-heading beside) left top size (if roomy (row-height) 0))
    (place (beside-console beside) left text-top size (if roomy (- (+ y height) text-top gap) 0))
    (+ width gap)))

;;; Drawing, and the pointer.

(defun draw-beside (beside)
  (when (beside-shown beside)
    (let ((play (first (beside-buttons beside))))
      (setf (button-icon play) (if (game-beside-p) :pause :run)
            (button-chosen play) (game-beside-p)))
    (mapc #'draw-widget (beside-widgets beside))
    (draw-game-state beside)))

(defun draw-game-state (beside)
  "At the right of the buttons, what the game waits for."
  (let* ((button (car (last (beside-buttons beside))))
         (pane (beside-game beside))
         (left (+ (widget-x button) (widget-width button) (editor-gap)))
         (right (+ (widget-x pane) (widget-width pane)))
         (text (fit-label (msg (cond ((eq (keys-of beside) :game) :beside-playing)
                                     ((game-beside-p) :beside-running)
                                     ((game-of-open-cart-p) :beside-paused)
                                     (t :beside-not-started)))
                          (max 0 (- right left)))))
    (ui-label text (- right (label-pixels text))
              (+ (widget-y button) (floor (- (widget-height button) (ui-line-height *ui*)) 2))
              :color :dim)))

(defmethod draw-widget ((pane game-pane))
  (let ((x (widget-x pane)) (y (widget-y pane)) (size (widget-width pane)))
    (if (game-of-open-cart-p)
        (draw-canvas-region (update-canvas (ui-canvas :game-beside +screen-width+ +screen-height+) *screen*)
                            0 0 +screen-width+ +screen-height+ x y size size)
        (ui-fill-rect x y size size :background))
    (when (eq (keys-of (game-pane-beside pane)) :game)
      (ui-rect (1- x) (1- y) (+ 2 size) (+ 2 size) :accent))))

(defmethod widget-press ((pane game-pane) x y)
  "A press on the game gives it the keys, and starts it if it is stopped."
  (declare (ignore x y))
  (let ((beside (game-pane-beside pane)))
    (if (game-beside-p)
        (give-keys beside :game)
        (play-beside beside))))

(defmethod draw-widget ((pane roomyane))
  (when (plusp (widget-height pane))
    (draw-console *console* :left (widget-x pane) :width (widget-width pane)
                            :top-y (widget-y pane) :bottom-y (+ (widget-y pane) (widget-height pane))
                            :focused (or (console-waiting-p) (eq (keys-of (roomyane-beside pane)) :console)))))

(defmethod widget-press ((pane roomyane) x y)
  (declare (ignore x y))
  (give-keys (roomyane-beside pane) :console))

(defmethod widget-wheel ((pane roomyane) steps)
  (scroll-console *console* (* 3 steps)))

;;; For the frame loop (screens.lisp).

(defun shown-beside ()
  "What is beside the code in the window now, or nil."
  (let* ((editor (and (eq *tab* :code) (cdr (assoc :code *editors*))))
         (beside (and editor (editor-beside editor))))
    (and beside (beside-shown beside) beside)))
