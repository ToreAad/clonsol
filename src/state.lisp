(in-package #:clonsol.runtime)

;;; The version and the state of the console session that several subsystems
;;; read, declared early so that each file can use them whatever its place in
;;; the load order. Each subsystem's own state stays in its file.

(defvar cl-user::*clonsol-version* nil
  "The version, set before loading where there is no ASDF (the browser's player).")

(defun version ()
  "The clonsol version, from the ASDF system definition (looked up by name,
since the browser's player loads clonsol without ASDF)."
  (let* ((asdf (find-package "ASDF"))
         (system (and asdf (funcall (find-symbol "FIND-SYSTEM" asdf) "clonsol" nil))))
    (or (and system (funcall (find-symbol "COMPONENT-VERSION" asdf) system))
        cl-user::*clonsol-version*
        "0.0.0")))

(defparameter *version* (version)
  "The version captured at load time, so a saved executable needs no ASDF lookup.")

(defvar *loop-state* nil
  "Nil when no frame loop runs, else :running, :stopping or :restarting (loop.lisp).")

(defvar *console* nil "The console, once the window is open (console.lisp).")
(defvar *tab* :console "The tab shown: :console or an editor's (editors.lisp).")
(defvar *inspector* nil "The inspector being shown, if any (inspector.lisp).")
(defvar *last-error* nil "The last error that opened the restart panel (debugger.lisp).")
(defvar *watches* '() "The values watched below the game screen, in the order added (watch.lisp).")

(defvar *web* nil "The server showing the editors in a browser (item 093, src/web.lisp), or nil.")
