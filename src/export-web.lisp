(in-package #:clonsol.console)

;;; Exporting a finished game as a web page (design.md, "Games in a
;;; browser"; backlog item 101). The player is built once by Nix and
;;; installed with clonsol (CLONSOL_WEB_PLAYER_DIR); exporting copies it and
;;; fills in the page: the cart's title and author, the cart itself, and in
;;; the single-file form the player too, so nothing but clonsol is needed.

(defun web-player-directory ()
  "The installed player's directory, or a CART-ERROR saying it is missing."
  (let* ((dir (uiop:getenv "CLONSOL_WEB_PLAYER_DIR"))
         (path (and dir (plusp (length dir)) (uiop:ensure-directory-pathname dir))))
    (if (and path (probe-file (merge-pathnames "index.html" path)))
        path
        (cart-error :web-player-missing))))

(defparameter *base64-digits*
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

(defun base64 (octets)
  "OCTETS (a vector of bytes) in base64, as one string."
  (with-output-to-string (out)
    (loop for i from 0 below (length octets) by 3
          for n = (min 3 (- (length octets) i))
          for word = (logior (ash (aref octets i) 16)
                             (if (> n 1) (ash (aref octets (+ i 1)) 8) 0)
                             (if (> n 2) (aref octets (+ i 2)) 0))
          do (dotimes (k 4)
               (write-char (base64-char word n k) out)))))

(defun base64-char (word n k)
  "Digit K (0 to 3) of the 24 bits WORD in base64, or = past the N bytes it holds."
  (if (<= k n)
      (char *base64-digits* (ldb (byte 6 (- 18 (* 6 k))) word))
      #\=))

(defun utf-8-base64 (text)
  (base64 (flexi-streams:string-to-octets text :external-format :utf-8)))

(defun file-octets (path)
  (with-open-file (in path :element-type '(unsigned-byte 8))
    (let ((octets (make-array (file-length in) :element-type '(unsigned-byte 8))))
      (read-sequence octets in)
      octets)))

(defun html-escape (text)
  (with-output-to-string (out)
    (loop for c across text
          do (case c
               (#\& (write-string "&amp;" out))
               (#\< (write-string "&lt;" out))
               (#\> (write-string "&gt;" out))
               (#\" (write-string "&quot;" out))
               (t (write-char c out))))))

(defun fill-template (template pairs)
  "TEMPLATE with each {{KEY}} replaced by its text from PAIRS, (key . text)."
  (let ((text template))
    (loop for (key . value) in pairs
          for mark = (format nil "{{~A}}" key)
          do (loop for start = (search mark text)
                   while start
                   do (setf text (concatenate 'string (subseq text 0 start) value
                                              (subseq text (+ start (length mark)))))))
    text))

(defun game-page (cart template &key module)
  "The game's page: TEMPLATE filled in for CART, with MODULE (the player's
JavaScript, wasm inlined) in the page when given."
  (let ((title (or (getf (cart-metadata cart) :name) (cart-name cart)))
        (author (getf (cart-metadata cart) :author "")))
    (fill-template
     template
     `(("TITLE" . ,(html-escape (princ-to-string title)))
       ("BYLINE" . ,(if (plusp (length (princ-to-string author)))
                        (html-escape (msg :web-export-byline author))
                        ""))
       ("LOADING" . ,(html-escape (msg :web-export-loading)))
       ("START" . ,(html-escape (msg :web-export-start)))
       ("CART" . ,(utf-8-base64 (bundle-text cart)))
       ("MODULE" . ,(if module
                        (format nil "<script type=\"text/plain\" id=\"clonsol-module\">~A</script>"
                                (base64 module))
                        ""))))))

(defun saved-cart (cart)
  "CART as it is saved on disk: what an export carries."
  (if (cart-directory cart)
      (read-cart (cart-name cart) (cart-directory cart))
      cart))

(defun folder-path-p (path)
  "True if PATH names a folder: it ends in a slash or is an existing folder."
  (or (uiop:directory-pathname-p path)
      (uiop:directory-exists-p path)))

(defun export-web-path (path name single-file)
  "Where EXPORT-WEB writes: the folder PATH, or NAME-web/ in the home
directory; with SINGLE-FILE the file PATH (NAME.html inside it when it
names a folder), or NAME.html in the home directory. A relative PATH is
taken from the home directory. Never among the carts' own files."
  (let* ((given (and path (merge-pathnames path (user-homedir-pathname))))
         (path (cond ((and single-file given (folder-path-p given))
                      (merge-pathnames (format nil "~A.html" name) (uiop:ensure-directory-pathname given)))
                     (single-file
                      (or given (merge-pathnames (format nil "~A.html" name) (user-homedir-pathname))))
                     (t
                      (uiop:ensure-directory-pathname
                       (or given (merge-pathnames (format nil "~A-web/" name) (user-homedir-pathname))))))))
    (when (among-cart-files-p (if single-file path (merge-pathnames "index.html" path)))
      (cart-error :export-into-cart (namestring path)))
    path))

(defun copy-binary (from to)
  (handler-case (with-open-file (out to :direction :output :element-type '(unsigned-byte 8)
                                        :if-exists :supersede)
                  (write-sequence (file-octets from) out))
    ((or stream-error file-error) (condition)
      (cart-error :write-failed (namestring to) (failure-reason condition)))))

(defun export-web (&key path single-file)
  "Write the open cart, as saved, as a web page that plays it in any browser:
by default a folder <cart>-web in your home directory (index.html,
clonsol.js, clonsol.wasm, the cart and LISENSER.txt) for putting on a web
site; with :SINGLE-FILE T one <cart>.html that also opens straight from the
disk. Returns the path."
  (let* ((open (current-cart))
         (cart (saved-cart open))
         (player (web-player-directory))
         (template (file-text (merge-pathnames "index.html" player)))
         (notices (file-text (merge-pathnames "LISENSER.txt" player)))
         (target (export-web-path path (cart-name cart) single-file)))
    (when (and (cart-directory open) (changed-files open))
      (format t "~&~A~%" (msg :web-export-unsaved)))
    (cond (single-file
           (write-cart-file target (game-page cart template
                                             :module (file-octets (merge-pathnames "single/clonsol.js" player))))
           (write-cart-file (make-pathname :name (format nil "~A-LISENSER" (pathname-name target)) :type "txt"
                                           :defaults target)
                            notices))
          (t
           (ensure-directories-exist target)
           (write-cart-file (merge-pathnames "index.html" target) (game-page cart template))
           (copy-binary (merge-pathnames "clonsol.js" player) (merge-pathnames "clonsol.js" target))
           (copy-binary (merge-pathnames "clonsol.wasm" player) (merge-pathnames "clonsol.wasm" target))
           (write-cart-file (merge-pathnames (format nil "~A.cart" (cart-name cart)) target) (bundle-text cart))
           (write-cart-file (merge-pathnames "LISENSER.txt" target) notices)))
    (format t "~&~A~%" (msg :web-exported (namestring target)))
    target))
