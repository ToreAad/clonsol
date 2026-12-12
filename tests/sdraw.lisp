(in-package #:clonsol-tests)

;;; SDRAW, SDRAW-LOOP and SCRAWL: the book's examples from chapter 6.

(def-suite sdraw-suite :in clonsol-suite)
(in-suite sdraw-suite)

(defun lines (&rest lines)
  (format nil "~{~A~%~}" lines))

(defun sdraw-text (object)
  (with-output-to-string (*standard-output*)
    (clonsol-toolkit:sdraw object)))

(test the-books-diagrams
  (is (equal (lines "[*|*]--->[*|*]--------->[*|*]--->NIL"
                    " |        |              |"
                    " v        v              v"
                    "ALPHA    [*|*]--->NIL   CHARLIE"
                    "          |"
                    "          v"
                    "         BRAVO")
             (sdraw-text '(alpha (bravo) charlie))))
  (is (equal (lines "[*|*]--->NESER"
                    " |"
                    " v"
                    "[*|*]--->[*|*]--->[*|*]--->NIL"
                    " |        |        |"
                    " v        v        v"
                    "FUGLER   HAR      IKKE")
             (sdraw-text (cons '(fugler har ikke) 'neser))))
  (is (equal (lines "[*|*]--->[*|*]--->[*|*]--->NIL"
                    " |        |        |"
                    " v        v        v"
                    "DE       HAR      NEBB")
             (sdraw-text '(de har nebb))))
  (is (equal (lines "NIL") (sdraw-text nil))))

(test nested-lists-keep-apart
  (let ((text (sdraw-text '((a b) (c d) e))))
    (is (equal (lines "[*|*]------------------>[*|*]------------------>[*|*]--->NIL"
                      " |                       |                       |"
                      " v                       v                       v"
                      "[*|*]--->[*|*]--->NIL   [*|*]--->[*|*]--->NIL   E"
                      " |        |              |        |"
                      " v        v              v        v"
                      "A        B              C        D")
               text)
        "~%~A" text)))

(test big-structures-end-in-etc
  (let ((text (sdraw-text (loop for i below 40 collect i))))
    (is (search "etc." text))
    (is (every (lambda (line) (<= (length line) 79)) (uiop:split-string text :separator '(#\Newline)))))
  (let ((circle (list 1 2)))
    (setf (cdr (last circle)) circle)
    (is (search "etc." (sdraw-text circle)) "a circular list ends")))

(test sdraw-loop-draws-each-result
  (let ((output (with-output-to-string (*standard-output*)
                  (with-input-from-string (*standard-input* "(append '(de) '(har nebb)) (avbryt)")
                    (clonsol-toolkit:sdraw-loop)))))
    (is (search "(AVBRYT) for å avslutte" output))
    (is (search (lines "[*|*]--->[*|*]--->[*|*]--->NIL") output))
    (is (search "Resultat: (DE HAR NEBB)" output))))

(test scrawl-takes-car-and-cdr
  (let ((output (with-output-to-string (*standard-output*)
                  (with-input-from-string (*standard-input* (lines "d" "a" "a" "a" "b" "s" "q"))
                    (clonsol-toolkit:scrawl '(alpha (bravo) charlie))))))
    (is (search (lines "[*|*]--->NIL" " |" " v" "BRAVO") output) "D then A gives (BRAVO)")
    (is (search (lines "BRAVO" "SCRAWL> ") output) "A again gives BRAVO")
    (is (search "BRAVO er ikke en cons-celle" output) "then nothing below it")))

(test the-console-draws-boxes-and-arrows
  (with-surface-ui (:width 640 :height 300)
    (let* ((console (clonsol::make-console))
           (clonsol::*console* console))
      (with-quiet-console
        (eval-in-console "(sdraw '(alpha (bravo) charlie))" console))
      (let ((texts (console-texts console)))
        (is (find "ALPHA    [*|*]--->NIL   CHARLIE" texts :test #'string=) "~S" texts))
      (is (some #'clonsol::diagram-line-p (coerce (clonsol::console-lines console) 'list)))
      (finishes (clonsol::draw-console console))
      (is (inked-box)))))
