(in-package #:clonsol.console)

;;; Where clonsol keeps its files (design.md, "Cart format"; backlog item
;;; 110): the data directory, the carts and their backups, the example
;;; carts, and the user's own files. Apart from cart.lisp so that the
;;; streams and the error explanations, which load before it, can say where
;;; a relative file name leads.

(defun data-directory (subdirectory)
  (uiop:xdg-data-home "clonsol" subdirectory))

(defun carts-directory () (data-directory "carts/"))

(defun backups-directory (name) (data-directory (format nil "backups/~A/" name)))

(defun beside-executable (subdirectory)
  "SUBDIRECTORY of the directory holding the running executable, if it
exists: how a Windows build, which has no wrapper to set the variables
below, finds what is installed next to clonsol.exe."
  (uiop:directory-exists-p
   (uiop:subpathname (uiop:pathname-directory-pathname sb-ext:*runtime-pathname*)
                     subdirectory)))

(defun examples-directory ()
  "Where the example carts are: $CLONSOL_EXAMPLES_DIR, carts/ beside the
executable, or carts/ in the source tree (carts-en/ in English)."
  (let ((env (uiop:getenv "CLONSOL_EXAMPLES_DIR")))
    (if (and env (plusp (length env)))
        (uiop:ensure-directory-pathname env)
        (or (beside-executable "carts/")
            (asdf:system-relative-pathname "clonsol" (if (eq *language* :en) "carts-en/" "carts/"))))))

(defun cart-home (name &optional (root (carts-directory)))
  (uiop:subpathname root (format nil "~A/" name)))

(defun cart-directory-path (cart)
  (or (cart-directory cart) (cart-home (cart-name cart))))

(defvar *user-directory* nil
  "(cart directory name pathname) of the user directory last made: the cart
it belongs to (nil for none) and that cart's directory and name then.")

(defun user-directory-of (cart)
  (if cart
      (uiop:subpathname (cart-directory-path cart) "files/")
      (data-directory "files/")))

(defun user-directory ()
  "Where the user's own files go, and where relative file names lead: files/
in the open cart's directory, or files/ in clonsol's data directory when no
cart is open (the book, chapter 9: WITH-OPEN-FILE, DRIBBLE). Never the
cart's directory itself, so a file the user writes cannot replace one of
the cart's own (item 054). The directory is made the first time it is asked
for with a cart (OPEN-CART asks) and then remembered, so a game's frames,
which bind it, do no file system calls (item 153)."
  (let ((cart *cart*) (made *user-directory*))
    (if (and made (eq cart (first made))
             (or (null cart)
                 (and (eq (cart-directory cart) (second made))
                      (eq (cart-name cart) (third made)))))
        (fourth made)
        (let ((path (ensure-directories-exist (user-directory-of cart))))
          (setf *user-directory*
                (list cart (and cart (cart-directory cart)) (and cart (cart-name cart)) path))
          path))))
