(in-package #:clonsol-tests)

(in-suite main-suite)

(defun run-main (arguments)
  "Call CLONSOL:MAIN with ARGUMENTS; return its exit code, stdout and stderr."
  (let* ((stdout (make-string-output-stream))
         (stderr (make-string-output-stream))
         (code (let ((*standard-output* stdout)
                     (*error-output* stderr))
                 (clonsol:main arguments))))
    (values code
            (get-output-stream-string stdout)
            (get-output-stream-string stderr))))

(test version-matches-system
  (is (string= (asdf:component-version (asdf:find-system "clonsol"))
               (clonsol:version))))

(test version-option-prints-version-line
  (multiple-value-bind (code stdout stderr) (run-main '("--version"))
    (is (= 0 code))
    (is (string= (format nil "clonsol ~A~%" (clonsol:version)) stdout))
    (is (string= "" stderr))))

(test help-option-prints-usage
  (dolist (option '("-h" "--help"))
    (multiple-value-bind (code stdout) (run-main (list option))
      (is (= 0 code))
      (is (search "Usage: clonsol" stdout)))))

(test unknown-option-is-a-usage-error
  (multiple-value-bind (code stdout stderr) (run-main '("--frobnicate"))
    (is (= 2 code))
    (is (string= "" stdout))
    (is (search "Unknown option: --frobnicate" stderr))
    (is (search "Usage: clonsol" stderr))))

(test too-many-arguments-is-a-usage-error
  (multiple-value-bind (code stdout stderr) (run-main '("--version" "--help"))
    (is (= 2 code))
    (is (string= "" stdout))
    (is (search "Too many arguments" stderr))))

(test web-url-option-serves-behind-a-proxy
  (multiple-value-bind (action options)
      (clonsol::parse-arguments '("--web-url" "https://pc.example.ts.net:5080"))
    (is (eq :console action))
    (is (eq t (getf options :web)))
    (is (string= "https://pc.example.ts.net:5080" (getf options :web-url))))
  (multiple-value-bind (code stdout stderr) (run-main '("--web-url" "pc:5080"))
    (is (= 2 code))
    (is (string= "" stdout))
    (is (search "--web-url needs" stderr))))

(test web-owner-option-needs-a-proxy
  (multiple-value-bind (action options)
      (clonsol::parse-arguments '("--web-url" "https://pc.example.ts.net:5080"
                                  "--web-owner" "eier@example.org"))
    (is (eq :console action))
    (is (string= "eier@example.org" (getf options :web-owner))))
  (unless (uiop:getenv "CLONSOL_WEB_URL")
    (multiple-value-bind (code stdout stderr) (run-main '("--web" "--web-owner" "eier@example.org"))
      (is (= 2 code))
      (is (string= "" stdout))
      (is (search "--web-owner needs --web-url" stderr)))))

(test sdl-libraries-are-loaded
  ;; The image must have libSDL2 and libSDL2_ttf open: the executable
  ;; reopens them at startup, which is what nix/package.nix wraps for.
  (is (cffi:foreign-library-loaded-p 'sdl2::libsdl2))
  (is (cffi:foreign-library-loaded-p 'sdl2-ttf::libsdl2-ttf)))

(test no-function-is-defined-twice
  ;; Every source file is in the one package, so a second DEFUN of a name
  ;; quietly replaces the first.
  (let ((seen (make-hash-table :test #'equal))
        (twice '()))
    (dolist (file (directory (asdf:system-relative-pathname "clonsol" "src/**/*.lisp")))
      (with-open-file (in file)
        (loop for line = (read-line in nil)
              while line
              do (when (and (> (length line) 7) (string= "(defun " line :end2 7))
                   (let ((name (subseq line 7 (position #\Space line :start 7))))
                     (when (gethash name seen) (push name twice))
                     (setf (gethash name seen) t))))))
    (is (null twice) "defined twice: ~{~A~^, ~}" twice)))

(defmacro with-environment-variable ((name value) &body body)
  (let ((old (gensym "OLD")))
    `(let ((,old (uiop:getenv ,name)))
       (setf (uiop:getenv ,name) ,value)
       (unwind-protect (progn ,@body)
         (if ,old (setf (uiop:getenv ,name) ,old) (sb-posix:unsetenv ,name))))))

(test startup-failure-is-reported-with-exit-status-1
  (with-environment-variable ("SDL_VIDEODRIVER" "bogus")
    (multiple-value-bind (code stdout stderr) (run-main '("--selftest"))
      (declare (ignore stdout))
      (is (= 1 code))
      (is (search "clonsol kunne ikke starte" stderr) "~S" stderr)
      (is (null clonsol::*platform*)))))
