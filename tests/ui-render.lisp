(in-package #:clonsol-tests)

;;; The UI layer, drawn on an image in memory without a graphics card. These check layout properties, not exact antialiased pixels.

(def-suite ui-render-suite :in clonsol-suite)
(in-suite ui-render-suite)

(defmacro with-surface-ui ((&key (width 320) (height 200) (size 16)) &body body)
  "Run BODY with *UI* drawing on a fresh WIDTH by HEIGHT image, cleared to
the background, and settings in a temporary directory."
  `(let ((old-config (uiop:getenv "XDG_CONFIG_HOME"))
         (config (temporary-directory)))
     (setf (uiop:getenv "XDG_CONFIG_HOME") (namestring config))
     (let ((clonsol::*ui* (clonsol::make-memory-ui ,width ,height :size ,size))
           (clonsol::*settings* :unloaded))
       (unwind-protect (progn (clonsol::ui-clear :background) ,@body)
         (setf (uiop:getenv "XDG_CONFIG_HOME") (or old-config ""))
         (uiop:delete-directory-tree config :validate t)))))

(defun ui-pixel (pixels x y)
  (logand #xffffff (aref pixels (+ x (* y (clonsol::ui-width clonsol::*ui*))))))

(defun inked-box (&optional (background (clonsol::ui-color-rgb :background)))
  "The bounding box (x0 y0 x1 y1) of pixels that differ from BACKGROUND, or nil."
  (let ((pixels (clonsol::read-ui-pixels))
        (width (clonsol::ui-width clonsol::*ui*))
        x0 y0 x1 y1)
    (dotimes (y (clonsol::ui-height clonsol::*ui*))
      (dotimes (x width)
        (unless (= background (ui-pixel pixels x y))
          (setf x0 (min x (or x0 x)) y0 (min y (or y0 y))
                x1 (max x (or x1 x)) y1 (max y (or y1 y))))))
    (and x0 (list x0 y0 x1 y1))))

(test monospace-metrics
  (with-surface-ui (:size 16)
    (let ((ui clonsol::*ui*))
      (is (< 6 (clonsol::ui-cell-width ui) 12))
      (is (< 16 (clonsol::ui-line-height ui) 26))
      (is (equal (list (* 3 (clonsol::ui-cell-width ui)) (* 2 (clonsol::ui-line-height ui)))
                 (multiple-value-list (clonsol::text-cell-position 3 2))))
      (is (= (floor 320 (clonsol::ui-cell-width ui)) (clonsol::ui-columns))))))

(test text-lands-in-its-cells
  (with-surface-ui ()
    (multiple-value-bind (x y) (clonsol::text-cell-position 4 3)
      (let ((end (clonsol::ui-text "(æøå)" x y)))
        (is (= end (+ x (* 5 (clonsol::ui-cell-width clonsol::*ui*)))))
        (destructuring-bind (x0 y0 x1 y1) (inked-box)
          (is (<= x x0) "starts in its first cell")
          (is (< x1 end) "ends in its last cell")
          (is (<= y y0))
          (is (< y1 (+ y (clonsol::ui-line-height clonsol::*ui*)))))))))

(test every-character-draws
  (with-surface-ui (:width 1200 :height 100)
    (dolist (char (coerce "()[]{}\"'`,;æøåÆØÅ–…•→√λ" 'list))
      (clonsol::ui-clear :background)
      (clonsol::ui-text (string char) 0 0)
      (is (not (null (inked-box))) "~C draws nothing" char))
    (is (string= "a?æ?" (clonsol::drawable-text (coerce (list #\a (code-char #x1F600) #\æ #\Newline) 'string)
                                                (clonsol::open-ui-font :regular)))
        "what the font lacks is a question mark")))

(test text-colours-and-styles
  (with-surface-ui ()
    (clonsol::ui-text "█████" 0 0 :color :error)
    (let ((pixels (clonsol::read-ui-pixels)))
      (is (= (clonsol::color-rgb 8) (ui-pixel pixels 3 8)) "full block in red"))
    (finishes (clonsol::ui-text-runs '(("(" :parens) ("defun" :keyword :bold)) 0 30))))

(test clipping-limits-drawing
  (with-surface-ui ()
    (clonsol::with-ui-clip (10 10 30 15)
      (clonsol::ui-fill-rect 0 0 320 200 :error)
      (clonsol::ui-text "clipped text everywhere" 0 10))
    (is (equal '(10 10 39 24) (inked-box)))
    (clonsol::ui-fill-rect 300 190 5 5 :ok)
    (is (equal '(10 10 304 194) (inked-box)) "the clip is gone afterwards")))

(test each-ui-has-its-own-canvas-of-an-owner
  ;; The window and the phone (item 093) may show an owner differently.
  (with-surface-ui ()
    (let* ((other (clonsol::make-memory-ui 64 64))
           (owner (list :editor))
           (indexed (make-array 4 :element-type '(unsigned-byte 8) :initial-contents '(8 8 8 8)))
           (mine (clonsol::ui-canvas owner 2 2))
           (theirs (clonsol::ui-canvas owner 2 2 other)))
      (is (eq mine (clonsol::ui-canvas owner 2 2)) "made once for each UI")
      (is (not (eq mine theirs)))
      (let ((clonsol::*ui* other))
        (clonsol::ui-clear :background)
        (clonsol::draw-canvas (clonsol::update-canvas theirs indexed) 4 4 :zoom 2)
        (is (= (clonsol::color-rgb 8) (ui-pixel (clonsol::read-ui-pixels) 4 4))
            "the other UI draws the owner's canvas")))))

(test canvases-scale-with-nearest-neighbour
  (with-surface-ui ()
    (let ((canvas (clonsol::make-ui-canvas 2 2))
          (indexed (make-array 4 :element-type '(unsigned-byte 8) :initial-contents '(8 11 12 10))))
      (clonsol::update-canvas canvas indexed)
      (clonsol::draw-canvas canvas 20 30 :zoom 4)
      (let ((pixels (clonsol::read-ui-pixels)))
        (is (= (clonsol::color-rgb 8) (ui-pixel pixels 20 30)))
        (is (= (clonsol::color-rgb 8) (ui-pixel pixels 23 33)))
        (is (= (clonsol::color-rgb 11) (ui-pixel pixels 24 30)))
        (is (= (clonsol::color-rgb 12) (ui-pixel pixels 20 34)))
        (is (= (clonsol::color-rgb 10) (ui-pixel pixels 27 37))))
      (is (equal '(20 30 27 37) (inked-box))))))

(test lines-have-their-ends
  (with-surface-ui ()
    (clonsol::ui-line 10 20 30 20 :error)
    (is (equal '(10 20 30 20) (inked-box)))
    (clonsol::ui-clear :background)
    (clonsol::ui-rect 5 6 7 8 :error)
    (is (equal '(5 6 11 13) (inked-box)))
    (let ((pixels (clonsol::read-ui-pixels)))
      (is (= (clonsol::ui-color-rgb :background) (ui-pixel pixels 6 7)) "not filled"))))

;;; Labels, in the proportional font, and the shapes behind widgets.

(test labels-are-measured-and-cut
  (with-surface-ui ()
    (is (< (clonsol::label-pixels "illi") (clonsol::label-pixels "mamm")) "each letter has its own width")
    (is (= 0 (clonsol::label-pixels "")))
    (let ((end (clonsol::ui-label "Følg ▶ Spill" 20 30)))
      (is (<= (abs (- end 20 (clonsol::label-pixels "Følg ▶ Spill"))) 1) "it ends where its width says")
      (destructuring-bind (x0 y0 x1 y1) (inked-box)
        (is (<= 19 x0) "it starts at its x")
        (is (<= x1 (1+ end)))
        (is (<= 30 y0 y1 (+ 30 (clonsol::ui-line-height clonsol::*ui*))) "and stays in its line")))
    (is (string= "Kopier" (clonsol::fit-label "Kopier" 200)))
    (let ((cut (clonsol::fit-label "Ved siden av hverandre" 80)))
      (is (<= (clonsol::label-pixels cut) 80) "cut to the room there is")
      (is (char= #\… (char cut (1- (length cut)))) "with a sign that it is"))))

(test a-round-rectangle-fills-its-box-but-the-corners
  (with-surface-ui ()
    (clonsol::ui-round-rect 10 20 40 30 :color :accent :radius 8)
    (let ((pixels (clonsol::read-ui-pixels)))
      (is (= (clonsol::ui-color-rgb :accent) (ui-pixel pixels 30 35)))
      (is (= (clonsol::ui-color-rgb :background) (ui-pixel pixels 10 20)) "round at the corner"))
    (is (equal '(10 20 49 49) (inked-box)))))

(test font-size-changes-reflow
  (with-surface-ui (:size 16)
    (let ((ui clonsol::*ui*)
          (width (clonsol::ui-cell-width clonsol::*ui*)))
      (is (= 20 (clonsol::set-ui-font-size 20)))
      (is (< width (clonsol::ui-cell-width ui)))
      (is (= 20 (clonsol::setting :font-size)) "the size is kept")
      (is (= 21 (clonsol::set-ui-font-size 21)))
      (let ((clonsol::*input* (clonsol::make-input)))
        (clonsol::input-key-down clonsol::*input* :+ :modifiers '(:ctrl))
        (clonsol::settings-part)
        (setf clonsol::*settings* :unloaded)
        (is (not (eql 21 (clonsol::setting :font-size))) "not written while the key is held")
        (clonsol::set-ui-font-size 21)
        (clonsol::input-key-up clonsol::*input* :+)
        (clonsol::settings-part))
      (setf clonsol::*settings* :unloaded)
      (is (= 21 (clonsol::setting :font-size)) "written when it is let go, and read back")
      (is (= 72 (clonsol::set-ui-font-size 500 :save nil)) "sizes are clamped")
      (finishes (clonsol::ui-text "stor" 0 0)))))

(test default-font-size-follows-the-window
  (is (= 18 (clonsol::default-font-size 1080)))
  (is (= 13 (clonsol::default-font-size 800)))
  (with-surface-ui (:size 16)
    (clonsol::resize-ui 640 1080)
    (is (= 18 (clonsol::ui-size clonsol::*ui*)) "no saved size: follow the height")
    (is (= 640 (clonsol::ui-width clonsol::*ui*)))
    (clonsol::set-ui-font-size 15)
    (clonsol::resize-ui 640 400)
    (is (= 15 (clonsol::ui-size clonsol::*ui*)) "a saved size stays")))

(defun code-screen-lines (columns rows)
  (loop for row below rows
        collect (list (list "(" :parens) (list "defun" :keyword) (list " linje-" :definition)
                      (list (princ-to-string row) :number)
                      (list (subseq (format nil " (x) \"blåbær æøå\" ; ~A" (make-string columns :initial-element #\x))
                                    0 (max 0 (- columns 20)))
                            :text))))

(test redrawing-a-screen-of-code-is-fast
  ;; A full 1920x1080 screen of coloured code with the software renderer.
  (with-surface-ui (:width 1920 :height 1080 :size 18)
    (let* ((rows (clonsol::ui-rows))
           (lines (code-screen-lines (clonsol::ui-columns) rows))
           (start (get-internal-real-time)))
      (dotimes (repeat 10)
        (clonsol::ui-clear :background)
        (loop for runs in lines
              for row from 0
              do (clonsol::ui-text-runs runs 0 (* row (clonsol::ui-line-height clonsol::*ui*))))
        (clonsol::read-ui-pixels))
      (let ((seconds (/ (- (get-internal-real-time) start) internal-time-units-per-second 10.0)))
        (format t "~&  ~D rows of code redrawn in ~,1F ms~%" rows (* 1000 seconds))
        (is (>= rows 40))
        ;; One frame at 30 fps is 33 ms; allow for a busy test machine.
        (is-in-time (< seconds 1/20) "one redraw took ~,1F ms" (* 1000 seconds))))))
