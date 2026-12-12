(in-package #:clonsol-tests)

;;; Gentle code hints from clint in the code editor (item 031).

(def-suite hints-suite :in clonsol-suite)
(in-suite hints-suite)

(defmacro with-hint-settings (&body body)
  "Run BODY with settings in a temporary directory, hints off, and no hints shown."
  `(let ((old-config (uiop:getenv "XDG_CONFIG_HOME")))
     (setf (uiop:getenv "XDG_CONFIG_HOME") (namestring (temporary-directory)))
     (unwind-protect
          (let ((clonsol::*settings* '())
                (clonsol::*code-hints* '())
                (clonsol::*editors* '()))
            ,@body)
       (setf (uiop:getenv "XDG_CONFIG_HOME") (or old-config "")))))

(defun clint-available-p ()
  (ignore-errors (uiop:run-program (list (clonsol::clint-program) "--help") :ignore-error-status t) t))

(defparameter *long-function*
  (format nil "(in-package #:cart.test-a)~%~%(defun init ())~%~%(defun lang ()~%~{  (print ~D)~%~})~%"
          (loop for i below 30 collect i)))

(test reading-json
  (is (equal '(("a" . 1) ("b" "x" "y\"z") ("c" . t) ("d"))
             (clonsol::read-json "{\"a\": 1, \"b\": [\"x\", \"y\\\"z\"], \"c\": true, \"d\": null}")))
  (is (equal "æ" (clonsol::read-json "\"\\u00e6\"")))
  (is (null (clonsol::read-json "not json {"))))

(test norwegian-suggestions
  (is (search "31 linjer lang"
              (clonsol::hint-text (clonsol::read-json "{\"rule_id\": \"definition-length\", \"measured\": {\"lines\": 31}}"))))
  (is (search "7 nivåer"
              (clonsol::hint-text (clonsol::read-json "{\"rule_id\": \"nesting-depth\", \"measured\": {\"depth\": 7}}"))))
  (is (null (clonsol::hint-text (clonsol::read-json "{\"rule_id\": \"parse-error\"}")))
      "unbalanced code is the editor's own business"))

(test a-too-long-function-gets-a-hint
  (if (not (clint-available-p))
      (skip "clint is not installed")
      (with-cart-home
        (with-hint-settings
          (clonsol:new-cart "test-a")
          (set-code *long-function*)
          (clonsol:save-cart)
          (let ((editor (clonsol::tab-editor :code)))
            (clonsol::set-hints t)
            (clonsol::refresh-hints :wait t)
            (is (= 1 (length clonsol::*code-hints*)) "~S" clonsol::*code-hints*)
            (clonsol::move editor #'clonsol::set-cursor 2 0)
            (let ((status (clonsol::code-status editor (clonsol::current-buffer editor))))
              (is (search "linjer lang" status) "the cursor on the DEFUN shows the hint: ~A" status))
            (is (null (clonsol::line-hint (clonsol::current-buffer editor) 0)) "other lines have none")
            (clonsol::toggle-hints editor)
            (is (null clonsol::*code-hints*) "turning hints off removes every mark")
            (is (search "av" (clonsol::code-message editor))))))))

(test hints-never-block-saving
  (with-cart-home
    (with-hint-settings
      (let ((old (uiop:getenv "CLONSOL_CLINT")))
        (setf (uiop:getenv "CLONSOL_CLINT") "/no/such/clint")
        (unwind-protect
             (progn
               (clonsol:new-cart "test-a")
               (clonsol::set-hints t)
               (set-code *long-function*)
               (finishes (clonsol:save-cart))
               (clonsol::refresh-hints :wait t)
               (is (null clonsol::*code-hints*))
               (is (equal *long-function* (uiop:read-file-string (cart-file "test-a" "main.lisp")))))
          (setf (uiop:getenv "CLONSOL_CLINT") (or old "")))))))

(test hints-are-off-at-first
  (with-hint-settings
    (is (null (clonsol::hints-on-p)))))

(test marks-are-drawn
  (with-surface-ui (:width 600 :height 300)
    (with-cart-home
      (let ((clonsol::*editors* '()))
        (clonsol:new-cart "test-a")
        (let* ((editor (clonsol::tab-editor :code))
               (clonsol::*code-hints* (list (list clonsol::*cart* "main.lisp" 3 "Tips: prøve"))))
          (clonsol::layout-editor editor 0 30 600 270)
          (is (equal "Tips: prøve" (clonsol::line-hint (clonsol::current-buffer editor) 0)))
          (finishes (clonsol::draw-editor editor 0 30 600 270)))))))
