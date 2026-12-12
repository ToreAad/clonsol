(in-package #:clonsol-tests)

;;; The message table and the Norwegian descriptions of the API.

(def-suite messages-suite :in clonsol-suite)
(in-suite messages-suite)

(defun exported-symbols (package)
  (let ((symbols '()))
    (do-external-symbols (symbol package symbols)
      (push symbol symbols))))

(defun symbols-without-description ()
  (loop for package in '(#:clonsol #:clonsol-toolkit)
        append (remove-if #'clonsol::norwegian-description (exported-symbols package))))

(test every-exported-symbol-has-a-norwegian-description
  (is (null (symbols-without-description))
      "Add these to *descriptions* in src/messages.lisp: ~(~{~S~^ ~}~)"
      (symbols-without-description)))

(test a-new-export-without-a-description-is-found
  (let ((symbol (intern "QQQ-NEW-EXPORT" '#:clonsol)))
    (export symbol '#:clonsol)
    (unwind-protect (is (member symbol (symbols-without-description)))
      (unexport symbol '#:clonsol)
      (unintern symbol '#:clonsol))))

(test every-description-belongs-to-an-export
  (loop for (key nil) on clonsol::*descriptions* by #'cddr
        do (is (loop for package in '(#:clonsol #:clonsol-toolkit)
                     thereis (eq :external (nth-value 1 (find-symbol (symbol-name key) package))))
               "~S is described but not exported" key)))

(test only-clonsols-own-symbols-are-described
  (is (null (clonsol::norwegian-description 'car)))
  (is (null (clonsol::norwegian-description 'clonsol::msg)))
  (is (search "Visker ut" (clonsol::norwegian-description 'clonsol:cls))))
