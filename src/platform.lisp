(in-package #:clonsol.console)

;;; The platform layer: the window, presentation of the game screen, events
;;; and the audio device, through raclette, which has the window from SDL3 and
;;; draws with OpenGL. With ui-render.lisp, the only code that calls raclette.
;;; Everything here runs on the main thread, except QUEUE-AUDIO and
;;; QUEUED-AUDIO-SAMPLES, which the audio thread calls.
;;;
;;; Every call is in a CRITICAL-SECTION, so that the watchdog's interrupt
;;; never lands inside raclette, SDL or the graphics driver.

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; Not in package.lisp, which the player shares, that has no use for it.
  (sb-ext:add-package-local-nickname '#:rl '#:raclette '#:clonsol.console))

(defstruct platform
  (window nil)                                          ; of raclette
  (game-image (rl:make-image +screen-width+ +screen-height+ :filter :nearest)) ; crisp game pixels
  (audio-output nil)                                    ; of raclette, or nil without a device
  (audio-wanted nil)                                    ; opened with sound
  (audio-stale nil)                                     ; there may be a device now (item 067)
  (controllers '() :type list)                          ; ids of the game controllers plugged in
  ;; Per player, the id of the controller that is that player, or nil: a free
  ;; slot for the next controller plugged in (item 060).
  (players (make-array +players+ :initial-element nil) :type simple-vector)
  (wheel-x 0) (wheel-y 0))                              ; parts of a step not yet passed on

(defvar *platform* nil
  "The open platform, or nil when no window is open.")

(defparameter *default-window-size* '(1280 800))

(defparameter *audio-rate* 22050)

;;; Pure helpers.

(defun game-viewport (window-width window-height)
  "Where the 128x128 game screen goes in a window of the given size:
left, top and the largest integer scale that fits (at least 1)."
  (let* ((scale (max 1 (min (floor window-width +screen-width+)
                            (floor window-height +screen-height+))))
         (size-x (* scale +screen-width+))
         (size-y (* scale +screen-height+)))
    (values (floor (- window-width size-x) 2)
            (floor (- window-height size-y) 2)
            scale)))

(defparameter *key-names*
  '(:page-up :pageup :page-down :pagedown :caps-lock :capslock :num-lock :numlock :scroll-lock :scrolllock
    :print-screen :printscreen :left-super :left-gui :right-super :right-gui
    :keypad-divide :keypad-/ :keypad-multiply :keypad-* :keypad-minus :keypad-- :keypad-plus :keypad-+
    :keypad-period :keypad-.)
  "raclette's names of keys that the input model has other names for, each before that name.")

(defun key-keyword (name character)
  "The input model's keyword for the key raclette calls NAME, with CHARACTER
printed on it or nil: :LEFT, :KEYPAD-4, :Ø, :+."
  (if character
      (intern (string (char-upcase character)) :keyword)
      (getf *key-names* name name)))

(defun modifier-keywords (modifiers)
  "raclette's MODIFIERS as the input model names them. AltGr is :altgr where
the keyboard's layout and driver say so, and else :alt. Either way a key with a
modifier is no plain-key shortcut (item 061)."
  (substitute :gui :super modifiers))

;;; Opening and closing.

(defun open-platform (&key (title "clonsol") (size *default-window-size*) (audio t))
  "Open the window and (if AUDIO) the audio device. CLONSOL_RENDERER=software
draws without the graphics card, as is also done where there is no OpenGL 3.3."
  (critical-section
    (setf *platform*
          (make-platform :window (rl:open-window :title title :width (first size) :height (second size)
                                                 ;; The loop keeps the time (loop.lisp), and the UI counts in pixels.
                                                 :vsync nil :samples 0 :in-pixels t
                                                 :software (equal (uiop:getenv "CLONSOL_RENDERER") "software"))))
    (clear-window)
    (when audio
      (setf (platform-audio-wanted *platform*) t)
      (open-audio-device))
    *platform*))

(defun close-platform (&optional (platform *platform*))
  "Close the audio device and the window."
  (when platform
    (critical-section
      (close-audio-device platform)
      (rl:close-window (platform-window platform)))
    (when (eq platform *platform*)
      (setf *platform* nil)))
  nil)

(defun platform-info (&optional (platform *platform*))
  "A plist describing the drivers in use."
  (critical-section
    (destructuring-bind (&key video renderer software) (rl:window-information (platform-window platform))
      (let ((output (platform-audio-output platform)))
        (list :video-driver video :renderer renderer :accelerated (not software)
              :audio-driver (and output (rl:sound-output-device output))
              :audio-rate (platform-audio-rate platform))))))

;;; Presentation.

(defun window-size (&optional (platform *platform*))
  "The window's size in pixels."
  (let ((window (platform-window platform)))
    (values (rl:window-width window) (rl:window-height window))))

(defun clear-window (&optional (platform *platform*))
  "Begin a new picture in the window, black."
  (critical-section
    (let ((window (platform-window platform)))
      (rl:begin-drawing window)
      (rl:with-drawing (window) (rl:clear rl:+black+)))))

(defun present-window (&optional (platform *platform*))
  "Show what has been drawn since CLEAR-WINDOW or UI-CLEAR. More can be drawn
on top of it afterwards."
  (critical-section (rl:show-window (platform-window platform))))

(defvar *color-palette*
  (map '(simple-array (unsigned-byte 32) (*)) (lambda (argb) (logior (ash (ldb (byte 24 0) argb) 8) 255)) *argb-palette*)
  "The palette as pixels of raclette's: #xRRGGBBAA.")

(defun draw-game-screen (&key (platform *platform*) (screen *screen*) (input *input*) (reserve 0))
  "Draw SCREEN full-window (less RESERVE pixels at the bottom) at the largest
integer scale, centred, and tell INPUT where it is so the mouse maps to game
coordinates."
  (let ((image (platform-game-image platform)))
    (screen->argb screen (rl:image-pixels image) *color-palette*)
    (rl:touch image)
    (multiple-value-bind (x y scale)
        (multiple-value-bind (width height) (window-size platform)
          (game-viewport width (max +screen-height+ (- height reserve))))
      (set-game-view input x y scale)
      (critical-section
        (rl:with-drawing ((platform-window platform))
          (rl:draw-image image x y :width (* scale +screen-width+)))))))

(defun present-game (&key (platform *platform*) (screen *screen*) (input *input*) (reserve 0) after)
  "Show SCREEN letterboxed in black on an otherwise empty window, leaving
RESERVE pixels at the bottom for AFTER, a function that draws there."
  (clear-window platform)
  (draw-game-screen :platform platform :screen screen :input input :reserve reserve)
  (when after (funcall after))
  (present-window platform))

(defun window-fullscreen-p (&optional (platform *platform*))
  (rl:fullscreen-p (platform-window platform)))

(defun toggle-fullscreen (&optional (platform *platform*))
  (critical-section
    (setf (rl:fullscreen-p (platform-window platform)) (not (window-fullscreen-p platform)))))

(defun resize-window (width height &optional (platform *platform*))
  "Ask for a window of WIDTH by HEIGHT pixels."
  (critical-section (rl:resize-window width height (platform-window platform))))

;;; Events: raclette's events become calls on the input model. POLL-EVENTS
;;; returns the events the frame loop itself handles, as keywords.

(defvar *recent-keys* '()
  "The last keys that went down, newest first, as (key modifiers), so the
modifiers a keyboard gives can be checked from the console with
(clonsol::recent-keys).")

(defun note-recent-key (key modifiers)
  (push (list key modifiers) *recent-keys*)
  (when (> (length *recent-keys*) 16)
    (setf *recent-keys* (subseq *recent-keys* 0 16))))

(defun recent-keys ()
  "The last 16 keys that went down, oldest first: each its key and the
modifiers held with it."
  (reverse *recent-keys*))

(defvar *key-characters* (make-hash-table)
  "The keyword each key that went down was given, by raclette's name of it: when
it comes up, raclette does not say again what is printed on it.")

(defun handle-key-down (platform input name &optional repeat character modifiers)
  (let ((key (key-keyword name character)) (modifiers (modifier-keywords modifiers)))
    (setf (gethash name *key-characters*) key)
    (unless repeat
      (note-recent-key key modifiers)
      ;; Holding F11 toggles once, not on every key repeat (item 058).
      (when (eq key :f11) (toggle-fullscreen platform)))
    (input-key-down input key :modifiers modifiers :repeat repeat)))

(defun handle-key-up (input name)
  (input-key-up input (gethash name *key-characters* (key-keyword name nil))))

(defun controller-player (platform id)
  "The player number of the game controller ID, or nil."
  (position id (platform-players platform)))

(defun seat-controllers (platform)
  "Give each free player slot to a controller that has no player yet."
  (let ((players (platform-players platform)))
    (dolist (id (platform-controllers platform))
      (let ((free (position nil players)))
        (when (and free (not (find id players)))
          (setf (svref players free) id))))))

(defun add-controller (platform id)
  "Give the controller ID, just plugged in, the first free player."
  (unless (member id (platform-controllers platform))
    (setf (platform-controllers platform) (append (platform-controllers platform) (list id))))
  (seat-controllers platform))

(defun remove-controller (platform input id)
  "Forget the unplugged controller ID, release its player's buttons and free
its player slot for the next controller."
  (let ((player (controller-player platform id)))
    (setf (platform-controllers platform) (remove id (platform-controllers platform)))
    (when player
      (input-release-pad input player)
      (setf (svref (platform-players platform) player) nil)
      (seat-controllers platform))))

(defparameter *controller-buttons*
  '(:south :a :east :b :west :x :north :y :up :dpad-up :down :dpad-down :left :dpad-left :right :dpad-right)
  "raclette's names of a controller's buttons, each before the input model's.")

(defun handle-controller-button (platform input id button down)
  (let ((player (controller-player platform id)) (button (getf *controller-buttons* button)))
    (when (and player button)
      (input-pad-button input player button down))))

(defun handle-mouse-button (input button down &optional pointer)
  (let ((number (position button '(nil :left :middle :right :back :forward))))
    (when number (input-mouse-button input number down :kind pointer))))

(defun handle-wheel (platform input x y)
  "Pass on whole steps of the wheel, and keep the rest: a touchpad turns it a
small part of a step at a time."
  (multiple-value-bind (steps rest) (truncate (+ y (platform-wheel-y platform)))
    (multiple-value-bind (sideways rest-x) (truncate (+ x (platform-wheel-x platform)))
      (setf (platform-wheel-y platform) rest (platform-wheel-x platform) rest-x)
      (input-mouse-wheel input steps sideways))))

(defun handle-input-event (platform input kind arguments)
  "Tell INPUT of an event, KIND with ARGUMENTS, of the keyboard, the mouse or a controller."
  (destructuring-bind (&optional a b c d e) arguments
    (declare (ignorable d))
    (case kind
      (:key-down (handle-key-down platform input a b c d))
      (:key-up (handle-key-up input a))
      (:text (input-text input a))
      (:mouse-move (input-mouse-motion input a b :kind (or e :mouse)))
      (:mouse-down (handle-mouse-button input a t (or c :mouse)))
      (:mouse-up (handle-mouse-button input a nil))
      (:wheel (handle-wheel platform input a b))
      (:gamepad-added (add-controller platform a))
      (:gamepad-removed (remove-controller platform input a))
      (:gamepad-down (handle-controller-button platform input a b t))
      (:gamepad-up (handle-controller-button platform input a b nil)))))

(defun post-window-event (event &optional (platform *platform*))
  "Have EVENT happen in the window, written as raclette's: for tests."
  (rl:post-event (platform-window platform) event))

(defun handle-event (platform input event)
  "Act on one EVENT of raclette's; return a keyword for the frame loop, or nil."
  (case (first event)
    (:close :quit)
    (:resize :resized)
    (:exposed :exposed)
    (:focus-lost (input-release-all input) nil)
    (:sound-device-added
     ;; An open device follows the user to another one by itself (item 067).
     (when (and (platform-audio-wanted platform) (null (platform-audio-output platform)))
       (setf (platform-audio-stale platform) t))
     nil)
    (t (handle-input-event platform input (first event) (rest event)) nil)))

(defun poll-events (&key (platform *platform*) (input *input*))
  "Handle every pending event; return the frame-loop events seen (:quit, :resized, :exposed)."
  (critical-section
    (let ((seen '()))
      (dolist (event (rl:window-events (platform-window platform)) seen)
        (let ((kind (handle-event platform input event)))
          (when kind (pushnew kind seen)))))))

;;; Audio: signed 16-bit mono samples, queued on a device at 22050 Hz.

(defun open-audio-device (&optional (platform *platform*))
  "Open the default audio device; on failure, carry on without sound."
  (setf (platform-audio-output platform) (rl:open-sound-output :rate *audio-rate* :channels 1)))

(defun close-audio-device (platform)
  (let ((output (shiftf (platform-audio-output platform) nil)))
    (when output (rl:close-sound-output output))))

(defun reopen-audio-device (&optional (platform *platform*))
  "Close the audio device, if one is open, and open the default one again."
  (critical-section
    (setf (platform-audio-stale platform) nil)
    (close-audio-device platform)
    (open-audio-device platform)))

(defun platform-audio-rate (platform)
  "Samples played a second, or 0 without an audio device."
  (let ((output (platform-audio-output platform)))
    (if output (rl:sound-output-rate output) 0)))

(defun queue-audio (samples &key (platform *platform*) (end (length samples)))
  "Queue SAMPLES, a (simple-array (signed-byte 16) (*)), on the audio device."
  (let ((output (platform-audio-output platform)))
    (when output (critical-section (rl:queue-samples output samples end)))))

(defun queued-audio-samples (&optional (platform *platform*))
  "How many samples are waiting in the audio device's queue."
  (let ((output (platform-audio-output platform)))
    (if output (critical-section (rl:queued-samples output)) 0)))

(defun clear-queued-audio (&optional (platform *platform*))
  (let ((output (platform-audio-output platform)))
    (when output (critical-section (rl:clear-samples output)))))

;;; Reading back what was drawn, for tests, screenshots and the phone.

(defun image-argb (image pixels)
  "Write the pixels of IMAGE into PIXELS, as #xAARRGGBB."
  (let ((colors (rl:image-pixels image)))
    (declare (type (simple-array (unsigned-byte 32) (*)) colors pixels) (optimize speed))
    (assert (= (length pixels) (length colors)))
    (dotimes (i (length pixels) pixels)
      (let ((color (aref colors i)))
        (setf (aref pixels i) (logior (ash color -8) (ash (logand color 255) 24)))))))

(defun read-window-pixels (&optional (platform *platform*))
  "What has been drawn in the window as 32-bit #xAARRGGBB pixels, row by row;
returns the pixels, the width and the height."
  (critical-section
    (let* ((image (rl:window-image (platform-window platform)))
           (width (rl:image-width image)) (height (rl:image-height image)))
      (values (image-argb image (make-array (* width height) :element-type '(unsigned-byte 32))) width height))))

(defun set-window-title (title &optional (platform *platform*))
  "Give the window TITLE, when it has another (item 127)."
  (when platform
    (critical-section (setf (rl:window-title (platform-window platform)) title))))

(defun show-system-cursor (show)
  "Show or hide the system's mouse cursor over the window (the UI draws its
own), from the next time the window is presented."
  (rl:set-cursor (if show :default :none) (platform-window *platform*)))

;;; The clipboard (item 081): the system's, shared with other programs. The editors
;;; use CLIPBOARD-TEXT and SET-CLIPBOARD-TEXT, which call the functions in
;;; *SYSTEM-CLIPBOARD*, so tests can put a fake clipboard there.

(defvar *clipboard* ""
  "Text last copied in clonsol; pasted when there is no system clipboard (no window).")

(defvar *system-clipboard* '(platform-clipboard-text . set-platform-clipboard-text)
  "Functions that read the system clipboard (nil when there is none) and write it.")

(defun platform-clipboard-text (&optional (platform *platform*))
  "The system clipboard's text, \"\" if it holds none, or nil without a window."
  (when platform
    (critical-section (rl:clipboard (platform-window platform)))))

(defun set-platform-clipboard-text (text &optional (platform *platform*))
  "Put TEXT on the system clipboard; true if there is one."
  (when platform
    (critical-section (setf (rl:clipboard (platform-window platform)) text))
    t))

(defun clipboard-text ()
  "The text to paste: the system clipboard's, so text copied in another
program comes in, or what was last copied in clonsol when there is no system clipboard."
  (or (funcall (car *system-clipboard*)) *clipboard*))

(defun set-clipboard-text (text)
  "Copy TEXT, for clonsol and for other programs."
  (setf *clipboard* text)
  (funcall (cdr *system-clipboard*) text)
  text)
