(in-package #:clonsol-tests)

;;; The icons on buttons (src/icons.lisp).

(def-suite icons-suite :in clonsol-suite)
(in-suite icons-suite)

(test every-icon-is-drawn-inside-its-square
  (loop for (name) on clonsol::*icons* by #'cddr
        do (with-surface-ui (:width 80 :height 80)
             (clonsol::draw-icon name 20 20 40)
             (let ((box (inked-box)))
               (is-true box "~A is drawn" name)
               (destructuring-bind (x0 y0 x1 y1) (or box '(0 0 0 0))
                 (is (and (<= 19 x0) (<= 19 y0) (<= x1 60) (<= y1 60)) "~A stays inside, not ~A" name box))))))

(test every-sprite-tool-has-an-icon
  (dolist (tool clonsol::*sprite-tools*)
    (is-true (getf clonsol::*icons* tool) "~A" tool))
  (loop for (nil nil icon) in clonsol::*sprite-key-buttons*
        do (is-true (getf clonsol::*icons* icon) "~A" icon)))
