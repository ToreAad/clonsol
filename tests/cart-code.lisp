(in-package #:clonsol-tests)

;;; src/cart-code.lisp (item 165 split cart.lisp; the shared helpers are in tests/cart.lisp).

(def-suite cart-code-suite :in clonsol-suite)
(in-suite cart-code-suite)

(test cart-code-uses-the-cart-policy
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code "(in-package #:cart.test-a)
(defun safe-car (x) (car x))
")
    (clonsol:reload-cart)
    (signals type-error (funcall (find-symbol "SAFE-CAR" "CART.TEST-A") 5))))

(test loading-a-cart-says-what-the-compiler-notes
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code "(in-package #:cart.test-a)
(defun draw () (cls 1) (later-133))
(defun pair () (cons 1))
")
    (let ((text (with-output-to-string (*error-output*) (clonsol:reload-cart))))
      (is (search "I main.lisp: draw kaller later-133, som ikke er definert ennå." text) "~A" text)
      (is (search "I main.lisp: Kompilatoren ser at pair trolig gir en feil" text) "~A" text)
      (is (search "CONS is called" text) "SBCL's text after it"))
    (set-code "(in-package #:cart.test-a)
(defun draw () (cls 1) (later-133))
(defun later-133 () 2)
")
    (is (equal "" (with-output-to-string (*error-output*) (clonsol:reload-cart)))
        "loaded again: a function defined later in the file, and the old ones again, say nothing")))

(test the-compilers-garbage-is-collected-when-the-code-is-loaded
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((collections 0))
      (counting-collections (collections)
        (clonsol:reload-cart))
      (is (= 1 collections) "once the code is loaded, not in a frame of the game"))))

