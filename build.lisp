(require :asdf)
(asdf:load-system "clonsol")

;; The language the executable starts in unless told otherwise (design.md,
;; "Language policy"): CLONSOL_LANGUAGE when it is built, no or en.
(let ((name (uiop:getenv "CLONSOL_LANGUAGE")))
  (when (and name (plusp (length name)))
    (setf clonsol::*default-language*
          (or (clonsol::language-named name) (error "clonsol has no language ~A." name)))))

(defun clonsol-entry ()
  ;; An error nothing handles ends the process instead of waiting in
  ;; SBCL's debugger (backlog item 056).
  (sb-ext:disable-debugger)
  (sb-ext:exit :code (clonsol:main)))

;; raclette opens SDL3 with the first window: from RACLETTE_SDL3, which
;; nix/package.nix sets, or beside the executable, where linux/clonsol.sh and
;; windows/clonsol.ps1 put it.
(sb-ext:save-lisp-and-die
 #-win32 "clonsol" #+win32 "clonsol.exe"
 :toplevel #'clonsol-entry
 :save-runtime-options t
 :executable t)
