(in-package #:clonsol.console)

;;; The platform layer: the window, the renderer, presentation of the game
;;; screen, SDL events and the audio device. With ui-render.lisp, the only
;;; code that calls SDL. Everything here runs on the main thread, except
;;; QUEUE-AUDIO and QUEUED-AUDIO-SAMPLES, which the audio thread calls.
;;;
;;; SDL is initialised with SDL2:INIT*, not SDL2:INIT, so cl-sdl2 starts no
;;; thread of its own: the thread that opens the platform is SDL's thread.

(defmacro with-sdl (&body body)
  "Run BODY, which calls SDL, with float traps masked as C code expects, in a
critical section: the watchdog's interrupt never lands inside SDL."
  `(critical-section
     (sb-int:with-float-traps-masked (:underflow :overflow :inexact :invalid :divide-by-zero)
       ,@body)))

(defstruct platform
  window
  renderer
  (renderer-name "" :type string)
  (accelerated nil)
  game-texture
  (pixels (make-array +screen-pixels+ :element-type '(unsigned-byte 32))
   :type (simple-array (unsigned-byte 32) (*)))
  (audio-device nil)
  (audio-rate 0)
  (audio-wanted nil)                                    ; opened with sound
  (audio-stale nil)                                     ; the device should be reopened (item 067)
  (controllers '() :type list)                         ; open game controllers
  ;; Per player, the instance id of the controller that is that player, or
  ;; nil: a free slot for the next controller plugged in (item 060).
  (players (make-array +players+ :initial-element nil) :type simple-vector)
  (title nil)                                           ; the window's title, as last set
  (game-rect (sdl2:make-rect 0 0 0 0))                  ; where the game screen goes, set each frame (item 166)
  (fullscreen nil))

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

(defun key-name-keyword (name)
  "The input model's keyword for an SDL key name: \"Left\" -> :LEFT,
\"Keypad 4\" -> :KEYPAD-4, \"Ø\" -> :Ø. Nil for an empty name."
  (unless (string= name "")
    (intern (substitute #\- #\Space (string-upcase name)) :keyword)))

(defun modifier-keywords (mod)
  "The modifiers held in the SDL key modifier bits MOD. SDL's MODE bit, which
some layouts and drivers give for AltGr, is :altgr; Right Alt stays :alt.
Either way a key with a modifier is no plain-key shortcut (item 061)."
  (let ((names (sdl2:mod-keywords mod)))
    (remove-duplicates
     (loop for name in names
           for modifier = (case name
                            ((:lshift :rshift) :shift)
                            ((:lctrl :rctrl) :ctrl)
                            ((:lalt :ralt) :alt)
                            ((:lgui :rgui) :gui)
                            (:mode :altgr))
           when modifier collect modifier))))

;;; Opening and closing.

(defun create-renderer (window)
  "An accelerated renderer for WINDOW if there is one, else the software
renderer. CLONSOL_RENDERER=software skips the accelerated one."
  (or (unless (equal (uiop:getenv "CLONSOL_RENDERER") "software")
        (ignore-errors (sdl2:create-renderer window -1 '(:accelerated))))
      (sdl2:create-renderer window -1 '(:software))))

(defun renderer-description (renderer)
  "The renderer's name and whether it is accelerated."
  (let ((info (sdl2:get-renderer-info renderer)))
    (values (plus-c:c-ref info sdl2-ffi:sdl-renderer-info :name)
            (logtest sdl2-ffi:+sdl-renderer-accelerated+
                     (plus-c:c-ref info sdl2-ffi:sdl-renderer-info :flags)))))

(defun create-game-texture (renderer)
  (let ((texture (sdl2:create-texture renderer :argb8888 :streaming
                                      +screen-width+ +screen-height+)))
    ;; Nearest-neighbour scaling, so game pixels stay crisp.
    (sdl2-ffi.functions:sdl-set-texture-scale-mode texture 0)
    texture))

(defun open-window (title width height)
  (sdl2:create-window :title title :w width :h height
                      :flags '(:shown :resizable :allow-highdpi)))

(defun open-platform (&key (title "clonsol") (size *default-window-size*) (audio t))
  "Initialise SDL, open the window, the renderer and (if AUDIO) the audio device."
  (with-sdl
    (sdl2:init* '(:video :audio :gamecontroller))
    (let* ((window (open-window title (first size) (second size)))
           (renderer (create-renderer window)))
      (multiple-value-bind (name accelerated) (renderer-description renderer)
        (setf *platform* (make-platform :window window :renderer renderer
                                        :renderer-name name :accelerated accelerated
                                        :game-texture (create-game-texture renderer))))
      (sdl2:start-text-input)
      (when audio
        (setf (platform-audio-wanted *platform*) t)
        (open-audio-device *platform* *audio-rate*))
      *platform*)))

(defun close-platform (&optional (platform *platform*))
  "Close the audio device, the window and SDL."
  (when platform
    (with-sdl
      (close-audio-device platform)
      (dolist (controller (platform-controllers platform))
        (sdl2:game-controller-close controller))
      (sdl2:destroy-texture (platform-game-texture platform))
      (sdl2:destroy-renderer (platform-renderer platform))
      (sdl2:destroy-window (platform-window platform))
      (when (plusp (sdl2-ttf:was-init)) (sdl2-ttf:quit))
      (sdl2:quit*))
    (when (eq platform *platform*)
      (setf *platform* nil)))
  nil)

(defun platform-info (&optional (platform *platform*))
  "A plist describing the drivers in use."
  (with-sdl
    (list :video-driver (sdl2:get-current-video-driver)
          :renderer (platform-renderer-name platform)
          :accelerated (platform-accelerated platform)
          :audio-driver (and (platform-audio-device platform)
                             (sdl2-ffi.functions:sdl-get-current-audio-driver))
          :audio-rate (platform-audio-rate platform))))

;;; Presentation.

(defun window-size (&optional (platform *platform*))
  "The renderer's output size in pixels (larger than the window on high-DPI screens)."
  (with-sdl
    (sdl2:get-renderer-output-size (platform-renderer platform))))

(defun clear-window (&optional (platform *platform*))
  (with-sdl
    (let ((renderer (platform-renderer platform)))
      (sdl2:set-render-draw-color renderer 0 0 0 255)
      (sdl2:render-clear renderer))))

(defun present-window (&optional (platform *platform*))
  (with-sdl (sdl2:render-present (platform-renderer platform))))

(defun upload-game-screen (platform screen)
  "Copy SCREEN, as 32-bit pixels, into the platform's game texture."
  (let ((pixels (platform-pixels platform)))
    (screen->argb screen pixels)
    (with-sdl
      (sb-sys:with-pinned-objects (pixels)
        (sdl2:update-texture (platform-game-texture platform) nil
                             (sb-sys:vector-sap pixels) (* 4 +screen-width+))))))

(defun draw-game-screen (&key (platform *platform*) (screen *screen*) (input *input*) (reserve 0))
  "Draw SCREEN full-window (less RESERVE pixels at the bottom) at the largest
integer scale, centred, and tell INPUT where it is so the mouse maps to game
coordinates."
  (upload-game-screen platform screen)
  (multiple-value-bind (x y scale)
      (multiple-value-bind (width height) (window-size platform)
        (game-viewport width (max +screen-height+ (- height reserve))))
    (set-game-view input x y scale)
    (with-sdl
      (sdl2:render-copy (platform-renderer platform) (platform-game-texture platform)
                        :dest-rect (let ((rect (platform-game-rect platform)))
                                     (setf (sdl2:rect-x rect) x
                                           (sdl2:rect-y rect) y
                                           (sdl2:rect-width rect) (* scale +screen-width+)
                                           (sdl2:rect-height rect) (* scale +screen-height+))
                                     rect)))))

(defun present-game (&key (platform *platform*) (screen *screen*) (input *input*) (reserve 0) after)
  "Show SCREEN letterboxed in black on an otherwise empty window, leaving
RESERVE pixels at the bottom for AFTER, a function that draws there."
  (clear-window platform)
  (draw-game-screen :platform platform :screen screen :input input :reserve reserve)
  (when after (funcall after))
  (present-window platform))

(defun toggle-fullscreen (&optional (platform *platform*))
  (with-sdl
    (setf (platform-fullscreen platform) (not (platform-fullscreen platform)))
    (sdl2:set-window-fullscreen (platform-window platform)
                                (and (platform-fullscreen platform) :desktop))))

;;; Events: SDL events become calls on the input model. POLL-EVENTS returns
;;; the events the frame loop itself handles, as keywords.

(defun window-event-kind (event)
  (autowrap:enum-key 'sdl2-ffi:sdl-window-event-id
                     (plus-c:c-ref event sdl2-ffi:sdl-event :window :event)))

(defvar *recent-keys* '()
  "The last keys that went down, newest first, as (key SDL-modifier-bits
modifiers), so the modifiers a keyboard gives can be checked from the
console with (clonsol::recent-keys).")

(defun note-recent-key (key mod)
  (push (list key (format nil "#x~4,'0X" mod) (modifier-keywords mod)) *recent-keys*)
  (when (> (length *recent-keys*) 16)
    (setf *recent-keys* (subseq *recent-keys* 0 16))))

(defun recent-keys ()
  "The last 16 keys that went down, oldest first: each its key, SDL's
modifier bits and the modifiers clonsol made of them."
  (reverse *recent-keys*))

(defun key-repeat-p (event)
  "True if the key EVENT is the system's key repeat."
  (plusp (plus-c:c-ref event sdl2-ffi:sdl-event :key :repeat)))

(defun handle-key-down (event input)
  (let* ((sym (plus-c:c-ref event sdl2-ffi:sdl-event :key :keysym :sym))
         (key (key-name-keyword (sdl2:get-key-name sym))))
    (when key
      (let ((mod (plus-c:c-ref event sdl2-ffi:sdl-event :key :keysym :mod)))
        (unless (key-repeat-p event) (note-recent-key key mod))
        (input-key-down input key :modifiers (modifier-keywords mod)
                                  :repeat (key-repeat-p event))))
    key))

(defun handle-key-up (event input)
  (let* ((sym (plus-c:c-ref event sdl2-ffi:sdl-event :key :keysym :sym))
         (key (key-name-keyword (sdl2:get-key-name sym))))
    (when key (input-key-up input key))))

(defun find-controller (platform instance-id)
  (find instance-id (platform-controllers platform) :key #'sdl2:game-controller-instance-id))

(defun controller-player (platform instance-id)
  "The player number of the game controller with INSTANCE-ID, or nil."
  (position instance-id (platform-players platform)))

(defun seat-controllers (platform)
  "Give each free player slot to an open controller that has no player yet."
  (let ((players (platform-players platform)))
    (dolist (controller (platform-controllers platform))
      (let ((id (sdl2:game-controller-instance-id controller))
            (free (position nil players)))
        (when (and free (not (find id players)))
          (setf (svref players free) id))))))

(defun add-controller (platform device-index)
  "Open the controller at DEVICE-INDEX and give it the first free player."
  (when (sdl2:game-controller-p device-index)
    (let* ((controller (sdl2:game-controller-open device-index))
           (id (sdl2:game-controller-instance-id controller)))
      (if (find-controller platform id)
          (sdl2:game-controller-close controller) ; already open: drop the extra reference
          (setf (platform-controllers platform)
                (append (platform-controllers platform) (list controller))))
      (seat-controllers platform))))

(defun remove-controller (platform input instance-id)
  "Close the unplugged controller INSTANCE-ID, release its player's buttons
and free its player slot for the next controller."
  (let ((controller (find-controller platform instance-id))
        (player (controller-player platform instance-id)))
    (when controller
      (setf (platform-controllers platform) (remove controller (platform-controllers platform)))
      (sdl2:game-controller-close controller))
    (when player
      (input-release-pad input player)
      (setf (svref (platform-players platform) player) nil)
      (seat-controllers platform))))

(defun controller-button-keyword (button)
  (case button
    (0 :a) (1 :b) (2 :x) (3 :y)
    (11 :dpad-up) (12 :dpad-down) (13 :dpad-left) (14 :dpad-right)))

(defun handle-controller-button (event platform input down)
  (let ((player (controller-player
                 platform (plus-c:c-ref event sdl2-ffi:sdl-event :cbutton :which)))
        (button (controller-button-keyword
                 (plus-c:c-ref event sdl2-ffi:sdl-event :cbutton :button))))
    (when (and player button)
      (input-pad-button input player button down))))

(defun note-audio-device-event (event platform)
  "Mark the audio device for reopening when an output device comes and none
is open, or when the open one goes (item 067). SDL also reports every device
there is at start, which changes nothing while one is open."
  (let ((which (plus-c:c-ref event sdl2-ffi:sdl-event :adevice :which))
        (device (platform-audio-device platform)))
    (when (and (platform-audio-wanted platform)
               (zerop (plus-c:c-ref event sdl2-ffi:sdl-event :adevice :iscapture))
               (if (eq (sdl2:get-event-type event) :audiodeviceadded)
                   (null device)
                   (eql which device)))
      (setf (platform-audio-stale platform) t))))

(defun handle-window-event (event input)
  (case (window-event-kind event)
    (:focus-lost (input-release-all input) nil)
    ((:resized :size-changed) :resized)
    (:exposed :exposed)))

(defconstant +touch-mouse-id+ #xFFFFFFFF
  "SDL_TOUCH_MOUSEID: the mouse id SDL gives the mouse events it makes from touches.")

(defun pointer-kind-of (which)
  ":touch for a mouse event SDL made from a touch, else :mouse."
  (if (eql which +touch-mouse-id+) :touch :mouse))

(defun handle-mouse-button (event input down)
  (input-mouse-button input (plus-c:c-ref event sdl2-ffi:sdl-event :button :button) down
                      :kind (pointer-kind-of (plus-c:c-ref event sdl2-ffi:sdl-event :button :which))))

(defun pixels-per-point (platform)
  "Renderer pixels per window point: 2 on a typical high-DPI screen."
  (let ((pixel-width (window-size platform))
        (point-width (sdl2:get-window-size (platform-window platform))))
    (if (plusp point-width) (/ pixel-width point-width) 1)))

(defun handle-mouse-motion (event platform input)
  ;; Mouse coordinates are in window points; scale them to renderer pixels.
  (let ((ratio (pixels-per-point platform)))
    (input-mouse-motion input
                        (* ratio (plus-c:c-ref event sdl2-ffi:sdl-event :motion :x))
                        (* ratio (plus-c:c-ref event sdl2-ffi:sdl-event :motion :y))
                        :kind (pointer-kind-of (plus-c:c-ref event sdl2-ffi:sdl-event :motion :which)))))

(defun handle-event (event platform input)
  "Feed one SDL event to INPUT; return a keyword for the frame loop, or nil."
  (case (sdl2:get-event-type event)
    (:quit :quit)
    (:keydown (let ((key (handle-key-down event input)))
                ;; Holding F11 toggles once, not on every key repeat (item 058).
                (when (and (eq key :f11) (not (key-repeat-p event)))
                  (toggle-fullscreen platform))
                nil))
    (:keyup (handle-key-up event input) nil)
    (:textinput (input-text input (plus-c:c-ref event sdl2-ffi:sdl-event :text :text string)) nil)
    (:mousemotion (handle-mouse-motion event platform input) nil)
    (:mousebuttondown (handle-mouse-button event input t) nil)
    (:mousebuttonup (handle-mouse-button event input nil) nil)
    (:mousewheel (input-mouse-wheel input (plus-c:c-ref event sdl2-ffi:sdl-event :wheel :y)
                                    (plus-c:c-ref event sdl2-ffi:sdl-event :wheel :x))
     nil)
    (:controllerdeviceadded
     (add-controller platform (plus-c:c-ref event sdl2-ffi:sdl-event :cdevice :which)) nil)
    (:controllerdeviceremoved
     (remove-controller platform input (plus-c:c-ref event sdl2-ffi:sdl-event :cdevice :which)) nil)
    ((:audiodeviceadded :audiodeviceremoved) (note-audio-device-event event platform) nil)
    (:controllerbuttondown (handle-controller-button event platform input t) nil)
    (:controllerbuttonup (handle-controller-button event platform input nil) nil)
    (:windowevent (handle-window-event event input))))

(defun poll-events (&key (platform *platform*) (input *input*))
  "Handle every pending SDL event; return the frame-loop events seen (:quit, :resized, :exposed)."
  (let ((seen '()))
    (with-sdl
      (sdl2:with-sdl-event (event)
        (loop while (plusp (sdl2:next-event event :poll))
              do (let ((kind (handle-event event platform input)))
                   (when kind (pushnew kind seen))))))
    seen))

;;; Audio: a device at 22050 Hz, signed 16-bit mono, fed with SDL_QueueAudio.

(defun open-audio-device (platform rate)
  "Open the default audio device; on failure, carry on without sound."
  (plus-c:c-let ((want sdl2-ffi:sdl-audio-spec) (have sdl2-ffi:sdl-audio-spec))
    (setf (want :freq) rate
          (want :format) sdl2-ffi:+audio-s16sys+
          (want :channels) 1
          (want :samples) 512
          (want :callback) (cffi:null-pointer)
          (want :userdata) (cffi:null-pointer))
    (let ((device (sdl2-ffi.functions:sdl-open-audio-device nil 0 (want plus-c:&) (have plus-c:&) 0)))
      (when (plusp device)
        (setf (platform-audio-device platform) device
              (platform-audio-rate platform) (have :freq))
        (sdl2-ffi.functions:sdl-pause-audio-device device 0)
        device))))

(defun close-audio-device (platform)
  (let ((device (platform-audio-device platform)))
    (when device
      (sdl2-ffi.functions:sdl-close-audio-device device)
      (setf (platform-audio-device platform) nil))))

(defun reopen-audio-device (&optional (platform *platform*))
  "Close the audio device, if one is open, and open the default one again."
  (with-sdl
    (setf (platform-audio-stale platform) nil)
    (close-audio-device platform)
    (open-audio-device platform *audio-rate*)))

(defun queue-audio (samples &key (platform *platform*) (end (length samples)))
  "Queue SAMPLES, a (simple-array (signed-byte 16) (*)), on the audio device."
  (let ((device (platform-audio-device platform)))
    (when device
      (with-sdl
        (sb-sys:with-pinned-objects (samples)
          (sdl2-ffi.functions:sdl-queue-audio device (sb-sys:vector-sap samples) (* 2 end)))))))

(defun queued-audio-samples (&optional (platform *platform*))
  "How many samples are waiting in the audio device's queue."
  (let ((device (platform-audio-device platform)))
    (if device
        (with-sdl (floor (sdl2-ffi.functions:sdl-get-queued-audio-size device) 2))
        0)))

(defun clear-queued-audio (&optional (platform *platform*))
  (let ((device (platform-audio-device platform)))
    (when device
      (with-sdl (sdl2-ffi.functions:sdl-clear-queued-audio device)))))

;;; Reading back what was drawn, for tests and screenshots.

(defun read-window-pixels (&optional (platform *platform*))
  "The renderer's current contents as 32-bit #xAARRGGBB pixels, row by row;
returns the pixels, the width and the height."
  (multiple-value-bind (width height) (window-size platform)
    (let ((pixels (make-array (* width height) :element-type '(unsigned-byte 32))))
      (with-sdl
        (sb-sys:with-pinned-objects (pixels)
          (sdl2-ffi.functions:sdl-render-read-pixels
           (platform-renderer platform) nil sdl2-ffi:+sdl-pixelformat-argb8888+
           (sb-sys:vector-sap pixels) (* 4 width))))
      (values pixels width height))))

(defun set-window-title (title &optional (platform *platform*))
  "Give the window TITLE, when it has another (item 127)."
  (when (and platform (platform-window platform)
             (not (equal title (platform-title platform))))
    (setf (platform-title platform) title)
    (with-sdl (sdl2:set-window-title (platform-window platform) title))))

(defun show-system-cursor (show)
  "Show or hide the system's mouse cursor over the window (the UI draws its own)."
  (with-sdl (sdl2-ffi.functions:sdl-show-cursor (if show 1 0))))

;;; The clipboard (item 081): SDL's, shared with other programs. The editors
;;; use CLIPBOARD-TEXT and SET-CLIPBOARD-TEXT, which call the functions in
;;; *SYSTEM-CLIPBOARD*, so tests can put a fake clipboard there.

(defvar *clipboard* ""
  "Text last copied in clonsol; pasted when there is no system clipboard (no window).")

(defvar *system-clipboard* '(platform-clipboard-text . set-platform-clipboard-text)
  "Functions that read the system clipboard (nil when there is none) and write it.")

(defun platform-clipboard-text (&optional (platform *platform*))
  "The system clipboard's text, \"\" if it holds none, or nil without a window."
  (when platform
    (with-sdl
      (if (zerop (sdl2-ffi.functions:sdl-has-clipboard-text))
          ""
          (multiple-value-bind (text pointer) (sdl2-ffi.functions:sdl-get-clipboard-text)
            (sdl2-ffi.functions:sdl-free pointer)
            (or text ""))))))

(defun set-platform-clipboard-text (text &optional (platform *platform*))
  "Put TEXT on the system clipboard; true if SDL took it."
  (when platform
    (with-sdl (zerop (sdl2-ffi.functions:sdl-set-clipboard-text text)))))

(defun clipboard-text ()
  "The text to paste: the system clipboard's, so text copied in another
program comes in, or what was last copied in clonsol when there is no system clipboard."
  (or (funcall (car *system-clipboard*)) *clipboard*))

(defun set-clipboard-text (text)
  "Copy TEXT, for clonsol and for other programs."
  (setf *clipboard* text)
  (funcall (cdr *system-clipboard*) text)
  text)