(test code-that-cannot-be-read-is-explained
  (with-cart-home
    (clonsol:new-cart "test-a")
    (set-code *unclosed-code*)
    (let ((text (cart-error-text #'clonsol:reload-cart)))
      (is (search "Klarte ikke å lese main.lisp" text) "~A" text)
      (is (search "linje 3" text) "~A" text)
      (is (search "parentesene" text) "the reader error's explanation: ~A" text))
    (clonsol:save-cart)
    (let ((text (cart-error-text #'clonsol:load-cart "test-a")))
      (is (search "linje 3" text) "~A" text)
      (is (not (search "NIL" text))))
    (set-code (format nil "(in-package #:cart.test-a)~%(defun init () (nope:ting))~%"))
    (let ((text (cart-error-text #'clonsol:reload-cart)))
      (is (search "linje 2" text) "~A" text)
      (is (search "Pakken nope finnes ikke" text) "~A" text))))

(test files-changed-on-disk-are-taken-in-once-a-second
  (with-cart-home
    (clonsol:new-cart "test-a")
    (let ((text (format nil "(in-package #:cart.test-a)~%~%(defun init () :fra-emacs)~%")))
      (write-text (cart-file "test-a" "main.lisp") text)
      (setf clonsol::*disk-checked* 0)
      (clonsol::take-disk-changes)
      (is (equal text (cdr (assoc "main.lisp" (clonsol::cart-code clonsol::*cart*) :test #'string=))))
      (set-code "(in-package #:cart.test-a) ; endret her")
      (write-text (cart-file "test-a" "main.lisp") "(in-package #:cart.test-a) ; og i Emacs")
      (setf clonsol::*disk-checked* 0)
      (clonsol::take-disk-changes)
      (is (search "endret her" (cdr (assoc "main.lisp" (clonsol::cart-code clonsol::*cart*) :test #'string=)))
          "a file changed in both places keeps clonsol's text"))))

(test game-frames-do-no-file-work
  (with-cart-home
    (let ((clonsol::*console* (clonsol::make-console)))
      (clonsol:new-cart "test-a")
      (set-code *counter-code*)
      (clonsol:reload-cart)
      (clonsol:run-cart)
      (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 5
            (clonsol::cart-last-autosave clonsol::*cart*) 0
            clonsol::*last-unsaved-check* 0
            clonsol::*disk-checked* 0)
      (is (= 0 (count-calls '(ensure-directories-exist clonsol::cart-files)
                            (lambda () (dotimes (i 5) (clonsol::frame-step))))))
      (is (= 5 (cart-symbol-value "*COUNT*")) "the game ran")
      (clonsol:stop-cart)
      (is (plusp (count-calls '(clonsol::cart-files) #'clonsol::frame-step)))
      (is (autosaved-text "test-a" "sprites.lisp") "autosaved when the game stopped"))))

;;; The cart's code files as the code editor changes them (item 169).

(defun code-file-names (&optional (cart clonsol::*cart*))
  (mapcar #'car (clonsol::cart-code cart)))

(defun cart-file-exists-p (name &optional (cart clonsol::*cart*))
  (probe-file (merge-pathnames name (clonsol::cart-directory-path cart))))

(test a-code-file-is-added-and-read-back
  (with-cart-home
    (clonsol:new-cart "filer")
    (let ((cart clonsol::*cart*))
      (clonsol::insert-code-file cart "fiender.lisp" (clonsol::new-code-file-text cart) 1)
      (is (equal '("main.lisp" "fiender.lisp") (code-file-names)))
      (is (equal '("main.lisp" "fiender.lisp") (getf (clonsol::cart-metadata cart) :code))
          "the cart's metadata lists it, so saving and reading find it")
      (is (clonsol::cart-dirty cart) "the cart is unsaved")
      (is (search "(in-package #:cart.filer)" (cdr (assoc "fiender.lisp" (clonsol::cart-code cart) :test #'string=)))
          "it begins with the line that says which package it is in")
      (is (not (cart-file-exists-p "fiender.lisp")) "nothing is written before the cart is saved")
      (clonsol:save-cart)
      (is-true (cart-file-exists-p "fiender.lisp")))
    (clonsol:load-cart "filer")
    (is (equal '("main.lisp" "fiender.lisp") (code-file-names)))))

(test code-files-move-in-the-order-they-are-loaded-in
  (with-cart-home
    (clonsol:new-cart "filer")
    (let ((cart clonsol::*cart*))
      (clonsol::insert-code-file cart "a.lisp" "" 1)
      (clonsol::insert-code-file cart "b.lisp" "" 2)
      (is-true (clonsol::move-code-file cart "b.lisp" -2))
      (is (equal '("b.lisp" "main.lisp" "a.lisp") (code-file-names)))
      (is (equal (code-file-names) (getf (clonsol::cart-metadata cart) :code)))
      (is (not (clonsol::move-code-file cart "b.lisp" -1)) "the first file cannot go further")
      (is-true (clonsol::move-code-file cart "b.lisp" 1))
      (is (equal '("main.lisp" "b.lisp" "a.lisp") (code-file-names)))
      (is (not (clonsol::move-code-file cart "a.lisp" 1)) "nor the last"))))

(test a-renamed-or-removed-code-file-leaves-the-directory-at-the-next-save
  (with-cart-home
    (clonsol:new-cart "filer")
    (let ((cart clonsol::*cart*))
      (clonsol::insert-code-file cart "fiender.lisp" "(in-package #:cart.filer)
(defun fiende () 1)
" 1)
      (clonsol:save-cart)
      (clonsol::rename-code-file cart "fiender.lisp" "monstre.lisp")
      (is (equal '("main.lisp" "monstre.lisp") (code-file-names)))
      (is-true (cart-file-exists-p "fiender.lisp") "the old file is there until the cart is saved")
      (clonsol:save-cart)
      (is (not (cart-file-exists-p "fiender.lisp")))
      (is (search "fiende" (clonsol::file-text (cart-file-exists-p "monstre.lisp"))))
      (is-true (clonsol::remove-code-file cart "monstre.lisp"))
      (is (clonsol::cart-dirty cart))
      (is (not (clonsol::remove-code-file cart "main.lisp")) "a cart keeps at least one code file")
      (clonsol:save-cart)
      (is (not (cart-file-exists-p "monstre.lisp")) "saving deletes the file taken out")
      (is (not (clonsol::cart-dirty cart)))
      (is-true (directory (merge-pathnames "*/monstre.lisp" (clonsol::backups-directory "filer")))
               "and the backup made before the save still has it"))
    (clonsol:load-cart "filer")
    (is (equal '("main.lisp") (code-file-names)))))

(test a-code-files-name-is-checked
  (with-cart-home
    (clonsol:new-cart "navn")
    (let ((cart clonsol::*cart*))
      (is (string= "fiender.lisp" (clonsol::code-file-name " Fiender ")))
      (is (string= "fiender.lisp" (clonsol::code-file-name "fiender.lisp")))
      (is (null (clonsol::code-file-problem cart "fiender")))
      (is (null (clonsol::code-file-problem cart "blåbær-2")))
      (is (string= (clonsol::msg :file-bad-name) (clonsol::code-file-problem cart "to ord")))
      (is (string= (clonsol::msg :file-bad-name) (clonsol::code-file-problem cart "../ute")))
      (is (string= (clonsol::msg :file-bad-name) (clonsol::code-file-problem cart "")))
      (is (string= (clonsol::msg :file-exists "main.lisp") (clonsol::code-file-problem cart "main")))
      (is (null (clonsol::code-file-problem cart "main" :except "main.lisp"))
          "the file being renamed may keep its name")
      (is (string= (clonsol::msg :file-reserved "sprites.lisp") (clonsol::code-file-problem cart "sprites")))
      (clonsol::write-file-atomically (merge-pathnames "poeng.lisp" (clonsol::cart-directory-path cart)) "(10 20)")
      (is (string= (clonsol::msg :file-on-disk "poeng.lisp") (clonsol::code-file-problem cart "poeng"))
          "a file the user wrote in the game's directory is not written over")
      ;; A file taken out and not yet saved away may come back under its name.
      (clonsol::insert-code-file cart "ting.lisp" "" 1)
      (clonsol:save-cart)
      (clonsol::remove-code-file cart "ting.lisp")
      (is (null (clonsol::code-file-problem cart "ting"))))))
