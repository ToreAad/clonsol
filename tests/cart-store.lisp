(in-package #:clonsol-tests)

;;; src/cart-store.lisp (item 165 split cart.lisp; the shared helpers are in tests/cart.lisp).

(def-suite cart-store-suite :in clonsol-suite)
(in-suite cart-store-suite)

(test a-failed-write-leaves-the-old-file
  (with-cart-home
    (let* ((path (cart-file "test-x" "main.lisp"))
           (temporary (format nil "~A.main.~D.tmp" (directory-namestring path) (sb-posix:getpid))))
      (write-text path "old")
      ;; A directory where the temporary file should go makes the write fail
      ;; before the rename, as a crash would.
      (ensure-directories-exist (uiop:ensure-directory-pathname temporary))
      (signals error (clonsol::write-file-atomically path "new"))
      (is (equal "old" (clonsol::file-text path)))
      (uiop:delete-empty-directory (uiop:ensure-directory-pathname temporary))
      (clonsol::write-file-atomically path "new")
      (is (equal "new" (clonsol::file-text path)))
      (is (equal '("main.lisp") (mapcar #'file-namestring
                                        (uiop:directory-files (directory-namestring path))))
          "no temporary files left"))))

(test saving-keeps-backups
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((clonsol::*backups-kept* 3))
      (dotimes (i 5)
        (setf (aref (clonsol::cart-sheet clonsol::*cart*) i) 9)
        (clonsol:save-cart))
      (let ((backups (clonsol::backup-directories "test-a")))
        (is (= 3 (length backups)))
        (is (probe-file (merge-pathnames "sprites.lisp" (first (last backups)))))))))

(test external-edits-are-not-overwritten
  (with-cart-home
    (clonsol:new-cart "test-a")
    (write-text (cart-file "test-a" "main.lisp") *counter-code*)
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 4)
    (is (= 1 (clonsol:save-cart)) "only sprites.lisp")
    (is (equal *counter-code* (clonsol::file-text (cart-file "test-a" "main.lisp"))))
    (clonsol:reload-cart)
    (is (equal *counter-code* (cdr (assoc "main.lisp" (clonsol::cart-code clonsol::*cart*)
                                          :test #'string=))))
    (is (fboundp (find-symbol "UPDATE" "CART.TEST-A")))))

(test autosave-and-recovery
  (with-cart-home
    (clonsol:new-cart "test-a")
    (is (not (clonsol::autosave-cart)) "nothing to autosave")
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 5)
    (is (clonsol::autosave-cart))
    (is (not (clonsol::autosave-cart)) "unchanged since the last autosave")
    (sleep 1.1)
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 1) 5)
    (clonsol::autosave-cart)
    (is (clonsol::autosave-newer-p clonsol::*cart*))
    (let ((files (directory-files-of (clonsol::autosave-directory "test-a"))))
      (is (member "sprites.lisp" files :test #'string=)))))

(test a-data-file-does-not-hide-a-newer-autosave
  (with-cart-home
    (clonsol:new-cart "test-a")
    (sleep 1.1)
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 5)
    (clonsol::autosave-cart)
    (sleep 1.1)
    ;; The book, chapter 9: a file written next to the cart's own files.
    (write-text (cart-file "test-a" "tømmer.dat") "(eik bjørk)")
    (is (clonsol::autosave-newer-p clonsol::*cart*))))

(test autosave-runs-from-the-frame-loop
  (with-cart-home
    (clonsol:new-cart "test-a")
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 5
          (clonsol::cart-last-autosave clonsol::*cart*) 0)
    (clonsol::frame-step)
    (is (probe-file (merge-pathnames "sprites.lisp" (clonsol::autosave-directory "test-a"))))))

(test switching-carts-autosaves-the-old-one
  (with-cart-home
    (clonsol:new-cart "test-b")
    (clonsol:new-cart "test-a")
    (set-code "(in-package #:cart.test-a) ; ULAGRET")
    (clonsol:load-cart "test-b")
    (is (search "ULAGRET" (autosaved-text "test-a" "main.lisp")) "load-cart")
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 5)
    (clonsol:new-cart "test-c")
    (is (autosaved-text "test-b" "sprites.lisp") "new-cart")
    (is (null (autosaved-text "test-c" "cart.lisp")) "nothing unsaved, nothing autosaved")))

(test quitting-autosaves
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((clonsol::*console* nil)
          (clonsol::*main-thread* clonsol::*main-thread*)
          (clonsol::*queue* (sb-concurrency:make-queue)))
      (clonsol::send-to-main-thread
       (lambda ()
         (set-code "(in-package #:cart.test-a) ; FØR LUKKING")
         ;; Not the autosave every minute: the one on the way out.
         (setf (clonsol::cart-last-autosave clonsol::*cart*) (get-universal-time))
         (clonsol::request-quit)))
      (clonsol::run-console :slynk-port nil :window nil))
    (is (search "FØR LUKKING" (autosaved-text "test-a" "main.lisp")))))

