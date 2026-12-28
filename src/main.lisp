(in-package #:clonsol.app)

(defun print-usage (stream)
  (format stream "~
Usage: clonsol [options]

Options:
  -h, --help     Show this help
  --version      Print the version and exit
  --selftest     Open a window with a test pattern, play a tone, report the
                 drivers in use and exit (CLONSOL_SELFTEST_SECONDS, default 3)
  --language L   Use the language L, no or en (default CLONSOL_LANGUAGE, else
                 what (use-language) saved, else the package's own)
  --slynk-port N Listen for SLY and spectacl on localhost port N (default
                 CLONSOL_SLYNK_PORT, or 4005; 0 picks a free port)
  --no-slynk     Do not start the Slynk server
  --web          Serve the editors to a browser on the home network (a phone
                 or tablet), at the link the console shows
  --web-port N   The port for --web (default CLONSOL_WEB_PORT, or 4080)
  --web-url URL  For --web behind a proxy such as tailscale serve: listen
                 on localhost only and give the link at URL (default
                 CLONSOL_WEB_URL)
  --web-owner L  With --web-url behind tailscale serve: let in only the
                 Tailscale login L, with no token in the link (default
                 CLONSOL_WEB_OWNER)

Without an action, clonsol opens its window and runs until it is closed.
"))

;;; The self-test (backlog item 003): a window with a test pattern, a line
;;; of UI text, a two-second tone, and a report of the drivers in use.

(defun draw-test-pattern ()
  "Draw the self-test pattern on the game screen."
  (reset-draw-state)
  (cls 1)
  (dotimes (c 16)
    (rectfill (* c 8) 0 (+ 7 (* c 8)) 15 c))
  (rect 0 16 127 127 7)
  (circfill 32 64 20 8)
  (circ 32 64 24 10)
  (line 64 32 120 96 11)
  (line 64 96 120 32 12)
  (text "clonsol" 64 104 7)
  (text "Blåbær ÆØÅ" 64 112 15))

(defun square-wave (frequency seconds rate &key (amplitude 3000))
  "SECONDS of a square wave at FREQUENCY Hz, as signed 16-bit samples at RATE."
  (let* ((count (round (* seconds rate)))
         (samples (make-array count :element-type '(signed-byte 16)))
         (half-period (/ rate frequency 2)))
    (dotimes (i count samples)
      (setf (aref samples i)
            (if (evenp (floor i half-period)) amplitude (- amplitude))))))

(defun environment-seconds (name default)
  (let ((value (uiop:getenv name)))
    (or (and value (ignore-errors (parse-integer value))) default)))

(defun draw-selftest-frame ()
  "The test pattern scaled up, with a line of Lisp in the UI font above it."
  (clear-window)
  (draw-game-screen)
  (when *ui*
    (ui-fill-rect 0 0 (ui-width *ui*) (* 2 (ui-line-height *ui*)) :background)
    (ui-text "(defun hilsen (navn) (format t \"Hei, ~A! æøå ÆØÅ [] {} '`\" navn))"
             (ui-cell-width *ui*) (floor (ui-line-height *ui*) 2)))
  (present-window))

(defun selftest-frames (seconds)
  "Show the test pattern for SECONDS or until the window is closed or Esc
is pressed; return the number of frames drawn."
  (loop with end = (+ (get-internal-real-time)
                      (* seconds internal-time-units-per-second))
        for frame from 0
        while (< (get-internal-real-time) end)
        do (when (or (member :quit (poll-events)) (key-held-p :escape))
             (return frame))
           (draw-selftest-frame)
           (sleep 1/30)
        finally (return frame)))

(defun report-selftest (frames queued-before)
  (let ((info (platform-info)))
    (format t "video driver: ~A~%renderer: ~A (~:[software~;accelerated~])~%"
            (getf info :video-driver) (getf info :renderer) (getf info :accelerated))
    (format t "audio driver: ~A at ~D Hz~%" (or (getf info :audio-driver) "none")
            (getf info :audio-rate))
    (format t "language: ~(~A~)~%" *language*)
    (format t "frames: ~D~%audio samples played: ~D~%UI font: ~A~@[ at ~D px~]~%"
            frames (- queued-before (queued-audio-samples))
            (or (ui-font-path) "not found") (and *ui* (ui-size *ui*)))))

(defun run-selftest ()
  "Run the self-test; return 0 if the window, renderer and audio device opened."
  (unwind-protect
       (progn
         (with-startup-errors
           (open-platform :title (msg :selftest-title))
           (when (ui-font-path) (open-window-ui)))
         (draw-test-pattern)
         (let ((rate (max 1 (platform-audio-rate *platform*))))
           (queue-audio (square-wave 440 2 rate)))
         (let ((queued (queued-audio-samples)))
           (report-selftest (selftest-frames (environment-seconds "CLONSOL_SELFTEST_SECONDS" 3))
                            queued))
         0)
    (close-ui)
    (close-platform)))

(defun default-command-line-arguments ()
  (rest sb-ext:*posix-argv*))

(define-condition usage-error (error)
  ((message :initarg :message :reader usage-error-message))
  (:report (lambda (condition stream)
             (write-string (usage-error-message condition) stream))))

(defun usage-error (control &rest arguments)
  (error 'usage-error :message (apply #'format nil control arguments)))

(defparameter *actions*
  '(("-h" . :help) ("--help" . :help) ("--version" . :version) ("--selftest" . :selftest)))

(defun parse-port (string)
  (let ((port (and string (ignore-errors (parse-integer string)))))
    (unless (and port (<= 0 port 65535))
      (usage-error "Not a port number: ~A" string))
    port))

(defun default-slynk-port ()
  "The port from CLONSOL_SLYNK_PORT, or 4005."
  (let ((value (uiop:getenv "CLONSOL_SLYNK_PORT")))
    (if (and value (plusp (length value))) (parse-port value) 4005)))

(defun parse-arguments (arguments)
  "The action (:console by default) and a plist of options from ARGUMENTS."
  (let ((action nil) (options '()))
    (loop while arguments
          do (let* ((argument (pop arguments))
                    (named (cdr (assoc argument *actions* :test #'equal))))
               (cond (named
                      (when action (usage-error "Too many arguments."))
                      (setf action named))
                     ((equal argument "--slynk-port")
                      (setf (getf options :slynk-port) (parse-port (pop arguments))))
                     ((equal argument "--language")
                      (setf (getf options :language)
                            (let ((name (pop arguments)))
                              (or (language-named name)
                                  (usage-error "Not a language clonsol has (no or en): ~A" name)))))
                     ((equal argument "--no-slynk")
                      (setf (getf options :no-slynk) t))
                     ((equal argument "--web")
                      (setf (getf options :web) t))
                     ((equal argument "--web-port")
                      (setf (getf options :web) t
                            (getf options :web-port) (parse-port (pop arguments))))
                     ((equal argument "--web-url")
                      (let ((url (pop arguments)))
                        (unless (and url (or (uiop:string-prefix-p "http://" url)
                                             (uiop:string-prefix-p "https://" url)))
                          (usage-error "--web-url needs an address beginning with http:// or https://."))
                        (setf (getf options :web) t
                              (getf options :web-url) url)))
                     ((equal argument "--web-owner")
                      (let ((owner (pop arguments)))
                        (unless (and owner (plusp (length owner)))
                          (usage-error "--web-owner needs a Tailscale login."))
                        (setf (getf options :web-owner) owner)))
                     (t (usage-error "Unknown option: ~A" argument)))))
    (when (and (getf options :web-owner) (not (or (getf options :web-url) (default-web-url))))
      (usage-error "--web-owner needs --web-url: only tailscale serve says who a visitor is."))
    (values (or action :console) options)))

(defun console-slynk-port (options)
  (cond ((getf options :no-slynk) nil)
        ((getf options :slynk-port))
        (t (default-slynk-port))))

(defun run-action (action options)
  (start-language (getf options :language))
  (ecase action
    (:help (print-usage *standard-output*) 0)
    (:version (format t "clonsol ~A~%" *version*) 0)
    (:selftest (run-selftest))
    (:console (run-console :slynk-port (console-slynk-port options)
                           :web (and (getf options :web) (or (getf options :web-port) (default-web-port)))
                           :web-url (or (getf options :web-url) (default-web-url))
                           :web-owner (or (getf options :web-owner) (default-web-owner))))))

(defun main (&optional (arguments (default-command-line-arguments)))
  "Run clonsol with ARGUMENTS and return the process exit code."
  (handler-case
      (multiple-value-call #'run-action (parse-arguments arguments))
    (usage-error (condition)
      (format *error-output* "~A~%~%" condition)
      (print-usage *error-output*)
      2)
    (startup-error (condition)
      (format *error-output* "~A~%" (msg :startup-failed condition))
      1)))
