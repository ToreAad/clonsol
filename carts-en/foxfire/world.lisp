(in-package #:cart.foxfire)

;;; WORLD: the areas on the map, what the tiles are made of, and the things
;;; that stand in them.
;;;
;;; The whole game lies on one map (F4). Each area is a rectangle of tiles.
;;; The sprites have flags (F3) that say what a tile does:
;;;
;;;   flag 0  solid ground           flag 4  can be smashed with a fire dash
;;;   flag 1  bridge and cloud:      flag 5  fragile: slides away when you
;;;           solid only from above          stand on it
;;;   flag 2  dangerous (spikes)     flag 7  is drawn as part of the level
;;;   flag 3  slippery (ice)
;;;
;;; Tiles without flag 7 are not drawn by TILEMAP. They are marks: there
;;; stands an ember, a cairn, an icicle or someone you meet. That way you
;;; can move everything in the map editor without changing the code.

(defparameter *areas*
  '((forest :name "Birch Forest" :x 0 :y 0 :width 64 :height 16 :tune forest :next cave)
    (cave :name "Troll Cave" :x 64 :y 0 :width 64 :height 32 :tune cave :next mountain)
    (mountain :name "Skypeak" :x 0 :y 16 :width 24 :height 48 :tune mountain :next summit)
    (summit :name "The Summit" :x 24 :y 48 :width 64 :height 16 :tune northern-lights :next nil))
  "The areas: the name, and then where on the map they lie (in tiles) and what belongs to them.")

(defvar *area* 'forest "The name of the area the fox is in.")
(defvar *left* 0 "The left edge of the area, in pixels.")
(defvar *right* 512 "The right edge of the area, in pixels.")
(defvar *top* 0 "The top edge of the area, in pixels.")
(defvar *bottom* 128 "The bottom edge of the area, in pixels.")

(defun about-area (property &optional (area *area*))
  "Look up PROPERTY for an area, for example (about-area :name)."
  (getf (rest (assoc area *areas*)) property))

(defun set-area (name)
  "Make NAME the area the fox is in, and work out its edges."
  (setf *area* name
        *left* (* 8 (about-area :x))
        *top* (* 8 (about-area :y))
        *right* (+ *left* (* 8 (about-area :width)))
        *bottom* (+ *top* (* 8 (about-area :height))))
  (make-filling))

;;; Filling. Most of the tiles in a level are rock with nothing on it:
;;; sprite 32 (stone) and 48 (cave stone), which are a single colour. They
;;; do not have flag 7, so TILEMAP skips them. Instead we find out once,
;;; when the fox comes to an area, where they lie in a row, and draw each
;;; run as one rectangle. One rectangle is much faster to draw than many
;;; sprites, and you notice it when the game runs as a web page.

(defvar *filling* (make-array 0)
  "For each row of tiles in the area: the runs of filling, as lists
(X0 X1 COLOUR) in pixels.")

(defun filling-colour (sprite)
  "The colour a tile of filling is drawn in, or NIL for all other sprites."
  (case sprite (32 5) (48 2)))

(defun filling-in-row (ty)
  "The runs of filling in map row TY, from left to right in the area."
  (let ((runs '())
        (start nil)
        (colour nil)
        (tx0 (about-area :x))
        (width (about-area :width)))
    (dotimes (i (+ width 1))
      (let ((new (and (< i width) (filling-colour (mget (+ tx0 i) ty)))))
        (unless (eql new colour)
          (when colour
            (push (list (* 8 (+ tx0 start)) (- (* 8 (+ tx0 i)) 1) colour) runs))
          (setf start i colour new))))
    runs))

(defun make-filling ()
  "Find the filling in the area the fox is in."
  (let ((height (about-area :height)))
    (setf *filling* (make-array height))
    (dotimes (i height)
      (setf (aref *filling* i) (filling-in-row (+ (about-area :y) i))))))

;;; The tiles.

(defun tile (x y)
  "The sprite on the map where the point X, Y is."
  (mget (floor x 8) (floor y 8)))

(defun inside-p (x y)
  "True if the point X, Y is inside the area."
  (and (>= x *left*) (< x *right*) (>= y *top*) (< y *bottom*)))

(defun solid-p (x y)
  "True if the point X, Y is inside solid ground. The edges to the left and
right are walls; above and below the area there is air."
  (cond ((or (< x *left*) (>= x *right*)) t)
        ((or (< y *top*) (>= y *bottom*)) nil)
        (t (fget (tile x y) 0))))

(defun tile-has-p (x y flag)
  "True if the tile at the point X, Y is in the area and has FLAG."
  (and (inside-p x y) (fget (tile x y) flag)))

(defun dangerous-p (x y)
  "True if the point X, Y hits the spikes themselves in a dangerous tile.
SGET looks in the sprite sheet to see if that very pixel of the sprite is drawn."
  (and (tile-has-p x y 2)
       (let ((n (tile x y)))
         (/= 0 (sget (+ (* 8 (mod n 16)) (mod x 8))
                     (+ (* 8 (floor n 16)) (mod y 8)))))))

;;; Changes to the map. Ice that is smashed and snow that slides are taken
;;; away with MSET. We remember what was there, so everything can be put back.

(defvar *changed* '() "The tiles the game has changed, as lists (X Y SPRITE-BEFORE).")

(defun change-tile (tx ty sprite)
  "Put SPRITE in tile TX, TY, and remember what was there."
  (unless (find-if (lambda (c) (and (= tx (first c)) (= ty (second c)))) *changed*)
    (push (list tx ty (mget tx ty)) *changed*))
  (mset tx ty sprite))

(defun restore-map ()
  "Put all changed tiles back to what they were."
  (dolist (c *changed*)
    (mset (first c) (second c) (third c)))
  (setf *changed* '()))

;;; The marks: which sprites on the map are things, and where they stand.

(defparameter *mark-sprites*
  '((12 ember) (25 cairn) (22 icicle) (20 gloombug) (23 spring)
    (16 owl) (18 hare) (112 grandma) (130 reindeer) (141 troll)
    (120 flame) (224 start) (225 exit) (166 exit) (167 exit))
  "The number of a sprite and what kind of thing stands there.")

(defvar *marks* '() "All the marks on the map, as lists (KIND TILE-X TILE-Y).")

(defun read-marks ()
  "Go through the whole map and find the marks."
  (let ((found '()))
    (dotimes (ty 64)
      (dotimes (tx 128)
        (let ((kind (second (assoc (mget tx ty) *mark-sprites*))))
          (when kind
            (push (list kind tx ty) found)))))
    (setf *marks* (nreverse found))))

(defun mark-in-area-p (mark &optional (area *area*))
  (let ((tx (second mark))
        (ty (third mark))
        (x (about-area :x area))
        (y (about-area :y area)))
    (and (>= tx x) (< tx (+ x (about-area :width area)))
         (>= ty y) (< ty (+ y (about-area :height area))))))

(defun find-mark (kind &optional (area *area*))
  "The first mark of KIND in the area, or NIL."
  (find-if (lambda (mark) (and (eq kind (first mark)) (mark-in-area-p mark area)))
           *marks*))

(defun count-marks (kind)
  (count kind *marks* :key #'first))
