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

;;; MSG looks texts up in a table made from *MESSAGES*.

(test msg-formats-its-text
  (is (string= "clonsol 1.2" (clonsol::msg :welcome-title "1.2")))
  (is (string= "; ingen verdier" (clonsol::msg :no-values)))
  (is (string= "[no-such-message]" (clonsol::msg :no-such-message))))

(test a-plain-text-is-a-new-string-each-time
  (let ((text (clonsol::msg :no-values)))
    (is (not (eq text (clonsol::msg :no-values))) "so changing one changes no other")
    (is (not (eq text (getf clonsol::*messages* :no-values))) "and not the table")))

(test msg-follows-the-message-table
  (let ((clonsol::*messages* '(:greeting "hei ~A" :tilde "100 ~~" :greeting "never")))
    (is (string= "hei du" (clonsol::msg :greeting "du")) "the first text of a key, as GETF")
    (is (string= "100 ~" (clonsol::msg :tilde)) "a directive is formatted without arguments too")
    (is (string= "[no-values]" (clonsol::msg :no-values))))
  (is (string= "; ingen verdier" (clonsol::msg :no-values)) "and the table of before is back"))