(test a-failing-autosave-does-not-stop-quitting
  (with-cart-home
    (clonsol:new-cart "test-a")
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 5)
    (sb-int:encapsulate 'clonsol::write-files 'fail
                        (lambda (function files directory)
                          (declare (ignore function files directory))
                          (error "disk full")))
    (unwind-protect (is (null (clonsol::safe-autosave)))
      (sb-int:unencapsulate 'clonsol::write-files 'fail))))

(test a-failing-write-leaves-no-temporary-file
  (with-cart-home
    (let ((path (cart-file "test-x" "main.lisp")))
      (write-text path "old")
      (sb-int:encapsulate 'clonsol::write-flushed-file 'fail
                          (lambda (function temporary text)
                            (funcall function temporary (subseq text 0 2))
                            (error 'sb-int:simple-stream-error :stream nil
                                   :format-control "No space left on device" :format-arguments '())))
      (unwind-protect (signals stream-error (clonsol::write-file-atomically path "new"))
        (sb-int:unencapsulate 'clonsol::write-flushed-file 'fail))
      (is (equal "old" (clonsol::file-text path)))
      (is (equal '("main.lisp") (directory-files-of (directory-namestring path)))))))

(test a-save-that-fails-half-way-is-explained
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code *counter-code*)
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 5)
    (let ((count 0))
      (sb-int:encapsulate 'clonsol::write-flushed-file 'fail
                          (lambda (function temporary text)
                            (when (and (search "carts/test-a/" (namestring temporary))
                                       (= 2 (incf count)))
                              (funcall function temporary "half")
                              (error (disk-full-error)))
                            (funcall function temporary text)))
      (let ((text (unwind-protect (cart-error-text #'clonsol:save-cart)
                    (sb-int:unencapsulate 'clonsol::write-flushed-file 'fail))))
        (is (search "disken er full" text) "~A" text)
        (is (search "Ingenting er tapt" text))))
    (is (null (hidden-files (clonsol::cart-home "test-a"))) "no temporary file left")
    (is (clonsol::changed-files clonsol::*cart*) "the changes are still to be saved")
    (is (plusp (clonsol:save-cart)))
    (is (null (clonsol::changed-files clonsol::*cart*)))))

(test saving-writes-the-cart-out-once
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code "(in-package #:cart.test-a) ; ENDRET")
    (multiple-value-bind (count calls)
        (count-calls '(clonsol::cart-files clonsol::write-cart-file) #'clonsol:save-cart)
      (declare (ignore count))
      (is (= 1 (count-if (lambda (args) (typep (first args) 'clonsol::cart)) calls)) "one render")
      (is (equal '("main.lisp")
                 (loop for (path) in calls
                       when (and (pathnamep path)
                                 (equal (pathname-directory path)
                                        (pathname-directory (clonsol::cart-home "test-a"))))
                         collect (file-namestring path)))
          "one file written among the cart's, main.lisp (the others go to the backup)"))
    (is (search "ENDRET" (clonsol::file-text (cart-file "test-a" "main.lisp"))))))

(test an-autosave-writes-only-what-changed
  (with-cart-home
    (clonsol:new-cart "test-a")
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 5)
    (is (clonsol::autosave-cart) "the first autosave writes the whole cart")
    (set-code "(in-package #:cart.test-a) ; AUTOLAGRET")
    (multiple-value-bind (count calls)
        (count-calls '(clonsol::cart-files clonsol::write-cart-file)
                     (lambda () (is (clonsol::autosave-cart))))
      (let ((written (remove-if-not #'pathnamep (mapcar #'first calls))))
        (is (= 2 count) "one render and one file written")
        (is (equal '("main.lisp") (mapcar #'file-namestring written)))))
    (let ((files (clonsol::cart-files clonsol::*cart*)))
      (setf clonsol::*cart* nil)
      (clonsol:load-cart "test-a")
      (clonsol:restore-autosave)
      (is (equal files (clonsol::cart-files clonsol::*cart*)) "the autosave gives the whole cart")
      (is (= 5 (aref (clonsol::cart-sheet clonsol::*cart*) 0))))))
