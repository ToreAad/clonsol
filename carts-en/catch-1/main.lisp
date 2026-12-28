(in-package #:cart.catch-1)

;;; Catch! A course in making a game, step 1 of 5: Drawing.
;;;
;;; This step uses only what chapters 1-3 of the book have shown: DEFUN and
;;; arithmetic. An apple falls down the screen, and a basket stands at the
;;; bottom.
;;;
;;; clonsol calls the function DRAW many times a second (30 frames a
;;; second), and (FRAME-COUNT) is how many frames have been drawn since the
;;; game started. Run the game with Ctrl-R, and stop it with Esc.
;;;
;;; MOD is a number function from Common Lisp that the book does not use:
;;; (mod 130 128) is 2, what is left over when you take away as many whole
;;; 128s as you can.

(defun apple-y ()
  "How far down the apple is: 2 pixels further down for each frame, and
then from the top again when it has fallen off the screen."
  (mod (* 2 (frame-count)) 128))

(defun draw ()
  (cls 12)                     ; the sky: colour 12 over the whole screen
  (rectfill 0 120 127 127 3)   ; the grass: a filled rectangle in colour 3
  (spr 2 60 (apple-y))         ; the apple is sprite 2 in the sprite editor (F3)
  (spr 1 60 112))              ; the basket is sprite 1

;;; Try it yourself (make a change, and press Ctrl-R again):
;;; - Replace the 12 in CLS with another number from 0 to 15.
;;; - Make the apple fall faster: change 2 to 3 in APPLE-Y.
;;; - Move the basket: change 60 in the last call of SPR.
;;; - Draw a new apple in the sprite editor (F3).
