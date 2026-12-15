;;; linux/init.lisp — what `nix develop' gives SBCL, for the Linux release build
;;;
;;; Loaded by linux/clonsol.sh before test.lisp or build.lisp (with
;;; --no-userinit), as windows/init.lisp is on Windows. The libraries come
;;; from the Quicklisp that `linux/clonsol.sh setup' installs in
;;; .linux/quicklisp, pinned to one dist; the script puts SDL2, SDL2_ttf and
;;; libffi from .linux/lib on LD_LIBRARY_PATH.

(require :asdf)

(defparameter cl-user::*clonsol-root*
  (merge-pathnames "../" (uiop:pathname-directory-pathname *load-truename*)))

(let ((setup (merge-pathnames ".linux/quicklisp/setup.lisp" cl-user::*clonsol-root*)))
  (unless (probe-file setup)
    (format *error-output* "~&Run `linux/clonsol.sh setup' first.~%")
    (uiop:quit 1))
  (load setup))

;; clonsol serves its editors over plain HTTP; without this Hunchentoot
;; loads cl+ssl, which opens whatever libssl the user's system has when the
;; executable starts.
(pushnew :hunchentoot-no-ssl *features*)

;; SDL2_ttf is built with its own FreeType, not nixpkgs', so the tests skip
;; the goldens whose antialiased text differs by a shade.
(pushnew :clonsol-own-freetype *features*)

(asdf:initialize-source-registry
 `(:source-registry (:directory ,cl-user::*clonsol-root*) :inherit-configuration))
