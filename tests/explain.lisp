(in-package #:clonsol-tests)

;;; Norwegian explanations, checked on real errors caught by the panel.

(def-suite explain-suite :in clonsol-suite)
(in-suite explain-suite)

(defun explanation-for (input &key (setup '()) line-source)
  "The explanation the panel would show for the error from typing INPUT,
after typing each of SETUP."
  (with-quiet-console
    (let* ((explanation :no-panel)
           (console (clonsol::make-console :line-source line-source))
           (clonsol::*panel-chooser*
             (lambda (panel)
               (setf explanation (clonsol::condition-explanation
                                  (clonsol::panel-condition panel) (clonsol::panel-frames panel)))
               (funcall (choose-named 'abort) panel))))
      (dolist (line setup) (eval-in-console line console))
      (eval-in-console input console)
      explanation)))

(test undefined-function
  (let ((text (explanation-for "(dobel 3)" :setup '("(defun dobbel (x) (* 2 x))"))))
    (is (search "Funksjonen dobel finnes ikke" text))
    (is (search "Mente du dobbel" text) "suggests the near spelling: ~A" text)))

(test unbound-variable
  (let ((text (explanation-for "(+ poengsum 1)" :setup '("(defvar poengsumm 0)"))))
    (is (search "Variabelen poengsum har ingen verdi" text))
    (is (search "'poengsum" text) "suggests a quote")
    (is (search "poengsumm" text) "and the near spelling")))

(test wrong-number-of-arguments
  (let ((text (explanation-for "(hei 1 2)" :setup '("(defun hei (navn) navn)"))))
    (is (search "hei fikk feil antall argumenter (2)" text) "~A" text)
    (is (search "(navn)" text) "shows the lambda list: ~A" text)))

(test symbol-added-to-a-number
  (let ((text (explanation-for "(+ 'tre 4)")))
    (is (search "Verdien TRE er ikke et tall" text) "~A" text)
    (is (search "symbol er ikke et tall" text))))

(test car-of-a-non-list
  (let ((text (explanation-for "(defun f (x) (first x)) (f 5)")))
    (is (search "virker bare på lister, men fikk 5" text) "~A" text)))

(test other-type-errors
  (is (search "er ikke en tekst" (explanation-for "(string-upcase 42)")))
  (is (search "er ikke en tabell" (explanation-for "(aref '(1 2) 0)"))))

(test division-by-zero
  (is (search "delte på null" (explanation-for "(/ 10 0)"))))

(test reader-errors
  (is (search "parentesene" (explanation-for "(+ 1 2))")))
  (is (search "parentesene" (explanation-for "(read-from-string \"(a b\")"))))

(test stack-exhaustion
  (is (search "Stakken ble full" (explanation-for "(f 1)" :setup '("(defun f (n) (f n))")))))

(test interrupted-code
  (is (search "stoppet midt i arbeidet"
              (clonsol::condition-explanation (make-condition 'clonsol::user-interrupt)))))

(test unknown-conditions-have-no-explanation
  (is (null (clonsol::condition-explanation (make-condition 'simple-error :format-control "x"))))
  (is (null (explanation-for "(error \"mitt eget problem\")"))))

(test the-panel-shows-the-explanation-above-the-original-text
  (with-quiet-console
    (let* ((lines nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf lines (mapcar #'first (clonsol::panel-lines panel)))
                                       (funcall (choose-named 'abort) panel))))
      (eval-in-console "(/ 1 0)")
      (let ((explanation (position-if (lambda (line) (search "delte på null" line)) lines))
            (original (position-if (lambda (line) (search "division" (string-downcase line))) lines)))
        (is (and explanation original (< explanation original)))))))

(test edit-distance
  (is (= 0 (clonsol::edit-distance "abc" "abc")))
  (is (= 1 (clonsol::edit-distance "dobbel" "dobel")))
  (is (= 2 (clonsol::edit-distance "first" "frist")))
  (is (= 3 (clonsol::edit-distance "" "abc"))))

;;; Errors the book leads to (item 042).

(defun book-path (name)
  "/usr/dst/NAME as an error shows it: on Windows, on the current drive."
  (namestring (merge-pathnames (concatenate 'string "/usr/dst/" name))))

(defun disk-full-error ()
  "The stream error a full disk gives, in the operating system's words."
  (make-condition 'sb-int:simple-stream-error
                  :stream nil
                  :format-control "couldn't write: ~A"
                  :format-arguments (list (sb-int:strerror #-win32 sb-posix:enospc #+win32 112))))

(test a-file-from-the-book-that-does-not-exist
  (with-cart-home
    (let ((text (explanation-for "(with-open-file (s \"/usr/dst/tømmer.dat\") (read s))")))
      (is (search (format nil "Filen ~A finnes ikke" (book-path "tømmer.dat")) text) "~A" text)
      (is (search "\"tømmer.dat\"" text) "suggests the name without a directory: ~A" text))))

(test a-file-in-a-directory-that-does-not-exist
  (with-cart-home
    (let ((text (explanation-for
                 "(with-open-file (s \"/usr/dst/tømmer.nydat\" :direction :output) (print 1 s))")))
      (is (search (format nil "Klarte ikke å åpne filen ~A" (book-path "tømmer.nydat")) text)
          "~A" text))))

(test errors-from-the-operating-system
  ;; Item 054: SB-POSIX's errors and a full disk get Norwegian words too.
  (is (search "filen eller mappen finnes ikke"
              (explanation-for "(sb-posix:open \"/finnes/ikke\" sb-posix:o-rdonly)")))
  ;; Windows refuses to open a directory as a file with "Access is denied".
  #-win32
  (is (search "det er en mappe"
              (explanation-for "(with-open-file (s \"/tmp\") (read-line s))")))
  (is (search "disken er full" (clonsol::condition-explanation (disk-full-error))))
  (is (search "systemet svarte"
              (clonsol::condition-explanation (make-condition 'sb-posix:syscall-error :errno 71 :name "x")))))

(test a-file-that-is-not-text
  (with-cart-home
    (let ((path (merge-pathnames "bilde.png" (uiop:getenv "HOME"))))
      (with-open-file (out path :direction :output :element-type '(unsigned-byte 8))
        (write-sequence #(137 80 78 71 255 254 0 200) out))
      (is (search "Filen er ikke tekst"
                  (explanation-for (format nil "(with-open-file (s ~S) (read-line s))" (namestring path))))))))

(test defining-a-name-that-belongs-to-common-lisp
  (let ((text (explanation-for "(defun nth (n x) (car (nthcdr n x)))")))
    (is (search "Navnet nth hører til Common Lisp" text) "~A" text)
    (is (search "min-nth" text))
    (is (search "endrer du Common Lisp for hele clonsol" text) "~A" text))
  (is (= 2 (nth 1 '(1 2 3))) "NTH is still Common Lisp's"))

;;; Item 080: wrong arguments to the API, index errors and end of file.

(defun error-text (thunk)
  "The text of the error THUNK signals."
  (handler-case (progn (funcall thunk) :no-error)
    (error (condition) (princ-to-string condition))))

(test wrong-api-arguments-are-norwegian
  (let ((text (error-text (lambda () (clonsol:btn :jump)))))
    (is (search ":jump er ikke en knapp" text) "~A" text)
    (is (search ":left, :right, :up, :down, :a, :b" text) "the buttons are listed"))
  (is (search "2 er ikke en spiller. Spillerne er 0 og 1" (error-text (lambda () (clonsol:btn :a 2)))))
  (is (search "ikke en spiller" (error-text (lambda () (clonsol:btnp :a 2)))))
  (let ((text (error-text (lambda () (clonsol::note-pitch 'h4)))))
    (is (search "h4 er ikke en note" text) "~A" text)
    (is (search "skriv b4 i stedet for h4" text) "H is written b"))
  (is (search "x4 er ikke en note" (error-text (lambda () (clonsol::note-parts 'x4)))))
  (let ((text (error-text (lambda () (clonsol::waveform-number :sinus)))))
    (is (search ":sinus er ikke en bølgeform" text) "~A" text)
    (is (search ":sine" text) "the waveforms are listed"))
  (let ((text (error-text (lambda () (clonsol::effect-number :wobble)))))
    (is (search ":wobble er ikke en noteeffekt" text) "~A" text)
    (is (search ":vibrato" text) "the effects are listed")))

(test index-errors-name-the-valid-indices
  (dolist (case '(("(aref (vector 1 2 3) 5)" "Indeksen 5" "3 elementer" "fra 0 til 2")
                  ("(elt '(1 2) 5)" "Indeksen 5" "2 elementer" "fra 0 til 1")
                  ("(elt (vector 1 2) 5)" "Indeksen 5" "fra 0 til 1")
                  ("(char \"abc\" 10)" "Indeksen 10" "3 elementer")
                  ("(aref (make-array 3) -1)" "Indeksen -1" "fra 0 til 2")
                  ("(let ((v (make-array 4))) (dotimes (i 5) (setf (aref v i) i)))" "Indeksen 4" "4 elementer" "fra 0 til 3")
                  ("(aref (vector) 0)" "ingen elementer")
                  ("(subseq \"abc\" 5)" "Start 5 passer ikke" "3 elementer")
                  ("(subseq '(1 2) 1 5)" "Start 1 og slutt 5" "fra 0 til 2")
                  ("(nth -1 '(1))" "et heltall som ikke er negativt")
                  ("(parse-integer \"12a\")" "PARSE-INTEGER fant ikke et heltall" ":junk-allowed")))
    (destructuring-bind (input &rest expected) case
      (let ((text (explanation-for input)))
        (is (not (search "er ikke et heltall." text)) "~A: ~A" input text)
        (dolist (part expected)
          (is (search part text) "~A: ~A" input text))))))

(test end-of-file-is-not-a-parenthesis-problem
  (with-cart-home
    (let ((path (merge-pathnames "f.txt" (uiop:getenv "HOME"))))
      (with-open-file (out path :direction :output)
        (format out "en~%to~%"))
      (dolist (input (list (format nil "(with-open-file (s ~S) (loop (print (read-line s))))" (namestring path))
                           (format nil "(with-open-file (s ~S) (read s) (read s) (read s))" (namestring path))))
        (let ((text (explanation-for input)))
          (is (search "ikke mer å lese i filen f.txt" text) "~A: ~A" input text)
          (is (search "(read-line s nil)" text))))
      (is (search "ikke mer å lese i teksten" (explanation-for "(read-from-string \"\")")))
      (dolist (input '("(read-from-string \"(a b\")" "(read-from-string \"\\\"ab\")"))
        (is (search "Sjekk at parentesene" (explanation-for input))
            "inside a form it is still about parentheses: ~A" input)))))

;;; Changing a defstruct while the game runs (backlog item 083).

(test changing-a-defstruct-is-explained
  (with-quiet-console
    (let* ((seen '())
           (console (clonsol::make-console))
           (clonsol::*panel-chooser*
             (lambda (panel)
               (let ((condition (clonsol::panel-condition panel)))
                 (push (list (type-of condition)
                             (clonsol::condition-explanation condition (clonsol::panel-frames panel))
                             (mapcar (lambda (restart) (clonsol::restart-label restart condition))
                                     (clonsol::panel-restarts panel)))
                       seen)
                 (if (typep condition 'clonsol::struct-redefinition)
                     (find 'continue (clonsol::panel-restarts panel) :key #'restart-name)
                     (funcall (choose-named 'abort) panel))))))
      (eval-in-console "(defstruct epletre x)" console)
      (eval-in-console "(defparameter *hage* (list 1 (make-epletre :x 1)))" console)
      (eval-in-console "(defstruct epletre x y)" console)
      (eval-in-console "(epletre-x (second *hage*))" console)
      (destructuring-bind (old redefinition) seen
        (destructuring-bind (type text labels) redefinition
          (is (eq 'simple-error type))
          (is (search "(defstruct epletre ...)" text) "~A" text)
          (is (member "Bruk den nye definisjonen" labels :test #'equal) "~S" labels)
          (is (find-if (lambda (label) (search "ikke velg denne" label)) labels)))
        (destructuring-bind (type text labels) old
          (is (eq 'sb-kernel:layout-invalid type))
          (is (search "Denne epletre ble laget før du endret defstruct-en" text) "~A" text)
          (is (search "Den ligger i *hage*" text) "names the variable: ~A" text)
          (is (not (find (clonsol::msg :restart-restart-game) labels :test #'equal))
              "no cart, so no restart of the game"))))))

(test a-game-whose-defstruct-changed-can-start-again
  ;; A cart's file compiled again does not mark the old values as old (SBCL
  ;; reads the new slot from them anyway), so the panel offers to start the
  ;; game again as soon as the DEFSTRUCT changes.
  (with-cart-home
    (with-quiet-console
      (let* ((offered nil)
             (text nil)
             (console (clonsol::make-console))
             (clonsol::*panel-chooser*
               (lambda (panel)
                 (let ((condition (clonsol::panel-condition panel)))
                   (setf offered (restart-names panel)
                         text (clonsol::condition-explanation condition (clonsol::panel-frames panel)))
                   (funcall (choose-named 'clonsol::restart-game) panel)))))
        (clonsol:new-cart "test-a")
        (set-code "(in-package #:cart.test-a)
(defstruct eple x)
(defvar *eple* (make-eple :x 1))
(defun update () (eple-x *eple*))
")
        (clonsol:reload-cart)
        (clonsol:run-cart)
        (clonsol::frame-step)
        (set-code "(in-package #:cart.test-a)
(defstruct eple x (y 7))
(defvar *eple* (make-eple :x 1))
(defun update () (eple-y *eple*))
")
        (eval-in-console "(reload-cart)" console)
        (is (member 'clonsol::restart-game offered) "~S" offered)
        (is (search "Start spillet helt på nytt" text) "~A" text)
        (clonsol::frame-step)
        (clonsol::frame-step)
        (is (eq :game clonsol::*mode*) "the game runs again")
        (is (eql 7 (funcall (find-symbol "EPLE-Y" "CART.TEST-A") (cart-symbol-value "*EPLE*")))
            "with a new eple")))))

(test an-old-structure-in-a-game-offers-to-start-again
  (with-cart-home
    (with-test-loop
      (let ((offered nil)
            (clonsol::*cart* (clonsol::make-cart :name "test-a")))
        (let ((clonsol::*panel-chooser*
                (lambda (panel)
                  (setf offered (list (type-of (clonsol::panel-condition panel)) (restart-names panel)))
                  (funcall (choose-named 'clonsol::stop-cart) panel))))
          (define-in-test-cart "(defstruct gammel x)")
          (define-in-test-cart "(defparameter *gammel* (make-gammel :x 1))")
          (handler-bind ((error (lambda (c) (declare (ignore c)) (invoke-restart 'continue))))
            (define-in-test-cart "(defstruct gammel x y)"))
          (define-in-test-cart "(defun update () (gammel-x *gammel*))")
          (clonsol::start-game '#:clonsol-test-cart)
          (steps 1)
          (is (member 'clonsol::restart-game (second offered)) "~S" offered))))))

;;; What the compiler notes (item 133).

(test the-compiler-s-warnings-become-notes
  (let ((clonsol::*cart* nil) (*error-output* (make-broadcast-stream)))
    (multiple-value-bind (value notes)
        (clonsol::call-noting-compiler
         (lambda ()
           (with-compilation-unit (:override t)
             (eval '(defun clonsol-user::f-x133 () (clonsol-user::nowhere-x133)))
             7)))
      (is (= 7 value))
      (is (equal '(("f-x133 kaller nowhere-x133, som ikke er definert ennå." nil)) notes)))))

(test a-warning-from-running-code-is-not-a-note
  (let ((clonsol::*cart* nil) (caught nil))
    (handler-bind ((warning (lambda (condition) (setf caught t) (muffle-warning condition))))
      (multiple-value-bind (value notes)
          (clonsol::call-noting-compiler (lambda () (warn "hei") 1))
        (is (= 1 value))
        (is (null notes))))
    (is (eq t caught) "it goes on as before")))
