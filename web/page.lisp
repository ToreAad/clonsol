;;; page.lisp — play a finished cart in a browser page (design.md, "Games in a
;;; browser"; backlog item 203). The page (web/index.html) starts MAIN with the
;;; cart in the file /game.cart and its language in /language. raclette,
;;; compiled to WebAssembly with this file, gives the window, the input and the
;;; sound; src/player.lisp plays the cart.

(defpackage #:clonsol.page
  (:use #:cl #:clonsol.runtime)
  (:local-nicknames (#:rl #:raclette))
  (:export #:main))

(in-package #:clonsol.page)

;;; There is no ASDF in a page to ask for the version (src/state.lisp).
(macrolet ((asd-version ()
             (with-open-file (in (merge-pathnames "../clonsol.asd" (or *compile-file-truename* *load-truename*)))
               (getf (cddr (read in)) :version))))
  (setf *version* (asd-version)))

(defvar *begun* nil
  "True once a key, a button or the screen was pressed: browsers play no sound before that.")
(defvar *owed* 0 "The part of a game frame that has gone by since the last one ran.")

(defun read-text (path)
  (with-open-file (in path :external-format :utf-8)
    (with-output-to-string (out)
      (loop for char = (read-char in nil) while char do (write-char char out)))))

;;; Input.

(defparameter *pad-buttons*
  '((:south :a) (:east :b) (:west :x) (:north :y)
    (:up :dpad-up :left-y -1) (:down :dpad-down :left-y 1)
    (:left :dpad-left :left-x -1) (:right :dpad-right :left-x 1))
  "raclette's name of a button, clonsol's, and which way to push the left stick for the same.")

(defvar *pads* (make-array (list +players+ (length *pad-buttons*)) :initial-element nil)
  "What each player's game controller held in the last frame.")

(defun read-pads ()
  "Tell the game which buttons of the controllers went down or up. The first two
controllers are the players."
  (let ((ids (sort (rl:gamepads) #'<)))
    (dotimes (player +players+)
      (let ((id (nth player ids)))
        (loop for (button name axis way) in *pad-buttons*
              for i from 0
              for down = (and id (or (rl:gamepad-down-p button id) (rl:gamepad-pressed-p button id)
                                     (and axis (> (* way (rl:gamepad-axis axis id)) 0.5))))
              unless (eq (not down) (not (aref *pads* player i)))
                do (setf (aref *pads* player i) down)
                   (player-pad player name (and down t))
                   (when down (setf *begun* t)))))))

(defun read-events ()
  "Tell the game what the keyboard and the mouse did."
  (dolist (event (rl:events))
    (destructuring-bind (kind &optional what repeated &rest more) event
      (declare (ignore more))
      (case kind
        (:key-down
         ;; With Ctrl and the like a key is the browser's.
         (unless (or repeated (rl:key-down-p :ctrl) (rl:key-down-p :alt) (rl:key-down-p :super))
           (setf *begun* t)
           (player-key what t)))
        (:key-up (player-key what nil))
        ((:mouse-down :mouse-up)
         (when (eq kind :mouse-down) (setf *begun* t))
         (let ((number (position what '(nil :left :middle :right))))
           (when number (input-mouse-button *input* number (eq kind :mouse-down)))))
        (:focus-lost (input-release-all *input*)))))
  (input-mouse-motion *input* (rl:mouse-x) (rl:mouse-y) :kind (rl:pointer-kind)))

;;; The screen.

(defvar *picture* (rl:make-image +screen-width+ +screen-height+ :filter :nearest) "The game's screen.")
(defvar *colors* (make-array 16 :element-type '(unsigned-byte 32)) "The palette as raclette's colours.")

(defun copy-screen ()
  "Copy the game's screen to *PICTURE*."
  (let ((pixels (rl:image-pixels *picture*)) (colors *colors*) (screen *screen*))
    (declare (type (simple-array (unsigned-byte 32) (*)) pixels colors) (type framebuffer screen)
             (optimize (speed 3) (safety 0)))
    ;; ECL makes a bignum of a colour on its way between the vectors, unless it
    ;; stops in a variable of its type.
    (dotimes (i +screen-pixels+)
      (let ((color (aref colors (logand 15 (aref screen i)))))
        (declare (type (unsigned-byte 32) color))
        (setf (aref pixels i) color))))
  (rl:touch *picture*))

(defun draw-screen ()
  "Draw the game in the middle of the window, each of its pixels a whole number of the screen's."
  (let* ((density (rl:window-density)) (width (rl:window-width)) (height (rl:window-height))
         (scale (/ (max 1 (floor (* density (min width height)) +screen-width+)) density))
         (size (* scale +screen-width+)))
    (flet ((middle (room) (/ (floor (* density (- room size)) 2) density)))
      (let ((x (middle width)) (y (middle height)))
        (set-game-view *input* x y scale)
        (rl:draw-image *picture* x y :width size :height size)))))

(defun draw-notice (heading text color &key top)
  "Write HEADING, and TEXT in COLOR under it, over the game: in the middle, or at
the TOP, where a phone's buttons do not cover a long text."
  (let* ((width (rl:window-width)) (room (min 600 (- width 32)))
         (lines (rl:wrap-text text room :size 16))
         (y (if top 24 (- (/ (rl:window-height) 2) (/ (* 24 (+ 2 (length lines))) 2)))))
    (flet ((centered (line y size color)
             (rl:draw-text line (/ (- width (rl:text-width line :size size)) 2) y color :size size)))
      (rl:draw-rectangle 0 0 width (rl:window-height) #x000000B8)
      (centered heading y 24 #xF4F1E8FF)
      (loop for line in lines for i from 0
            do (centered line (+ y 40 (* 24 i)) 16 color)))))

;;; The loop.

(defun game-title ()
  (princ-to-string (or (getf (cart-metadata *cart*) :name) (cart-name *cart*))))

(defun run-owed-frames ()
  "Run the game's frames that are due. Drawing is what takes time, so when the
page has fallen behind it catches up by up to four frames that are not drawn:
the picture gets jerkier, but the game keeps its speed (item 125). True if any ran."
  (setf *owed* (min 5 (+ *owed* (* (rl:frame-time) *frame-rate*))))
  (when (>= *owed* 1)
    (loop while (>= *owed* 1)
          do (decf *owed*)
             (player-frame (< *owed* 1) nil))
    (copy-screen)
    t))

(defun keep-sound-whole ()
  "Have more sound wait after a frame that took longer than what waited, which was
heard as a hole. A slow machine soon has enough, and a fast one keeps the sound
close to the picture (item 125)."
  (when (> (rl:frame-time) rl:*sound-ahead*)
    (setf rl:*sound-ahead* (min 0.3 (+ rl:*sound-ahead* 0.03)))))

(defvar *look* nil "What the picture shown depends on, besides the game's screen.")

(defun frame ()
  "One frame of the page. A screen shows two of them or more for each of a game's, and
a picture with nothing new in it is not drawn again."
  (read-events)
  (read-pads)
  (when *begun* (keep-sound-whole))
  (let ((new (and *begun* (run-owed-frames)))
        (look (list *begun* (player-error) (rl:window-width) (rl:window-height) (rl:window-density))))
    (cond ((or new (not (equal look *look*)))
           (setf *look* look)
           (draw-page))
          (t (rl:keep-picture)))))

(defun draw-page ()
  "Draw the game, or what is wrong with it."
  (rl:clear rl:+black+)
  ;; The game's screen has the error too, cut to fit; the page shows all of it.
  (cond ((player-error) (draw-notice (game-title) (player-error) #xF5C9A0FF :top t))
        (t (draw-screen)
           (unless *begun* (draw-notice (game-title) (msg :web-export-start) #xF4F1E8FF)))))

(defun main ()
  "Load the cart and show it, with clonsol's own texts in the page's language.
The page calls this once."
  (set-language (or (language-named (read-text "/language")) *default-language*))
  (dotimes (i 16) (setf (aref *colors* i) (logior (ash (color-rgb i) 8) 255)))
  (player-load (read-text "/game.cart"))
  (copy-screen)
  (rl:play-sound (rl:make-sound-stream (lambda () (render-safely *audio-state*)) :rate +sample-rate+))
  (rl:run 'frame :title (game-title) :samples 0))
