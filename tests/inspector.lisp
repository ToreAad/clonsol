(in-package #:clonsol-tests)

(def-suite inspector-suite :in clonsol-suite)
(in-suite inspector-suite)

(defun part-labels (object)
  (mapcar #'first (nth-value 1 (clonsol::inspect-parts object))))

(defun part-value (object label)
  (second (find label (nth-value 1 (clonsol::inspect-parts object)) :key #'first :test #'string=)))

(test walking-a-list-cons-by-cons
  (let ((inspector (clonsol::make-inspector :stack (list (list 'a 'b 'c)))))
    (is (equal '("car" "cdr") (part-labels (clonsol::current-value inspector))))
    (clonsol::inspector-enter inspector 1)
    (is (equal '(b c) (clonsol::current-value inspector)))
    (clonsol::inspector-enter inspector 1)
    (is (equal '(c) (clonsol::current-value inspector)))
    (clonsol::inspector-enter inspector 0)
    (is (eq 'c (clonsol::current-value inspector)))
    (clonsol::inspector-back inspector)
    (clonsol::inspector-back inspector)
    (clonsol::inspector-back inspector)
    (is (equal '(a b c) (clonsol::current-value inspector)))
    (is (not (clonsol::inspector-done inspector)))
    (clonsol::inspector-back inspector)
    (is (clonsol::inspector-done inspector) "back from the first value closes")))

(defvar kat 'pus)

(test a-symbol-shows-value-function-and-property-list
  (setf (get 'kat 'farge) 'svart)
  (is (equal '("navn" "pakke" "verdi" "funksjon" "egenskapsliste") (part-labels 'kat)))
  (is (eq 'pus (part-value 'kat "verdi")))
  (is (equal '(farge svart) (part-value 'kat "egenskapsliste")))
  (is (equal "(ingen funksjon)" (clonsol::short-print (part-value 'kat "funksjon"))))
  (is (eq (fdefinition 'car) (part-value 'car "funksjon")))
  (is (equal "(ingen verdi)" (clonsol::short-print (part-value 'udefinert-symbol-her "verdi")))))

(defstruct punkt x y)

(test other-values
  (let ((table (make-hash-table)))
    (setf (gethash :a table) 1)
    (is (equal '(":A") (part-labels table)))
    (is (= 1 (part-value table ":A"))))
  (is (equal '("0" "1") (part-labels (vector 'x 'y))))
  (is (equal '("0" "1" "2" "3" "4") (part-labels "tekst")))
  (is (eql #\k (part-value "tekst" "2")) "a string's characters are its parts")
  (is (equal '("x" "y") (part-labels (make-punkt :x 1 :y 2))))
  (is (= 2 (part-value (make-punkt :x 1 :y 2) "y")))
  (finishes (clonsol::inspect-parts 42))
  (finishes (clonsol::inspect-parts #'car)))

;;; Norwegian views (backlog item 085).

(defun inspect-title (object)
  (nth-value 0 (clonsol::inspect-parts object)))

(defclass hund () ((navn :initarg :navn) (alder)))

(defun english-title-p (title)
  (search "The object is" title))

(test structures-and-objects-in-norwegian
  (let ((punkt (make-punkt :x 1 :y 2))
        (hund (make-instance 'hund :navn "Fido")))
    (is (equal "En struktur av typen punkt" (inspect-title punkt)))
    (is (equal '("x" "y") (part-labels punkt)))
    (is (equal "Et objekt av klassen hund" (inspect-title hund)))
    (is (equal '("navn" "alder") (part-labels hund)))
    (is (equal "Fido" (part-value hund "navn")))
    (is (equal "(ingen verdi)" (clonsol::short-print (part-value hund "alder"))))
    (let ((inspector (clonsol::make-inspector :stack (list hund))))
      (clonsol::inspector-enter inspector 1)
      (is (eq hund (clonsol::current-value inspector)) "an unbound slot cannot be entered")
      (clonsol::inspector-enter inspector 0)
      (is (equal "Fido" (clonsol::current-value inspector))))))

(test arrays-functions-and-numbers-in-norwegian
  (let ((array (make-array '(2 3) :initial-contents '((1 2 3) (4 5 6)))))
    (is (equal "En tabell med 2 × 3 celler" (inspect-title array)))
    (is (equal '("[0,0]" "[0,1]" "[0,2]" "[1,0]" "[1,1]" "[1,2]") (part-labels array)))
    (is (= 6 (part-value array "[1,2]"))))
  (is (equal "Funksjonen car" (inspect-title #'car)))
  (is (equal '(list) (part-value #'car "argumenter")))
  (let ((closure (let ((n 5)) (lambda () (incf n)))))
    (is (search "uten navn" (inspect-title closure)))
    (is (equal "(ingen argumenter)" (clonsol::short-print (part-value closure "argumenter"))))
    (is (eql 5 (part-value closure "verdi den husker 1")) "the value, not SBCL's value cell"))
  (is (equal "Et heltall" (inspect-title 42)))
  (is (equal "En brøk: 3 delt på 4" (inspect-title 3/4)))
  (is (equal "Et desimaltall" (inspect-title 1.5)))
  (is (equal "Tegnet a (tegnkode 97)" (inspect-title #\a)))
  (is (null (part-labels 42)))
  (dolist (object (list (make-punkt) (make-instance 'hund) (make-array '(2 2)) #'car
                        (lambda (x) x) 7 #\b (find-package :cl) #'print-object (make-condition 'error)))
    (is (not (english-title-p (inspect-title object))) "~S: ~A" object (inspect-title object))))

;;; A list's elements (backlog item 086).

(test a-list-element-by-element
  (let* ((list (loop for i below 30 collect (make-punkt :x i)))
         (inspector (clonsol::make-inspector :stack (list list))))
    (flet ((key (k) (clonsol::inspector-key inspector (clonsol::make-key-event k))))
      (is (equal '("car" "cdr") (mapcar #'first (clonsol::current-parts inspector))) "the book's view first")
      (key :e)
      (is (= 30 (length (clonsol::current-parts inspector))))
      (is (search "En liste med 30 elementer" (nth-value 0 (clonsol::inspector-parts inspector))))
      (clonsol::inspector-enter inspector 29)
      (is (= 29 (punkt-x (clonsol::current-value inspector))) "one step to the thirtieth")
      (clonsol::inspector-back inspector)
      (is (eq :elements (clonsol::inspector-list-view inspector)) "the choice is kept")
      (key :e)
      (is (equal '("car" "cdr") (mapcar #'first (clonsol::current-parts inspector)))))))

(test dotted-and-circular-lists-stay-conses
  (let ((circular (list 1 2 3)))
    (setf (cdr (last circular)) circular)
    (dolist (list (list (cons 1 2) (list* 1 2 3) circular))
      (let ((inspector (clonsol::make-inspector :stack (list list) :list-view :elements)))
        (is (equal '("car" "cdr") (mapcar #'first (clonsol::current-parts inspector))))))))

;;; What the inspector leaves out (backlog item 088).

(defun inspector-texts (inspector &optional columns)
  (mapcar #'first (clonsol::inspector-lines inspector columns)))

(test the-help-and-titles-wrap-and-parts-keep-one-row
  (let* ((inspector (clonsol::make-inspector :stack (list (list 1 "en lang tekst" :x))))
         (lines (clonsol::inspector-lines inspector 40))
         (prose (remove-if #'third lines))
         (help (clonsol::msg :inspect-help)))
    (is (every (lambda (line) (<= (length (first line)) 40)) prose))
    (is (search (format nil "~{~A~^ ~}" (last (mapcar #'first prose)
                                            (length (clonsol::wrap-words help 40))))
                help)
        "the help comes whole, over several lines")
    (is (> (length (clonsol::wrap-words help 40)) 1))
    (is (equal (loop for i below (length (clonsol::current-parts inspector)) collect i)
               (remove nil (mapcar #'third lines)))
        "one row per part")))

(test long-vectors-come-in-pages
  (let* ((vector (make-array 1200 :initial-element 0))
         (inspector (clonsol::make-inspector :stack (list vector))))
    (flet ((key (k) (clonsol::inspector-key inspector (clonsol::make-key-event k))))
      (is (= 500 (length (clonsol::current-parts inspector))))
      (is (member "… og 700 til (PageDown viser de neste)" (inspector-texts inspector) :test #'equal))
      (key :pagedown)
      (is (equal "500" (first (first (clonsol::current-parts inspector)))))
      (key :pagedown)
      (is (= 200 (length (clonsol::current-parts inspector))))
      (is (equal "1199" (first (car (last (clonsol::current-parts inspector))))))
      (is (member "… 1000 før disse (PageUp viser de forrige)" (inspector-texts inspector) :test #'equal))
      (is (not (find-if (lambda (text) (search "til (PageDown" text)) (inspector-texts inspector))))
      (key :pagedown)
      (is (= 1000 (clonsol::inspector-start inspector)) "no page after the last")
      (key :pageup)
      (is (= 500 (clonsol::inspector-start inspector)))
      (clonsol::inspector-enter inspector 0)
      (is (= 0 (clonsol::inspector-start inspector)) "a part starts at its first page"))))

(test big-hash-tables-and-lists-come-in-pages-too
  (let ((table (make-hash-table)))
    (dotimes (i 600) (setf (gethash i table) i))
    (let ((inspector (clonsol::make-inspector :stack (list table))))
      (is (= 500 (length (clonsol::current-parts inspector))))
      (clonsol::inspector-page inspector 1)
      (is (= 100 (length (clonsol::current-parts inspector))))))
  (let ((inspector (clonsol::make-inspector :stack (list (make-list 501 :initial-element 'x))
                                            :list-view :elements)))
    (is (member "… og 1 til (PageDown viser de neste)" (inspector-texts inspector) :test #'equal))))

(test a-long-value-wraps
  (let* ((inspector (clonsol::make-inspector :stack (list (loop for i below 20 collect 'eplekake))))
         (texts (inspector-texts inspector 40)))
    (is (search "(EPLEKAKE" (second texts)))
    (is (search "EPLEKAKE" (third texts)) "the value goes on on the next line")
    (is (<= (length (second texts)) 40))
    (is (search "…" (fourth texts)) "and stops after three lines")))

;;; Changing values from the inspector (backlog item 087).

(defun type-into (inspector letter text)
  "Press LETTER (as SDL sends it: the key, then its text), type TEXT and Enter."
  (flet ((send (event) (clonsol::inspector-key inspector event)))
    (send (clonsol::make-key-event (intern (string-upcase letter) :keyword)))
    (send (clonsol::make-key-event :text-input '() nil letter))
    (loop for char across text
          do (send (clonsol::make-key-event :text-input '() nil (string char))))
    (send (clonsol::make-key-event :return))))

(defun select-part (inspector label)
  (setf (clonsol::inspector-selected inspector)
        (position label (clonsol::current-parts inspector) :key #'first :test #'string=)))

(test setting-parts-from-the-inspector
  (with-quiet-console
    (let* ((punkt (make-punkt :x 1 :y 2))
           (vector (vector 1 2 3))
           (cons (list 'a 'b))
           (inspector (clonsol::make-inspector :stack (list punkt))))
      (select-part inspector "y")
      (type-into inspector "s" "(+ 40 2)")
      (is (= 42 (punkt-y punkt)) "a struct slot")
      (is (= 42 (part-value punkt "y")) "and the view shows it")
      (is (search "y er nå 42" (clonsol::inspector-message inspector)))
      (setf (clonsol::inspector-stack inspector) (list vector))
      (select-part inspector "1")
      (type-into inspector "s" ":to")
      (is (eq :to (aref vector 1)) "a vector element")
      (setf (clonsol::inspector-stack inspector) (list cons))
      (select-part inspector "car")
      (type-into inspector "S" "'z")
      (is (eq 'z (car cons)) "a car, and Shift-S works too")
      (setf (clonsol::inspector-stack inspector) (list 'kat))
      (select-part inspector "verdi")
      (type-into inspector "s" "'mus")
      (is (eq 'mus (symbol-value 'kat)) "a symbol's value")
      (setf kat 'pus)
      (select-part inspector "navn")
      (clonsol::inspector-key inspector (clonsol::make-key-event :s))
      (is (null (clonsol::inspector-input inspector)))
      (is (equal "navn kan ikke endres her." (clonsol::inspector-message inspector))))))

(test evaluating-with-the-inspected-value
  (with-quiet-console
    (let* ((punkt (make-punkt :x 3 :y 4))
           (inspector (clonsol::make-inspector :stack (list (list 1 punkt)))))
      (clonsol::inspector-enter inspector 1)
      (clonsol::inspector-enter inspector 0)
      (is (eq punkt clonsol-toolkit:*inspected*) "going into a part makes it *inspected*")
      (type-into inspector "x" "(list (clonsol-tests::punkt-x clonsol-toolkit:*inspected*) :ok)")
      (is (search "(3 :OK)" (clonsol::inspector-message inspector)) "~A" (clonsol::inspector-message inspector))
      (clonsol::inspector-key inspector (clonsol::make-key-event :i))
      (is (equal '(3 :ok) (clonsol::current-value inspector)) "i opens the result")
      (clonsol::inspector-back inspector)
      (is (eq punkt clonsol-toolkit:*inspected*))
      (type-into inspector "x" "(+ 1")
      (is (equal (clonsol::msg :inspect-unreadable-form) (clonsol::inspector-message inspector)))
      (let ((clonsol::*panel-chooser* (choose-named 'abort)))
        (type-into inspector "x" "(error \"au\")"))
      (is (equal (clonsol::msg :inspect-abandoned) (clonsol::inspector-message inspector))
          "an error opens a panel; aborting it comes back here"))))

(test inspect-sets-inspected
  (with-quiet-console
    (eval-in-console "(inspect '(ost kjeks))")
    (is (equal '("OST" "KJEKS") (mapcar #'symbol-name clonsol-toolkit:*inspected*))
        "kept after the inspector closes")))

(test esc-cancels-typing
  (let ((inspector (clonsol::make-inspector :stack (list (list 1 2)))))
    (clonsol::inspector-key inspector (clonsol::make-key-event :x))
    (clonsol::inspector-key inspector (clonsol::make-key-event :text-input '() nil "q"))
    (is (equal "q" (clonsol::inspector-text inspector)))
    (is (search "Regn ut" (first (car (last (clonsol::inspector-lines inspector))))) "the prompt shows")
    (clonsol::inspector-key inspector (clonsol::make-key-event :escape))
    (is (null (clonsol::inspector-input inspector)))
    (is (not (clonsol::inspector-done inspector)) "Esc while typing does not close")))

(test inspector-keys
  (let ((inspector (clonsol::make-inspector :stack (list (list 1 2)))))
    (flet ((key (k) (clonsol::inspector-key inspector (clonsol::make-key-event k))))
      (key :down)
      (key :return)
      (is (equal '(2) (clonsol::current-value inspector)))
      (key :backspace)
      (key :|1|)
      (is (eql 1 (clonsol::current-value inspector)))
      (key :escape)
      (is (clonsol::inspector-done inspector)))))

(test inspect-in-the-console-without-a-window
  (with-quiet-console
    (let ((lines (eval-in-console "(inspect '(ost kjeks))")))
      (is (some (lambda (line) (search "car = OST" line)) lines))
      (is (some (lambda (line) (search "cdr = (KJEKS)" line)) lines)))))

(test trace-output-is-indented-by-depth
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (eval-in-console "(defun fakultet (n) (if (zerop n) 1 (* n (fakultet (1- n)))))" console)
      (eval-in-console "(trace fakultet)" console)
      (let* ((lines (eval-in-console "(fakultet 2)" console))
             (calls (remove-if-not (lambda (line) (search "FAKULTET" line)) lines))
             (indents (mapcar (lambda (line) (position-if-not (lambda (c) (char= c #\Space)) line))
                              calls)))
        (is (<= 4 (length calls)) "calls and returns: ~S" lines)
        (is (< (first indents) (second indents) (third indents)) "deeper calls are indented more"))
      (eval-in-console "(untrace fakultet)" console))))

(test apropos-and-describe-in-the-console
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (eval-in-console "(defun skilpadde-fart () 3)" console)
      (is (some (lambda (line) (search "SKILPADDE-FART" line))
                (eval-in-console "(apropos \"skilpadde\")" console)))
      (is (some (lambda (line) (search "Lambda-list" line))
                (eval-in-console "(describe 'car)" console))))))

(test argument-hint-while-typing
  (let ((console (clonsol::make-console)))
    (clonsol::insert-text console "(mapcar ")
    (is (search "(mapcar function list &rest more-lists)" (clonsol::console-hint console)))
    (clonsol::set-input console "(list 1 (+ 2 ")
    (is (eql 0 (search "(+ &rest numbers)" (clonsol::console-hint console))))
    (clonsol::set-input console "(list 1 (+ 2 3) ")
    (is (eql 0 (search "(list " (clonsol::console-hint console))) "back in the outer form")
    (clonsol::set-input console "(ikke-en-funksjon ")
    (is (null (clonsol::console-hint console)))
    (clonsol::set-input console "42")
    (is (null (clonsol::console-hint console)))))

(test the-inspector-draws
  (with-surface-ui (:width 500 :height 300)
    (let ((inspector (clonsol::make-inspector :stack (list (make-list 40 :initial-element 'x)))))
      (setf (clonsol::inspector-selected inspector) 1)
      (finishes (clonsol::draw-inspector inspector))
      (is (inked-box (clonsol::color-rgb 0))))))

;;; The inspector's loop is a frame like the frame loop's (item 159).

(test queued-work-runs-while-the-inspector-is-open
  (as-main-thread ()
    (let* ((inspector (clonsol::make-inspector :stack (list (list 1 2 3))))
           (job (main-thread-job (lambda () (setf (clonsol::inspector-done inspector) :job)))))
      (call-later 5 (lambda () (unless (clonsol::inspector-done inspector)
                                 (setf (clonsol::inspector-done inspector) :timed-out))))
      (clonsol::inspector-loop inspector)
      (is (eq :job (clonsol::inspector-done inspector)) "the job ran and closed the inspector")
      (is (eq t (sb-thread:join-thread job :default :timed-out)) "on the main thread, and returned"))))

(test autosave-runs-while-the-inspector-is-open
  (with-cart-home
    (clonsol:new-cart "test-a")
    (setf (cdr (first (clonsol::cart-code clonsol::*cart*))) "(in-package #:cart.test-a) ; changed")
    (setf (clonsol::cart-last-autosave clonsol::*cart*) 0)
    (as-main-thread ()
      (let ((inspector (clonsol::make-inspector :stack (list (list 1 2 3))))
            (autosave (merge-pathnames "main.lisp" (clonsol::autosave-directory "test-a"))))
        ;; Close the inspector once the autosave is there.
        (sb-thread:make-thread (lambda ()
                                 (loop repeat 250 until (probe-file autosave) do (sleep 1/50))
                                 (setf (clonsol::inspector-done inspector) :autosaved)))
        (clonsol::inspector-loop inspector)
        (is (eq :autosaved (clonsol::inspector-done inspector)))
        (is (probe-file autosave))))))
