(in-package #:clonsol.runtime)

;;; The input model: game buttons for two players, the keyboard and the mouse,
;;; fed by events from the platform layer and read by carts, the console and
;;; the editors. Pure Lisp: keys are keywords named after the key (:left,
;;; :z, :return, :f1, ...), so tests drive it with synthetic events.

(defparameter *buttons* '(:left :right :up :down :a :b)
  "The game buttons, in the order of their bit numbers.")

(defparameter *default-key-buttons*
  '((:left 0 :left) (:right 0 :right) (:up 0 :up) (:down 0 :down)
    (:z 0 :a) (:x 0 :b)
    (:s 1 :left) (:f 1 :right) (:e 1 :up) (:d 1 :down)
    (:q 1 :a) (:w 1 :b))
  "Which key presses which button: (key player button).
The letters exist on a Norwegian keyboard as well as an English one.")

(defparameter *pad-buttons*
  '((:dpad-left . :left) (:dpad-right . :right) (:dpad-up . :up) (:dpad-down . :down)
    (:a . :a) (:b . :b) (:x . :b) (:y . :a))
  "Which game controller button presses which game button.")

(defconstant +players+ 2)

(defparameter *repeat-delay* 0.5
  "Seconds a button is held before BTNP starts repeating.")
(defparameter *repeat-interval* 2/15
  "Seconds between repeats of BTNP while a button is held.")

