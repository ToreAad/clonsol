(in-package #:clonsol-tests)

;;; Getting work back: the autosave, older backups, deleted and renamed carts
;;; (item 070). WITH-CART-HOME and friends are in tests/cart.lisp.

(def-suite backups-suite :in clonsol-suite)
(in-suite backups-suite)

(defun open-code ()
  (cdr (assoc "main.lisp" (clonsol::cart-code clonsol::*cart*) :test #'string=)))

(test restoring-an-autosave
  (with-cart-home
    (clonsol:new-cart "test-a")
    (signals clonsol::cart-error (clonsol:restore-autosave))
    (set-code "(in-package #:cart.test-a) ; AUTOLAGRET")
    (clonsol::autosave-cart)
    (setf clonsol::*cart* nil)
    (clonsol:load-cart "test-a")
    (is (not (search "AUTOLAGRET" (open-code))) "the saved version is opened")
    (is (equal "test-a" (clonsol:restore-autosave)))
    (is (search "AUTOLAGRET" (open-code)))
    (is (equal '("main.lisp") (mapcar #'car (clonsol::changed-files clonsol::*cart*)))
        "restored as unsaved changes")
    (clonsol:save-cart)
    (is (search "AUTOLAGRET" (clonsol::file-text (cart-file "test-a" "main.lisp"))))))

(defun make-backup (name stamp text)
  "A backup of cart NAME made at STAMP, with TEXT in its main.lisp."
  (let ((dir (uiop:subpathname (clonsol::backups-directory name) (format nil "~A/" stamp))))
    (clonsol::copy-cart-directory (clonsol::cart-home name) dir)
    (write-text (merge-pathnames "main.lisp" dir) text)
    dir))

(test older-backups-are-kept-by-hour-and-day
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((clonsol::*backups-kept* 3))
      (make-backup "test-a" "2026-01-01T10-00-00" "GOD KODE")
      (dotimes (i 10)
        (make-backup "test-a" (format nil "2026-01-02T10-00-0~D" i) (format nil "kode ~D" i)))
      (dotimes (i 25)
        (setf (aref (clonsol::cart-sheet clonsol::*cart*) i) 9)
        (clonsol:save-cart))
      (let ((names (clonsol:list-backups "test-a")))
        (is (member "2026-01-01T10-00-00" names :test #'string=)
            "a backup older than the last saves is kept")
        (is (member "2026-01-02T10-00-09" names :test #'string=) "the newest of its hour")
        (is (not (member "2026-01-02T10-00-08" names :test #'string=)) "not the others")
        (is (<= (length names) (+ 3 24 30)))
        (is (string< (second names) (first names)) "newest first")))))

(test backups-made-in-the-same-second-sort-in-order
  (is (string< (clonsol::backup-order-key #p"/b/2026-11-28T10-00-00/")
               (clonsol::backup-order-key #p"/b/2026-11-28T10-00-00-1/")))
  (is (string< (clonsol::backup-order-key #p"/b/2026-11-28T10-00-00-2/")
               (clonsol::backup-order-key #p"/b/2026-11-28T10-00-00-10/"))))

(test deleting-moves-the-cart-to-the-backups
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code *counter-code*)
    (clonsol:save-cart)
    (write-text (merge-pathnames "tømmer.dat" (clonsol::user-directory)) "(eik bjørk)")
    (is (equal "test-a" (clonsol:delete-cart "test-a")))
    (is (null clonsol::*cart*) "the open cart is closed")
    (is (not (probe-file (cart-file "test-a" "cart.lisp"))))
    (is (not (member "test-a" (clonsol:list-carts) :test #'string=)))
    (signals clonsol::cart-error (clonsol:delete-cart "test-a"))
    (is (equal "test-a" (clonsol:restore-cart "test-a")))
    (is (equal *counter-code* (clonsol::file-text (cart-file "test-a" "main.lisp"))))
    (is (probe-file (cart-file "test-a" "files/tømmer.dat")) "with the user's own files")
    (finishes (clonsol:load-cart "test-a"))))

(test restoring-an-older-backup-backs-up-the-cart-first
  (with-cart-home
    (clonsol:new-cart "test-a")
    (make-backup "test-a" "2026-01-01T10-00-00" "(in-package #:cart.test-a) ; GAMMEL")
    (set-code "(in-package #:cart.test-a) ; NY")
    (clonsol:save-cart)
    (signals clonsol::cart-error (clonsol:restore-cart "test-a" "1999-01-01T00-00-00"))
    (signals clonsol::cart-error (clonsol:restore-cart "test-b"))
    (clonsol:restore-cart "test-a" "2026-01-01T10-00-00")
    (is (search "GAMMEL" (open-code)) "the open cart is opened again")
    (is (search "NY" (clonsol::file-text (merge-pathnames "main.lisp"
                                                          (clonsol::find-backup "test-a" nil))))
        "the version it replaced is the newest backup")))

(test renaming-a-cart
  (with-cart-home
    (clonsol:new-cart "test-b")
    (clonsol:new-cart "test-a")
    (set-code *counter-code*)
    (signals clonsol::cart-error (clonsol:rename-cart "test-a" "test-b"))
    (is (equal "test-c" (clonsol:rename-cart "test-a" "test-c")))
    (is (equal "test-c" (clonsol::cart-name clonsol::*cart*)) "the open cart follows")
    (is (eql 0 (search "(in-package #:cart.test-c)" (clonsol::file-text (cart-file "test-c" "main.lisp")))))
    (is (search "(defvar *count* 0)" (clonsol::file-text (cart-file "test-c" "main.lisp")))
        "unsaved code was saved first")
    (is (not (probe-file (cart-file "test-a" "cart.lisp"))))
    (is (clonsol:list-backups "test-a") "the old name keeps a backup")
    (is (fboundp (find-symbol "UPDATE" "CART.TEST-C")))))

(test example-carts-missing-at-the-first-start-come-later
  (with-cart-home
    (is (eq t (clonsol::start-for-the-first-time)) "no examples yet")
    (clonsol:new-cart "test-b")
    (setf clonsol::*cart* nil)
    (let ((example (uiop:subpathname (uiop:getenv-pathname "CLONSOL_EXAMPLES_DIR" :ensure-directory t)
                                     "test-ex/")))
      (clonsol::copy-cart-directory (clonsol::cart-home "test-b") example)
      (is (null (clonsol::start-for-the-first-time)))
      (is (probe-file (cart-file "test-ex" "cart.lisp")) "installed on a later start")
      (clonsol:delete-cart "test-ex")
      (clonsol::start-for-the-first-time)
      (is (not (probe-file (cart-file "test-ex" "cart.lisp"))) "a deleted example stays deleted"))))
