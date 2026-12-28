(in-package #:clonsol.console)

;;; Carts (design.md, "Cart format" and "Console commands"): the example
;;; carts, the console's cart commands that take a cart through its
;;; lifecycle (load, run, stop, reload, reset), and bundles. The cart as text
;;; is in cart-text.lisp, saving in cart-store.lisp, its code in
;;; cart-code.lisp (item 165).

(defun find-cart-directory (name)
  "The directory of cart NAME, copying an example cart there on first use."
  (let ((own (cart-home name))
        (example (cart-home name (examples-directory))))
    (cond ((probe-file (merge-pathnames "cart.lisp" own)) own)
          ((probe-file (merge-pathnames "cart.lisp" example))
           (copy-cart-directory example own)
           own)
          (t (cart-error :no-such-cart name)))))

(defun copy-cart-directory (from to)
  (write-files (directory-files from (standard-file-names from)) to))

(defun first-start-p ()
  "True before clonsol has made the user's carts directory."
  (not (uiop:directory-exists-p (carts-directory))))

(defun installed-examples-path ()
  (merge-pathnames "examples.lisp" (data-directory "")))

(defun installed-examples ()
  "The names of the example carts installed among the user's own so far."
  (let ((path (installed-examples-path)))
    (and (probe-file path)
         (ignore-errors (read-data-string (file-text path) "examples.lisp")))))

(defun install-example-carts ()
  "Copy every example cart that was never installed, and that the user does
not have, into their carts directory, and note it as installed. An example
that was missing on the first start (or came with an update) is installed
later; one the user deleted does not come back."
  (ensure-directories-exist (carts-directory))
  (let* ((examples (examples-directory))
         (installed (installed-examples))
         (new (set-difference (cart-names examples) installed :test #'string=)))
    (dolist (name new)
      (unless (probe-file (merge-pathnames "cart.lisp" (cart-home name)))
        (copy-cart-directory (cart-home name examples) (cart-home name))))
    (when new
      (write-file-atomically (installed-examples-path)
                             (write-data-string (append installed new))))))

;;; Console commands (design.md, "Console commands").

(defun current-cart ()
  (or *cart* (cart-error :no-cart)))

(defun template-code (name)
  "The code a new cart starts with."
  (format nil "(in-package #:~(~A~))

(defun init ()
  )

(defun update ()
  )

(defun draw ()
  (cls 1)
  (text \"~A\" 4 4 7))
" (cart-package-name name) name))

(defun console-follows-cart (cart)
  "The console works in CART's package from now on, however the cart was
opened: from the console, the list of games or Slynk (item 168)."
  (when *console*
    (setf (console-package *console*) (ensure-cart-package (cart-name cart)))
    (request-redraw)))

(defun open-cart (cart)
  "Make CART the open cart: its package, its data in the runtime, its code
loaded. Unsaved changes to the cart open before are autosaved first; its
game and sounds stop and are forgotten (item 072)."
  (forget-game)
  (safe-autosave)
  (setf *cart* cart)
  ;; Made now, so that a game's frames find it made (item 153); if it
  ;; cannot be, a file the cart writes says why.
  (ignore-errors (user-directory))
  (ensure-cart-package (cart-name cart))
  (forget-code-music)
  (copy-cart-data-to-runtime cart)
  (load-cart-code cart)
  (when (and (null (cart-autosaved cart)) (autosave-newer-p cart))
    (format t "~&~A~%" (msg :autosave-found (cart-name cart))))
  (console-follows-cart cart)
  (cart-name cart))

(defun new-cart (name &key (title name))
  "Make a new cart called NAME, with an empty sprite sheet and map and a
code file to start from, save it and open it."
  (let ((name (check-cart-name name)))
    (when (probe-file (merge-pathnames "cart.lisp" (cart-home name)))
      (cart-error :cart-exists name))
    (let ((cart (make-cart :name name :directory (cart-home name)
                           :metadata (list :format +cart-format+ :name (string title)
                                           :author "" :fps 30 :code '("main.lisp"))
                           :code (list (cons "main.lisp" (template-code name))))))
      (write-cart cart)
      (open-cart cart))))

(defun load-cart (name)
  "Open the cart called NAME: read it, make its package and load its code.
An example cart is copied to your own carts the first time."
  (let ((name (check-cart-name name)))
    (open-cart (read-cart name (find-cart-directory name)))))

(defvar *after-save-functions* '()
  "Functions called with no arguments after the open cart is saved (the code hints).")

(defun save-cart ()
  "Save the open cart; return the number of files written."
  (prog1 (write-cart (current-cart))
    (dolist (function *after-save-functions*)
      (ignore-errors (funcall function)))))

(defun run-cart ()
  "Run the open cart from the start: its code loaded again if it changed since
it was last loaded, fresh sprites and map, INIT, then UPDATE and DRAW every frame."
  (let ((cart (current-cart)))
    (load-changed-code cart)
    (copy-cart-data-to-runtime cart)
    (start-game (ensure-cart-package (cart-name cart)) :fps (cart-fps cart))
    (cart-name cart)))

(defun say-run-problem (condition)
  "Stop the game and tell CONDITION, a problem with the cart, in the console."
  (stop-game)
  (if *console*
      (console-say *console* :error "~A" condition)
      (format *error-output* "~&~A~%" condition)))

(defun run-open-cart ()
  "Ctrl-R: run the open cart, if there is one, its changed code loaded first.
An error in the code opens the restart panel; giving it up leaves the game
stopped. A problem with the cart, such as code that cannot be read, is told
in the console, since no evaluation is there to show it."
  (when *cart*
    (when (eq :abort (block run
                       (with-eval-restarts (run)
                         (with-debugger
                           (handler-case (run-cart)
                             (cart-error (condition)
                               (say-run-problem condition)))))))
      (stop-game))))

(defun stop-cart ()
  "Stop the running cart; its variables keep their values."
  (stop-game))

(defun reload-cart ()
  "Load the open cart's code again without resetting its variables
(DEFVAR keeps its value). Code files changed on disk are taken in."
  (let ((cart (current-cart)))
    (refresh-code-from-disk cart)
    (load-cart-code cart)
    (cart-name cart)))

(defun restart-game-helps-p (condition)
  "True when a cart is open and CONDITION comes from a changed DEFSTRUCT: the
panel then offers to start the game again, which forgets every value made
with the old definition (item 083)."
  (and *cart*
       (typep condition '(or struct-redefinition sb-kernel:layout-invalid))
       t))

(defun reset-cart ()
  "Throw away the cart's package and all its state, load the code again and run it."
  (let* ((cart (current-cart))
         (package (cart-package cart)))
    (forget-game)
    (when package (delete-package package))
    (ensure-cart-package (cart-name cart))
    (forget-code-music)
    (load-cart-code cart)
    (run-cart)))

(defun cart-names (directory)
  (loop for dir in (uiop:subdirectories directory)
        for name = (car (last (pathname-directory dir)))
        when (and (valid-cart-name-p name) (probe-file (merge-pathnames "cart.lisp" dir)))
          collect name))

(defun list-carts ()
  "The names of your carts and of the example carts, in order."
  (sort (remove-duplicates (append (cart-names (carts-directory))
                                   (cart-names (examples-directory)))
                           :test #'string=)
        #'cart-name<))

;;; Bundles: one .cart file for sharing, the files separated by header lines.

(defun ends-with-newline-p (text)
  (let ((length (length text)))
    (and (plusp length) (char= #\Newline (char text (1- length))))))

(defun bundle-text (cart)
  (with-output-to-string (out)
    (format out ";;; clonsol cart ~A, format ~D~%" (cart-name cart) +cart-format+)
    (loop for (file . text) in (cart-files cart)
          do (format out "~A~%~A" (separator-line file) text)
             (unless (ends-with-newline-p text)
               (terpri out)))))

(defun real-directory (directory)
  "DIRECTORY with links and .. resolved, if it exists."
  (or (probe-file directory) directory))

(defun among-cart-files-p (path)
  "True if PATH is in the carts or backups directory, or next to a cart.lisp."
  (let ((directory (real-directory (uiop:pathname-directory-pathname path))))
    (or (probe-file (merge-pathnames "cart.lisp" directory))
        (some (lambda (root) (uiop:subpathp directory (real-directory root)))
              (list (carts-directory) (data-directory "backups/"))))))

(defun export-path (path name)
  "Where EXPORT-CART writes: PATH, a relative one taken from the home
directory, or NAME.cart there; never a cart's own file."
  (let ((path (merge-pathnames (or path (format nil "~A.cart" name)) (user-homedir-pathname))))
    (when (among-cart-files-p path)
      (cart-error :export-into-cart (namestring path)))
    (unless (string-equal (pathname-type path) "cart")
      (cart-error :export-not-cart (namestring path)))
    path))

(defun export-cart (&optional path)
  "Write the open cart as one .cart file, by default in your home directory
(where a name without a directory goes too); return its path."
  (let ((cart (current-cart)))
    (write-cart-file (export-path path (cart-name cart)) (bundle-text cart))))

(defun suggested-cart-name (text)
  "TEXT made into a cart name as well as it goes: \"My Game\" gives \"my-game\"."
  (let ((name (string-trim "-" (substitute-if #\- (lambda (c) (not (cart-name-char-p c)))
                                              (string-downcase text)))))
    (if (valid-cart-name-p name) name (msg :default-game-name))))

(defun import-name (path name)
  "The name of the cart IMPORT-CART makes: NAME, or the file's name if it can be one."
  (cond (name (check-cart-name name))
        ((valid-cart-name-p (string-downcase (pathname-name path)))
         (string-downcase (pathname-name path)))
        (t (cart-error :import-needs-name (file-namestring path) (namestring path)
                       (suggested-cart-name (pathname-name path))))))

(defun bundle-file-text (path)
  "The text of the .cart file at PATH, or a CART-ERROR saying in Norwegian why there is none."
  (let ((found (probe-file path)))
    (cond ((null found) (cart-error :import-missing (namestring path)))
          ((uiop:directory-pathname-p found) (cart-error :import-directory (namestring path)))
          (t (handler-case (file-text found)
               (sb-int:stream-decoding-error ()
                 (cart-error :import-not-text (namestring path)))
               ((or stream-error file-error) (condition)
                 (cart-error :unreadable-file (namestring path) (failure-reason condition))))))))

(defun import-path (path)
  "PATH, a name without a directory taken from the home directory, as EXPORT-CART does."
  (merge-pathnames path (user-homedir-pathname)))

(defun import-cart (path &optional name)
  "Make a new cart from the .cart file at PATH, called NAME (by default the
file's name); return the name. Open it with LOAD-CART. A name without a
directory is looked for in your home directory, where EXPORT-CART puts it."
  (let* ((path (import-path path))
         (files (parse-bundle (bundle-file-text path)))
         (name (import-name path name))
         (directory (cart-home name)))
    (when (probe-file (merge-pathnames "cart.lisp" directory))
      (cart-error :cart-exists name))
    (unless files (cart-error :bundle-no-files (namestring path)))
    (unless (assoc "cart.lisp" files :test #'string=)
      (cart-error :bundle-no-metadata (namestring path)))
    (read-cart-files (make-cart :name name) files)
    (write-files files directory)
    name))
