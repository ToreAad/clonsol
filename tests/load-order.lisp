(in-package #:clonsol-tests)

;;; The load order says what builds on what (backlog item 110): a function
;;; never calls one defined in a file that loads after its own, except for
;;; the few calls listed here, each with the reason it has to be that way.
;;; Calls are found from the compiled code (SB-INTROSPECT), so a function
;;; passed by name (a hook) is not a call.

(require :sb-introspect)

(def-suite load-order-suite :in clonsol-suite)
(in-suite load-order-suite)

(defparameter *later-calls-allowed*
  '(;; Every runtime call is a safe point; stopping there is the watchdog's,
    ;; which only the console has (the browser's player never stops there).
    ("watchdog" clonsol::stop-at-safe-point))
  "(file function): calls of FUNCTION, defined in FILE, allowed from files
that load before it.")

(defun clonsol-source-files ()
  "The source files of the clonsol system, in load order, by name."
  (mapcar (lambda (component) (namestring (asdf:component-pathname component)))
          (asdf:component-children (asdf:find-system "clonsol"))))

(defun definition-file (function)
  (let* ((source (ignore-errors (sb-introspect:find-definition-source function)))
         (path (and source (sb-introspect:definition-source-pathname source))))
    (and path (namestring path))))

(defun later-calls ()
  "(caller-file callee-file caller callee) for each call into a later file."
  (let ((order (clonsol-source-files)) (calls '()))
    (dolist (package (list* '#:clonsol '#:clonsol-toolkit clonsol::*layer-packages*))
      (do-symbols (symbol package)
        (when (and (eq (symbol-package symbol) (find-package package))
                   (fboundp symbol) (not (macro-function symbol)) (not (special-operator-p symbol)))
          (let* ((function (fdefinition symbol))
                 (here (position (definition-file function) order :test #'equal)))
            (when here
              (dolist (callee (ignore-errors (sb-introspect:find-function-callees function)))
                (let* ((file (definition-file callee))
                       (there (position file order :test #'equal)))
                  (when (and there (> there here))
                    (pushnew (list (pathname-name (nth here order)) (pathname-name file)
                                   symbol (sb-kernel:%fun-name callee))
                             calls :test #'equal)))))))))
    calls))

(defun allowed-later-call-p (call)
  (destructuring-bind (from to caller callee) call
    (declare (ignore from caller))
    (find-if (lambda (allowed) (and (string= (first allowed) to) (eq (second allowed) callee)))
             *later-calls-allowed*)))

(test no-function-calls-into-a-later-file
  (let ((calls (remove-if #'allowed-later-call-p (later-calls))))
    (is (null calls) "~{~&  ~{~A -> ~A: ~(~S~) calls ~(~S~)~}~}" calls)))
