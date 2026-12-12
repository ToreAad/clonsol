(in-package #:clonsol-tests)

;;; Every source file has a test file of its own, tests/NAME.lisp (AGENTS.md,
;;; "Testing Guidelines"; backlog item 115), or is listed here with the file
;;; that tests it.

(def-suite test-files-suite :in clonsol-suite)
(in-suite test-files-suite)

(defparameter *shared-test-files*
  '(("compat" . "runtime-basics") ("state" . "runtime-basics")
    ("palette" . "runtime-basics") ("safe-points" . "runtime-basics")
    ("settings" . "files"))
  "(source . test file) for the small files whose tests share a file.")

(test every-source-file-has-its-tests
  (let* ((tests (mapcar (lambda (component) (pathname-name (asdf:component-pathname component)))
                        (asdf:component-children (asdf:find-system "clonsol/tests"))))
         (missing (loop for component in (remove-if-not (lambda (component) (typep component 'asdf:cl-source-file))
                                                        (asdf:component-children (asdf:find-system "clonsol")))
                        for name = (pathname-name (asdf:component-pathname component))
                        for shared = (cdr (assoc name *shared-test-files* :test #'string=))
                        unless (member (or shared name) tests :test #'string=)
                          collect name)))
    (is (null missing) "No test file for ~{~A~^, ~}" missing)))
