(in-package #:clonsol-tests)

;;; The console model, driven by typing into it, without a window.

(def-suite console-suite :in clonsol-suite)
(in-suite console-suite)

(defun line-text (runs)
  (apply #'concatenate 'string (mapcar #'first runs)))

(defun console-texts (console)
  (map 'list #'line-text (clonsol::console-lines console)))

(defun type-line (console text)
  "Type TEXT into CONSOLE and press Enter."
  (clonsol::insert-text console text)
  (clonsol::submit-input console))

(defun eval-in-console (text &optional (console (clonsol::make-console)))
  "The scrollback lines after typing TEXT, minus the echoed input."
  (let ((before (length (clonsol::console-lines console))))
    (type-line console text)
    (remove-if (lambda (line) (search "> " line))
               (nthcdr before (console-texts console)))))

(defmacro with-quiet-console (&body body)
  `(let ((clonsol::*ui* nil)
         (clonsol::*platform* nil))
     ,@body))

(defmacro with-fake-clipboard ((text) &body body)
  "Run BODY with a fake system clipboard holding the variable TEXT, which
BODY can read to see what was copied."
  `(let* ((clonsol::*clipboard* "")
          (clonsol::*system-clipboard* (cons (lambda () ,text)
                                             (lambda (new) (setf ,text new)))))
     ,@body))

(test pasting-into-the-console
  (let ((outside (format nil "(defun f (x)~C~%~C(* x 2))" #\Return #\Tab))
        (console (clonsol::make-console)))
    (with-fake-clipboard (outside)
      (clonsol::insert-text console "(list ")
      (is (clonsol::console-key console (clonsol::make-key-event :v '(:ctrl))))
      (is (equal (format nil "(list (defun f (x)~%        (* x 2))") (clonsol::console-input console))
          "CRLF becomes a newline, a tab spaces; nothing closes itself")
      (is (= (length (clonsol::console-input console)) (clonsol::console-cursor console))))))

(test ctrl-l-clears-the-console
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (eval-in-console "(+ 1 2)" console)
      (clonsol::insert-text console "(car")
      (is (plusp (length (clonsol::console-lines console))))
      (is (clonsol::console-key console (clonsol::make-key-event :l '(:ctrl))))
      (is (zerop (length (clonsol::console-lines console))))
      (is (equal "(car" (clonsol::console-input console)) "the input stays")
      (is (equal '("A") (eval-in-console " '(a b c))" console)) "and the console goes on"))))

(test book-chapter-3-forms
  (with-quiet-console
    (dolist (case '(("(+ 2 3)" "5")
                    ("(equal 'kirk 'spock)" "NIL")
                    ("(list 'james t 'kirk)" "(JAMES T KIRK)")
                    ("(first (list 'a 'b 'c))" "A")
                    ("'(rest (a b c))" "(REST (A B C))")
                    ("(cons 'a '(b c))" "(A B C)")
                    ("(length \"blåbær\")" "6")
                    ("\"Hei, verden\"" "\"Hei, verden\"")
                    ("(* 2 (+ 3 4))" "14")))
      (destructuring-bind (input expected) case
        (is (equal (list expected) (eval-in-console input)) "~A" input)))))

(test forms-over-several-lines-are-one-form
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (type-line console "(defun dobbel (x)")
      (is (search (format nil "~%  ") (clonsol::console-input console)) "Enter indents")
      (type-line console "(* 2 x))")
      (is (string= "" (clonsol::console-input console)))
      (is (equal '("DOBBEL") (eval-in-console "'dobbel" console)) "a cleared input")
      (is (equal '("8") (eval-in-console "(dobbel 4)" console))))))

(test several-forms-on-one-line
  (with-quiet-console
    (is (equal '("1" "2") (eval-in-console "1 2")))))

(test values-and-no-values
  (with-quiet-console
    (is (equal '("3" "1") (eval-in-console "(floor 7 2)")))
    (is (equal (list (clonsol::msg :no-values)) (eval-in-console "(values)")))))

(test huge-and-circular-values-print-quickly
  (with-quiet-console
    (let ((start (get-internal-real-time))
          (circular (eval-in-console "(let ((x (list 1 2 3))) (setf (cdr (last x)) x) x)"))
          (long (eval-in-console "(make-list 100000 :initial-element 'x)"))
          (deep (eval-in-console "(let ((x nil)) (dotimes (i 1000 x) (setf x (list x))))")))
      (is-in-time (< (- (get-internal-real-time) start) internal-time-units-per-second))
      (is (search "#1=" (first circular)))
      (is (search "..." (car (last long))))
      (is (< (reduce #'+ long :key #'length) 300))
      (is (search "#" (first deep))))))

(test output-appears-in-the-console
  (with-quiet-console
    (is (equal '("hei" "NIL") (eval-in-console "(format t \"hei~%\")")))
    (is (equal '("" "5 " "5") (eval-in-console "(print 5)")))
    (let ((console (clonsol::make-console)))
      (eval-in-console "(defun hilsen () (princ \"hei \") (princ \"du\") 'ferdig)" console)
      (is (equal '("hei du" "FERDIG") (eval-in-console "(hilsen)" console))))))

(test reading-from-the-console
  (with-quiet-console
    (let* ((typed (list "Kari" "(a b c)" "y"))
           (console (clonsol::make-console :line-source (lambda () (pop typed)))))
      (is (equal '("Kari" "\"Kari\"" "NIL")
                 (eval-in-console "(read-line)" console)))
      (is (equal '("(a b c)" "(A B C)") (eval-in-console "(read)" console)))
      (push "Ola" typed)
      (is (equal "Navn? Ola" (first (eval-in-console "(progn (princ \"Navn? \") (read-line))" console)))
          "the answer continues the question's line")
      (is (equal "T" (car (last (eval-in-console "(y-or-n-p \"Fortsette?\")" console)))))
      (is (equal '("NIL" "T") (eval-in-console "(read-line *standard-input* nil nil)" console))
          "no more lines is end of file"))))

(test queued-work-runs-while-read-line-waits
  ;; Item 159: the wait for a typed line runs frames like the frame loop's.
  (as-main-thread ()
    (let* ((console (clonsol::make-console))
           (job (main-thread-job (lambda () (setf (clonsol::console-typed-line console) "svar")))))
      (call-later 5 (lambda () (unless (clonsol::console-typed-line console)
                                 (setf (clonsol::console-typed-line console) :timed-out))))
      (is (equal "svar" (clonsol::wait-for-typed-line console)) "the job ran and gave the line")
      (is (eq t (sb-thread:join-thread job :default :timed-out)) "on the main thread, and returned")
      (is (not (clonsol::console-reading console)) "no longer reading"))))

(test a-closed-window-ends-the-wait-for-a-line
  (as-main-thread ()
    (let ((console (clonsol::make-console)))
      (main-thread-job #'clonsol::request-quit)
      (call-later 5 (lambda () (setf (clonsol::console-typed-line console) :timed-out)))
      (is (null (clonsol::wait-for-typed-line console))))))

(test errors-are-shown-and-the-console-goes-on
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (let ((lines (eval-in-console "(car 5)" console)))
        (is (some (lambda (line) (eql 0 (search "Feil:" line))) lines)))
      (is (equal '("3") (eval-in-console "(+ 1 2)" console)))
      (is (null (eval-in-console "(+ 1" console)) "an open form is not evaluated")
      (is (search "(+ 1" (clonsol::console-input console))))))

(test history
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (type-line console "(+ 1 1)")
      (type-line console "(+ 2 2)")
      (clonsol::insert-text console "(+ 3")
      (clonsol::history-step console -1)
      (is (equal "(+ 2 2)" (clonsol::console-input console)))
      (clonsol::history-step console -1)
      (is (equal "(+ 1 1)" (clonsol::console-input console)))
      (clonsol::history-step console -1)
      (is (equal "(+ 1 1)" (clonsol::console-input console)) "stays at the oldest")
      (clonsol::history-step console 1)
      (clonsol::history-step console 1)
      (is (equal "(+ 3" (clonsol::console-input console)) "back to what was being typed"))))

(test history-steps-past-forms-of-several-lines
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (flet ((key (k) (clonsol::console-key console (clonsol::make-key-event k)))
             (input () (clonsol::console-input console)))
        (type-line console "(+ 1 1)")
        (type-line console (format nil "(defun f (x)~%  (* x 2))"))
        (type-line console "(+ 3 3)")
        (clonsol::insert-text console "(draw")
        (let ((ups (loop repeat 5 do (key :up) collect (input))))
          (is (equal "(+ 3 3)" (first ups)))
          (is (search "defun" (second ups)))
          (is (equal "(+ 1 1)" (third ups)) "Up steps past the defun")
          (is (equal "(+ 1 1)" (fifth ups)) "and stays at the oldest"))
        (let ((downs (loop repeat 5 do (key :down) collect (input))))
          (is (search "defun" (first downs)))
          (is (equal "(+ 3 3)" (second downs)) "Down steps past the defun")
          (is (equal "(draw" (third downs)) "back to what was being typed")
          (is (equal "(draw" (fifth downs))))
        (clonsol::set-input console (format nil "(list 1~%2)") 2)
        (key :down)
        (is (equal (format nil "(list 1~%2)") (input)) "Down moves within the input first")
        (is (= 10 (clonsol::console-cursor console)))))))

(test repl-variables
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (eval-in-console "(+ 40 2)" console)
      (is (equal '("42") (eval-in-console "*" console))))))

(test editing-keys
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (flet ((key (k) (clonsol::console-key console (clonsol::make-key-event k))))
        (clonsol::insert-text console "(lst 1)")
        (key :home)
        (key :right) (key :right)
        (clonsol::insert-text console "i")
        (is (equal "(list 1)" (clonsol::console-input console)))
        (key :end) (key :backspace)
        (is (equal "(list 1" (clonsol::console-input console)))
        (key :home) (key :delete)
        (is (equal "list 1" (clonsol::console-input console)))
        (is (not (clonsol::console-key console (clonsol::make-key-event :s '(:ctrl))))
            "chords are left for others")))))

(test typing-and-enter-keep-their-order
  (with-quiet-console
    (let ((clonsol::*input* (clonsol::make-input))
          (console (clonsol::make-console)))
      (clonsol::input-text clonsol::*input* "(+ 1 2)")
      (clonsol::input-key-down clonsol::*input* :return)
      (clonsol::input-text clonsol::*input* "(+ 3")
      (clonsol::handle-console-keys console)
      (is (equal "3" (car (last (console-texts console)))))
      (is (equal "(+ 3" (clonsol::console-input console))))))

(test typed-norwegian-text-reaches-the-input
  (with-quiet-console
    (let ((clonsol::*input* (clonsol::make-input))
          (console (clonsol::make-console)))
      (clonsol::input-text clonsol::*input* "(list \"blåbær\" 'ærlig 'søt)")
      (clonsol::handle-console-keys console)
      (is (equal '("(\"blåbær\" ÆRLIG SØT)") (progn (clonsol::submit-input console)
                                                    (last (console-texts console))))))))

(test console-package-follows-the-open-cart
  (with-cart-home
    (with-quiet-console
      (let ((console (clonsol::make-console)))
        (is (equal "clonsol-user> " (clonsol::prompt-string console)))
        (eval-in-console "(new-cart \"test-a\")" console)
        (is (equal "cart.test-a> " (clonsol::prompt-string console)))
        (eval-in-console "(defvar *liv* 3)" console)
        (is (boundp (find-symbol "*LIV*" "CART.TEST-A")))))))

(test cart-output-goes-to-the-console
  (with-test-loop
    (let ((clonsol::*console* (clonsol::make-console)))
      (define-test-cart-function update () (format t "tikk~%"))
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 1)
      (is (member "tikk" (console-texts clonsol::*console*) :test #'string=)))))

(test documentation-of-ones-own-function
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (eval-in-console (format nil "(defun gjennomsnitt (x y)~%  \"Returnerer gjennomsnittet (middelverdien) av de to argumentene.\"~%  (/ (+ x y) 2.0))") console)
      (is (equal '("\"Returnerer gjennomsnittet (middelverdien) av de to argumentene.\"")
                 (eval-in-console "(documentation 'gjennomsnitt 'function)" console)))
      (is (search "*print-length*"
                  (string-downcase (format nil "~{~A~}" (eval-in-console "(apropos \"print-length\")" console))))))))

(test time-and-room-write-to-the-console
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (eval-in-console "(defun addup (n) (do ((i 0 (+ i 1)) (sum 0 (+ sum i))) ((> i n) sum)))" console)
      (let ((lines (eval-in-console "(time (addup 1000))" console)))
        (is (find-if (lambda (line) (search "Evaluation took" line)) lines))
        (is (equal "500500" (car (last lines)))))
      (is (find-if (lambda (line) (search "Dynamic space usage" line)) (eval-in-console "(room)" console)))
      (is (find-if (lambda (line) (search "Søppelsamlingen er ferdig" line)) (eval-in-console "(gc)" console))))))

(test describe-shows-a-structure
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (eval-in-console "(defstruct starship (name nil) (speed 0) (condition 'green) (shields 'down))" console)
      (eval-in-console "(setf s1 (make-starship :name \"Enterprise\" :speed 1 :condition 'yellow :shields 'up))" console)
      (let ((text (format nil "~{~A~%~}" (eval-in-console "(describe s1)" console))))
        (is (search "STARSHIP" text))
        (is (search "\"Enterprise\"" text))
        (is (search "YELLOW" text))))))

(test break-shows-the-variables-where-it-stopped
  ;; Chapter 10: under the panel, the console evaluates in the user's own
  ;; innermost call, so PRICE and COMMISSION are the ones BREAK stopped in.
  (with-quiet-console
    (let* ((console (clonsol::make-console))
           (seen '())
           (clonsol::*panel-chooser*
             (lambda (panel)
               (dolist (name '("PRICE" "COMMISSION-RATE" "COMMISSION"))
                 (push (clonsol::eval-in-selected-frame (find-symbol name '#:clonsol-user)) seen))
               (funcall (choose-named 'continue) panel))))
      (eval-in-console (format nil "(defun analyze-profit (price commission-rate)
  (let* ((commission (* price commission-rate))
         (result (cond ((> commission 100) 'rich) ((< commission 100) 'poor))))
    (break \"Verdien av RESULT er ~~S\" result)
    (format t \"~~&Jeg spår at du vil være: ~~S\" result)
    result))") console)
      (let ((lines (eval-in-console "(analyze-profit 2000 0.05)" console)))
        (is (equal '("Jeg spår at du vil være: NIL" "NIL") (last lines 2)) "~S" lines))
      (is (equal '(2000 0.05 100.0) (reverse seen))))))

(test the-first-start-says-welcome
  (let ((first (console-texts (clonsol::make-greeting-console :first-start t)))
        (later (console-texts (clonsol::make-greeting-console))))
    (is (find-if (lambda (line) (search "Velkommen" line)) first))
    (is (notany (lambda (line) (search "Velkommen" line)) later))
    (is (find-if (lambda (line) (search "(help)" line)) later))))

(test the-console-follows-the-cart-after-reset-cart
  (with-quiet-console
    (with-cart-home
      (let ((console (clonsol::make-console)))
        (eval-in-console "(new-cart \"test-a\")" console)
        (eval-in-console "(reset-cart)" console)
        (is (not (null (package-name (clonsol::console-package console))))
            "the console's package is not the deleted one")
        (is (equal '("TRIPPEL") (eval-in-console "(defun trippel (x) (* 3 x))" console)))
        (is (equal '("9") (eval-in-console "(trippel 3)" console)))
        (is (eq (find-package "CART.TEST-A") (symbol-package (find-symbol "TRIPPEL" "CART.TEST-A"))))))))

;;; Files (the book, chapter 9): relative names lead to the user's directory.

(test relative-file-names-lead-to-the-carts-files-directory
  (with-cart-home
    (clonsol:new-cart "bok-ni")
    (with-quiet-console
      (let ((console (clonsol::make-console)))
        (setf (clonsol::console-package console) (clonsol::ensure-cart-package "bok-ni"))
        (eval-in-console "(with-open-file (s \"tømmer.dat\" :direction :output) (print '(eik bjørk) s))"
                         console)
        (is (probe-file (merge-pathnames "files/tømmer.dat" (clonsol::cart-home "bok-ni"))))
        (let ((lines (eval-in-console "(with-open-file (s \"tømmer.dat\") (read s))" console)))
          (is (find "(EIK BJØRK)" lines :test #'search) "~S" lines))))))

(test a-users-file-cannot-replace-the-carts-own
  ;; Item 054: the book's WITH-OPEN-FILE on a name that is one of the cart's
  ;; files used to overwrite it, and the next LOAD-CART failed.
  (with-cart-home
    (clonsol:new-cart "bok-ni")
    (with-quiet-console
      (let ((console (clonsol::make-console))
            (map (clonsol::file-text (merge-pathnames "map.lisp" (clonsol::cart-home "bok-ni")))))
        (setf (clonsol::console-package console) (clonsol::ensure-cart-package "bok-ni"))
        (eval-in-console "(with-open-file (s \"map.lisp\" :direction :output :if-exists :supersede) (print '(1 2 3) s))"
                         console)
        (is (equal map (clonsol::file-text (merge-pathnames "map.lisp" (clonsol::cart-home "bok-ni")))))
        (finishes (clonsol:load-cart "bok-ni"))))))

(test relative-file-names-without-a-cart
  (with-cart-home
    (with-quiet-console
      (eval-in-console "(with-open-file (s \"notat.txt\" :direction :output) (write-line \"hei\" s))")
      (is (probe-file (merge-pathnames "notat.txt" (clonsol::data-directory "files/")))))))

(defun press-tab (console &optional chord)
  (clonsol::console-key console (if chord
                                    (clonsol::make-key-event :space '(:ctrl))
                                    (clonsol::make-key-event :tab))))

(test tab-completes-a-symbol
  (with-quiet-console
    (let ((console (clonsol::make-console)))
      (clonsol::insert-text console "(rectf")
      (is (press-tab console))
      (is (equal "(rectfill" (clonsol::console-input console)) "a unique prefix is completed")
      (is (null (clonsol::console-note console)))
      (clonsol::set-input console "(multiple-value-")
      (press-tab console)
      (is (equal "(multiple-value-" (clonsol::console-input console)) "nothing more they share")
      (is (search "multiple-value-bind" (clonsol::console-hint console)) "the matches are listed")
      (is (search "multiple-value-list" (clonsol::console-hint console)))
      (clonsol::insert-text console "b")
      (is (not (search "multiple-value-list" (or (clonsol::console-hint console) "")))
          "typing takes the list away")
      (clonsol::set-input console "(zqxjkv")
      (press-tab console t)
      (is (equal "(zqxjkv" (clonsol::console-input console)) "no match leaves the input alone")
      (is (search "zqxjkv" (clonsol::console-hint console)) "and says so")
      (clonsol::set-input console "(print \"rectf")
      (press-tab console)
      (is (equal "(print \"rectf" (clonsol::console-input console)) "nothing is completed in a string"))))

;;; What the compiler notes (item 133).

(defun last-line-role (console)
  (second (first (aref (clonsol::console-lines console) (1- (length (clonsol::console-lines console)))))))

(test defining-a-function-again-prints-only-its-name
  ;; SBCL itself keeps quiet when a function typed in is typed in again; it
  ;; warns when the first definition came from a file, as the cart's do.
  (with-cart-home
    (with-quiet-console
      (clonsol:new-cart "test-a")
      (set-code "(in-package #:cart.test-a)
(defun draw () (cls 1))
(defmacro twice (x) `(* 2 ,x))
")
      (clonsol:reload-cart)
      (let ((console (clonsol::make-console)))
        (setf (clonsol::console-package console) (clonsol::cart-package))
        (is (equal '("DRAW") (eval-in-console "(defun draw () (cls 2))" console))
            "no warning about the redefinition")
        (is (equal '("TWICE") (eval-in-console "(defmacro twice (x) `(+ ,x ,x))" console)))))))

(defun redefined-in-the-console-133 () 1)

(test redefining-a-name-of-another-package-still-warns
  (with-quiet-console
    (let ((console (clonsol::make-console)) (clonsol::*cart* nil))
      (is (some (lambda (line) (search "redefining" line))
                (eval-in-console "(defun clonsol-tests::redefined-in-the-console-133 () 1)" console))))))

(test calling-a-function-not-yet-defined-is-one-norwegian-line
  (with-quiet-console
    (let ((console (clonsol::make-console)) (clonsol::*cart* nil))
      (is (equal '("DRAW-133" "draw-133 kaller foo-133, som ikke er definert ennå.")
                 (eval-in-console "(defun draw-133 () (cls 1) (foo-133 3))" console)))
      (is (eq :warning (last-line-role console)) "in the warning colour")
      (is (equal '("DRAW-133") (eval-in-console "(defun draw-133 () (cls 1))" console))
          "and nothing once it calls only what is defined")
      (eval-in-console "(defun twice-133 (x) (* 2 x))" console)
      (is (equal '("USE-133" "use-133 kaller twize-133, som ikke er definert ennå. Mente du twice-133?")
                 (eval-in-console "(defun use-133 () (twize-133 2))" console))
          "with a suggestion when a name is close"))))

(test using-a-variable-not-yet-defined-is-one-norwegian-line
  (with-quiet-console
    (let ((console (clonsol::make-console)) (clonsol::*cart* nil))
      (is (equal '("SCORE-133" "score-133 bruker variabelen *points-133*, som ikke er definert ennå.")
                 (eval-in-console "(defun score-133 () (+ *points-133* 1))" console))))))

(test a-real-warning-is-explained-and-shown
  (with-quiet-console
    (let* ((console (clonsol::make-console)) (clonsol::*cart* nil)
           (lines (eval-in-console "(defun pair-133 () (cons 1))" console)))
      (is (= 3 (length lines)) "~S" lines)
      (is (equal "PAIR-133" (first lines)))
      (is (equal "Kompilatoren ser at pair-133 trolig gir en feil når den kjøres:" (second lines)))
      (is (search "CONS is called with one argument" (third lines)) "SBCL's text after it")
      (is (eq :dim (last-line-role console))))))
