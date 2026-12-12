(in-package #:clonsol-tests)

;;; HELP (src/help.lisp; item 165 moved it from console.lisp).

(def-suite help-suite :in clonsol-suite)
(in-suite help-suite)

(test help-explains-in-norwegian
  (let ((text (with-output-to-string (*standard-output*) (clonsol:help))))
    (is (search "Konsollen (F1)" text))
    (is (search "Prøv igjen" text))
    (is (search "(help 'spr)" text) "it says help can take a name")))

(test help-on-a-symbol-is-norwegian
  (let ((text (with-output-to-string (*standard-output*) (clonsol:help 'clonsol:text))))
    (is (search "(text " text) "~A" text)
    (is (search (clonsol::norwegian-description 'clonsol:text) text)))
  (is (equal (with-output-to-string (*standard-output*) (clonsol:help 'clonsol:spr))
             (with-output-to-string (*standard-output*) (clonsol:help :spr)))
      "a keyword names the same symbol")
  (is (search "ingen dokumentasjon"
              (with-output-to-string (*standard-output*) (clonsol:help :zqxjkv)))))

;;; Nothing of the previous cart acts on the next (item 072).

(defun help-text (topic)
  (let ((*package* (find-package '#:clonsol-user)))
    (with-output-to-string (*standard-output*) (clonsol:help topic))))

(test help-with-odd-arguments
  ;; Item 080: a function counts as its name; the rest is explained.
  (is (equal (help-text 'clonsol:text) (help-text #'clonsol:text)))
  (dolist (topic (list 5 '(clonsol:text) "" (lambda (x) x)))
    (let ((text (help-text topic)))
      (is (search "er ikke et navn" text) "~S: ~A" topic text)
      (is (search "(help 'spr)" text))))
  (is (search "Mente du spr" (help-text "sprr")) "a near spelling is suggested"))
