(in-package #:clonsol.runtime)

;;; Reading and writing text files without ever leaving a half-written one
;;; (design.md, "Cart format", "Saving never loses work"). Used by carts and
;;; settings.

(defun file-text (path)
  (with-open-file (in path :external-format :utf-8)
    (let ((text (make-string (file-length in))))
      (subseq text 0 (read-sequence text in)))))

#-win32
(defun fsync-path (path)
  "Flush PATH (a file or a directory) to the disk."
  (let ((fd (sb-posix:open (uiop:native-namestring path) sb-posix:o-rdonly)))
    (unwind-protect (sb-posix:fsync fd)
      (sb-posix:close fd))))

#+win32
(defun win32-errno (code)
  "The errno for the Windows error CODE, so the error is explained as on Unix."
  (case code
    ((2 3) sb-posix:enoent)
    ((5 32 33) sb-posix:eacces)
    ((39 112) sb-posix:enospc)
    (19 sb-posix:erofs)
    (t code)))

#+win32
(defun win32-error (name)
  "Signal the error of the Windows call NAME that just failed."
  (error 'sb-posix:syscall-error :name name :errno (win32-errno (sb-win32:get-last-error))))

;;; Windows has no fsync and cannot open a directory as a file: a file is
;;; flushed with FlushFileBuffers on the handle of a stream open for
;;; writing (SBCL's streams hold Windows handles, and file names stay
;;; Unicode this way), and a directory needs nothing, since RENAME-PATH asks
;;; MoveFileEx to write the rename through.
#+win32
(defun fsync-path (path)
  "Flush PATH (a file or a directory) to the disk."
  (unless (uiop:directory-pathname-p path)
    (with-open-file (out path :direction :output :if-exists :append)
      (when (zerop (sb-alien:alien-funcall
                    (sb-alien:extern-alien "FlushFileBuffers"
                                           (function sb-alien:int (sb-alien:unsigned 64)))
                    (sb-sys:fd-stream-fd out)))
        (win32-error "FlushFileBuffers")))))

#-win32
(defun rename-path (from to)
  "Rename the file or directory FROM to TO, replacing a file TO."
  (sb-posix:rename (uiop:native-namestring from) (uiop:native-namestring to)))

#+win32
(defun rename-path (from to)
  "Rename the file or directory FROM to TO, replacing a file TO."
  ;; As rename(2) does, an empty directory TO is replaced too.
  (when (and (uiop:directory-pathname-p to) (uiop:directory-exists-p to)
             (null (uiop:directory-files to)) (null (uiop:subdirectories to)))
    (uiop:delete-empty-directory to))
  (when (zerop (sb-alien:alien-funcall
                (sb-alien:extern-alien "MoveFileExW"
                                       (function sb-alien:int
                                                 (sb-alien:c-string :external-format :utf-16le)
                                                 (sb-alien:c-string :external-format :utf-16le)
                                                 sb-alien:unsigned))
                (uiop:native-namestring from) (uiop:native-namestring to)
                ;; MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH
                9))
    (win32-error "MoveFileExW")))

(defun temporary-path (path)
  "The temporary file next to PATH that WRITE-FILE-ATOMICALLY writes first."
  (make-pathname :name (format nil ".~A.~D.tmp" (pathname-name path) (sb-posix:getpid))
                 :type nil :defaults path))

(defun write-flushed-file (path text)
  (with-open-file (out path :direction :output :if-exists :supersede
                            :external-format :utf-8)
    (write-string text out)
    (finish-output out))
  (fsync-path path))

(defun write-file-atomically (path text &key (sync-directory t))
  "Replace PATH with TEXT so that a crash leaves either the old or the new
file. A relative PATH is merged with *DEFAULT-PATHNAME-DEFAULTS* first, as
OPEN does. If the write fails, the temporary file is deleted. Without
SYNC-DIRECTORY the rename is not yet flushed: the caller writing several
files flushes their directory once after the last (item 153)."
  (let* ((path (merge-pathnames path))
         (temporary (temporary-path path))
         (renamed nil))
    (ensure-directories-exist path)
    (unwind-protect
         (progn (write-flushed-file temporary text)
                (rename-path temporary path)
                (setf renamed t))
      (unless renamed
        (ignore-errors (delete-file temporary))))
    (when sync-directory
      (fsync-path (uiop:pathname-directory-pathname path)))
    path))
