(in-package #:clonsol-tests)

;;; Exporting a game as a web page (src/export-web.lisp, backlog item 101),
;;; with a stand-in for the player Nix installs.

(def-suite export-web-suite :in clonsol-suite)
(in-suite export-web-suite)

(defun fake-web-player (root)
  "A directory laid out as the installed player, with small stand-in files."
  (let ((dir (uiop:subpathname root "player/")))
    (write-text (merge-pathnames "index.html" dir)
                (format nil "<title>{{TITLE}}</title>{{BYLINE}}|{{LOADING}}~%<cart>{{CART}}</cart>~%{{ANNET}} {"))
    (dolist (file clonsol::*web-player-files*)
      (write-text (merge-pathnames file dir) "player"))
    (write-text (merge-pathnames "single/index.html" dir) "<html lang=\"{{LANGUAGE}}\"><title>{{TITLE}}</title>inlined player<cart>{{CART}}</cart><pre>{{LICENSES}}</pre>")
    (write-text (merge-pathnames "LISENSER.txt" dir) "ECL <LGPL> {{CART}}")
    (write-text (merge-pathnames "LICENCES.txt" dir) "ECL in English")
    dir))

(defmacro with-web-player ((dir) &body body)
  `(with-cart-home
     (let ((,dir (fake-web-player (uiop:getenv "HOME")))
           (saved (uiop:getenv "CLONSOL_WEB_PLAYER_DIR")))
       (setf (uiop:getenv "CLONSOL_WEB_PLAYER_DIR") (namestring ,dir))
       (unwind-protect (progn ,@body)
         (setf (uiop:getenv "CLONSOL_WEB_PLAYER_DIR") (or saved ""))))))

(defun base64-decode (text)
  (let ((digits clonsol::*base64-digits*) (bits 0) (count 0) (out '()))
    (loop for c across text
          for v = (position c digits)
          when v do (setf bits (logior (ash bits 6) v)) (incf count 6)
                    (when (>= count 8)
                      (decf count 8)
                      (push (ldb (byte 8 count) bits) out)))
    (coerce (nreverse out) '(vector (unsigned-byte 8)))))

(defun between (text start end)
  (let* ((a (+ (search start text) (length start)))
         (b (search end text :start2 a)))
    (subseq text a b)))

(test base64-is-standard
  (loop for (in out) in '(("" "") ("f" "Zg==") ("fo" "Zm8=") ("foo" "Zm9v") ("foob" "Zm9vYg==")
                          ("blåbær" "YmzDpWLDpnI="))
        do (is (equal out (clonsol::utf-8-base64 in)))))

(test export-web-writes-a-folder-that-carries-the-saved-cart
  (with-web-player (player)
    (clonsol:new-cart "test-web" :title "Mitt <spill>")
    (setf (getf (clonsol::cart-metadata clonsol::*cart*) :author) "Ada")
    (clonsol:save-cart)
    (let* ((dir (clonsol:export-web))
           (page (clonsol::file-text (merge-pathnames "index.html" dir))))
      (is (equal (merge-pathnames "test-web-web/" (user-homedir-pathname)) dir))
      (dolist (file '("index.html" "raclette.js" "raclette-web.js" "raclette-web.wasm" "test-web.cart" "LISENSER.txt"))
        (is (probe-file (merge-pathnames file dir)) "~A is missing" file))
      (is (search "<title>Mitt &lt;spill&gt;</title>av Ada|Laster …" page))
      (is (search "{{ANNET}} {" page) "what is not a place to fill in is left as it is")
      (is (equal (clonsol::bundle-text (clonsol::read-cart "test-web"))
                 (flexi-streams:octets-to-string (base64-decode (between page "<cart>" "</cart>"))
                                                 :external-format :utf-8)))
      (is (null (search "inlined player" page)) "the folder's page loads the files beside it"))))

(test a-title-that-looks-like-a-place-is-only-a-title
  (is (equal "a {{B}} 2" (clonsol::fill-template "a {{A}} {{B}}" '(("A" . "{{B}}") ("B" . "2"))))))

(test export-web-takes-what-is-saved
  (with-web-player (player)
    (clonsol:new-cart "test-web")
    (set-code (format nil "(in-package #:cart.test-web)~%(defun draw () (cls 9))~%"))
    (let* ((page (clonsol::file-text (merge-pathnames "index.html" (clonsol:export-web))))
           (cart (flexi-streams:octets-to-string (base64-decode (between page "<cart>" "</cart>"))
                                                 :external-format :utf-8)))
      (is (null (search "cls 9" cart)) "the unsaved change is not exported"))))

(test export-web-single-file-inlines-the-player
  (with-web-player (player)
    (clonsol:new-cart "test-web")
    (let* ((path (clonsol:export-web :single-file t))
           (page (clonsol::file-text path)))
      (is (equal (merge-pathnames "test-web.html" (user-homedir-pathname)) path))
      (is (search "<title>test-web</title>inlined player<cart>" page))
      (is (search "<pre>ECL &lt;LGPL&gt; {{CART}}</pre>" page) "the page has the licences in it")
      (is (probe-file (merge-pathnames "test-web-LISENSER.txt" (user-homedir-pathname)))))))

(test export-web-refuses-the-carts-own-files-and-a-missing-player
  (with-web-player (player)
    (clonsol:new-cart "test-web")
    (signals clonsol::cart-error (clonsol:export-web :path (clonsol::cart-home "test-web")))
    (setf (uiop:getenv "CLONSOL_WEB_PLAYER_DIR") "")
    (signals clonsol::cart-error (clonsol:export-web))))

(test export-web-writes-into-a-folder-named-without-a-slash
  (with-web-player (player)
    (clonsol:new-cart "test-web")
    (let* ((home (user-homedir-pathname))
           (entries (lambda ()
                      (sort (mapcar #'namestring (append (uiop:directory-files home) (uiop:subdirectories home)))
                            #'string<)))
           (before (funcall entries))
           (dir (clonsol:export-web :path "spillet")))
      (is (equal (merge-pathnames "spillet/" home) dir))
      (dolist (file '("index.html" "raclette.js" "raclette-web.js" "raclette-web.wasm" "test-web.cart" "LISENSER.txt"))
        (is (probe-file (merge-pathnames file dir)) "~A is missing" file)
        (is (not (probe-file (merge-pathnames file home))) "~A was written beside the folder" file))
      (is (equal (sort (cons (namestring (merge-pathnames "spillet/" home)) before) #'string<)
                 (funcall entries))
          "nothing but the folder is new in the home directory"))))

(test export-web-single-file-into-a-folder
  (with-web-player (player)
    (clonsol:new-cart "test-web")
    (let ((home (user-homedir-pathname)))
      (is (equal (merge-pathnames "ut/test-web.html" home)
                 (clonsol:export-web :path "ut/" :single-file t)))
      (is (probe-file (merge-pathnames "ut/test-web-LISENSER.txt" home)))
      (ensure-directories-exist (merge-pathnames "finnes/" home))
      (is (equal (merge-pathnames "finnes/test-web.html" home)
                 (clonsol:export-web :path "finnes" :single-file t)))
      (is (probe-file (merge-pathnames "finnes/test-web-LISENSER.txt" home)))
      (is (not (probe-file (merge-pathnames "test-web.html" home)))))))

(test export-web-is-in-the-language-in-use
  (with-web-player (player)
    (clonsol:new-cart "test-web")
    (is (search "lang=\"nb\"" (clonsol::file-text (clonsol:export-web :single-file t))))
    (in-language (:en)
      (let ((page (clonsol::file-text (clonsol:export-web :single-file t))))
        (is (search "lang=\"en\"" page))
        (is (search "<pre>ECL in English</pre>" page)))
      (is (probe-file (merge-pathnames "test-web-LICENCES.txt" (user-homedir-pathname))))
      (is (probe-file (merge-pathnames "LICENCES.txt" (clonsol:export-web)))))))
