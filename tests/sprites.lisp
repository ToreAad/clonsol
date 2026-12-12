(in-package #:clonsol-tests)

(def-suite sprites-suite :in clonsol-suite)
(in-suite sprites-suite)

(defparameter *test-sprites*
  ;; Sprite 1: an arrow pointing right, colour 8 on transparent 0.
  ;; Sprite 2: a framed box, colours 12 and 7, with 0 inside.
  ;; Sprite 3: solid 11.  Sprite 17 (below 1): a diagonal of 10.
  '((1 "........"
       "...8...."
       "...88..."
       "88888.8."
       "88888..8"
       "...88..."
       "...8...."
       "........")
    (2 "cccccccc"
       "c777777c"
       "c7....7c"
       "c7....7c"
       "c7....7c"
       "c7....7c"
       "c777777c"
       "cccccccc")
    (3 "bbbbbbbb" "bbbbbbbb" "bbbbbbbb" "bbbbbbbb"
       "bbbbbbbb" "bbbbbbbb" "bbbbbbbb" "bbbbbbbb")
    (17 "a......." ".a......" "..a....." "...a...."
        "....a..." ".....a.." "......a." ".......a")))

(defun load-test-sprites ()
  (clonsol::clear-sprites-and-map)
  (loop for (n . rows) in *test-sprites*
        do (multiple-value-bind (ox oy) (clonsol::sprite-origin n)
             (loop for row in rows
                   for y from 0
                   do (loop for c across row
                            for x from 0
                            do (clonsol:sset (+ ox x) (+ oy y)
                                             (if (char= c #\.) 0 (digit-char-p c 16))))))))

(defmacro with-test-sprites (&body body)
  `(let ((clonsol::*sheet* (clonsol::make-sheet))
         (clonsol::*tile-map* (clonsol::make-tile-map))
         (clonsol::*sprite-flags* (clonsol::make-sprite-flags)))
     (load-test-sprites)
     (fresh-screen 1)
     ,@body))

(test sheet-pixels
  (with-test-sprites
    (is (= 8 (clonsol:sget 11 1)))
    (is (= 0 (clonsol:sget -1 0)))
    (is (= 0 (clonsol:sget 0 128)))
    (finishes (clonsol:sset 500 500 3))
    (clonsol:sset 0 0 5)
    (is (= 5 (clonsol:sget 0 0)))))

(test spr-draws-with-transparency
  (with-test-sprites
    (clonsol:spr 1 10 10)
    (is (= 1 (clonsol:pget 10 10)) "colour 0 is transparent")
    (is (= 8 (clonsol:pget 13 11)))
    (clonsol:palt 0 nil)
    (clonsol:spr 1 30 10)
    (is (= 0 (clonsol:pget 30 10)) "opaque when palt says so")
    (clonsol:palt)
    (clonsol:palt 7 t)
    (clonsol:spr 2 50 10)
    (is (= 1 (clonsol:pget 51 51)))
    (is (= 1 (clonsol:pget 51 11)) "7 made transparent")
    (is (= 12 (clonsol:pget 50 10)))))

(test spr-flips
  (with-test-sprites
    (clonsol:spr 1 0 0 :flip-x t)
    (is (= 8 (clonsol:pget 4 1)) "column 3 lands in column 4")
    (is (= 8 (clonsol:pget 0 4)) "the tip is on the left")
    (fresh-screen 1)
    (clonsol:spr 17 0 0 :flip-y t)
    (is (= 10 (clonsol:pget 0 7)))
    (is (= 10 (clonsol:pget 7 0)))))

(test spr-blocks
  (with-test-sprites
    (clonsol:spr 1 0 0 :w 2 :h 2)
    (is (= 12 (clonsol:pget 8 0)) "sprite 2 to the right")
    (is (= 10 (clonsol:pget 0 8)) "sprite 17 below")))

(test spr-uses-pal-camera-and-clip
  (with-test-sprites
    (clonsol:pal 8 9)
    (clonsol:camera -20 -20)
    (clonsol:clip 20 20 4 8)
    (clonsol:spr 1 0 0)
    (clonsol:camera)
    (is (= 9 (clonsol:pget 23 21)))
    (is (= 1 (clonsol:pget 24 23)) "clipped")))

(test sprite-golden
  (with-test-sprites
    (clonsol:spr 1 0 0)
    (clonsol:spr 1 10 0 :flip-x t)
    (clonsol:spr 1 20 0 :flip-y t)
    (clonsol:spr 1 30 0 :flip-x t :flip-y t)
    (clonsol:spr 2 40 0)
    (clonsol:spr 1 50 0 :w 3 :h 2)
    (clonsol:spr 3 -4 20)
    (clonsol:spr 3 124 20)
    (clonsol:spr 2 60 -4)
    (clonsol:camera -10 -40)
    (clonsol:spr 17 0 0)
    (clonsol:camera)
    (clonsol:clip 80 40 6 6)
    (clonsol:spr 2 78 38)
    (clonsol:clip)
    (clonsol:pal 8 14)
    (clonsol:spr 1 100 40)
    (is (matches-golden-p "sprites"))))

(test sspr-stretches
  (with-test-sprites
    (clonsol:sspr 8 0 8 8 0 0 :dw 16 :dh 16)
    (is (= 8 (clonsol:pget 6 2)))
    (is (= 8 (clonsol:pget 7 3)))
    (is (= 1 (clonsol:pget 5 2)))
    (fresh-screen 1)
    (clonsol:sspr 16 0 8 8 0 0 :dw 4 :dh 4)
    (is (= 12 (clonsol:pget 0 0)))
    (is (= 1 (clonsol:pget 4 0)))))

(test sspr-golden
  (with-test-sprites
    (clonsol:sspr 8 0 8 8 0 0 :dw 32 :dh 32)
    (clonsol:sspr 8 0 8 8 40 0 :dw 32 :dh 16 :flip-x t)
    (clonsol:sspr 16 0 16 8 0 40)
    (clonsol:sspr 16 0 8 8 40 40 :dw 5 :dh 11)
    (clonsol:sspr 8 8 8 8 60 60 :dw 64 :dh 64)
    (is (matches-golden-p "sspr"))))

;;; Item 074: large stretches draw every visible pixel and skip the rest.

(defun sspr-huge-screen ()
  "The screen after the large stretches of item 074, sprite 2 (a framed box)."
  (clonsol:sspr 16 0 8 8 -1720 -960 :dw 2048 :dh 2048)
  (clonsol:sspr 8 0 8 8 -1200 100 :dw 1400 :dh 20))

(test sspr-past-1024
  (with-test-sprites
    (clonsol:sspr 24 0 8 8 -960 -960 :dw 2048 :dh 2048)
    (is (= (* 128 128) (count 11 clonsol::*screen*)))
    (fresh-screen 0)
    (clonsol:sspr 24 0 8 8 -1200 0 :dw 1400 :dh 64)
    (is (= (* 128 64) (count 11 clonsol::*screen*)))
    (fresh-screen 0)
    (clonsol:camera 1200 0)
    (clonsol:sspr 24 0 8 8 0 0 :dw 1400 :dh 64)
    (is (= (* 128 64) (count 11 clonsol::*screen*)))))

(test sspr-huge-golden
  (with-test-sprites
    (sspr-huge-screen)
    (is (matches-golden-p "sspr-huge"))
    (fresh-screen 1)
    (clonsol:camera 1000 40)
    (clonsol:sspr 16 0 8 8 -720 -920 :dw 2048 :dh 2048)
    (clonsol:sspr 8 0 8 8 -200 140 :dw 1400 :dh 20)
    (is (matches-golden-p "sspr-huge"))))

;;; Item 151: a blit visits only the destination pixels inside the clip,
;;; and TILEMAP only the tiles that can touch it.

(test sspr-off-screen-is-free
  (with-test-sprites
    (clonsol:sspr 8 0 8 8 200 200 :dw 1000 :dh 1000)
    (clonsol:sspr 8 0 8 8 -2000 0 :dw 1000 :dh 1000)
    (clonsol:clip 10 10 0 0)
    (clonsol:sspr 8 0 8 8 0 0 :dw 1000 :dh 1000)
    (is (= (* 128 128) (count 1 clonsol::*screen*)))
    (clonsol:clip 10 10 2 3)
    (clonsol:sspr 24 0 8 8 -500 -500 :dw 1000 :dh 1000)
    (is (= 6 (count 11 clonsol::*screen*)))
    (is (= 11 (clonsol:pget 11 12)))))

(test spr-at-the-sheet-edges
  (with-test-sprites
    (clonsol:sset 127 0 9)
    (clonsol:sset 0 127 9)
    (clonsol:sspr 120 0 16 8 0 0)
    (is (= 9 (clonsol:pget 7 0)))
    (is (= 1 (clonsol:pget 8 0)) "columns past the sheet draw nothing")
    (clonsol:sspr 120 0 16 8 0 20 :flip-x t)
    (is (= 9 (clonsol:pget 8 20)))
    (is (= 1 (clonsol:pget 7 20)))
    (clonsol:sspr -8 120 16 16 40 40 :flip-y t)
    (is (= 9 (clonsol:pget 48 48)))
    (is (= 1 (clonsol:pget 47 48)))
    (is (= 1 (clonsol:pget 48 47)))))

(defun count-tile-draws (thunk)
  "The number of tiles THUNK draws."
  (let ((calls 0))
    (sb-int:encapsulate 'clonsol::draw-tile 'count-calls
                        (lambda (f &rest args) (incf calls) (apply f args)))
    (unwind-protect (funcall thunk)
      (sb-int:unencapsulate 'clonsol::draw-tile 'count-calls))
    calls))

(test tilemap-visits-only-tiles-on-the-screen
  (with-test-sprites
    (fill clonsol::*tile-map* 3)
    (is (= 256 (count-tile-draws (lambda () (clonsol:tilemap :w 128 :h 64)))))
    (clonsol:camera 3 5)
    (is (= (* 17 17) (count-tile-draws (lambda () (clonsol:tilemap :w 128 :h 64)))))
    (is (= (* 128 128) (count 11 clonsol::*screen*)))
    (clonsol:camera 1000 300)
    (is (= (* 3 17) (count-tile-draws (lambda () (clonsol:tilemap :w 128 :h 64)))))
    (clonsol:camera)
    (clonsol:clip 20 20 10 1)
    (is (= 2 (count-tile-draws (lambda () (clonsol:tilemap :w 128 :h 64)))))
    (is (= 0 (count-tile-draws (lambda () (clonsol:tilemap :x 30 :w 128 :h 64)))))))

(test flags
  (with-test-sprites
    (is (= 0 (clonsol:fget 1)))
    (clonsol:fset 1 0 t)
    (clonsol:fset 1 2 t)
    (is (= 5 (clonsol:fget 1)))
    (is (clonsol:fget 1 2))
    (is (not (clonsol:fget 1 1)))
    (clonsol:fset 1 0 nil)
    (is (= 4 (clonsol:fget 1)))
    (clonsol:fset 1 #b10000001)
    (is (= 129 (clonsol:fget 1)))
    (is (clonsol:fget 1 7))))

(test map-tiles
  (with-test-sprites
    (is (= 0 (clonsol:mget 0 0)))
    (clonsol:mset 3 4 17)
    (is (= 17 (clonsol:mget 3 4)))
    (is (= 0 (clonsol:mget -1 0)))
    (is (= 0 (clonsol:mget 0 64)))
    (finishes (clonsol:mset 128 0 1))
    (clonsol:mset 127 63 2)
    (is (= 2 (clonsol:mget 127 63)))))

(defun make-test-map ()
  (dotimes (x 16)
    (clonsol:mset x 0 2)
    (clonsol:mset x 15 2))
  (dotimes (y 16)
    (clonsol:mset 0 y 2)
    (clonsol:mset 15 y 2))
  (clonsol:mset 5 5 1)
  (clonsol:mset 6 5 3)
  (clonsol:mset 7 7 17)
  (clonsol:fset 2 0 t)
  (clonsol:fset 3 0 t)
  (clonsol:fset 3 1 t))

(test tilemap-golden
  (with-test-sprites
    (make-test-map)
    (clonsol:tilemap)
    (is (matches-golden-p "tilemap"))))

(test tilemap-partial-offset-golden
  (with-test-sprites
    (make-test-map)
    (clonsol:tilemap :cx 4 :cy 4 :x 20 :y 30 :w 5 :h 4)
    (clonsol:camera 4 0)
    (clonsol:tilemap :cx 0 :cy 14 :x 0 :y 100 :w 20 :h 3)
    (is (matches-golden-p "tilemap-partial"))))

(test tilemap-layers
  (with-test-sprites
    (make-test-map)
    (clonsol:tilemap :layer 1)
    (is (= 12 (clonsol:pget 0 0)) "sprite 2 has flag 0")
    (is (= 11 (clonsol:pget 48 40)) "sprite 3 has flags 0 and 1")
    (is (= 1 (clonsol:pget 43 41)) "sprite 1 has no flags")
    (fresh-screen 1)
    (clonsol:tilemap :layer 3)
    (is (= 1 (clonsol:pget 0 0)) "sprite 2 lacks flag 1")
    (is (= 11 (clonsol:pget 48 40)))
    (fresh-screen 1)
    (clonsol:tilemap :layer 1)
    (is (matches-golden-p "tilemap-layer"))))

(test changing-the-sheet-shows-at-once
  (with-test-sprites
    (clonsol:spr 3 0 0)
    (is (= 11 (clonsol:pget 0 0)))
    (clonsol:sset 24 0 4)
    (clonsol:spr 3 0 0)
    (is (= 4 (clonsol:pget 0 0)))))

(test sprites-off-screen-never-signal
  (with-test-sprites
    (finishes
      (clonsol:spr 1 -1000000 1000000 :w 100 :h 100)
      (clonsol:spr 300 64 64)
      (clonsol:sspr -50 -50 500 500 -10 -10 :dw 100000 :dh 3)
      (clonsol:sspr 0 0 0 0 0 0)
      (clonsol:tilemap :cx -10 :cy 60 :x -1000 :w 1000 :h 1000))))

(test sheet-hex-rows-round-trip
  (with-test-sprites
    (make-test-map)
    (let ((sheet (clonsol::make-sheet))
          (tile-map (clonsol::make-tile-map))
          (map-rows (clonsol::map-hex-rows)))
      (is (= 64 (length map-rows)))
      (is (= 256 (length (first map-rows))))
      (is (string= "02020202" (subseq (first map-rows) 0 8)))
      (is (equalp clonsol::*sheet*
                  (clonsol::read-sheet-hex-rows (clonsol::sheet-hex-rows) sheet)))
      (is (equalp clonsol::*tile-map* (clonsol::read-map-hex-rows map-rows tile-map))))))
