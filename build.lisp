(require :asdf)
(asdf:load-system "clonsol")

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
