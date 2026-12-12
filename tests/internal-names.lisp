(in-package #:clonsol-tests)

;;; Clonsol's layer packages (src/package.lisp) and the internal names made
;;; readable as CLONSOL::NAME (src/internal-names.lisp); backlog item 111.

(require :sb-introspect)

(def-suite internal-names-suite :in clonsol-suite)
(in-suite internal-names-suite)

(defun layer-packages ()
  (mapcar #'find-package clonsol::*layer-packages*))

(test each-layer-uses-only-the-ones-below
  (loop for (package . higher) on (layer-packages)
        do (dolist (other higher)
             (is (not (member other (package-use-list package)))
                 "~A uses ~A, a later layer" (package-name package) (package-name other)))))

(test internal-names-are-readable-from-clonsol
  (dolist (package (layer-packages))
    (do-symbols (symbol package)
      (when (and (eq (symbol-package symbol) package) (fboundp symbol))
        (let ((seen (find-symbol (symbol-name symbol) '#:clonsol)))
          (unless (eq seen symbol)
            (is (eq seen symbol) "CLONSOL::~A is not ~S" (symbol-name symbol) symbol)))))))

(test carts-see-only-the-api
  (let ((externals '()))
    (do-external-symbols (symbol '#:clonsol) (push symbol externals))
    (is (every (lambda (symbol) (eq (symbol-package symbol) (find-package '#:clonsol))) externals)
        "CLONSOL exports nothing of its layers")
    (is (null (find-symbol "TEXT-LINES" (clonsol::ensure-cart-package "test-layers"))) "an internal helper")
    (delete-package (clonsol::ensure-cart-package "test-layers"))))

(defun definition-files (symbol types)
  (remove-duplicates
   (loop for type in types
         append (loop for source in (ignore-errors (sb-introspect:find-definition-sources-by-name symbol type))
                      for path = (sb-introspect:definition-source-pathname source)
                      when (and path (search "/src/" (namestring path)))
                        collect (namestring path)))
   :test #'equal))

(test no-name-is-defined-in-two-files
  ;; The accident the layers guard against between layers, checked within
  ;; them: a second DEFUN of a name silently replaces the first.
  (let ((twice '()))
    (dolist (package (cons (find-package '#:clonsol) (layer-packages)))
      (do-symbols (symbol package)
        (when (eq (symbol-package symbol) package)
          (dolist (kind '((:function :macro :generic-function) (:variable :constant)
                          (:structure :class :condition :type)))
            (let ((files (definition-files symbol kind)))
              (when (rest files)
                (push (list symbol (mapcar #'pathname-name files)) twice)))))))
    (is (null twice) "~{~&  ~{~S in ~{~A~^, ~}~}~}" twice)))

(test no-layer-uses-a-name-a-lower-layer-forgot-to-export
  ;; A later file that names a lower layer's function or variable, which
  ;; that layer does not export, reads a new symbol of its own: an
  ;; undefined function at run time. Add the name to the lower layer's
  ;; :EXPORT in src/package.lisp.
  (let ((missing '()))
    (loop for (package . lower) on (reverse (layer-packages))
          do (do-symbols (symbol package)
               (when (and (eq (symbol-package symbol) package)
                          (not (fboundp symbol)) (not (boundp symbol)) (not (find-class symbol nil)))
                 (dolist (other lower)
                   (let ((theirs (find-symbol (symbol-name symbol) other)))
                     (when (and theirs (eq (symbol-package theirs) other)
                                (or (fboundp theirs) (boundp theirs)))
                       (push (list (symbol-name symbol) (package-name package) (package-name other))
                             missing)))))))
    (is (null missing) "~{~&  ~{~(~A~) in ~A: export it from ~A~}~}" missing)))
