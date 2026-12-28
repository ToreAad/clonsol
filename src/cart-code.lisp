(in-package #:clonsol.console)

;;; A cart's code (design.md, "Cart format"; item 165 split cart.lisp):
;;; compiling and loading it, explaining code that does not compile, and
;;; taking in code changed on disk.

(defparameter *cart-policy* '(optimize (debug 3) (safety 3) (speed 0))
  "Compilation policy for cart code, unless the cart's metadata gives :optimize.")

;;; The lifecycle.

;;; The editors show and edit the cart's own sprites, flags and map, so what
;;; a game changes stays out of the cart (item 071); with no cart, the game's.

(defun shown-sheet () (if *cart* (cart-sheet *cart*) *sheet*))
(defun shown-flags () (if *cart* (cart-flags *cart*) *sprite-flags*))
(defun shown-tile-map () (if *cart* (cart-tile-map *cart*) *tile-map*))

(defun game-of-open-cart-p ()
  "True if the stopped game can be resumed: its package still exists and,
with a cart open, is that cart's (item 072)."
  (and *cart-package* (package-name *cart-package*)
       (or (null *cart*) (eq *cart-package* (cart-package *cart*)))))

(defun cart-policy (cart)
  (or (getf (cart-metadata cart) :optimize) *cart-policy*))

(defun fasl-path (cart file)
  (uiop:xdg-cache-home "clonsol" "fasl" (cart-name cart)
                       (make-pathname :name (pathname-name file) :type "fasl")))

(defun code-source-path (cart file text)
  "The file to compile for FILE: the cart's own file if TEXT is what it
holds, else a copy of TEXT in the cache (for unsaved changes)."
  (let ((own (merge-pathnames file (cart-directory-path cart))))
    (if (and (probe-file own) (equal text (file-text own)))
        own
        (write-file-atomically (uiop:xdg-cache-home "clonsol" "unsaved" (cart-name cart) file)
                               text))))

(defun unreadable-form (condition)
  "The reader's error inside CONDITION, a compiler error, if the compiler
could not read a form."
  (let ((inner (sb-int:encapsulated-condition condition)))
    (and (typep inner 'sb-c::input-error-in-compile-file)
         (sb-int:encapsulated-condition inner))))

(defun read-error-line (condition)
  "The line (from 1) where the reader was when it signalled CONDITION, while
its stream is still open; for an unclosed form, the line the form starts on."
  (or (car (sb-c::input-error-in-compile-file-line/col (sb-int:encapsulated-condition condition)))
      (ignore-errors
       (let ((line (cdr (assoc :line (sb-int:stream-error-position-info
                                      (stream-error-stream (unreadable-form condition)))))))
         (if (consp line) (first line) line)))))

(defun compile-code-file (source fasl)
  "Compile SOURCE into FASL. Return the fasl, or nil when there is none, and
when a form could not be read, the reader's error and its line."
  (let ((read-error nil) (line nil))
    (handler-bind ((sb-c:compiler-error
                     (lambda (condition)
                       (when (and (not read-error) (unreadable-form condition))
                         (setf read-error (unreadable-form condition)
                               line (read-error-line condition))))))
      (values (compile-file source :output-file fasl :external-format :utf-8 :verbose nil)
              read-error line))))

(defun unreadable-code-error (file read-error line)
  "Signal that FILE could not be compiled, saying where and why when READ-ERROR tells."
  (cart-error :code-unreadable file line
              (if read-error (failure-reason read-error) (msg :code-not-compiled))))

(defun load-code-file (cart file text)
  (let ((source (code-source-path cart file text))
        (fasl (ensure-directories-exist (fasl-path cart file))))
    (let ((*package* (ensure-cart-package (cart-name cart))))
      (multiple-value-bind (output read-error line) (compile-code-file source fasl)
        (unless output
          (unreadable-code-error file read-error line))
        (load output)))))

(defun load-cart-code (cart)
  "Compile and load CART's code files in order, in its package, as one
compilation unit, so a call of a function in a later file is no warning.
What the compiler notes is said afterwards, with each file's name (item 133).
Once every file is loaded, the code is noted as CART's loaded code."
  (let ((code (copy-alist (cart-code cart))))
    (prog1 (say-compiler-notes
            (nth-value 1 (call-noting-compiler
                          (lambda ()
                            (with-compilation-unit (:policy (cart-policy cart) :override t)
                              (loop for (file . text) in code
                                    do (load-code-file cart file text))))
                          :package (ensure-cart-package (cart-name cart)))))
      (setf (cart-loaded-code cart) code)
      ;; The compiler's garbage goes now, not in a frame of the game (session.lisp).
      (collect-garbage-early))))

(defun load-changed-code (cart)
  "Compile and load CART's code if its text, as typed, is not what was last
loaded, so running the cart runs the code as it stands (an edit in the code
editor, a file changed on disk); unchanged code is not compiled again.
True if it was loaded."
  (unless (equal (cart-code cart) (cart-loaded-code cart))
    (load-cart-code cart)
    t))

(defun disk-text (cart file)
  "The text of FILE in CART's directory, or nil if there is none."
  (let ((path (merge-pathnames file (cart-directory-path cart))))
    (and (probe-file path) (file-text path))))

(defun fresh-code-text (cart file text)
  "TEXT, or the text on disk if only the disk copy changed since the last save."
  (let ((saved (saved-text cart file))
        (disk (disk-text cart file)))
    (cond ((and disk (equal text saved) (not (equal disk saved)))
           (setf (cart-saved cart)
                 (mapcar (lambda (entry) (if (string= (car entry) file) (cons file disk) entry))
                         (cart-saved cart)))
           disk)
          (t text))))

(defun refresh-code-from-disk (cart)
  "Take in code files changed on disk (by Emacs, say) that were not changed here."
  (setf (cart-code cart)
        (loop for (file . text) in (cart-code cart)
              collect (cons file (fresh-code-text cart file text)))))

(defvar *disk-checked* 0 "When (universal time) the open cart's files were last checked.")
(defparameter *disk-check-interval* 1 "Seconds between checks for code changed on disk.")

(defun code-file-changed-since-p (cart time)
  (some (lambda (entry)
          (let ((date (ignore-errors (file-write-date (merge-pathnames (car entry) (cart-directory-path cart))))))
            (and date (>= date time))))
        (cart-code cart)))

(defun take-disk-changes ()
  "Every second: take in code files of the open cart changed on disk (by
Emacs or spectacl) and not changed here, so the code editor shows them. The
image is left as it is: whoever changed the file compiles it, or RELOAD-CART
does. Not while a game runs, whose frames touch no files (item 153)."
  (let ((now (get-universal-time)))
    (when (and *cart* (not (game-fills-window-p))
               (>= (- now *disk-checked*) *disk-check-interval*))
      (let ((since *disk-checked*))
        (setf *disk-checked* now)
        (when (code-file-changed-since-p *cart* since)
          (refresh-code-from-disk *cart*))))))

;;; The cart's code files as the code editor changes them (item 169): a new
;;; file, a new name, another place in the order they are loaded in, or out
;;; of the cart. The names are in the cart's metadata, where saving finds
;;; them; a file taken out is deleted from the cart's directory at the next
;;; save, after the backup that keeps it (WRITE-CART).

(defparameter *data-file-names* '("cart.lisp" "sprites.lisp" "map.lisp" "sfx.lisp" "music.lisp" "score.lisp")
  "The cart's own files, which no code file can be called.")

(defun code-file-name (text)
  "The name of the code file the user means by TEXT: in lowercase, ending in .lisp."
  (let ((name (string-downcase (string-trim " " text))))
    (if (and (> (length name) 5) (string= ".lisp" name :start2 (- (length name) 5)))
        name
        (concatenate 'string name ".lisp"))))

(defun code-file-problem (cart text &key except)
  "Why the name typed as TEXT cannot be a code file of CART, in Norwegian, or
nil when it can. EXCEPT is the file being given the name, which may keep it."
  (let* ((name (code-file-name text))
         (base (subseq name 0 (- (length name) 5))))
    (cond ((not (valid-cart-name-p base)) (msg :file-bad-name))
          ((equal name except) nil)
          ((member name *data-file-names* :test #'string=) (msg :file-reserved name))
          ((assoc name (cart-code cart) :test #'string=) (msg :file-exists name))
          ;; A file of that name the user wrote there, or one taken out of
          ;; the cart and not yet saved away: saving would write over it.
          ((and (probe-file (merge-pathnames name (cart-directory-path cart)))
                (not (assoc name (cart-saved cart) :test #'string=)))
           (msg :file-on-disk name)))))

(defun set-code-files (cart code)
  "Make CODE, a list of (file . text), CART's code files, loaded in that order."
  (let ((metadata (copy-list (cart-metadata cart))))
    (setf (getf metadata :code) (mapcar #'car code)
          (cart-metadata cart) metadata
          (cart-code cart) code)
    (note-cart-change cart)
    code))

(defun new-code-file-text (cart)
  "What a new code file of CART holds: the line that says which package its code is in."
  (format nil "(in-package #:~(~A~))~%~%" (cart-package-name (cart-name cart))))

(defun insert-code-file (cart name text index)
  "Put the code file NAME with TEXT at INDEX among CART's code files; return its entry."
  (let* ((code (cart-code cart))
         (index (max 0 (min index (length code))))
         (entry (cons name text)))
    (set-code-files cart (append (subseq code 0 index) (list entry) (nthcdr index code)))
    entry))

(defun remove-code-file (cart name)
  "Take the code file NAME out of CART; a cart keeps at least one. What the
file defined stays defined until the cart is loaded again."
  (let ((code (cart-code cart)))
    (when (and (rest code) (assoc name code :test #'string=))
      (set-code-files cart (remove name code :key #'car :test #'string=))
      t)))

(defun rename-code-file (cart old new)
  "Call the code file OLD of CART NEW, where it is; return its new entry."
  (let ((entry nil))
    (set-code-files cart (loop for (file . text) in (cart-code cart)
                               collect (if (string= file old)
                                           (setf entry (cons new text))
                                           (cons file text))))
    entry))

(defun move-code-file (cart name delta)
  "Move the code file NAME of CART DELTA places later in the order the files
are loaded in (earlier when negative); true if it moved."
  (let* ((code (cart-code cart))
         (from (position name code :key #'car :test #'string=))
         (to (and from (max 0 (min (1- (length code)) (+ from delta))))))
    (when (and from (/= from to))
      (let ((rest (remove name code :key #'car :test #'string=)))
        (set-code-files cart (append (subseq rest 0 to) (list (nth from code)) (nthcdr to rest))))
      t)))
