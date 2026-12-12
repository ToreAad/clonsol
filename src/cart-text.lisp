(in-package #:clonsol.console)

;;; A cart as text (design.md, "Cart format"; item 165 split cart.lisp): its
;;; name, and the files it is written as and read back from. Pure, but for
;;; reading a cart's directory. Saving is in cart-store.lisp, its code in
;;; cart-code.lisp, the commands in cart.lisp.

(defconstant +cart-format+ 1)

;;; Names and places.

(defparameter *cart-name-letters* "abcdefghijklmnopqrstuvwxyzæøå"
  "The letters cart names may have, in Norwegian alphabetical order.")

(defun cart-name-char-p (c)
  "The letters a-z, æ, ø and å, digits and hyphens may be in cart names."
  (or (find c *cart-name-letters*) (digit-char-p c) (char= c #\-)))

(defun valid-cart-name-p (name)
  (and (stringp name) (<= 1 (length name) 40)
       (every #'cart-name-char-p name)
       (find (char name 0) *cart-name-letters*)
       t))

(defun cart-name-sort-key (name)
  "NAME spelled so that STRING< sorts in Norwegian order: æ, ø and å after z."
  (map 'string (lambda (c)
                 (let ((letter (position c "æøå")))
                   (if letter (code-char (+ (char-code #\z) 1 letter)) c)))
       name))

(defun cart-name< (a b)
  (string< (cart-name-sort-key a) (cart-name-sort-key b)))

(defun check-cart-name (designator)
  "The cart name for DESIGNATOR (a string or symbol), checked."
  (let ((name (string-downcase (string designator))))
    (unless (valid-cart-name-p name)
      (cart-error :bad-cart-name name))
    name))

(defun write-data-string (form)
  "FORM printed so READ-DATA-STRING reads it back."
  (with-standard-io-syntax
    (let ((*package* (find-package '#:clonsol.cart-data))
          (*print-case* :downcase)
          (*print-readably* nil)
          (*print-pretty* t)
          (*print-right-margin* 100))
      (prin1-to-string form))))

;;; Rendering the files of a cart as text, and reading them back.

(defun metadata-text (cart)
  (format nil "~A~%" (write-data-string (cart-metadata cart))))

(defun quoted-rows (rows indent)
  "ROWS as quoted strings, one per line, each after INDENT spaces but the first."
  (format nil (format nil "~~{\"~~A\"~~^~~%~A~~}" (make-string indent :initial-element #\Space))
          rows))

(defun sprites-text (cart)
  (format nil "(:sprites~% (:rows (~A)~%  :flags ~A))~%"
          (quoted-rows (sheet-hex-rows (cart-sheet cart)) 9)
          (flags-text (cart-flags cart))))

(defun flags-text (flags)
  "The 256 flag bytes as #(...), sixteen to a line."
  (format nil "#(~{~{~D~^ ~}~^~%           ~})"
          (loop for start from 0 below (length flags) by 16
                collect (coerce (subseq flags start (+ start 16)) 'list))))

(defun map-text (cart)
  (let ((rows (map-hex-rows (cart-tile-map cart))))
    (format nil "(:map~% (:rows (~A)))~%" (quoted-rows rows 9))))

(defun list-text (key items)
  (format nil "(~(~S~)~% (~{~A~^~%  ~}))~%" key (mapcar #'write-data-string items)))

(defun cart-files (cart)
  "Every file of CART as (file . text), in a fixed order."
  (append (list (cons "cart.lisp" (metadata-text cart)))
          (mapcar (lambda (entry) (cons (car entry) (cdr entry))) (cart-code cart))
          (list (cons "sprites.lisp" (sprites-text cart))
                (cons "map.lisp" (map-text cart))
                (cons "sfx.lisp" (list-text :sfx (cart-sfx cart)))
                (cons "music.lisp" (list-text :music (cart-music cart))))
          (when (or (cart-scores cart) (assoc "score.lisp" (cart-saved cart) :test #'string=))
            (list (cons "score.lisp" (list-text :scores (cart-scores cart)))))))

(defun directory-files (directory names)
  "(name . text) for each of NAMES that exists in DIRECTORY."
  (loop for name in names
        for path = (merge-pathnames name directory)
        when (probe-file path) collect (cons name (file-text path))))

(defun standard-file-names (directory)
  "The names of the files that make up the cart in DIRECTORY."
  (let* ((metadata-path (merge-pathnames "cart.lisp" directory))
         (metadata (and (probe-file metadata-path)
                        (read-data-string (file-text metadata-path) "cart.lisp"))))
    (append '("cart.lisp") (code-files metadata)
            '("sprites.lisp" "map.lisp" "sfx.lisp" "music.lisp" "score.lisp"))))

(defun read-cart (name &optional (directory (cart-home name)))
  "Read the cart NAME from DIRECTORY."
  (unless (probe-file (merge-pathnames "cart.lisp" directory))
    (cart-error :no-such-cart name))
  (let* ((files (directory-files directory (standard-file-names directory)))
         (cart (make-cart :name name :directory directory)))
    (read-cart-files cart files)
    (setf (cart-saved cart) files)
    cart))
