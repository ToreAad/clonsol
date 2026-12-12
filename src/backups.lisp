(in-package #:clonsol.console)

;;; Getting work back from the backups (design.md, "Cart format", item 070):
;;; the autosave, an older backup, a deleted cart. Deleting and renaming a
;;; cart keep it among the backups, so neither loses anything.

(defun autosaved-cart (cart)
  "The cart CART's autosave holds, to be opened in its place."
  (let* ((name (cart-name cart))
         (directory (autosave-directory name)))
    (unless (probe-file (merge-pathnames "cart.lisp" directory))
      (cart-error :no-autosave name))
    (let ((restored (read-cart name directory)))
      (setf (cart-directory restored) (cart-directory-path cart)
            (cart-saved restored) (cart-saved cart)
            (cart-autosaved restored) (cart-files restored))
      (check-unsaved restored)
      restored)))

(defun restore-autosave ()
  "Open the open cart as its autosave has it. What the autosave holds becomes
unsaved changes: Ctrl-S saves them, and the saved version goes to the backups."
  (let ((restored (autosaved-cart (current-cart))))
    ;; The changes in memory are replaced by the autosave the user asked for,
    ;; so they are not autosaved over it first.
    (setf *cart* nil)
    (open-cart restored)
    (format t "~&~A~%" (msg :autosave-restored (cart-name restored)))
    (cart-name restored)))

(defun list-backups (name)
  "The backups of cart NAME, newest first, by the time they were made."
  (reverse (mapcar #'directory-name (backup-directories (check-cart-name name)))))

(defun find-backup (name backup)
  "The directory of BACKUP (a name from LIST-BACKUPS) of cart NAME, or its newest."
  (let ((dirs (backup-directories name)))
    (cond ((null dirs) (cart-error :no-backups name))
          ((null backup) (car (last dirs)))
          ((find backup dirs :key #'directory-name :test #'string=))
          (t (cart-error :no-such-backup backup name)))))

(defun copy-user-files (from to)
  "Copy the user's own files (the files/ directory) from cart directory FROM to TO."
  (let ((files (uiop:subpathname from "files/")))
    (dolist (file (uiop:directory-files files))
      (uiop:copy-file file (ensure-directories-exist
                            (merge-pathnames (file-namestring file)
                                             (uiop:subpathname to "files/")))))))

(defun copy-every-file (from to)
  "Copy every file directly in directory FROM to directory TO, as it is.
Used to back up a cart before a restore, even one whose files cannot be read."
  (dolist (file (uiop:directory-files from))
    (uiop:copy-file file (merge-pathnames (file-namestring file) to))))

(defun restore-cart (name &optional backup)
  "Bring back cart NAME as its newest backup has it, or as BACKUP (a name
from LIST-BACKUPS) has it. A deleted cart comes back; a cart that exists
is backed up first, so this can be undone too."
  (let* ((name (check-cart-name name))
         (from (find-backup name backup))
         (home (cart-home name)))
    (when (probe-file (merge-pathnames "cart.lisp" home))
      (copy-every-file home (new-backup-directory name)))
    (copy-cart-directory from home)
    (copy-user-files from home)
    (when (and *cart* (string= name (cart-name *cart*)))
      (load-cart name))
    (format t "~&~A~%" (msg :cart-restored name (directory-name from)))
    name))

(defun existing-cart-home (name)
  "The directory of the user's cart NAME, which must exist."
  (let ((home (cart-home name)))
    (unless (probe-file (merge-pathnames "cart.lisp" home))
      (cart-error :no-such-cart name))
    home))

(defun move-to-backups (name)
  "Move the directory of cart NAME, with the user's own files, into its backups."
  (let ((home (existing-cart-home name)))
    (rename-path (uiop:ensure-directory-pathname home) (new-backup-directory name))
    (prune-backups name)))

(defun close-cart-named (name)
  "If cart NAME is open, stop it and close it, autosaving what was not saved."
  (when (and *cart* (string= name (cart-name *cart*)))
    (forget-game)
    (safe-autosave)
    (setf *cart* nil)))

(defun delete-cart (name)
  "Delete cart NAME: it is moved to the backups, and RESTORE-CART brings it back."
  (let ((name (check-cart-name name)))
    (existing-cart-home name)
    (close-cart-named name)
    (move-to-backups name)
    (format t "~&~A~%" (msg :cart-deleted name))
    name))

(defun renamed-code (text old new)
  "TEXT with its (in-package #:cart.OLD) line for cart NEW."
  (let ((line (format nil "(in-package #:~(~A~))" (cart-package-name old))))
    (if (eql 0 (search line text))
        (concatenate 'string (format nil "(in-package #:~(~A~))" (cart-package-name new))
                     (subseq text (length line)))
        text)))

(defun rename-cart (old new)
  "Give cart OLD the name NEW. An open cart is saved first; the cart as it
was under the old name is moved to the old name's backups."
  (let* ((old (check-cart-name old))
         (new (check-cart-name new))
         (open (and *cart* (string= old (cart-name *cart*)))))
    (existing-cart-home old)
    (when (probe-file (merge-pathnames "cart.lisp" (cart-home new)))
      (cart-error :cart-exists new))
    (when open (save-cart))
    (let ((cart (read-cart old (cart-home old))))
      (setf (cart-name cart) new
            (cart-directory cart) (cart-home new)
            (cart-saved cart) '()
            (cart-code cart) (loop for (file . text) in (cart-code cart)
                                   collect (cons file (renamed-code text old new))))
      (write-cart cart))
    (copy-user-files (cart-home old) (cart-home new))
    (move-to-backups old)
    (when open
      (setf *cart* nil)
      (load-cart new))
    new))