(defstruct (key-event (:constructor make-key-event (key &optional modifiers repeat text)))
  "A key going down, or (with key :text-input) text typed, for the console
and editors, in the order they happened."
  (key nil :type symbol)
  (modifiers '() :type list)
  (repeat nil)
  (text nil))

(defstruct (input (:conc-name in-))
  (keys (make-hash-table) :type hash-table)            ; keys held down
  (key-buttons *default-key-buttons* :type list)
  ;; Per player and button: frames held, a press seen since the last frame
  ;; step, and whether a game controller holds it.
  (frames (make-array (list +players+ 6) :initial-element 0))
  (tapped (make-array (list +players+ 6) :initial-element nil))
  (pad-held (make-array (list +players+ 6) :initial-element nil))
  (fps 30)
  (events '() :type list)                              ; key events, newest first
  (text '() :type list)                                ; text typed, newest first
  (window-x 0) (window-y 0)                            ; mouse in window pixels
  (mouse-buttons 0 :type (unsigned-byte 8))            ; bit n-1 for button n
  ;; Buttons pressed since the last frame step, and in the last frame: a
  ;; press and release between two frames still counts (item 059).
  (mouse-pressed 0 :type (unsigned-byte 8))
  (frame-mouse-pressed 0 :type (unsigned-byte 8))
  (pointer :mouse)                                     ; what moves the pointer: :mouse, :pen or :touch
  (wheel 0)                                            ; wheel steps since the last frame
  (frame-wheel 0)
  (wheel-x 0)                                          ; and sideways, positive to the right (item 139)
  (frame-wheel-x 0)
  ;; Where the game screen is in the window: left, top and pixels per game pixel.
  (view-x 0) (view-y 0) (view-scale 1))

(defvar *input* (make-input)
  "The input state that BTN, BTNP and the mouse functions read.")

(defun button-index (button)
  (or (position button *buttons*)
      (error (msg :not-a-button button *buttons*))))

(defun player-index (player)
  (if (and (integerp player) (< -1 player +players+))
      player
      (error (msg :not-a-player player (1- +players+)))))

;;; Events from the platform layer.

(defun key-buttons-for (key input)
  "The (player button) pairs that KEY presses."
  (loop for (k player button) in (in-key-buttons input)
        when (eq k key) collect (list player button)))

(defun tap-button (input player button)
  (setf (aref (in-tapped input) player (button-index button)) t))

(defun input-key-down (input key &key modifiers repeat)
  "Record that KEY went down, with MODIFIERS (a list of :shift :ctrl :alt :gui :altgr)."
  (unless repeat
    (setf (gethash key (in-keys input)) t)
    (loop for (player button) in (key-buttons-for key input)
          do (tap-button input player button)))
  (push (make-key-event key (sort (copy-list modifiers) #'string<) repeat)
        (in-events input))
  nil)

(defun input-key-up (input key)
  (remhash key (in-keys input))
  nil)

(defun input-text (input string)
  "Record text typed, already composed by the system (dead keys, æ, ø, å)."
  (push string (in-text input))
  (push (make-key-event :text-input '() nil string) (in-events input))
  nil)

(defun pad-button (pad-button)
  (cdr (assoc pad-button *pad-buttons*)))

(defun input-pad-button (input player pad-button down)
  "Record game controller PLAYER's PAD-BUTTON going down or up."
  (let ((button (pad-button pad-button)))
    (when (and button (< -1 player +players+))
      (setf (aref (in-pad-held input) player (button-index button)) down)
      (when down (tap-button input player button))))
  nil)

(defun input-release-pad (input player)
  "Release every button game controller PLAYER holds, as when it is unplugged."
  (dotimes (b (length *buttons*))
    (setf (aref (in-pad-held input) player b) nil))
  nil)

(defun input-mouse-motion (input x y &key kind)
  "Record the mouse at window pixel X, Y; KIND (:mouse, :pen or :touch), if
given, is what moved it (item 092)."
  (setf (in-window-x input) x (in-window-y input) y)
  (when kind (setf (in-pointer input) kind))
  nil)

(defun input-mouse-button (input n down &key kind)
  "Record mouse button N (1 left, 2 middle, 3 right) going down or up; KIND,
if given, is what pressed it: :mouse, :pen or a finger (:touch)."
  (when kind (setf (in-pointer input) kind))
  (when (<= 1 n 8)
    (let ((bit (ash 1 (1- n)))
          (buttons (in-mouse-buttons input)))
      (setf (in-mouse-buttons input)
            (if down (logior buttons bit) (logandc2 buttons bit)))
      (when down
        (setf (in-mouse-pressed input) (logior (in-mouse-pressed input) bit)))))
  nil)

(defun input-mouse-wheel (input steps &optional (sideways 0))
  "Record the wheel turned STEPS (positive away from the user) and SIDEWAYS
(positive to the right), as a touchpad or two fingers on the phone do."
  (incf (in-wheel input) steps)
  (incf (in-wheel-x input) sideways)
  nil)

(defun input-release-all (input)
  "Forget every held key and button, as when the window loses focus."
  (clrhash (in-keys input))
  (fill-array (in-pad-held input) nil)
  (fill-array (in-tapped input) nil)
  (setf (in-mouse-buttons input) 0
        (in-mouse-pressed input) 0
        (in-frame-mouse-pressed input) 0)
  nil)

(defun fill-array (array value)
  (dotimes (i (array-total-size array) array)
    (setf (row-major-aref array i) value)))

(defun set-game-view (input x y scale)
  "Tell the input model where the game screen is drawn in the window."
  (setf (in-view-x input) x (in-view-y input) y (in-view-scale input) scale)
  nil)

;;; The frame step: run once per frame before the cart's update.

(defun button-down-p (input player button-index)
  (let ((button (nth button-index *buttons*)))
    (or (aref (in-tapped input) player button-index)
        (aref (in-pad-held input) player button-index)
        (loop for (key p b) in (in-key-buttons input)
              thereis (and (= p player) (eq b button) (gethash key (in-keys input)))))))

(defun step-button (input player b)
  "Count one more frame for a held button, or reset a released one."
  (let ((frames (in-frames input)))
    (setf (aref frames player b)
          (if (button-down-p input player b) (1+ (aref frames player b)) 0))))

(defun step-input (input)
  "Advance button counters by one frame and start a new frame's wheel count."
  (dotimes (player +players+)
    (dotimes (b 6)
      (step-button input player b)))
  (fill-array (in-tapped input) nil)
  (setf (in-frame-wheel input) (in-wheel input)
        (in-wheel input) 0
        (in-frame-wheel-x input) (in-wheel-x input)
        (in-wheel-x input) 0
        (in-frame-mouse-pressed input) (in-mouse-pressed input)
        (in-mouse-pressed input) 0)
  nil)

(defun repeat-frames (seconds fps)
  (max 1 (round (* seconds fps))))

(defun repeat-tick-p (frames fps)
  "True on the frames where a button held for FRAMES frames repeats."
  (let ((delay (repeat-frames *repeat-delay* fps))
        (interval (repeat-frames *repeat-interval* fps)))
    (or (= frames 1)
        (and (> frames delay) (zerop (mod (- frames delay 1) interval))))))

;;; The game API.

(defvar *game-deaf* nil
  "True while a game beside the code runs without having the keys: then no
button is held for it, and the mouse is not pressed (src/beside.lisp).")

(defun button-frames (player button)
  "The frames PLAYER has held BUTTON, as the game hears it."
  (let ((frames (aref (in-frames *input*) (player-index player) (button-index button))))
    (if *game-deaf* 0 frames)))

(defun btn (button &optional (player 0))
  "True while BUTTON (:left :right :up :down :a or :b) is held by PLAYER."
  (safe-point)
  (plusp (button-frames player button)))

(defun btnp (button &optional (player 0))
  "True in the frame BUTTON is pressed, then repeatedly while it is held."
  (safe-point)
  (let ((frames (button-frames player button)))
    (and (plusp frames) (repeat-tick-p frames (in-fps *input*)))))

(defun window->game (input wx wy)
  "Window pixel WX, WY as game screen coordinates."
  (let ((scale (in-view-scale input)))
    (values (floor (- wx (in-view-x input)) scale)
            (floor (- wy (in-view-y input)) scale))))

(defun mouse-x ()
  "The mouse's x on the game screen (it may be outside 0-127)."
  (values (window->game *input* (in-window-x *input*) (in-window-y *input*))))

(defun mouse-y ()
  "The mouse's y on the game screen (it may be outside 0-127)."
  (nth-value 1 (window->game *input* (in-window-x *input*) (in-window-y *input*))))

(defun mouse-button (&optional (n 1))
  "True while mouse button N is held: 1 left, 2 middle, 3 right. A button
pressed and released between two frames counts as held for one frame."
  (and (<= 1 n 8)
       (not *game-deaf*)
       (logbitp (1- n) (logior (in-mouse-buttons *input*)
                               (in-frame-mouse-pressed *input*)))))

(defun pointer-kind (&optional (input *input*))
  "What last moved or pressed the pointer: :mouse, :pen or :touch (item 092)."
  (in-pointer input))

(defun mouse-buttonp (&optional (n 1))
  "True in the frame mouse button N is pressed, however short the press."
  (and (<= 1 n 8) (not *game-deaf*) (logbitp (1- n) (in-frame-mouse-pressed *input*))))

(defun mouse-wheel ()
  "Wheel steps in the last frame, positive away from the user."
  (if *game-deaf* 0 (in-frame-wheel *input*)))

(defun mouse-wheel-x ()
  "Sideways wheel steps in the last frame, positive to the right (item 139)."
  (if *game-deaf* 0 (in-frame-wheel-x *input*)))

;;; For the console and editors: keys, chords and typed text.

(defun key-held-p (key &optional (input *input*))
  (values (gethash key (in-keys input))))

(defun take-key-events (&optional (input *input*))
  "The key events since the last call, oldest first."
  (critical-section
    (prog1 (reverse (in-events input))
      (setf (in-events input) '()))))

(defun take-escape (&optional (input *input*))
  "True if Esc went down since the key events were last taken. The Esc
events are removed; the others stay for the console and editors."
  (critical-section
    (when (find :escape (in-events input) :key #'key-event-key)
      (setf (in-events input) (remove :escape (in-events input) :key #'key-event-key))
      t)))

(defun take-text (&optional (input *input*))
  "The text typed since the last call, as one string."
  (prog1 (apply #'concatenate 'string (reverse (in-text input)))
    (setf (in-text input) '())))

(defun chord-p (event chord)
  "True if EVENT is the key CHORD: a list of modifiers then a key, as (:ctrl :s)."
  (let ((modifiers (butlast chord)))
    (and (eq (key-event-key event) (car (last chord)))
         (null (set-exclusive-or modifiers (key-event-modifiers event))))))
