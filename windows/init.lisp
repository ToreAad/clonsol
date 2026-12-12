;;; windows/init.lisp — what `nix develop' gives SBCL, on Windows
;;;
;;; Loaded by windows/clonsol.ps1 before dev.lisp, test.lisp or build.lisp
;;; (with --no-userinit). The libraries come from the Quicklisp that
;;; `windows/clonsol.ps1 setup' installs in .windows/quicklisp, pinned to
;;; one dist; the script puts the DLLs and MSYS2's gcc (which cffi-libffi
;;; needs to grovel) on PATH.

(require :asdf)

(defparameter cl-user::*clonsol-root*
  (merge-pathnames "../" (uiop:pathname-directory-pathname *load-truename*)))

(let ((setup (merge-pathnames ".windows/quicklisp/setup.lisp" cl-user::*clonsol-root*)))
  (unless (probe-file setup)
    (format *error-output* "~&Run `windows/clonsol.ps1 setup' first.~%")
    (uiop:quit 1))
  (load setup))

;; clonsol serves its editors over plain HTTP; without this Hunchentoot
;; loads cl+ssl, which looks for OpenSSL's DLLs when it loads.
(pushnew :hunchentoot-no-ssl *features*)

(asdf:initialize-source-registry
 `(:source-registry (:directory ,cl-user::*clonsol-root*) :inherit-configuration))
