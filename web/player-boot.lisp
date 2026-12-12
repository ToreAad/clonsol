;;; player-boot.lisp — loads the game player into ECL in the browser (backlog
;;; item 100), and gives the page's calls (player.c) their Lisp side.

(defpackage #:clonsol-web (:use #:cl))
(in-package #:clonsol-web)

(defvar *started* (get-internal-real-time))

;;; When the player was compiled ahead of time (web/cross-compile.lisp) and
;;; linked in, the package is already there; else its sources are loaded
;;; and compiled to bytecode now, which is much slower to run.
(unless (find-package "CLONSOL")
  (with-open-file (in "/clonsol/files.lisp")
    (dolist (file (read in))
      (load (format nil "/clonsol/~A.lisp" file) :verbose nil))))

(defun utf8-bytes->string (bytes)
  "BYTES, a base string holding one UTF-8 byte per character, decoded.
ECL's own EXT:OCTETS-TO-STRING asks for far too much memory on long texts
in the WebAssembly build, so this decodes by hand; a broken sequence gives
the replacement character."
  (let ((out (make-array (length bytes) :element-type 'character :fill-pointer 0))
        (i 0) (n (length bytes)))
    (flet ((byte-at (k) (if (< k n) (char-code (char bytes k)) 0)))
      (loop while (< i n)
            do (let* ((b (byte-at i))
                      (count (cond ((< b #x80) 0) ((= (logand b #xe0) #xc0) 1)
                                   ((= (logand b #xf0) #xe0) 2) ((= (logand b #xf8) #xf0) 3)
                                   (t nil)))
                      (code (and count (if (zerop count) b (logand b (ash #x3f (- count)))))))
                 (incf i)
                 (when count
                   (dotimes (k count)
                     (let ((next (byte-at i)))
                       (if (= (logand next #xc0) #x80)
                           (setf code (logior (ash code 6) (logand next #x3f)) i (1+ i))
                           (return (setf code nil))))))
                 (vector-push (code-char (or code #xfffd)) out))))
    (coerce out 'simple-string)))

(defun string->utf8-bytes (string)
  "STRING as UTF-8, one byte per character of a base string."
  (let ((out (make-array (* 4 (length string)) :element-type 'base-char :fill-pointer 0)))
    (flet ((put (b) (vector-push (code-char b) out)))
      (loop for c across string
            for code = (char-code c)
            do (cond ((< code #x80) (put code))
                     ((< code #x800) (put (logior #xc0 (ash code -6))) (put (logior #x80 (logand code #x3f))))
                     ((< code #x10000) (put (logior #xe0 (ash code -12)))
                      (put (logior #x80 (logand (ash code -6) #x3f))) (put (logior #x80 (logand code #x3f))))
                     (t (put (logior #xf0 (ash code -18))) (put (logior #x80 (logand (ash code -12) #x3f)))
                        (put (logior #x80 (logand (ash code -6) #x3f))) (put (logior #x80 (logand code #x3f)))))))
    (coerce out 'simple-base-string)))

(defmacro safely (&body body)
  "Run BODY; an error that escapes is reported on the console and gives nil,
so it never reaches ECL's debugger, which would wait for input."
  `(handler-case (progn ,@body)
     (error (condition)
       (format *error-output* "~&clonsol: ~A~%" condition)
       nil)))

(defun web-load (bytes) (safely (clonsol::player-load (utf8-bytes->string bytes))))
(defun web-frame (draw) (or (safely (clonsol::player-frame draw)) 0))
(defun web-pixels () (clonsol::player-pixels))
(defun web-samples () (clonsol::player-samples))
(defun web-key (bytes down)
  (safely (clonsol::player-key (intern (string-upcase (utf8-bytes->string bytes)) :keyword) down)))
(defun web-pad (player bytes down)
  (safely (clonsol::player-pad player (intern (string-upcase (utf8-bytes->string bytes)) :keyword) down)))
(defun web-error ()
  (let ((text (clonsol::player-error)))
    (and text (string->utf8-bytes text))))

(format t "~&clonsol player loaded in ~D ms~%"
        (round (* 1000 (- (get-internal-real-time) *started*)) internal-time-units-per-second))

(defun web-eval (bytes)
  "Evaluate the form in BYTES and return what it printed, for checks and debugging."
  (string->utf8-bytes
   (handler-case (let ((*package* (find-package "CLONSOL")))
                   (prin1-to-string (eval (read-from-string (utf8-bytes->string bytes)))))
     (error (condition) (format nil "ERROR: ~A" condition)))))
