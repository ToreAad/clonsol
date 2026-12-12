(in-package #:clonsol-tests)

(def-suite gfx-suite :in clonsol-suite)
(in-suite gfx-suite)

(defun count-color (c)
  (count c clonsol::*screen*))

(test palette-has-sixteen-colours
  (is (= 16 (length clonsol::*palette-colors*)))
  (is (= #xff000000 (aref clonsol::*argb-palette* 0)))
  (is (= #xfff4f1e8 (aref clonsol::*argb-palette* 7)))
  (is (= 12 (clonsol::color-number :sky))))

(test cls-fills-the-screen
  (fresh-screen 3)
  (is (= 16384 (count-color 3)))
  (clonsol:cls)
  (is (= 16384 (count-color 0))))

(test pset-and-pget
  (fresh-screen)
  (clonsol:pset 10 20 8)
  (is (= 8 (clonsol:pget 10 20)))
  (is (= 1 (count-color 8)))
  (clonsol:pset 3.7 4.2 9)
  (is (= 9 (clonsol:pget 3 4)) "reals are floored")
  (clonsol:pset 0 0 17)
  (is (= 1 (clonsol:pget 0 0)) "colours wrap to 0-15"))

(test pget-off-screen-is-zero
  (fresh-screen 5)
  (is (= 0 (clonsol:pget -1 0)))
  (is (= 0 (clonsol:pget 128 0)))
  (is (= 0 (clonsol:pget 0 1000000)))
  (is (= 5 (clonsol:pget 127 127))))

(test default-colour
  (fresh-screen)
  (clonsol:pset 1 1)
  (is (= 7 (clonsol:pget 1 1)))
  (is (= 7 (clonsol:color 12)))
  (clonsol:pset 2 2)
  (is (= 12 (clonsol:pget 2 2))))

(test line-ends-are-included
  (fresh-screen)
  (clonsol:line 2 3 40 17 7)
  (is (= 7 (clonsol:pget 2 3)))
  (is (= 7 (clonsol:pget 40 17)))
  (is (= 39 (count-color 7)) "one pixel per column on a shallow line"))

(test line-is-symmetric-in-its-ends
  (fresh-screen)
  (clonsol:line 0 0 9 9 7)
  (is (= 10 (count-color 7)))
  (loop for i from 0 to 9 do (is (= 7 (clonsol:pget i i))))
  (fresh-screen)
  (clonsol:line 5 50 5 10 7)
  (is (= 41 (count-color 7))))

(test line-far-off-screen-is-clipped-correctly
  (fresh-screen)
  (clonsol:line -100000 64 100000 64 7)
  (is (= 128 (count-color 7)))
  (fresh-screen)
  (clonsol:line -1000000 -1000000 1000000 1000000 7)
  (loop for i from 0 below 128 do (is (= 7 (clonsol:pget i i))))
  (is (= 128 (count-color 7))))

(test lines-golden
  (fresh-screen)
  (loop for i from 0 below 16
        do (clonsol:line 64 64 (* i 8) 0 i)
           (clonsol:line 64 64 127 (* i 8) i))
  (clonsol:line 0 127 127 100 7)
  (is (matches-golden-p "lines")))

(test rect-and-rectfill-golden
  (fresh-screen 1)
  (clonsol:rect 4 4 40 20 7)
  (clonsol:rect 60 30 50 10 8)          ; corners in either order
  (clonsol:rectfill 4 30 40 50 9)
  (clonsol:rectfill 70 70 70 70 10)     ; a single pixel
  (clonsol:rect 80 80 80 90 11)         ; a single column
  (clonsol:rectfill -10 100 20 140 12)  ; partly off-screen
  (clonsol:rect 100 -5 140 20 13)
  (is (matches-golden-p "rects")))

(test rectfill-counts
  (fresh-screen)
  (clonsol:rectfill 10 10 19 14 7)
  (is (= 50 (count-color 7)))
  (fresh-screen)
  (clonsol:rect 10 10 19 14 7)
  (is (= 26 (count-color 7))))

(test filled-shapes-draw-the-pixels-pset-would
  ;; Item 167: rectfill, rect and circfill clip their rows and spans once a
  ;; call; each pixel they draw is one pset draws, through the same clip.
  (let ((state (sb-ext:seed-random-state 167))
        (expected (clonsol::make-framebuffer)))
    (flet ((r (n) (- (random n state) (floor n 4))))
      (dotimes (trial 300)
        (clonsol::reset-draw-state)
        (clonsol:clip (r 160) (r 160) (random 140 state) (random 140 state))
        (clonsol:camera (r 40) (r 40))
        (clonsol:pal 7 (random 16 state))
        (let ((x0 (r 180)) (y0 (r 180)) (x1 (r 180)) (y1 (r 180)) (kind (random 2 state)))
          (fill clonsol::*screen* 0)
          (if (zerop kind)
              (clonsol:rectfill x0 y0 x1 y1 7)
              (clonsol:rect x0 y0 x1 y1 7))
          (replace expected clonsol::*screen*)
          (fill clonsol::*screen* 0)
          (loop for y from (min y0 y1) to (max y0 y1)
                do (loop for x from (min x0 x1) to (max x0 x1)
                         when (or (zerop kind) (member x (list x0 x1)) (member y (list y0 y1)))
                           do (clonsol:pset x y 7)))
          (is (equalp expected clonsol::*screen*) "~:[rect~;rectfill~] ~D ~D ~D ~D" (zerop kind) x0 y0 x1 y1))))
    (clonsol::reset-draw-state)))

(test circles-golden
  (fresh-screen)
  (loop for r from 0 to 6
        do (clonsol:circ (+ 8 (* r 16)) 10 r 7)
           (clonsol:circfill (+ 8 (* r 16)) 30 r 9))
  (clonsol:circ 40 80 30 12)
  (clonsol:circfill 100 90 20 11)
  (clonsol:circ 120 125 15 8)
  (is (matches-golden-p "circles")))

;;; Huge numbers (backlog item 068): the part on the screen is drawn.

(test huge-circles-golden
  (fresh-screen)
  (clonsol:circfill 64 -9970 10000 12)   ; filled down to y = 30
  (clonsol:circ 64 5000 4950 7)          ; its top crosses y = 50
  (clonsol:circ -2000 64 2100 8)         ; its right side crosses x = 100
  (clonsol:circ 64 64 (expt 2 30) 9)     ; the screen is inside it: nothing
  (is (= 12 (clonsol:pget 64 30)))
  (is (= 0 (clonsol:pget 64 31)))
  (is (= 7 (clonsol:pget 64 50)))
  (is (= 8 (clonsol:pget 100 64)))
  (is (= 0 (count-color 9)))
  (is (matches-golden-p "huge-circles")))

(test a-huge-circle-around-the-screen-fills-it
  (fresh-screen)
  (clonsol:circfill 64 64 (expt 2 30) 5)
  (is (= 16384 (count-color 5)))
  (fresh-screen)
  (clonsol:circfill 64 (+ 64 (expt 2 30)) (expt 2 20) 5)
  (is (= 0 (count-color 5)) "far below, it misses the screen"))

(test huge-lines-golden
  (fresh-screen)
  (clonsol:line 64 0 2e8 4e8 7)
  (is (= 7 (clonsol:pget 114 100)))
  (let ((rows (clonsol::screen-hex-rows)))
    (fresh-screen)
    (clonsol:line 64 0 256 384 7)       ; the same slope with small numbers
    (is (equal rows (clonsol::screen-hex-rows))))
  (clonsol:line -3e9 127 3e9 -1e9 11)
  (is (matches-golden-p "huge-lines")))

(test clip-with-only-x-is-explained-as-an-argument-count
  (let ((condition (handler-case (clonsol:clip 10) (error (e) e))))
    (is (typep condition 'program-error))
    (is (= 1 (clonsol::argument-count condition))))
  (clonsol:clip))

(defun pixel-set (c)
  "The list of (x y) with colour C on the screen."
  (loop for i below 16384
        when (= c (aref clonsol::*screen* i))
          collect (list (mod i 128) (floor i 128))))

(test circles-are-symmetric
  (dolist (r '(1 2 5 9 20))
    (fresh-screen)
    (clonsol:circ 64 64 r 7)
    (let ((points (pixel-set 7)))
      (dolist (p points)
        (destructuring-bind (x y) p
          (is (member (list (- 128 x) y) points :test #'equal))
          (is (member (list y x) points :test #'equal))))
      (is (member (list (+ 64 r) 64) points :test #'equal)))))

(test circfill-covers-its-outline
  (fresh-screen)
  (clonsol:circfill 64 64 10 9)
  (clonsol:circ 64 64 10 7)
  (clonsol:circfill 64 64 10 9)
  (is (= 0 (count-color 7)))
  (is (= 0 (clonsol:pget 64 75)))
  (is (= 0 (clonsol:pget 75 64))))

(test camera-offsets-drawing
  (fresh-screen)
  (clonsol:camera 10 20)
  (clonsol:pset 15 25 7)
  (is (= 7 (clonsol:pget 15 25)) "pget uses the camera too")
  (clonsol:camera)
  (is (= 7 (clonsol:pget 5 5)))
  (is (equal '(0 0) (multiple-value-list (clonsol:camera -3 -4))))
  (is (equal '(-3 -4) (multiple-value-list (clonsol:camera)))))

(test camera-golden
  (fresh-screen)
  (clonsol:camera -20 -30)
  (clonsol:rect 0 0 30 20 7)
  (clonsol:circfill 15 10 6 8)
  (clonsol:line 0 0 30 20 9)
  (clonsol:camera 40 40)
  (clonsol:rectfill 40 40 50 50 11)
  (clonsol:circ 130 130 20 12)
  (is (matches-golden-p "camera")))

(test clip-restricts-drawing
  (fresh-screen)
  (clonsol:clip 10 10 20 5)
  (clonsol:rectfill 0 0 127 127 7)
  (is (= 100 (count-color 7)))
  (is (= 7 (clonsol:pget 10 10)))
  (is (= 7 (clonsol:pget 29 14)))
  (is (= 0 (clonsol:pget 30 14)))
  (is (= 0 (clonsol:pget 29 15)))
  (clonsol:clip)
  (clonsol:rectfill 0 0 127 127 8)
  (is (= 16384 (count-color 8))))

(test clip-ignores-camera
  (fresh-screen)
  (clonsol:camera 5 5)
  (clonsol:clip 0 0 10 10)
  (clonsol:rectfill 0 0 127 127 7)
  (clonsol:camera)
  (is (= 7 (clonsol:pget 0 0)))
  (is (= 100 (count-color 7))))

(test clip-golden
  (fresh-screen 1)
  (clonsol:clip 20 30 60 40)
  (clonsol:circfill 50 50 30 9)
  (clonsol:line 0 0 127 127 7)
  (clonsol:rect 10 40 100 60 8)
  (clonsol:clip -10 -10 20 20)
  (clonsol:rectfill 0 0 127 127 12)
  (clonsol:clip 120 120 50 50)
  (clonsol:circ 127 127 5 11)
  (is (matches-golden-p "clip")))

(test cls-ignores-clip-and-camera
  (fresh-screen)
  (clonsol:clip 0 0 1 1)
  (clonsol:camera 50 50)
  (clonsol:cls 4)
  (is (= 16384 (count-color 4))))

(test pal-swaps-colours
  (fresh-screen)
  (clonsol:pal 7 8)
  (clonsol:pset 1 1 7)
  (clonsol:rectfill 2 2 3 3 7)
  (is (= 8 (clonsol:pget 1 1)))
  (is (= 5 (count-color 8)))
  (clonsol:pal)
  (clonsol:pset 1 1 7)
  (is (= 7 (clonsol:pget 1 1))))

(test palt-sets-transparency
  (fresh-screen)
  (is (clonsol::transparent-p 0))
  (clonsol:palt 0 nil)
  (clonsol:palt 5)
  (is (not (clonsol::transparent-p 0)))
  (is (clonsol::transparent-p 5))
  (clonsol:palt)
  (is (clonsol::transparent-p 0))
  (is (not (clonsol::transparent-p 5))))

(test drawing-off-screen-never-signals
  (fresh-screen)
  (let ((*random-state* (sb-ext:seed-random-state 42))
        (coords (list -1000000000 -129 -1 0 64 127 128 1000 1000000000 -0.5 127.9 1/3)))
    (flet ((any () (nth (random (length coords)) coords)))
      (dotimes (i 2000)
        (clonsol:camera (any) (any))
        (clonsol:clip (any) (any) (any) (any))
        (finishes
          (clonsol:pset (any) (any) i)
          (clonsol:pget (any) (any))
          (clonsol:line (any) (any) (any) (any) i)
          (clonsol:rect (any) (any) (any) (any) i)
          (clonsol:rectfill (any) (any) (any) (any) i)
          (clonsol:circ (any) (any) (any) i)
          (clonsol:circfill (any) (any) (any) i))))))

(test screen-converts-to-argb
  (fresh-screen)
  (clonsol:pset 0 0 8)
  (let ((pixels (make-array 16384 :element-type '(unsigned-byte 32))))
    (clonsol::screen->argb clonsol::*screen* pixels)
    (is (= #xffe23c3c (aref pixels 0)))
    (is (= #xff000000 (aref pixels 1)))))

(test hex-rows-round-trip
  (fresh-screen)
  (clonsol:circfill 64 64 40 13)
  (clonsol:line 0 0 127 50 15)
  (let ((rows (clonsol::screen-hex-rows))
        (copy (clonsol::make-framebuffer)))
    (is (= 128 (length rows)))
    (is (every (lambda (row) (= 128 (length row))) rows))
    (is (equalp clonsol::*screen* (clonsol::hex-rows->pixels rows copy 128)))))
