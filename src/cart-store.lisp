(in-package #:clonsol.console)

;;; Saving a cart so work is never lost (design.md, "Cart format"; item 165
;;; split cart.lisp): writing, backups and their pruning (restoring them is in
;;; backups.lisp), the unsaved mark and autosave.

(defparameter *backups-kept* 20 "The newest backups kept of each cart.")
(defparameter *hourly-backups-kept* 24
  "Older backups kept as well: the newest of each of this many hours with backups.")
(defparameter *daily-backups-kept* 30
  "And the newest of each of this many days with backups.")
(defparameter *autosave-interval* 60 "Seconds between autosaves of a changed cart.")

;;; Writing without losing work: each file goes to a temporary file in the
;;; same directory, is flushed to disk and renamed over the old one, and the
;;; previous version is copied to the backups first.

(defun timestamp ()
  (multiple-value-bind (s m h day month year) (get-decoded-time)
    (format nil "~D-~2,'0D-~2,'0DT~2,'0D-~2,'0D-~2,'0D" year month day h m s)))

(defun new-backup-directory (name)
  "A fresh directory under the backups of cart NAME, named by the time."
  (loop for n from 0
        for suffix = (if (zerop n) "" (format nil "-~D" n))
        for dir = (uiop:subpathname (backups-directory name) (format nil "~A~A/" (timestamp) suffix))
        unless (probe-file dir) return (ensure-directories-exist dir)))

(defun directory-name (directory)
  "The last component of DIRECTORY, a directory pathname."
  (car (last (pathname-directory directory))))

(defun backup-order-key (dir)
  "A string that sorts backup DIR by its time, and by its number among
backups made in the same second (2026-11-28T10-00-00-1 after ...-00)."
  (let* ((name (directory-name dir))
         (number (and (> (length name) 20)
                      (parse-integer name :start 20 :junk-allowed t))))
    (format nil "~A~6,'0D" (subseq name 0 (min 19 (length name))) (or number 0))))

(defun backup-directories (name)
  "The timestamped backups of cart NAME, oldest first."
  (let ((all (uiop:subdirectories (backups-directory name))))
    (sort (remove "autosave" all :test #'string= :key #'directory-name)
          #'string< :key #'backup-order-key)))

(defun newest-per-period (dirs length count)
  "The newest of DIRS (oldest first) in each of the COUNT latest periods; a
backup's period is the first LENGTH characters of its timestamp, so 13 is
its hour and 10 its day."
  (let ((periods '()) (kept '()))
    (dolist (dir (reverse dirs) kept)
      (let* ((name (directory-name dir))
             (period (subseq name 0 (min length (length name)))))
        (when (and (< (length periods) count)
                   (not (member period periods :test #'string=)))
          (push period periods)
          (push dir kept))))))

(defun backups-to-keep (dirs)
  "The newest *BACKUPS-KEPT* of DIRS, and the newest of each recent hour and day."
  (append (last dirs *backups-kept*)
          (newest-per-period dirs 13 *hourly-backups-kept*)
          (newest-per-period dirs 10 *daily-backups-kept*)))

(defun prune-backups (name)
  (let* ((dirs (backup-directories name))
         (keep (backups-to-keep dirs)))
    (dolist (dir dirs)
      (unless (member dir keep :test #'equal)
        (uiop:delete-directory-tree dir :validate t)))))

(defun back-up-cart (cart)
  "Copy the cart's files as they are on disk now into a new backup."
  (let ((files (directory-files (cart-directory-path cart)
                                (standard-file-names (cart-directory-path cart)))))
    (when files
      (write-files files (new-backup-directory (cart-name cart)))
      (prune-backups (cart-name cart)))))

(defun saved-text (cart file)
  "The text of FILE as CART last read or wrote it, or nil."
  (cdr (assoc file (cart-saved cart) :test #'string=)))

(defun files-changed-from (files old)
  "The (file . text) of FILES whose text is not the text OLD has for that file."
  (loop for entry in files
        unless (equal (cdr entry) (cdr (assoc (car entry) old :test #'string=)))
          collect entry))

(defun changed-files (cart &optional (files (cart-files cart)))
  "The files whose text differs from what was last read or written. FILES
is CART written out as text (CART-FILES), when the caller has it already."
  (files-changed-from files (cart-saved cart)))

(defmacro with-write-failures ((path) &body body)
  "Run BODY; a failure to write (a full disk, say) is a CART-ERROR that
says, in Norwegian, which file (PATH) and why."
  `(handler-case (progn ,@body)
     ((or stream-error file-error sb-posix:syscall-error) (condition)
       (cart-error :write-failed (namestring ,path) (failure-reason condition)))))

(defun removed-files (cart files)
  "The names of the files CART last read or wrote that are not among FILES,
the cart as text now: code files taken out of the cart (item 169)."
  (set-difference (mapcar #'car (cart-saved cart)) (mapcar #'car files) :test #'string=))

(defun delete-cart-files (names directory)
  "Delete each of the files NAMES in DIRECTORY that is there; a failure is a CART-ERROR."
  (dolist (name names)
    (let ((path (merge-pathnames name directory)))
      (with-write-failures (path)
        (when (probe-file path) (delete-file path))))))

(defun write-cart (cart)
  "Write the files of CART that changed, after backing up the old versions,
and delete the code files taken out of it, which the backup still has. The
cart is written out as text once (item 153)."
  (let* ((files (cart-files cart))
         (changed (changed-files cart files))
         (removed (removed-files cart files))
         (directory (cart-directory-path cart)))
    (when (or changed removed)
      (back-up-cart cart)
      (write-files changed directory)
      (delete-cart-files removed directory)
      (setf (cart-saved cart) files))
    (setf (cart-dirty cart) nil)
    (length changed)))

(defparameter *unsaved-check-interval* 10
  "Seconds between looks at whether a cart that seems saved was changed
outside the editors (from the console or Slynk).")

(defvar *last-unsaved-check* 0 "When the open cart was last compared with what was saved (internal time).")

(defun check-unsaved (&optional (cart *cart*))
  "Compare CART with what was last read or written, which writes it all out
as text, and remember whether it differs. For changes the editors do not
see: from the console, from Slynk, a restored autosave."
  (when cart
    (setf *last-unsaved-check* (get-internal-real-time)
          (cart-dirty cart) (and (changed-files cart) t))))

(defun maybe-check-unsaved ()
  "Now and then, look whether the open cart, which seems saved, changed
outside the editors; called by the frame loop, never while drawing, and
not while a game runs: the game changes only the runtime's copies, so the
look waits until it stops (item 153)."
  (let ((cart *cart*))
    (when (and cart (not (cart-dirty cart)) (not (game-fills-window-p))
               (> (- (get-internal-real-time) *last-unsaved-check*)
                  (* *unsaved-check-interval* internal-time-units-per-second)))
      (check-unsaved cart))))

;;; Autosave: every minute, unsaved changes go to backups/<cart>/autosave/.

(defun autosave-directory (name)
  (uiop:subpathname (backups-directory name) "autosave/"))

(defun write-cart-file (path text &key (sync-directory t))
  "Write TEXT to PATH atomically; a failure is a CART-ERROR."
  (with-write-failures (path)
    (write-file-atomically path text :sync-directory sync-directory)))

(defun write-files (files directory)
  "Write each (file . text) of FILES into DIRECTORY, each file atomically,
flushing the directory once after the last."
  (when files
    (loop for (file . text) in files
          do (write-cart-file (merge-pathnames file directory) text :sync-directory nil))
    (with-write-failures (directory)
      (fsync-path directory))))

(defun autosave-cart (&optional (cart *cart*))
  "Write CART to its autosave directory if it has unsaved changes and changed
since the last autosave. The cart is written out as text once, and only the
files that changed since the last autosave are written: the first autosave
of a cart, or one finding the directory empty, writes them all, so the
directory always holds the whole cart (item 153)."
  (let* ((files (cart-files cart))
         (directory (autosave-directory (cart-name cart)))
         (new (files-changed-from files (cart-autosaved cart))))
    (when (and new (changed-files cart files))
      (write-files (if (probe-file (merge-pathnames "cart.lisp" directory)) new files)
                   directory)
      (setf (cart-autosaved cart) files)
      t)))

(defun safe-autosave (&optional (cart *cart*))
  "Autosave CART if there is one; a failure is told on standard error and
in the console, and never stops what comes next (switching carts, quitting)."
  (when cart
    (handler-case (autosave-cart cart)
      (error (condition)
        (format *error-output* "~&~A~%" (msg :autosave-failed condition))
        (when *console*
          (ignore-errors (console-say *console* :error "~A" (msg :autosave-failed condition))))
        nil))))

(defun maybe-autosave ()
  "Autosave the open cart if a minute has passed; called by the frame loop,
but not while a game runs, which changes only the runtime's copies: the
autosave waits until the game stops (item 153)."
  (let ((cart *cart*) (now (get-universal-time)))
    (when (and cart (not (game-fills-window-p))
               (>= (- now (cart-last-autosave cart)) *autosave-interval*))
      (setf (cart-last-autosave cart) now)
      (safe-autosave cart))))

(defun newest-write-date (directory)
  "The newest write date of the cart's own files in DIRECTORY; data files
the user wrote there (WITH-OPEN-FILE, DRIBBLE) do not count."
  (reduce #'max (loop for name in (standard-file-names directory)
                      for path = (probe-file (merge-pathnames name directory))
                      when path collect (file-write-date path))
          :initial-value 0))

(defun autosave-newer-p (cart)
  "True if CART has an autosave newer than its saved files, with different contents."
  (let ((dir (autosave-directory (cart-name cart))))
    (and (probe-file (merge-pathnames "cart.lisp" dir))
         (> (newest-write-date dir) (newest-write-date (cart-directory-path cart)))
         (not (equal (directory-files dir (standard-file-names dir)) (cart-saved cart))))))
