(in-package #:clonsol.runtime)

;;; What a cart holds, read from its files' text: the cart structure, data
;;; files read safely, bundles taken apart, and the cart's data put in the
;;; runtime (design.md, "Cart format"). Pure Lisp without files or uiop, so
;;; the browser's player (player.lisp) reads carts with the same code as the
;;; console (cart.lisp), which adds files on disk, saving and the lifecycle.

(define-condition cart-error (error)
  ((key :initarg :key :reader cart-error-key)
   (arguments :initarg :arguments :initform '() :reader cart-error-arguments))
  (:report (lambda (condition stream)
             (write-string (apply #'msg (cart-error-key condition)
                                  (cart-error-arguments condition))
                           stream)))
  (:documentation "A problem with a cart, explained to the user in Norwegian."))

(defun cart-error (key &rest arguments)
  (error 'cart-error :key key :arguments arguments))

(defstruct (cart (:constructor %make-cart))
  (name "" :type string)                 ; the directory name, lowercase
  directory
  (metadata '() :type list)              ; the plist in cart.lisp
  (stored-code '() :type list)           ; (file . text) for each code file; read it with CART-CODE
  (loaded-code '() :type list)           ; (file . text) as last compiled and loaded
  (code-writer nil)                      ; a function that writes code still being edited into it
  (sheet (make-sheet) :type sheet)
  (flags (make-sprite-flags) :type sprite-flags)
  (tile-map (make-tile-map) :type tile-map)
  (sfx '() :type list)                   ; kept as data until items 016 and 018
  (music '() :type list)
  (scores '() :type list)                ; the sheet music pieces (item 048)
  (saved '() :type list)                 ; (file . text) as last read or written
  (autosaved '() :type list)
  (last-autosave 0)
  (dirty nil))                           ; true once changed since last read or written (item 113)

(defun make-cart (&rest arguments &key code &allow-other-keys)
  (let ((cart (apply #'%make-cart :allow-other-keys t arguments)))
    (setf (cart-stored-code cart) code)
    cart))

;;; The code editor writes what is typed into the cart's code only when the
;;; text is needed (item 145): it leaves a CODE-WRITER in the cart, and
;;; reading or replacing the code calls it first, so saving, autosave,
;;; running the cart and the bundle all see the text as typed.

(defun write-pending-code (cart)
  (let ((writer (cart-code-writer cart)))
    (when writer
      (setf (cart-code-writer cart) nil)
      (funcall writer))))

(defun cart-code (cart)
  "CART's code files as (file . text), with what is being edited written in."
  (write-pending-code cart)
  (cart-stored-code cart))

(defun (setf cart-code) (code cart)
  (write-pending-code cart)
  (setf (cart-stored-code cart) code))

(defvar *cart* nil "The open cart.")

(defun cart-package-name (name)
  (format nil "CART.~:@(~A~)" name))

(defun ensure-cart-package (name)
  "The package of cart NAME, made if needed: it uses CL, clonsol and the toolkit."
  (or (find-package (cart-package-name name))
      (make-package (cart-package-name name) :use '(#:cl #:clonsol #:clonsol-toolkit))))

(defun cart-package (&optional (cart *cart*))
  (find-package (cart-package-name (cart-name cart))))

;;; Reading data files: *read-eval* off, symbols in a scratch package, and
;;; only plain data accepted.

(defpackage #:clonsol.cart-data (:use))

(defun plain-data-p (object &optional (seen (make-hash-table :test #'eq)) (depth 0))
  "True if OBJECT is made only of lists, vectors, numbers, strings and symbols,
without cycles. Lists are walked along, not recursed down, so a long list
needs no deep stack (the browser's player has a small one)."
  (cond ((> depth 10000) nil)
        ((or (numberp object) (stringp object) (symbolp object)) t)
        ((gethash object seen) nil)
        ((consp object)
         (loop for tail = object then (cdr tail)
               while (consp tail)
               do (when (gethash tail seen) (return nil))
                  (setf (gethash tail seen) t)
                  (unless (plain-data-p (car tail) seen (1+ depth)) (return nil))
               finally (return (plain-data-p tail seen (1+ depth)))))
        ((simple-vector-p object)
         (setf (gethash object seen) t)
         (every (lambda (element) (plain-data-p element seen (1+ depth))) object))
        (t nil)))

(defun read-data-string (string file)
  "The one form in STRING, read safely and checked to be plain data."
  (let ((form (handler-case
                  (with-standard-io-syntax
                    (let ((*read-eval* nil)
                          (*package* (find-package '#:clonsol.cart-data)))
                      (read-from-string string)))
                (error (condition) (cart-error :unreadable-file file condition)))))
    (unless (plain-data-p form)
      (cart-error :unsafe-data file))
    form))

(defun section (form key file)
  "The plist under KEY in the data file FORM, which must start with KEY."
  (unless (and (consp form) (eq (first form) key))
    (cart-error :unsafe-data file))
  (second form))

(defun install-sprites (cart form)
  (let ((section (section form :sprites "sprites.lisp")))
    (read-sheet-hex-rows (getf section :rows) (cart-sheet cart))
    (replace (cart-flags cart) (getf section :flags))))

(defun install-map (cart form)
  (read-map-hex-rows (getf (section form :map "map.lisp") :rows) (cart-tile-map cart)))

(defun code-files (metadata)
  (or (getf metadata :code) '("main.lisp")))

(defun read-cart-files (cart files)
  "Fill CART from FILES, an alist of file names and their text."
  (flet ((text (file) (or (cdr (assoc file files :test #'string=))
                          (cart-error :missing-file file))))
    (let ((metadata (read-data-string (text "cart.lisp") "cart.lisp")))
      (setf (cart-metadata cart) metadata
            (cart-code cart) (mapcar (lambda (file) (cons file (text file))) (code-files metadata)))
      (install-sprites cart (read-data-string (text "sprites.lisp") "sprites.lisp"))
      (install-map cart (read-data-string (text "map.lisp") "map.lisp"))
      (setf (cart-sfx cart) (section (read-data-string (text "sfx.lisp") "sfx.lisp") :sfx "sfx.lisp")
            (cart-music cart) (section (read-data-string (text "music.lisp") "music.lisp")
                                       :music "music.lisp"))
      (let ((scores (cdr (assoc "score.lisp" files :test #'string=))))
        (setf (cart-scores cart) (and scores (read-scores scores))))
      cart)))

(defun read-scores (text)
  "The pieces of sheet music in the text of score.lisp, each checked and made whole."
  (let ((data (section (read-data-string text "score.lisp") :scores "score.lisp")))
    (handler-case (mapcar #'normal-score data)
      (error (condition) (cart-error :bad-score condition)))))

(defun copy-cart-data-to-runtime (cart)
  "Give the game a fresh copy of the cart's sprites, flags and map, and its
sound effects in the bank."
  (replace *sheet* (cart-sheet cart))
  (replace *sprite-flags* (cart-flags cart))
  (replace *tile-map* (cart-tile-map cart))
  (handler-case (progn (install-cart-sfx (cart-sfx cart))
                       (install-cart-music (cart-music cart)))
    (error (condition) (cart-error :bad-sfx condition)))
  (setf *score-songs* (score-songs (cart-scores cart)))
  (reinstall-code-music))

(defun cart-fps (cart)
  (let ((fps (getf (cart-metadata cart) :fps 30)))
    (if (member fps '(30 60)) fps 30)))

(defparameter *bundle-separator* '(";;; ---- " " ----")
  "The line before each file in a bundle: this prefix, the file's name, this
suffix. The writer (cart.lisp) and the reader here share it (item 165).")

(defun separator-line (file)
  "The bundle separator line for FILE."
  (destructuring-bind (prefix suffix) *bundle-separator*
    (concatenate 'string prefix file suffix)))

(defun separator-file (line)
  "The file name in a bundle separator LINE, or nil."
  (destructuring-bind (prefix suffix) *bundle-separator*
    (when (and (> (length line) (+ (length prefix) (length suffix)))
               (string= prefix line :end2 (length prefix))
               (string= suffix line :start2 (- (length line) (length suffix))))
      (subseq line (length prefix) (- (length line) (length suffix))))))

(defun safe-file-name-p (file)
  (and (plusp (length file)) (not (find #\/ file)) (not (find #\\ file))
       (char/= #\. (char file 0))))

(defun parse-bundle (text)
  "The files in bundle TEXT, as (file . text)."
  (let ((files '()) (current nil) (lines '()))
    (flet ((finish ()
             (when current
               (let ((text (format nil "~{~A~%~}" (reverse lines))))
                 (push (cons current text) files)))))
      (dolist (line (split-lines text))
        (let ((file (separator-file line)))
          (cond (file (finish) (setf current file lines '()))
                (current (push line lines)))))
      (finish))
    (dolist (entry files)
      (unless (safe-file-name-p (car entry)) (cart-error :bundle-bad-name (car entry))))
    (mapcar (lambda (entry) (cons (car entry) (string-right-trim-one-newline (cdr entry))))
            (reverse files))))

(defun string-right-trim-one-newline (text)
  "TEXT without the extra newline the last line of a file gets from splitting."
  (if (and (>= (length text) 2) (string= (format nil "~%~%") text :start2 (- (length text) 2)))
      (subseq text 0 (1- (length text)))
      text))

(defun note-cart-change (&optional (cart *cart*))
  "Remember that CART changed since it was last read or written: an editor's
change, its undo or redo (item 113)."
  (when cart (setf (cart-dirty cart) t)))

(defun cart-open-p ()
  "True when a cart is open."
  (and *cart* t))
