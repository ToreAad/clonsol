(require :asdf)
(asdf:load-system "clonsol")

(defun clonsol-entry ()
  ;; An error nothing handles ends the process instead of waiting in
  ;; SBCL's debugger (backlog item 056).
  (sb-ext:disable-debugger)
  (sb-ext:exit :code (clonsol:main)))

;; The saved core reopens libSDL2 and libSDL2_ttf by soname at startup;
;; nix/package.nix wraps the executable so LD_LIBRARY_PATH finds them. On
;; Windows, SDL2.dll and the others are found beside clonsol.exe
;; (windows/clonsol.ps1 package).
(sb-ext:save-lisp-and-die
 #-win32 "clonsol" #+win32 "clonsol.exe"
 :toplevel #'clonsol-entry
 :save-runtime-options t
 :executable t)
