(in-package #:clonsol)

;;; Every internal name, readable as CLONSOL::NAME (backlog item 111). The
;;; code lives in layer packages (CLONSOL.RUNTIME to CLONSOL.APP, in
;;; package.lisp); for Slynk, spectacl, the tests and the browser's boot
;;; file, each name present in one of them is imported into CLONSOL too,
;;; internal there, so carts, which use CLONSOL, still see only its
;;; exported API. Loaded last. Where two layers each have their own symbol
;;; of a name (a local variable, say), the lower layer's is the one CLONSOL
;;; gets.

(defparameter *layer-packages*
  '(#:clonsol.runtime #:clonsol.console #:clonsol.shell #:clonsol.editors #:clonsol.app)
  "Clonsol's own packages, lowest first.")

(defun import-internal-names ()
  "Import into CLONSOL every symbol of the layer packages whose name it does
not already have; return how many."
  (loop for name in *layer-packages*
        for package = (find-package name)
        when package
          sum (import-own-symbols package)))

(defun import-own-symbols (package)
  "Import into CLONSOL every symbol PACKAGE owns whose name CLONSOL does not
already have; return how many."
  (let ((count 0))
    (do-symbols (symbol package count)
      (when (and (eq (symbol-package symbol) package)
                 (not (find-symbol (symbol-name symbol) '#:clonsol)))
        (import (list symbol) '#:clonsol)
        (incf count)))))

(import-internal-names)
