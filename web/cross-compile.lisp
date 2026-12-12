;;; cross-compile.lisp — compile the game player's Lisp to WebAssembly
;;; objects with the host ECL, for linking into the page (backlog item 103).
;;;
;;; ecl --norc --load web/cross-compile.lisp -- TARGET-INFO OUT-DIR FILE...
;;;
;;; TARGET-INFO is the target-info.lsp of ECL built for wasm32 (nix/ecl-wasm.nix).
;;; Each FILE (a source path without .lisp, in load order) is compiled to C and
;;; by Emscripten to an object, then loaded here so later files see its macros
;;; and structures, as ECL's manual describes ("Cross compilation"). The
;;; objects become OUT-DIR/libclonsol-player.a, initialised by init_clonsol_player.

(require :cmp)

(defun command-line-arguments ()
  (rest (member "--" ext:*command-args* :test #'string=)))

(destructuring-bind (target-info out-dir &rest files) (command-line-arguments)
  (let* ((target (c:read-target-info target-info))
         (out (pathname (concatenate (quote string) out-dir "/")))
         (objects '()))
    (ensure-directories-exist out)
    (dolist (file files)
      (let ((object (merge-pathnames (make-pathname :name (substitute #\- #\/ file) :type "o") out)))
        (unless (compile-file (concatenate 'string file ".lisp")
                              :target target :system-p t :output-file object
                              :c-file (and (ext:getenv "CLONSOL_KEEP_C") t))
          (error "Could not compile ~A" file))
        (push object objects)
        (load (concatenate 'string file ".lisp"))))
    ;; For this target ECL names the library exactly as given.
    (let ((library (with-compilation-unit (:target target)
                     (c:build-static-library (merge-pathnames "libclonsol-player.a" out)
                                             :lisp-files (reverse objects)
                                             :init-name "init_clonsol_player"))))
      (format t "~&;;; Built ~A~%" library))))
(ext:quit 0)
