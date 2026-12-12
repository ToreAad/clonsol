(in-package #:clonsol.console)

;;; DRIBBLE (the book, chapter 9, "Lisp Toolkit: DRIBBLE"): in the console,
;;; (dribble "fil.log") records what the console shows to a file in the open
;;; cart's directory (USER-DIRECTORY), and (dribble) stops. SBCL's own
;;; DRIBBLE changes the global standard streams, which the console binds for
;;; each evaluation, so the console records instead; elsewhere SBCL's DRIBBLE
;;; does as usual.

(defun start-dribble (console file)
  (stop-dribble console nil)
  (let* ((path (merge-pathnames file (user-directory)))
         (stream (progn (ensure-directories-exist path)
                        (open path :direction :output :if-exists :append :if-does-not-exist :create
                                   :external-format :utf-8))))
    (format stream "~A~%~A~%" (msg :dribble-file-header (namestring path))
            (msg :dribble-file-started (timestamp-text)))
    (finish-output stream)
    (format t "~&~A~%" (msg :dribble-started (namestring path)))
    (setf (console-dribble-next console) stream)
    path))

(defun stop-dribble (console &optional (say t))
  (let ((stream (or (console-dribble console) (console-dribble-next console))))
    (when stream
      (setf (console-dribble console) nil
            (console-dribble-next console) nil)
      (let ((file (namestring (pathname stream))))
        (close stream)
        (when say (format t "~&~A~%" (msg :dribble-finished file)))))))

(defun timestamp-text ()
  (multiple-value-bind (second minute hour day month year) (get-decoded-time)
    (declare (ignore second))
    (format nil "~D.~D.~D ~2,'0D:~2,'0D" day month year hour minute)))

(defun console-dribble-call (original &optional (file nil file-p) &rest options)
  "DRIBBLE, with the console recording when it is where output goes."
  (let ((console (console-of *standard-output*)))
    (cond ((null console) (apply original (if file-p (list* file options) '())))
          (file-p (start-dribble console file) (values))
          (t (stop-dribble console) (values)))))

(sb-int:encapsulate 'dribble 'clonsol #'console-dribble-call)
