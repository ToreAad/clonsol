(in-package #:clonsol.console)

;;; PPMX (the book, chapter 14, "Lisp Toolkit: PPMX"): the book's own
;;; definition, with its headings taken from the message table.

(defmacro clonsol-toolkit:ppmx (form)
  "Pretty-print the macro expansion of FORM (not evaluated): the first step
and, if it expands further, the final expansion."
  `(let* ((exp1 (macroexpand-1 ',form))
          (exp (macroexpand exp1))
          (*print-circle* nil))
     (cond ((equal exp exp1)
            (format t "~&~A" (msg :ppmx-expansion))
            (pprint exp))
           (t (format t "~&~A" (msg :ppmx-first))
              (pprint exp1)
              (format t "~%~%~A" (msg :ppmx-final))
              (pprint exp)))
     (format t "~%~%")
     (values)))
