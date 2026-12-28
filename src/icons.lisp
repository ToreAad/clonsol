(in-package #:clonsol.shell)

;;; Icons (design.md, "Editors"): the pictures on the tool strips and in the
;;; tab bar, as shapes on a square of 20 by 20. UI-SHAPES draws them at any
;;; size: (:line x y ...), (:box x y width height) for an outline, (:block ...)
;;; filled, (:ring x y radius start end) for a circle or an arc in degrees,
;;; (:dot x y radius) and (:triangle x y ...).

(defparameter *icons*
  '(:pencil ((:line 4 16 5 12 14 3 17 6 8 15 4 16))
    :fill ((:line 9 3 3 9 9 15 15 9 7 1) (:dot 17 15 2))
    :eraser ((:line 8 17 3 12 12 3 17 8 8 17 17 17) (:line 7 8 12 13))
    :line ((:line 4 16 16 4))
    :rectangle ((:box 3 5 14 10))
    :circle ((:ring 10 10 7))
    :picker ((:line 4 16 5 12 11 6 14 9 8 15 4 16) (:line 10 4 16 10) (:dot 15 5 2.6))
    :select ((:line 3 6 3 3 6 3) (:line 14 3 17 3 17 6) (:line 17 14 17 17 14 17) (:line 6 17 3 17 3 14)
             (:line 9 3 11 3) (:line 9 17 11 17) (:line 3 9 3 11) (:line 17 9 17 11))
    :flip-h ((:line 10 2 10 18) (:line 7 6 2 10 7 14) (:line 13 6 18 10 13 14))
    :flip-v ((:line 2 10 18 10) (:line 6 7 10 2 14 7) (:line 6 13 10 18 14 13))
    :turn ((:ring 10 11 6.5 -20 250) (:line 11 8 16.5 9 18 4))
    :copy ((:box 7 7 10 10) (:line 4 13 3 13 3 3 13 3 13 4))
    :cut ((:line 5 3 13 13) (:line 15 3 7 13) (:ring 5 15 2.8) (:ring 15 15 2.8))
    :paste ((:box 4 4 12 14) (:block 7 2 6 4))
    :empty ((:line 3 5 17 5) (:line 8 5 8 3 12 3 12 5) (:line 5 5 6 17 14 17 15 5) (:line 10 8 10 14))
    :undo ((:line 7 4 3 8 7 12) (:line 3 8 13 8 16 11 13 15 8 15))
    :redo ((:line 13 4 17 8 13 12) (:line 17 8 7 8 4 11 7 15 12 15))
    :save ((:line 10 3 10 12) (:line 6 8 10 12 14 8) (:line 3 13 3 17 17 17 17 13))
    :arrow ((:triangle 1 1 1 16 5 12.5) (:triangle 1 1 5 12.5 12 12))
    :arrow-edge ((:line 1 1 1 16 5 12.5 12 12 1 1))
    :check ((:line 4 10 8 15 16 5))
    :step-down ((:triangle 13 4 13 16 6 10))
    :step-up ((:triangle 7 4 7 16 14 10))
    :run ((:triangle 5 3 5 17 17 10))
    :pause ((:block 5 4 3.5 12) (:block 11.5 4 3.5 12))
    :next-frame ((:triangle 4 4 4 16 12 10) (:block 13 4 2.5 12))
    :full-window ((:line 11 3 17 3 17 9) (:line 17 3 11 9) (:line 9 17 3 17 3 11) (:line 3 17 9 11)))
  "The shapes of each icon, by name.")

(defun draw-icon (name x y size &optional (color :text))
  "Icon NAME, SIZE pixels wide, with its top left at X, Y."
  (ui-shapes (getf *icons* name) x y size color))

(defun icon-pixels ()
  "How large an icon is drawn: a little less than a line of text is high."
  (max 8 (round (* 9/10 (ui-line-height *ui*)))))
