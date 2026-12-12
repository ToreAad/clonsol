(in-package #:clonsol-tests)

;;; Writing files without leaving a half-written one (src/files.lisp) and
;;; the settings kept that way (src/settings.lisp); backlog item 115.

(def-suite files-suite :in clonsol-suite)
(in-suite files-suite)

(defmacro with-temporary-directory ((directory) &body body)
  `(let ((,directory (uiop:ensure-directory-pathname
                      (uiop:merge-pathnames* (format nil "clonsol-test-~D/" (random 1000000))
                                             (uiop:temporary-directory)))))
     (ensure-directories-exist ,directory)
     (unwind-protect (progn ,@body)
       (uiop:delete-directory-tree ,directory :validate t :if-does-not-exist :ignore))))

(test a-file-is-replaced-whole
  (with-temporary-directory (directory)
    (let ((path (merge-pathnames "a.lisp" directory)))
      (clonsol::write-file-atomically path "først")
      (is (equal "først" (clonsol::file-text path)))
      (clonsol::write-file-atomically path "så æøå")
      (is (equal "så æøå" (clonsol::file-text path)) "UTF-8 both ways")
      (is (equal (list path) (directory (merge-pathnames "*.*" directory))) "no temporary file left"))))

(test a-failed-write-leaves-the-old-file
  (with-temporary-directory (directory)
    (let ((path (merge-pathnames "a.lisp" directory)))
      (clonsol::write-file-atomically path "gammel")
      (sb-int:encapsulate 'clonsol::write-flushed-file 'fail
                          (lambda (function path text)
                            (funcall function path (subseq text 0 2))
                            (error "No space left on device")))
      (unwind-protect
           (signals error (clonsol::write-file-atomically path "ny tekst"))
        (sb-int:unencapsulate 'clonsol::write-flushed-file 'fail))
      (is (equal "gammel" (clonsol::file-text path)) "the old file is whole")
      (is (equal (list path) (directory (merge-pathnames "*.*" directory)))
          "the half-written temporary file is gone"))))

(test settings-are-kept-and-a-damaged-file-gives-the-defaults
  (with-temporary-directory (directory)
    (let ((path (merge-pathnames "settings.lisp" directory)))
      (sb-int:encapsulate 'clonsol::settings-path 'here (lambda (function) (declare (ignore function)) path))
      (unwind-protect
           (let ((clonsol::*settings* :unloaded))
             (is (= 7 (clonsol::setting :font-size 7)) "the default with no file")
             (setf (clonsol::setting :font-size) 18)
             (setf clonsol::*settings* :unloaded)
             (is (= 18 (clonsol::setting :font-size)) "read back from the file")
             (clonsol::write-file-atomically path "(:font-size #.(error \"no\"))")
             (setf clonsol::*settings* :unloaded)
             (let ((*error-output* (make-broadcast-stream)))
               (is (= 7 (clonsol::setting :font-size 7)) "a damaged file is never evaluated"))
             (is (search "#.(error" (uiop:read-file-string (merge-pathnames "settings-damaged.lisp" directory)))
                 "and it is kept beside, so the next change loses nothing (item 166)"))
        (sb-int:unencapsulate 'clonsol::settings-path 'here)))))
