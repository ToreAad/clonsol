(in-package #:clonsol-tests)

;;; The restart panel, with a test hook choosing the restart.

(def-suite debugger-suite :in clonsol-suite)
(in-suite debugger-suite)

(defun restart-names (panel)
  (mapcar #'restart-name (clonsol::panel-restarts panel)))

(defun choose-named (name)
  "A panel chooser that picks the restart called NAME."
  (lambda (panel) (find name (clonsol::panel-restarts panel) :key #'restart-name)))

(test every-callback-offers-the-cart-restarts
  (dolist (callback '("INIT" "UPDATE" "DRAW"))
    (with-test-loop
      (let* ((offered nil)
             (clonsol::*panel-chooser* (lambda (panel)
                                         (setf offered (restart-names panel))
                                         (funcall (choose-named 'clonsol::stop-cart) panel))))
        (setf (fdefinition (intern callback '#:clonsol-test-cart))
              (lambda () (error "boom in ~A" callback)))
        (clonsol::start-game '#:clonsol-test-cart)
        (steps 1)
        (dolist (name '(clonsol:retry clonsol:skip-frame clonsol::stop-cart))
          (is (member name offered) "~A offers ~A" callback name))
        (is (eq :idle clonsol::*mode*) "stop-cart stopped it")))))

(test the-conditions-own-restarts-are-offered
  (with-test-loop
    (let* ((offered nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf offered (restart-names panel))
                                       (find 'continue (clonsol::panel-restarts panel)
                                             :key #'restart-name))))
      (define-test-cart-function update () (cerror "Fortsett likevel" "et lite problem"))
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 1)
      (is (member 'continue offered))
      (is (eq :game clonsol::*mode*) "continue went on with the game"))))

(test fixing-the-code-and-retrying-continues-the-game
  ;; The draw function calls a function that does not exist yet; the panel
  ;; opens, the function is defined, and retry carries on with the same state.
  (with-test-loop
    (let* ((count 0)
           (missing (intern "TEGN-SPILLER" '#:clonsol-test-cart))
           (panels 0)
           (clonsol::*panel-chooser*
             (lambda (panel)
               (incf panels)
               (is (search "TEGN-SPILLER" (princ-to-string (clonsol::panel-condition panel))))
               (setf (fdefinition missing) (lambda () (clonsol:pset 1 1 9)))
               (funcall (choose-named 'clonsol:retry) panel))))
      (fmakunbound missing)
      (define-test-cart-function update () (incf count))
      (setf (fdefinition (intern "DRAW" '#:clonsol-test-cart))
            (lambda () (funcall missing)))
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 3)
      (is (= 1 panels))
      (is (= 3 count) "update ran once per frame, the state kept")
      (is (= 9 (clonsol:pget 1 1)))
      (is (eq :game clonsol::*mode*)))))

(test skipping-a-frame
  (with-test-loop
    (let ((draws 0)
          (fail t)
          (clonsol::*panel-chooser* (choose-named 'clonsol:skip-frame)))
      (define-test-cart-function update () (when fail (setf fail nil) (error "en gang")))
      (define-test-cart-function draw () (incf draws))
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 2)
      (is (= 1 draws) "the failing frame was not drawn")
      (is (eq :game clonsol::*mode*)))))

(test handler-case-in-user-code-still-works
  (with-test-loop
    (let ((clonsol::*panel-chooser* (lambda (panel) (declare (ignore panel)) (error "no panel expected")))
          (caught nil))
      (define-test-cart-function update ()
        (handler-case (error "handled") (error () (setf caught t))))
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 1)
      (is (eq t caught)))))

(test console-errors-offer-retry-and-abort
  (with-quiet-console
    (let* ((offered nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf offered (restart-names panel))
                                       (funcall (choose-named 'abort) panel)))
           (console (clonsol::make-console)))
      (is (equal '("1") (eval-in-console "1 (car 5) 3" console)) "abort gives up the rest")
      (is (member 'clonsol:retry offered))
      (is (eq 'abort (car (last offered))) "nothing beyond clonsol's own abort"))))

(test use-value-reads-its-value-from-the-console
  (with-quiet-console
    (let* ((typed (list "42"))
           (console (clonsol::make-console :line-source (lambda () (pop typed))))
           (clonsol::*panel-chooser* (choose-named 'use-value)))
      (is (equal "43" (car (last (eval-in-console "(1+ udefinert-variabel)" console))))))))

(test nested-panels
  (with-quiet-console
    (let* ((console (clonsol::make-console))
           (levels '())
           (clonsol::*panel-chooser*
             (lambda (panel)
               (push (clonsol::panel-level panel) levels)
               (if (= 1 (clonsol::panel-level panel))
                   (progn
                     (is (search "[1] " (clonsol::prompt-string console)))
                     (eval-in-console "(car 'inni)" console)
                     (funcall (choose-named 'abort) panel))
                   (funcall (choose-named 'abort) panel)))))
      (eval-in-console "(car 'ute)" console)
      (is (equal '(1 2) (reverse levels)))
      (is (search "clonsol-user> " (clonsol::prompt-string console)))
      (is (= 0 clonsol::*debug-level*)))))

(test too-deep-falls-back-to-text
  (with-quiet-console
    (let* ((console (clonsol::make-console))
           (clonsol::*max-debug-level* 1)
           (clonsol::*panel-chooser*
             (lambda (panel)
               (eval-in-console "(car 'inni)" console)
               (funcall (choose-named 'abort) panel))))
      (eval-in-console "(car 'ute)" console)
      (is (some (lambda (line) (search "INNI" line)) (console-texts console))
          "the inner error was shown as text"))))

(test break-opens-the-panel-with-continue
  (with-quiet-console
    (let ((clonsol::*panel-chooser* (choose-named 'continue)))
      (is (equal '("NIL" "2") (eval-in-console "(break \"pause\") 2"))))))

(test the-backtrace-shows-where-it-happened
  (with-test-loop
    (let* ((frames nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf frames (clonsol::panel-frames panel))
                                       (funcall (choose-named 'clonsol::stop-cart) panel))))
      (eval `(defun ,(intern "DRAW" '#:clonsol-test-cart) () (let ((liv 3)) (car liv))))
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 1)
      (is (plusp (length frames)))
      (is (<= (length frames) clonsol::*panel-frames*))
      (is (some (lambda (frame) (search "DRAW" (clonsol::frame-info-name frame))) frames)))))

(defun test-frames ()
  (list (clonsol::make-frame-info :name "CART.PONG::DRAW" :args '() :locals '((liv . 3) (navn . "Kari"))
                                  :call (intern "DRAW" '#:clonsol-test-cart))
        (clonsol::make-frame-info :name "CLONSOL::CALL-CART" :args '("DRAW") :locals '()
                                  :call 'clonsol::call-cart)))

(defmacro with-test-panel ((panel) &body body)
  "Run BODY with PANEL made for an error, inside the error's dynamic extent,
where its restarts are still alive (SBCL allocates them on the stack)."
  `(restart-case
       (handler-bind ((error (lambda (condition)
                               (let ((,panel (clonsol::make-panel
                                              :condition condition
                                              :restarts (compute-restarts condition)
                                              :frames (test-frames))))
                                 ,@body
                                 (invoke-restart 'abort)))))
         (error "test"))
     (clonsol:retry () nil)
     (abort () nil)))

;;; Runaway code (item 012).

(test recursion-without-a-base-case-in-the-console
  (with-quiet-console
    (let* ((condition nil)
           (offered nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf condition (clonsol::panel-condition panel)
                                             offered (restart-names panel))
                                       (funcall (choose-named 'abort) panel)))
           (console (clonsol::make-console)))
      (eval-in-console "(defun f (n) (f n))" console)
      (eval-in-console "(f 1)" console)
      (is (typep condition 'storage-condition))
      (is (member 'abort offered))
      (is (equal '("3") (eval-in-console "(+ 1 2)" console)) "the console goes on")
      (eval-in-console "(f 2)" console)
      (is (typep condition 'storage-condition) "and it can happen again"))))

(test recursion-without-a-base-case-in-a-cart
  (with-test-loop
    (let* ((condition nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf condition (clonsol::panel-condition panel))
                                       (funcall (choose-named 'clonsol::stop-cart) panel))))
      (eval `(defun ,(intern "DYKK" '#:clonsol-test-cart) (n)
               (declare (optimize (debug 3)))
               (1+ (,(intern "DYKK" '#:clonsol-test-cart) n))))
      (eval `(defun ,(intern "DRAW" '#:clonsol-test-cart) ()
               (,(intern "DYKK" '#:clonsol-test-cart) 0)))
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 1)
      (is (typep condition 'storage-condition))
      (is (eq :idle clonsol::*mode*)))))

(defmacro with-fast-watchdog ((&key (check '(constantly t))) &body body)
  "Run BODY with a watchdog that interrupts after 0.2 s and a CHECK for Esc."
  `(let ((old-delay clonsol::*watchdog-delay*)
         (old-interval clonsol::*watchdog-interval*)
         (old-check clonsol::*interrupt-check*))
     (setf clonsol::*watchdog-delay* 1/5
           clonsol::*watchdog-interval* 1/20
           clonsol::*interrupt-check* ,check)
     (clonsol::start-watchdog)
     (unwind-protect (progn ,@body)
       (clonsol::stop-watchdog)
       (setf clonsol::*watchdog-delay* old-delay
             clonsol::*watchdog-interval* old-interval
             clonsol::*interrupt-check* old-check))))

(test esc-stops-an-endless-loop-in-the-console
  (with-quiet-console
    (let* ((condition nil)
           (offered nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf condition (clonsol::panel-condition panel)
                                             offered (restart-names panel))
                                       (funcall (choose-named 'abort) panel)))
           (console (clonsol::make-console)))
      (with-fast-watchdog ()
        (eval-in-console "(loop)" console))
      (is (typep condition 'clonsol::user-interrupt))
      (is (member 'continue offered))
      (is (equal '("3") (eval-in-console "(+ 1 2)" console))))))

(test continue-after-an-interrupt-goes-on-running
  (with-quiet-console
    (let* ((panels 0)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (incf panels)
                                       (funcall (choose-named (if (= panels 1) 'continue 'abort))
                                                panel)))
           (console (clonsol::make-console)))
      (eval-in-console "(defvar *runder* 0)" console)
      (with-fast-watchdog ()
        (eval-in-console "(loop (incf *runder*))" console))
      (is (= 2 panels) "continued after the first interrupt, aborted at the second"))))

(test the-watchdog-leaves-a-beating-thread-alone
  (with-quiet-console
    (let ((clonsol::*panel-chooser* (lambda (panel) (declare (ignore panel)) (error "no panel expected"))))
      (with-fast-watchdog ()
        (dotimes (i 10)
          (clonsol::beat)
          (sleep 0.05)))
      (pass))))

(test asking-for-too-much-memory
  (with-quiet-console
    (let* ((condition nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf condition (clonsol::panel-condition panel))
                                       (funcall (choose-named 'abort) panel)))
           (console (clonsol::make-console)))
      (eval-in-console "(length (make-array (expt 10 11) :element-type 'double-float))" console)
      (is (typep condition 'storage-condition) "got ~A" (type-of condition))
      (is (equal '("3") (eval-in-console "(+ 1 2)" console))))))

(test the-books-debugger-exercise
  ;; Chapter 8: FACT breaks at zero; in the panel we look at N in the call
  ;; (FACT 2) and return 10 from it, so (fact 5) gives 5 * 4 * 3 * 10 = 600.
  ;; (The book lists under each call form the variables of the call making it.)
  (with-quiet-console
    (eval-in-console "(defun fact (n) (cond ((zerop n) (break \"N is zero.\")) (t (* n (fact (- n 1))))))")
    (let* ((seen nil)
           (clonsol::*panel-chooser*
             (lambda (panel)
               (let ((index (position-if (lambda (frame)
                                           (and (search "FACT" (clonsol::frame-info-name frame))
                                                (equal '(2) (clonsol::frame-info-args frame))))
                                         (clonsol::panel-frames panel))))
                 (setf (clonsol::panel-selected panel) (+ (clonsol::panel-restart-count panel) index))
                 (push (clonsol::eval-in-selected-frame (find-symbol "N" '#:clonsol-user)) seen)
                 (clonsol-toolkit:return-from-frame 10)))))
      (is (equal '("600") (eval-in-console "(fact 5)")))
      (is (equal '(2) seen) "N in the selected call is 2"))))

;;; Running a call again (backlog item 082).

(defun define-in-test-cart (text &optional (policy clonsol::*cart-policy*))
  "Compile the definition in TEXT into the test cart package with POLICY."
  (let ((*package* (find-package '#:clonsol-test-cart))
        (sb-ext:*evaluator-mode* :compile))
    (with-compilation-unit (:policy policy :override t)
      (eval (read-from-string text)))))

(defun test-cart-symbol (name)
  (intern name '#:clonsol-test-cart))

(defun select-frame-named (panel name)
  "Select the innermost frame in PANEL whose name contains NAME; return its index."
  (let ((index (position-if (lambda (frame) (search name (clonsol::frame-info-name frame)))
                            (clonsol::panel-frames panel))))
    (when index
      (unless (member index (clonsol::shown-frame-indices panel))
        (setf (clonsol::panel-all-frames panel) t))  ; clonsol's own calls are folded away
      (setf (clonsol::panel-selected panel) (clonsol::item-index panel (list :frame index))))
    index))

(test running-a-fixed-call-again
  ;; HALV fails on an odd number; the panel fixes it and runs the call
  ;; (HALV 3) again: UPDATE gets the new value and carries on from there.
  (with-test-loop
    (let* ((panels 0)
           (clonsol::*panel-chooser*
             (lambda (panel)
               (incf panels)
               (define-in-test-cart "(defun halv (n) (/ n 2))")
               (is (select-frame-named panel "HALV"))
               (is (null (clonsol::frame-restart-problem (clonsol::panel-target-frame panel))))
               (clonsol::restart-selected-call panel)
               (or (clonsol::panel-choice panel)
                   (funcall (choose-named 'clonsol::stop-cart) panel)))))
      (define-in-test-cart "(defparameter *spor* '())")
      (define-in-test-cart "(defun halv (n) (if (oddp n) (error \"oddetall ~A\" n) (/ n 2)))")
      (define-in-test-cart "(defun update () (push :foer *spor*) (push (halv 3) *spor*) (push :etter *spor*))")
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 1)
      (is (= 1 panels))
      (is (equal '(:etter 3/2 :foer) (symbol-value (test-cart-symbol "*SPOR*")))
          "the rest of UPDATE ran once, with the new value")
      (is (eq :game clonsol::*mode*)))))

(test calls-that-cannot-run-again-say-why
  (with-test-loop
    (let* ((notes '())
           (clonsol::*panel-chooser*
             (lambda (panel)
               (dolist (name '("RASK" "CALL-CART"))
                 (setf (clonsol::panel-note panel) nil)
                 (is (select-frame-named panel name) "~A is on the stack" name)
                 (clonsol::restart-selected-call panel)
                 (is (null (clonsol::panel-choice panel)) "nothing chosen for ~A" name)
                 (push (clonsol::panel-note panel) notes))
               (clonsol::panel-lines panel)
               (funcall (choose-named 'clonsol::stop-cart) panel))))
      ;; Compiled with (debug 0), RASK keeps neither its arguments nor a way back into it.
      (define-in-test-cart "(defun rask (n) (let ((m (* n 2))) (when (plusp m) (cerror \"c\" \"feil ~A\" m)) m))"
                           '(optimize (debug 0)))
      (define-in-test-cart "(defun update () (+ 1 (rask 3)))")
      (clonsol::start-game '#:clonsol-test-cart)
      (steps 1)
      (is (equal (list (clonsol::msg :cannot-restart-system-frame) (clonsol::msg :cannot-restart-frame))
                 notes))
      (is (eq :idle clonsol::*mode*)))))

(test restart-frame-from-the-console
  ;; As the book's FACT exercise, but the panel fixes LITEN and runs (LITEN 2) again.
  (with-quiet-console
    (eval-in-console "(defun liten (n) (if (< n 3) (error \"for liten\") n))")
    (eval-in-console "(defun to-liten (n) (list (liten n) :ferdig))")
    (let ((clonsol::*panel-chooser*
            (lambda (panel)
              (eval-in-console "(defun liten (n) (* n 10))")
              (select-frame-named panel "LITEN")
              (clonsol-toolkit:restart-frame))))
      (is (equal '("(20 :FERDIG)") (eval-in-console "(to-liten 2)"))))))

(test restart-frame-needs-a-panel
  (let ((clonsol::*panel* nil))
    (signals error (clonsol-toolkit:restart-frame))))

;;; Inspecting locals from the panel (backlog item 084).

(defmacro capturing-inspections ((values) &body body)
  "Run BODY with INSPECT-VALUE recording what it is given in VALUES instead of showing it."
  `(let ((,values '()))
     (sb-int:encapsulate 'clonsol::inspect-value 'capture
                         (lambda (function object &rest rest)
                           (declare (ignore function rest))
                           (push object ,values)
                           (values)))
     (unwind-protect (progn ,@body)
       (sb-int:unencapsulate 'clonsol::inspect-value 'capture))))

(test enter-on-a-local-inspects-it
  (with-test-panel (panel)
    (capturing-inspections (seen)
      (flet ((key (k) (clonsol::panel-key panel (clonsol::make-key-event k))))
        (setf (clonsol::panel-selected panel) (clonsol::item-index panel '(:frame 0)))
        (key :return)
        (is (equal '(:local 0 0) (clonsol::panel-item panel (1+ (clonsol::panel-selected panel))))
            "the locals are items after their frame")
        (key :down)
        (is (eq (first (clonsol::panel-frames panel)) (clonsol::selected-frame panel))
            "a selected local selects its frame for the console")
        (key :return)
        (key :down)
        (key :return)
        (is (equal '("Kari" 3) seen))
        (is (null (clonsol::panel-choice panel)))))))

(test locals-are-rows-for-the-mouse
  (with-surface-ui (:width 640 :height 900)
    (let ((clonsol::*console* (clonsol::make-console)))
      (with-test-panel (panel)
        (setf (clonsol::panel-restarts panel) (subseq (clonsol::panel-restarts panel) 0 2)
              (clonsol::panel-expanded panel) '(0))
        (clonsol::draw-panel-screen panel)
        (is (find '(:local 0 1) (clonsol::panel-rows panel) :key #'third :test #'equal))))))

(test a-value-that-is-gone-says-so
  (with-test-panel (panel)
    (capturing-inspections (seen)
      (setf (clonsol::panel-frames panel)
            (list (clonsol::make-frame-info :name "F" :args '()
                                            :locals (list (cons 'borte clonsol::*unavailable-value*))))
            (clonsol::panel-expanded panel) '(0))
      (let ((index (clonsol::item-index panel '(:local 0 0))))
        (is (search "(ikke tilgjengelig)" (first (find '(:local 0 0) (clonsol::panel-lines panel)
                                                       :key #'third :test #'equal))))
        (clonsol::activate-item panel index)
        (is (null seen))
        (is (equal (clonsol::msg :local-unavailable) (clonsol::panel-note panel)))))))

(test more-locals-than-shown
  (with-test-panel (panel)
    (setf (clonsol::panel-frames panel)
          (list (clonsol::make-frame-info :name "F" :args '()
                                          :locals (loop for i below 15 collect (cons i i))))
          (clonsol::panel-expanded panel) '(0))
    (is (= (+ (clonsol::panel-restart-count panel) 1 clonsol::*panel-locals*)
           (clonsol::panel-items panel)))
    (is (find "      … og 3 til" (clonsol::panel-lines panel) :key #'first :test #'equal))))

(test inspecting-a-local-of-a-real-error
  (with-test-loop
    (capturing-inspections (seen)
      (let ((clonsol::*panel-chooser*
              (lambda (panel)
                (let ((frame (select-frame-named panel "TELL-EPLER")))
                  (clonsol::activate-item panel (clonsol::panel-selected panel))
                  (let ((local (position 'kurv (clonsol::frame-info-locals (nth frame (clonsol::panel-frames panel)))
                                         :key (lambda (local) (symbol-name (car local)))
                                         :test #'string=)))
                    (is (integerp local) "the local is shown")
                    (clonsol::activate-item panel (clonsol::item-index panel (list :local frame local)))
                    (is (null (clonsol::panel-note panel)) "~A ~S" (clonsol::panel-note panel)
                        (clonsol::frame-info-locals (nth frame (clonsol::panel-frames panel))))))
                (funcall (choose-named 'clonsol::stop-cart) panel))))
        (define-in-test-cart "(defun tell-epler (kurv) (let ((n (length kurv))) (when (> n 2) (error \"for mange\")) n))")
        (define-in-test-cart "(defun update () (tell-epler (list 1 2 3)))")
        (clonsol::start-game '#:clonsol-test-cart)
        (steps 1)
        (is (equal '((1 2 3)) seen))))))

;;; The panel's loop does the frame loop's housekeeping (backlog item 037).

(defun close-panel-later (panel seconds)
  "A thread that ends PANEL's loop with the choice :timed-out after SECONDS,
so a test of PANEL-LOOP fails instead of hanging."
  (sb-thread:make-thread (lambda ()
                           (sleep seconds)
                           (unless (clonsol::panel-choice panel)
                             (setf (clonsol::panel-choice panel) :timed-out)))))

(defmacro with-running-panel-loop ((panel) &body body)
  "Run BODY with PANEL open and the loop state of a running frame loop on this thread."
  `(with-test-panel (,panel)
     (close-panel-later ,panel 5)
     (as-main-thread ()
       (let ((clonsol::*panel* ,panel))
         ,@body))))

(test queued-work-runs-while-the-panel-is-open
  (with-running-panel-loop (panel)
    (let* ((main sb-thread:*current-thread*)
           (helper (sb-thread:make-thread
                    (lambda ()
                      (clonsol::call-in-main-thread
                       (lambda ()
                         (setf (clonsol::panel-choice panel) (first (clonsol::panel-restarts panel)))
                         (eq sb-thread:*current-thread* main)))))))
      (is (eq (first (clonsol::panel-restarts panel)) (clonsol::panel-loop panel))
          "the job ran and its choice ended the panel")
      (is (eq t (sb-thread:join-thread helper :default :timed-out))
          "the job ran on the main thread and returned to its caller"))))

(test autosave-runs-while-the-panel-is-open
  (with-cart-home
    (clonsol:new-cart "test-a")
    (setf (cdr (first (clonsol::cart-code clonsol::*cart*))) "(in-package #:cart.test-a) ; changed")
    (setf (clonsol::cart-last-autosave clonsol::*cart*) 0)
    (with-running-panel-loop (panel)
      (let ((autosave (merge-pathnames "main.lisp" (clonsol::autosave-directory "test-a"))))
        ;; Close the panel once the autosave is there.
        (sb-thread:make-thread (lambda ()
                                 (loop repeat 100 until (probe-file autosave) do (sleep 1/50))
                                 (setf (clonsol::panel-choice panel) :autosaved)))
        (is (eq :autosaved (clonsol::panel-loop panel)))
        (is (probe-file autosave))))))

;;; Safer interrupts (backlog item 038).

(test a-busy-loop-typed-at-an-interrupt-panel-can-be-stopped-too
  (with-quiet-console
    (let* ((panels '())
           (console (clonsol::make-console))
           (clonsol::*panel-chooser*
             (lambda (panel)
               (push (type-of (clonsol::panel-condition panel)) panels)
               (when (= 1 (length panels))
                 ;; At the first panel, run another endless loop from its console.
                 (eval-in-console "(loop)" console))
               (funcall (choose-named 'abort) panel))))
      (with-fast-watchdog ()
        (eval-in-console "(loop)" console))
      (is (equal '(clonsol::user-interrupt clonsol::user-interrupt) panels)
          "panels: ~S" panels))))

(test a-busy-loop-that-draws-stops-at-a-safe-point
  (with-quiet-console
    (let* ((where nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf where (clonsol::interrupt-where (clonsol::panel-condition panel)))
                                       (funcall (choose-named 'abort) panel)))
           (console (clonsol::make-console)))
      (with-fast-watchdog ()
        (eval-in-console "(loop (pset 1 1 7))" console))
      (is (eq :safe-point where))
      (is (equal '("3") (eval-in-console "(+ 1 2)" console))))))

(test a-pure-loop-is-interrupted
  (with-quiet-console
    (let* ((where nil)
           (clonsol::*panel-chooser* (lambda (panel)
                                       (setf where (clonsol::interrupt-where (clonsol::panel-condition panel)))
                                       (funcall (choose-named 'abort) panel)))
           (console (clonsol::make-console)))
      (with-fast-watchdog ()
        (eval-in-console "(loop)" console))
      (is (eq :interrupt where)))))

;;; The text fallback never fails itself (backlog item 056).

(define-condition broken-report (error) ()
  (:report (lambda (condition stream)
             (declare (ignore condition stream))
             (error "the report broke"))))

(defstruct unprintable)

(defmethod print-object ((object unprintable) stream)
  (declare (ignore stream))
  (error "print-object broke"))

(defun text-fallback-for (input)
  "The lines the console shows for INPUT when no window can show a panel."
  (with-quiet-console
    (let* ((console (clonsol::make-console))
           (clonsol::*console* console)
           (clonsol::*panel-chooser* nil))
      (eval-in-console input console))))

(test broken-reports-are-shown-in-the-text-fallback
  (loop for (input expected) in '(("(error 'clonsol-tests::broken-report)" "BROKEN-REPORT")
                                  ("(error \"x ~A\" (clonsol-tests::make-unprintable))" "SIMPLE-ERROR")
                                  ("(+ 1 (clonsol-tests::make-unprintable))" "TYPE-ERROR"))
        for lines = (text-fallback-for input)
        do (is (some (lambda (line) (and (search "Feil" line) (search expected line))) lines)
               "~A gave ~S" input lines)
           (is (notany (lambda (line) (search "clonsol selv" line)) lines))))

(test text-fallback-names-the-function-with-wrong-arguments
  (let ((lines (text-fallback-for "(print)")))
    (is (some (lambda (line) (search "print fikk feil antall argumenter (0)" line)) lines)
        "~S" lines)
    (is (notany (lambda (line) (search "nil fikk" line)) lines))))
