;;; compat.lisp — the implementation-specific calls of the game runtime
;;;
;;; The game runtime (the `clonsol/player' system: drawing, font, input,
;;; sprites, sound and music) runs in SBCL, as part of the console, and in
;;; ECL, in a browser (design.md, "Games in a browser"). Every call it makes
;;; that is not standard Common Lisp lives here, with a branch for each.

(in-package #:clonsol.runtime)

(defmacro truncate-single-float (x)
  "X, a single float whose integer part is a (signed-byte 32), truncated
towards zero. ECL's TRUNCATE takes the float as an object, so the player
would make one for each sound sample; a C cast does not (item 167)."
  #+ecl `(ffi:c-inline (,x) (:float) :int "(int)(#0)" :one-liner t :side-effects nil)
  #-ecl `(values (truncate (the single-float ,x))))

(defun signal-argument-count-error (count)
  "Signal the error the implementation gives for a call with COUNT arguments
that does not fit, so that it is explained in the same way."
  (error #+sbcl 'sb-int:simple-program-error
         #+ecl 'si::simple-program-error
         #-(or sbcl ecl) 'simple-error
         :format-control "invalid number of arguments: ~D" :format-arguments (list count)))
