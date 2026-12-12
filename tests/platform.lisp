(in-package #:clonsol-tests)

;;; The platform layer, run headless with SDL's dummy drivers.

(def-suite platform-suite :in clonsol-suite)
(in-suite platform-suite)

(test game-viewport-uses-the-largest-integer-scale
  (is (equal '(256 16 6) (multiple-value-list (clonsol::game-viewport 1280 800))))
  (is (equal '(0 0 1) (multiple-value-list (clonsol::game-viewport 128 128))))
  (is (equal '(0 64 2) (multiple-value-list (clonsol::game-viewport 256 384))))
  (is (= 1 (nth-value 2 (clonsol::game-viewport 100 50))) "never below 1"))

(test key-names-become-keywords
  (is (eq :left (clonsol::key-name-keyword "Left")))
  (is (eq :z (clonsol::key-name-keyword "Z")))
  (is (eq :keypad-4 (clonsol::key-name-keyword "Keypad 4")))
  (is (eq (intern "Ø" :keyword) (clonsol::key-name-keyword "ø")))
  (is (null (clonsol::key-name-keyword ""))))

(test altgr-is-its-own-modifier
  ;; Item 061: SDL's MODE bit is AltGr on some layouts and drivers.
  (is (equal '(:altgr) (clonsol::modifier-keywords sdl2-ffi:+kmod-mode+)))
  (is (equal '(:alt) (clonsol::modifier-keywords sdl2-ffi:+kmod-ralt+)))
  (is (equal '(:altgr :shift)
             (sort (clonsol::modifier-keywords
                    (logior sdl2-ffi:+kmod-mode+ sdl2-ffi:+kmod-lshift+))
                   #'string<)))
  (is (null (clonsol::modifier-keywords 0))))

(defmacro with-headless-platform ((&rest options) &body body)
  "Run BODY with a platform opened on SDL's dummy video and audio drivers."
  `(progn
     (setf (uiop:getenv "SDL_VIDEODRIVER") "dummy"
           (uiop:getenv "SDL_AUDIODRIVER") "dummy")
     (let ((clonsol::*platform* nil)
           (clonsol::*input* (clonsol::make-input)))
       (clonsol::open-platform ,@options)
       (unwind-protect (progn ,@body)
         (clonsol::close-platform)))))

(defun window-pixel (pixels width x y)
  (logand #xffffff (aref pixels (+ x (* y width)))))

(test headless-window-shows-the-game-screen
  (with-headless-platform (:audio nil)
    (let ((info (clonsol::platform-info)))
      (is (equal "dummy" (getf info :video-driver)))
      (is (stringp (getf info :renderer))))
    (fresh-screen 1)
    (clonsol:pset 0 0 8)
    (clonsol::present-game)
    (multiple-value-bind (pixels width height) (clonsol::read-window-pixels)
      (is (= 1280 width))
      (is (= 800 height))
      (is (= #x000000 (window-pixel pixels width 10 10)) "letterbox")
      (is (= #xe23c3c (window-pixel pixels width 256 16)) "pixel 0,0 at 6x")
      (is (= #xe23c3c (window-pixel pixels width 261 21)))
      (is (= #x1d2240 (window-pixel pixels width 262 16)))
      (is (= #x1d2240 (window-pixel pixels width 1023 783))))))

(test mouse-maps-through-the-presented-viewport
  (with-headless-platform (:audio nil)
    (clonsol::present-game)
    (clonsol::input-mouse-motion clonsol::*input* (+ 256 (* 6 10) 3) (+ 16 (* 6 20)))
    (is (= 10 (clonsol:mouse-x)))
    (is (= 20 (clonsol:mouse-y)))))

(test polling-events-headless
  (with-headless-platform (:audio nil)
    (finishes (clonsol::poll-events))))

(test headless-audio-device-plays-queued-samples
  (with-headless-platform ()
    (is (= 22050 (clonsol::platform-audio-rate clonsol::*platform*)))
    (clonsol::queue-audio (clonsol::square-wave 440 1 22050))
    (let ((queued (clonsol::queued-audio-samples)))
      (is (< 0 queued 22051))
      (sleep 0.2)
      (is (< (clonsol::queued-audio-samples) queued) "the dummy device consumes samples"))
    (clonsol::clear-queued-audio)
    (is (= 0 (clonsol::queued-audio-samples)))))

(test selftest-pattern-golden
  (clonsol::draw-test-pattern)
  (is (matches-golden-p "selftest")))

(test closing-the-window-stops-the-loop
  (with-headless-platform (:audio nil)
    (let ((clonsol::*loop-state* :running)
          (clonsol::*mode* :idle))
      (clonsol::with-sdl (sdl2:push-quit-event))
      (clonsol::frame-step)
      (is (eq :stopping clonsol::*loop-state*)))))

(defun push-escape-key ()
  "Put an Esc key press into SDL's event queue."
  (clonsol::with-sdl
    (sdl2:with-sdl-event (event :keydown)
      (setf (plus-c:c-ref event sdl2-ffi:sdl-event :key :keysym :sym) sdl2-ffi:+sdlk-escape+
            (plus-c:c-ref event sdl2-ffi:sdl-event :key :state) 1)
      (sdl2:push-event event))))

(test esc-from-sdl-interrupts-a-busy-main-thread
  ;; The watchdog interrupts the busy thread, which reads SDL's events itself
  ;; and finds the Esc key.
  (with-headless-platform (:audio nil)
    (let* ((clonsol::*ui* nil)
           (condition nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf condition (clonsol::panel-condition panel))
                                       (find 'abort (clonsol::panel-restarts panel)
                                             :key #'restart-name)))
           (console (clonsol::make-console)))
      (push-escape-key)
      (with-fast-watchdog (:check 'clonsol::escape-pressed-p)
        (type-line console "(loop)"))
      (is (typep condition 'clonsol::user-interrupt)))))

;;; Key repeat (item 058).

(defun push-key-down (sym &key (repeat 0) (mod 0))
  "Put a key press, or with REPEAT the system's key repeat, into SDL's event queue."
  (clonsol::with-sdl
    (sdl2:with-sdl-event (event :keydown)
      (setf (plus-c:c-ref event sdl2-ffi:sdl-event :key :keysym :sym) sym
            (plus-c:c-ref event sdl2-ffi:sdl-event :key :keysym :mod) mod
            (plus-c:c-ref event sdl2-ffi:sdl-event :key :repeat) repeat
            (plus-c:c-ref event sdl2-ffi:sdl-event :key :state) 1)
      (sdl2:push-event event))))

(test held-f11-toggles-fullscreen-once
  (with-headless-platform (:audio nil)
    (let ((states '()))
      (dolist (repeat '(0 1 1))
        (push-key-down sdl2-ffi:+sdlk-f11+ :repeat repeat)
        (clonsol::poll-events)
        (push (clonsol::platform-fullscreen clonsol::*platform*) states))
      (is (equal '(t t t) (reverse states))))))

(test recent-keys-show-the-modifier-bits
  (with-headless-platform (:audio nil)
    (let ((clonsol::*recent-keys* '()))
      (push-key-down sdl2-ffi:+sdlk-7+ :mod sdl2-ffi:+kmod-mode+)
      (push-key-down sdl2-ffi:+sdlk-7+ :mod sdl2-ffi:+kmod-mode+ :repeat 1)
      (clonsol::poll-events)
      (is (equal '((:|7| "#x4000" (:altgr))) (clonsol::recent-keys)) "repeats are left out")
      (is (equal '(:altgr) (clonsol::key-event-modifiers (first (clonsol::take-key-events))))))))

;;; Game controllers plugged in and out (item 060), with SDL's virtual joysticks.

(defun attach-pad ()
  "Plug in a virtual game controller; return its instance id once the platform has it."
  (let* ((index (clonsol::with-sdl
                  (cffi:foreign-funcall "SDL_JoystickAttachVirtual"
                                        :int 1 :int 6 :int 15 :int 1 :int)))
         (id (clonsol::with-sdl
               (cffi:foreign-funcall "SDL_JoystickGetDeviceInstanceID" :int index :int))))
    (clonsol::poll-events)
    id))

(defun detach-pad (id)
  "Unplug the virtual game controller with instance id ID."
  (clonsol::with-sdl
    (let ((index (loop for i below (sdl2-ffi.functions:sdl-num-joysticks)
                       when (= id (cffi:foreign-funcall "SDL_JoystickGetDeviceInstanceID"
                                                        :int i :int))
                         return i)))
      (cffi:foreign-funcall "SDL_JoystickDetachVirtual" :int index :int)))
  (clonsol::poll-events))

(defun press-pad (id down)
  "Press or release button A of the virtual game controller ID."
  (let ((controller (clonsol::find-controller clonsol::*platform* id)))
    (clonsol::with-sdl
      (cffi:foreign-funcall "SDL_JoystickSetVirtualButton"
                            :pointer (cffi:foreign-funcall "SDL_GameControllerGetJoystick"
                                                           :pointer (autowrap:ptr controller)
                                                           :pointer)
                            :int 0 :uint8 (if down 1 0) :int)
      (sdl2-ffi.functions:sdl-game-controller-update)))
  (clonsol::poll-events))

(defun pad-a-held (player)
  (aref (clonsol::in-pad-held clonsol::*input*) player (clonsol::button-index :a)))

(defun pad-player (id)
  (clonsol::controller-player clonsol::*platform* id))

(test a-replugged-pad-keeps-its-player
  (with-headless-platform (:audio nil)
    (let ((id (attach-pad)))
      (is (eql 0 (pad-player id)))
      (press-pad id t)
      (is (pad-a-held 0))
      (detach-pad id)
      (is (null (clonsol::platform-controllers clonsol::*platform*)) "closed")
      (is (not (pad-a-held 0)) "a button held while unplugging is released")
      (dotimes (i 2)
        (let ((again (attach-pad)))
          (is (eql 0 (pad-player again)) "replug ~D" (1+ i))
          (press-pad again t)
          (is (pad-a-held 0))
          (is (not (pad-a-held 1)))
          (press-pad again nil)
          (detach-pad again))))))

(test two-pads-keep-their-players-across-a-replug
  (with-headless-platform (:audio nil)
    (let* ((pad-1 (attach-pad))
           (pad-2 (attach-pad)))
      (is (equal '(0 1) (list (pad-player pad-1) (pad-player pad-2))))
      (detach-pad pad-1)
      (is (eql 1 (pad-player pad-2)) "the second keeps player 1")
      (let ((again (attach-pad)))
        (is (eql 0 (pad-player again)) "the first comes back as player 0")
        (press-pad pad-2 t)
        (is (pad-a-held 1))
        (is (not (pad-a-held 0)))))))

;;; Resizing (item 047): the UI follows the window's size.

(test the-ui-follows-the-window-size
  (with-headless-platform (:audio nil :size '(960 1011))
    (let* ((clonsol::*settings* (list :font-size 16))
           (clonsol::*ui* (clonsol::open-ui (clonsol::platform-renderer clonsol::*platform*) 960 1011)))
      (unwind-protect
           (flet ((ui-size () (list (clonsol::ui-width clonsol::*ui*) (clonsol::ui-height clonsol::*ui*))))
             (clonsol::with-sdl (sdl2:set-window-size (clonsol::platform-window clonsol::*platform*) 700 600))
             (clonsol::handle-platform-events)
             (is (equal '(700 600) (ui-size)) "a smaller window")
             (clonsol::toggle-fullscreen)
             (clonsol::handle-platform-events)
             (is (equal (multiple-value-list (clonsol::window-size)) (ui-size)) "fullscreen")
             (clonsol::toggle-fullscreen)
             (clonsol::handle-platform-events)
             (setf (clonsol::ui-width clonsol::*ui*) 1)
             (clonsol::handle-platform-events)
             (is (equal (multiple-value-list (clonsol::window-size)) (ui-size))
                 "a size that changed without an event is caught too"))
        (clonsol::close-ui)))))

;;; A game that reads from the console (item 079): the console is shown
;;; while it waits, Enter gives the line back, and Esc opens the panel.

(defmacro with-reading-game ((&key chooser) &body body)
  "Run BODY with a headless window, its UI and a console, and the test cart
running an UPDATE that asks for a name and keeps the answer in ANSWER."
  `(with-headless-platform (:audio nil)
     (let* ((clonsol::*settings* (list :font-size 16))
            (clonsol::*ui* (clonsol::open-ui (clonsol::platform-renderer clonsol::*platform*) 640 480))
            (clonsol::*console* (clonsol::make-console))
            (clonsol::*tab* :code)
            (clonsol::*panel* nil)
            (clonsol::*panel-chooser* ,chooser)
            (clonsol::*loop-state* :running)
            (clonsol::*mode* :game)
            (clonsol::*cart-frames* 0)
            (clonsol::*last-error* nil)
            (clonsol::*cart-package* (find-package '#:clonsol-test-cart))
            (answer :none))
       (define-test-cart-function update ()
         (format t "Hva heter du? ")
         (setf answer (read-line)))
       (unwind-protect (progn ,@body)
         (clonsol::close-ui)))))

(defun type-into-input (text)
  (clonsol::input-text clonsol::*input* text)
  (clonsol::input-key-down clonsol::*input* :return))

(defun call-recording-draws (thunk &optional (after-first-draw (constantly nil)))
  "Call THUNK; return what the console showed each time it was drawn, as
(reading-p tab text-of-the-unfinished-line). AFTER-FIRST-DRAW is called once
the console has been drawn the first time."
  (let ((seen '()))
    (sb-int:encapsulate 'clonsol::draw-console 'record-draws
                        (lambda (function console &rest args)
                          (push (list (clonsol::console-reading console)
                                      clonsol::*tab*
                                      (line-text (reverse (clonsol::console-partial console))))
                                seen)
                          (multiple-value-prog1 (apply function console args)
                            (when (= 1 (length seen)) (funcall after-first-draw)))))
    (unwind-protect (funcall thunk)
      (sb-int:unencapsulate 'clonsol::draw-console 'record-draws))
    (reverse seen)))

(test a-game-reading-a-line-shows-the-console
  (with-reading-game ()
    (let ((draws (call-recording-draws #'clonsol::run-game-frame
                                       ;; Typed once the question shows.
                                       (lambda () (type-into-input "Ola")))))
      (is (equal "Ola" answer) "Enter gives the line to the game")
      (is (equal '(t :console "Hva heter du? ") (first draws))
          "the console with the question is drawn while the game waits")
      (is (eq :game clonsol::*mode*) "the game goes on")
      (is (eq :code clonsol::*tab*) "the tab shown before comes back")
      (is (not (clonsol::console-waiting-p)) "the game screen is shown again"))))

(test escape-stops-a-game-reading-a-line
  (let ((explanation nil))
    (with-reading-game (:chooser (lambda (panel)
                                   (setf explanation (clonsol::condition-explanation
                                                      (clonsol::panel-condition panel)))
                                   (find 'clonsol:stop-cart (clonsol::panel-restarts panel)
                                         :key #'restart-name)))
      (clonsol::input-key-down clonsol::*input* :escape)
      (clonsol::run-game-frame)
      (is (equal (clonsol::msg :explain-read-interrupt) explanation))
      (is (eq :none answer) "no line was read")
      (is (eq :idle clonsol::*mode*) "the game was stopped"))))

(test continuing-after-escape-goes-on-reading
  (with-reading-game (:chooser (lambda (panel)
                                 (type-into-input "Kari")
                                 (find 'continue (clonsol::panel-restarts panel) :key #'restart-name)))
    (clonsol::input-key-down clonsol::*input* :escape)
    (clonsol::run-game-frame)
    (is (equal "Kari" answer))
    (is (eq :game clonsol::*mode*))))

(test the-clipboard-goes-through-sdl
  ;; SDL's dummy video driver keeps its own clipboard, so the round trip can
  ;; be checked headless; under Wayland and X11 it is the desktop's.
  (let ((clonsol::*clipboard* "")
        (clonsol::*system-clipboard* '(clonsol::platform-clipboard-text . clonsol::set-platform-clipboard-text)))
    (is (null (let ((clonsol::*platform* nil)) (clonsol::platform-clipboard-text))) "no window, no clipboard")
    (with-headless-platform (:audio nil)
      (is (clonsol::set-clipboard-text (format nil "(print \"blåbær\")~%;; to linjer")))
      (is (equal (format nil "(print \"blåbær\")~%;; to linjer") (clonsol::platform-clipboard-text))
          "UTF-8 both ways")
      (setf clonsol::*clipboard* "")
      (is (equal (format nil "(print \"blåbær\")~%;; to linjer") (clonsol::clipboard-text))))
    (let ((clonsol::*platform* nil))
      (is (equal "" (clonsol::clipboard-text)) "without a window, clonsol's own copy"))))
