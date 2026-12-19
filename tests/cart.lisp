(in-package #:clonsol-tests)

;;; Carts, in a temporary $XDG_DATA_HOME and $XDG_CACHE_HOME.

(def-suite cart-suite :in clonsol-suite)
(in-suite cart-suite)

(defun temporary-directory ()
  (let ((dir (uiop:ensure-directory-pathname
              (format nil "~Aclonsol-test-~36R/" (uiop:temporary-directory) (random (expt 36 8))))))
    (ensure-directories-exist dir)))

(defmacro with-cart-home (&body body)
  "Run BODY with empty data, cache and example directories, no open cart and a quiet loop."
  `(let* ((root (temporary-directory))
          (saved (mapcar #'uiop:getenv '("XDG_DATA_HOME" "XDG_CACHE_HOME" "CLONSOL_EXAMPLES_DIR" "HOME"))))
     (setf (uiop:getenv "HOME") (namestring (ensure-directories-exist (uiop:subpathname root "home/")))
           (uiop:getenv "XDG_DATA_HOME") (namestring (uiop:subpathname root "data/"))
           (uiop:getenv "XDG_CACHE_HOME") (namestring (uiop:subpathname root "cache/"))
           (uiop:getenv "CLONSOL_EXAMPLES_DIR") (namestring (uiop:subpathname root "examples/")))
     (unwind-protect
          (let ((clonsol::*cart* nil)
                (clonsol::*user-directory* nil)
                (clonsol::*platform* nil)
                (clonsol::*mode* :idle)
                (clonsol::*cart-package* nil)
                (clonsol::*frame-stats* (clonsol::make-frame-stats))
                (*standard-output* (make-broadcast-stream))
                (*error-output* (make-broadcast-stream)))
            ,@body)
       (loop for name in '("XDG_DATA_HOME" "XDG_CACHE_HOME" "CLONSOL_EXAMPLES_DIR" "HOME")
             for value in saved
             do (setf (uiop:getenv name) (or value "")))
       (dolist (package (list-all-packages))
         (when (eql 0 (search "CART.TEST" (package-name package)))
           (delete-package package)))
       (uiop:delete-directory-tree root :validate t))))

(defun cart-file (name file)
  (merge-pathnames file (clonsol::cart-home name)))

(defun write-text (path text)
  (ensure-directories-exist path)
  (with-open-file (out path :direction :output :if-exists :supersede :external-format :utf-8)
    (write-string text out)))

(defun set-code (text &optional (file "main.lisp"))
  (setf (cdr (assoc file (clonsol::cart-code clonsol::*cart*) :test #'string=)) text))

(defparameter *counter-code*
  "(in-package #:cart.test-a)

(defvar *count* 0)
(defvar *started* nil)

(defun init () (setf *started* t))
(defun update () (incf *count*))
(defun draw () (cls 2) (spr 1 0 0))
")

(test new-cart-writes-every-file
  (with-cart-home
    (is (equal "test-a" (clonsol:new-cart "test-a")))
    (dolist (file '("cart.lisp" "main.lisp" "sprites.lisp" "map.lisp" "sfx.lisp" "music.lisp"))
      (is (probe-file (cart-file "test-a" file)) "~A missing" file))
    (is (find-package "CART.TEST-A"))
    (is (search "(in-package #:cart.test-a)" (clonsol::file-text (cart-file "test-a" "main.lisp"))))
    (signals clonsol::cart-error (clonsol:new-cart "test-a"))
    (signals clonsol::cart-error (clonsol:new-cart "Not OK"))))

(defun fill-test-data (cart)
  (setf (aref (clonsol::cart-sheet cart) 0) 7
        (aref (clonsol::cart-sheet cart) 16383) 15
        (aref (clonsol::cart-flags cart) 3) 129
        (aref (clonsol::cart-tile-map cart) 8191) 255
        (clonsol::cart-sfx cart) '((:id 0 :name clonsol.cart-data::hopp :speed 8
                                    :notes ((24 :square 5 :none))))
        (clonsol::cart-music cart) '((:id 0 :channels (0 nil nil nil) :flags (:loop-start)))
        (getf (clonsol::cart-metadata cart) :author) "Blåbær Ærlig Øye"))

(test save-and-load-round-trip
  (with-cart-home
    (clonsol:new-cart "test-a")
    (fill-test-data clonsol::*cart*)
    (set-code *counter-code*)
    (is (= 6 (clonsol:save-cart)) "every file changed but... ")
    (let ((files (clonsol::cart-files clonsol::*cart*))
          (old clonsol::*cart*))
      (clonsol:load-cart "test-a")
      (is (not (eq old clonsol::*cart*)))
      (is (equal files (clonsol::cart-files clonsol::*cart*)))
      (is (equalp (clonsol::cart-sheet old) (clonsol::cart-sheet clonsol::*cart*)))
      (is (equalp (clonsol::cart-flags old) (clonsol::cart-flags clonsol::*cart*)))
      (is (equalp (clonsol::cart-tile-map old) (clonsol::cart-tile-map clonsol::*cart*)))
      (is (equal (clonsol::cart-sfx old) (clonsol::cart-sfx clonsol::*cart*)))
      (is (equal "Blåbær Ærlig Øye" (getf (clonsol::cart-metadata clonsol::*cart*) :author)))
      (is (= 0 (clonsol:save-cart)) "nothing changed, nothing written"))))

(defun directory-files-of (dir)
  (mapcar #'file-namestring (uiop:directory-files dir)))

(defun autosaved-text (name file)
  (let ((path (merge-pathnames file (clonsol::autosave-directory name))))
    (and (probe-file path) (clonsol::file-text path))))

(defun cart-symbol-value (name)
  (symbol-value (find-symbol name "CART.TEST-A")))

(test run-stop-run-repeatedly
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code *counter-code*)
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 8) 11)
    (clonsol:save-cart)
    (clonsol:load-cart "test-a")
    (dotimes (round 3)
      (clonsol:run-cart)
      (is (eq :game clonsol::*mode*))
      (dotimes (i 4) (clonsol::frame-step))
      (is (= 11 (clonsol:pget 0 0)) "the sprite from the cart")
      (clonsol:stop-cart)
      (is (eq :idle clonsol::*mode*))
      (clonsol::frame-step))
    (is (= 12 (cart-symbol-value "*COUNT*")) "stop keeps the state")))

(test runs-start-with-the-carts-own-map
  (with-cart-home
    (clonsol:new-cart "test-a")
    (setf (aref (clonsol::cart-tile-map clonsol::*cart*) 0) 3)
    (clonsol:run-cart)
    (clonsol:mset 0 0 9)
    (clonsol:stop-cart)
    (clonsol:run-cart)
    (is (= 3 (clonsol:mget 0 0)) "the game's changes are not kept or saved")))

(test reload-keeps-state-and-reset-clears-it
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code *counter-code*)
    (clonsol:reload-cart)
    (clonsol:run-cart)
    (dotimes (i 3) (clonsol::frame-step))
    (set-code (concatenate 'string *counter-code* "(defun update () (incf *count* 10))"))
    (clonsol:reload-cart)
    (clonsol::frame-step)
    (is (= 13 (cart-symbol-value "*COUNT*")) "defvar kept its value, the new update ran")
    (clonsol:reset-cart)
    (is (= 0 (cart-symbol-value "*COUNT*")))
    (is (eq t (cart-symbol-value "*STARTED*")) "init ran again")
    (is (eq :game clonsol::*mode*))))

(test example-carts-are-copied-on-first-use
  (with-cart-home
    (clonsol:new-cart "test-b")
    (let ((example (uiop:subpathname (uiop:getenv-pathname "CLONSOL_EXAMPLES_DIR" :ensure-directory t)
                                     "test-ex/")))
      (clonsol::copy-cart-directory (clonsol::cart-home "test-b") example)
      (delete-file (merge-pathnames "music.lisp" example))
      (write-text (merge-pathnames "music.lisp" example) "(:music ())")
      (write-text (merge-pathnames "main.lisp" example) "(in-package #:cart.test-ex)")
      (is (equal '("test-b" "test-ex") (clonsol:list-carts)))
      (is (equal "test-ex" (clonsol:load-cart "test-ex")))
      (is (probe-file (cart-file "test-ex" "cart.lisp")))
      (delete-package "CART.TEST-EX"))))

(test export-and-import-round-trip
  (with-cart-home
    (clonsol:new-cart "test-a")
    (fill-test-data clonsol::*cart*)
    (set-code *counter-code*)
    (let* ((path (clonsol:export-cart (merge-pathnames "test-a.cart" (uiop:getenv "XDG_DATA_HOME"))))
           (files (clonsol::cart-files clonsol::*cart*)))
      (is (equal "test-c" (clonsol:import-cart path "test-c")))
      (signals clonsol::cart-error (clonsol:import-cart path "test-c"))
      (let ((imported (clonsol::read-cart "test-c")))
        (is (equal (mapcar #'cdr files) (mapcar #'cdr (clonsol::cart-files imported))))))))

(defun hidden-files (directory)
  (remove-if-not (lambda (path) (char= #\. (char (file-namestring path) 0)))
                 (uiop:directory-files directory)))

(test a-relative-export-goes-to-the-home-directory
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let* ((*default-pathname-defaults* (clonsol::user-directory))
           (path (clonsol:export-cart "spill.cart")))
      (is (equal (uiop:getenv "HOME") (namestring (uiop:pathname-directory-pathname path))))
      (is (search ";;; clonsol cart test-a" (clonsol::file-text path)))
      (is (null (hidden-files (uiop:getenv "HOME"))) "no temporary file left")
      (is (null (hidden-files (clonsol::cart-home "test-a")))))
    (is (probe-file (clonsol:export-cart)) "the default name")))

(defun cart-error-text (function &rest arguments)
  (handler-case (progn (apply function arguments) nil)
    (clonsol::cart-error (condition) (princ-to-string condition))))

(test an-export-onto-the-carts-files-is-refused
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code *counter-code*)
    (clonsol:save-cart)
    (let ((main (cart-file "test-a" "main.lisp")))
      (is (search "blant spillenes egne filer" (cart-error-text #'clonsol:export-cart main)))
      (is (search "blant spillenes egne filer"
                  (cart-error-text #'clonsol:export-cart (cart-file "test-a" "kopi.cart"))))
      (is (search "slutter ikke på .cart" (cart-error-text #'clonsol:export-cart "main.lisp")))
      (is (search "slutter ikke på .cart" (cart-error-text #'clonsol:export-cart "~/")))
      (is (equal *counter-code* (clonsol::file-text main)) "main.lisp is untouched"))))

(defparameter *unclosed-code*
  "(in-package #:cart.test-a)

(defun init ( )
  (setf *x* 1)

(defun draw () (cls 1))
")

(test imports-that-cannot-work-are-explained
  (with-cart-home
    (let ((home (uiop:getenv "HOME")))
      (with-open-file (out (merge-pathnames "bilde.cart" home) :direction :output
                                                                :element-type '(unsigned-byte 8))
        (write-sequence #(137 80 78 71 255 254 0 200) out))
      (write-text (merge-pathnames "notat.cart" home) "(print 'hei)")
      (write-text (merge-pathnames "halv.cart" home) (format nil ";;; ---- main.lisp ----~%(print 1)~%"))
      (is (search "ikke tekst" (cart-error-text #'clonsol:import-cart "bilde.cart")))
      (is (search "er en mappe" (cart-error-text #'clonsol:import-cart home)))
      (is (search "er en mappe" (cart-error-text #'clonsol:import-cart (string-right-trim "/" home))))
      (is (search "mangler linjene" (cart-error-text #'clonsol:import-cart "notat.cart")))
      (is (search "mangler filen cart.lisp" (cart-error-text #'clonsol:import-cart "halv.cart")))
      (is (search "Fant ikke filen" (cart-error-text #'clonsol:import-cart "borte.cart")))
      (clonsol:new-cart "test-a")
      (clonsol:export-cart "My Game.cart")
      (let ((text (cart-error-text #'clonsol:import-cart "My Game.cart")))
        (is (search "som andre argument" text) "~A" text)
        (is (search "\"my-game\"" text) "suggests a name: ~A" text))
      (is (equal "my-game" (clonsol:import-cart "My Game.cart" "my-game")))
      (is (equal "test-a-kopi" (progn (clonsol:export-cart "test-a-kopi.cart")
                                      (clonsol:import-cart "test-a-kopi.cart")))
          "a name without a directory is found in the home directory"))))

(test bundles-cannot-write-outside-the-cart
  (with-cart-home
    (let ((path (merge-pathnames "evil.cart" (uiop:getenv "XDG_DATA_HOME"))))
      (write-text path (format nil ";;; ---- cart.lisp ----~%(:format 1)~%;;; ---- ../../x.lisp ----~%boo~%"))
      (signals clonsol::cart-error (clonsol:import-cart path)))))

(test commands-need-an-open-cart
  (with-cart-home
    (signals clonsol::cart-error (clonsol:run-cart))
    (signals clonsol::cart-error (clonsol:save-cart))
    (signals clonsol::cart-error (clonsol:load-cart "nothing-here"))
    (is (search "Ingen spill" (handler-case (clonsol:save-cart)
                                (error (c) (princ-to-string c)))))))

(test the-first-start-puts-the-example-carts-among-the-users-own
  (with-cart-home
    (setf (uiop:getenv "CLONSOL_EXAMPLES_DIR")
          (namestring (asdf:system-relative-pathname "clonsol" "carts/")))
    (is (clonsol::first-start-p))
    (is (eq t (clonsol::start-for-the-first-time)))
    (is (not (clonsol::first-start-p)))
    (is (null (clonsol::start-for-the-first-time)) "only the first time")
    (dolist (name '("hei" "figur" "pong" "plattform" "romskyting" "musikkboks"))
      (is (probe-file (cart-file name "main.lisp")) "~A is among the user's carts" name))
    (write-text (cart-file "pong" "main.lisp") "(in-package #:cart.pong) ; mitt")
    (clonsol::install-example-carts)
    (is (search "mitt" (uiop:read-file-string (cart-file "pong" "main.lisp")))
        "a cart the user has is never overwritten")))

(defun press-escape ()
  (clonsol::escape-key (clonsol::make-key-event :escape)))

(defun main-code (text)
  (setf (cdr (first (clonsol::cart-code clonsol::*cart*)))
        (format nil "(in-package #:cart.~A)~%~A~%" (clonsol::cart-name clonsol::*cart*) text)))

(test esc-never-resumes-the-game-of-another-cart
  (with-cart-home
    (clonsol:new-cart "test-one")
    (clonsol:run-cart)
    (press-escape)
    (is (eq :idle clonsol::*mode*))
    (press-escape)
    (is (eq :game clonsol::*mode*) "the cart's own game resumes")
    (press-escape)
    (clonsol:new-cart "test-two")
    (is (null clonsol::*cart-package*) "the old game is forgotten")
    (press-escape)
    (is (eq :idle clonsol::*mode*) "so Esc stays in the console")))

(test esc-after-a-failed-reset-stays-in-the-console
  (with-cart-home
    (clonsol:new-cart "test-three")
    (clonsol:run-cart)
    (clonsol:stop-cart)
    (main-code "(defun draw () (cls 2)) (error \"boom\")")
    (signals error (clonsol:reset-cart))
    (is (null clonsol::*cart-package*) "the deleted package is not kept")
    (press-escape)
    (is (eq :idle clonsol::*mode*))))

(defun playing-sfx ()
  (map 'list (lambda (player) (and (clonsol::sfx-player-sfx player) t))
       (clonsol::mixer-players (clonsol::audio-mixer clonsol::*audio-state*))))

(test the-game-s-sounds-stop-with-it
  (with-cart-home
    (let ((clonsol::*audio-state* (clonsol::make-audio-state))
          (clonsol::*audio-thread* nil))
      (clonsol:new-cart "test-sound")
      (main-code "(defsfx tone (:speed 8) c4 e4 g4) (defun init () (sfx 'tone :loop t))")
      (clonsol:reload-cart)
      (clonsol:run-cart)
      (is (equal '(t nil nil nil) (playing-sfx)))
      (clonsol::run-open-cart)
      (is (equal '(t nil nil nil) (playing-sfx)) "running again starts from silence")
      (press-escape)
      (is (equal '(nil nil nil nil) (playing-sfx)) "Esc stops the sounds")
      (clonsol:run-cart)
      (clonsol:new-cart "test-other")
      (is (equal '(nil nil nil nil) (playing-sfx)) "and so does opening another cart"))))

;;; Ctrl-R runs the code as it stands: what was typed since the code was
;;; last loaded is compiled first, without Ctrl-Enter, and code that did not
;;; change is not compiled again.

(test running-loads-the-code-as-it-stands
  (with-cart-home
    (clonsol:new-cart "test-run")
    (main-code "(defun draw () (cls 3))")
    (clonsol::run-open-cart)
    (clonsol::frame-step)
    (is (= 3 (clonsol:pget 0 0)) "the edited DRAW runs")
    (is (= 0 (count-calls '(clonsol::load-cart-code) #'clonsol::run-open-cart))
        "unchanged code is not compiled again")
    (main-code "(defun draw () (cls 4))")
    (clonsol:run-cart)
    (clonsol::frame-step)
    (is (= 4 (clonsol:pget 0 0)) "and RUN-CART in the console does the same")))

(test running-code-that-cannot-be-read-says-why-in-the-console
  (with-cart-home
    (let* ((console (clonsol::make-console))
           (clonsol::*console* console)
           (panels 0)
           (clonsol::*panel-chooser* (lambda (panel) (incf panels) (funcall (choose-named 'abort) panel))))
      (clonsol:new-cart "test-run")
      (main-code "(defun draw () (cls 3)")
      (clonsol::run-open-cart)
      (is (eq :idle clonsol::*mode*) "the game does not start")
      (is (= 0 panels) "no panel")
      (is (some (lambda (line) (search "Klarte ikke å lese main.lisp" line)) (console-texts console))))))

(test an-error-while-running-loads-the-code-opens-the-panel
  (with-cart-home
    (let* ((panels 0)
           (clonsol::*panel-chooser* (lambda (panel) (incf panels) (funcall (choose-named 'abort) panel))))
      (clonsol:new-cart "test-run")
      (main-code "(defun draw () (cls 3)) (error \"boom\")")
      (clonsol::run-open-cart)
      (is (= 1 panels))
      (is (eq :idle clonsol::*mode*) "giving up leaves the game stopped"))))

;;; Item 153: a game's frames touch no files and write no cart out; a save
;;; or an autosave writes the cart out once and only the files that changed.

(defun count-calls (names thunk)
  "The number of calls of the functions NAMES while THUNK runs, and the
arguments of each, newest first, as a second value."
  (let ((count 0) (calls '()))
    (sb-ext:without-package-locks
      (dolist (name names)
        (sb-int:encapsulate name 'count-calls
                            (lambda (function &rest args)
                              (incf count)
                              (push args calls)
                              (apply function args)))))
    (unwind-protect (funcall thunk)
      (sb-ext:without-package-locks
        (dolist (name names)
          (sb-int:unencapsulate name 'count-calls))))
    (values count calls)))

