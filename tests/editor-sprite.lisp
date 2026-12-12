(in-package #:clonsol-tests)

;;; The sprite editor: each tool on the resulting sheet, undo, and the mouse.

(def-suite editor-sprite-suite :in clonsol-suite)
(in-suite editor-sprite-suite)

(defmacro with-sprite-editor ((editor &key (sprite 0)) &body body)
  `(let ((clonsol::*sheet* (clonsol::make-sheet))
         (clonsol::*sprite-flags* (clonsol::make-sprite-flags))
         (clonsol::*cart* nil))
     (let ((,editor (make-instance 'clonsol::sprite-editor)))
       (clonsol::select-sprite ,editor ,sprite)
       ,@body)))

(defun sprite-rows (sprite)
  "Sprite SPRITE as 8 strings of hex digits, . for 0."
  (multiple-value-bind (ox oy) (clonsol::sprite-origin sprite)
    (loop for y below 8
          collect (coerce (loop for x below 8
                                for c = (clonsol:sget (+ ox x) (+ oy y))
                                collect (if (zerop c) #\. (char-downcase (digit-char c 16))))
                          'string))))

(defun use-tool (editor tool x0 y0 x1 y1)
  "Use TOOL as one undoable stroke, in the sprite's own pixel coordinates."
  (setf (clonsol::editor-tool editor) tool)
  (multiple-value-bind (ox oy) (clonsol::sprite-origin (clonsol::editor-sprite editor))
    (clonsol::change-sheet editor "test"
                           (lambda () (clonsol::apply-tool editor tool (+ ox x0) (+ oy y0) (+ ox x1) (+ oy y1))))))

(test pencil-line-rectangle-and-circle
  (with-sprite-editor (editor)
    (setf (clonsol::editor-colour editor) 8)
    (use-tool editor :pencil 0 0 0 0)
    (use-tool editor :line 1 7 7 1)
    (setf (clonsol::editor-colour editor) 12)
    (use-tool editor :rectangle 2 2 5 4)
    (is (equal '("8......."
                 ".......8"
                 "..cccc8."
                 "..c..c.."
                 "..cccc.."
                 "...8...."
                 "..8....."
                 ".8......")
               (sprite-rows 0)))
    (clonsol::undo (clonsol::editor-undo editor))
    (clonsol::undo (clonsol::editor-undo editor))
    (clonsol::undo (clonsol::editor-undo editor))
    (setf (clonsol::editor-colour editor) 10)
    (use-tool editor :circle 3 3 3 6)
    (is (equal '("..aaa..."
                 ".a...a.."
                 "a.....a."
                 "a.....a."
                 "a.....a."
                 ".a...a.."
                 "..aaa..."
                 "........")
               (sprite-rows 0)))))

(test drawing-stays-in-the-sprite
  (with-sprite-editor (editor :sprite 1)
    (use-tool editor :line 0 0 20 0)
    (is (every #'zerop (subseq clonsol::*sheet* 16 24)) "sprite 2 untouched")))

(test fill
  (with-sprite-editor (editor)
    (setf (clonsol::editor-colour editor) 9)
    (use-tool editor :rectangle 0 0 4 4)
    (setf (clonsol::editor-colour editor) 3)
    (use-tool editor :fill 2 2 2 2)
    (is (equal "93339..." (second (sprite-rows 0))) "inside the border")
    (use-tool editor :fill 6 6 6 6)
    (is (equal "93339333" (second (sprite-rows 0))) "the outside up to the border")
    (is (equal "33333333" (sixth (sprite-rows 0))))))

(test colour-picker
  (with-sprite-editor (editor)
    (clonsol:sset 3 3 14)
    (setf (clonsol::editor-tool editor) :picker)
    (clonsol::apply-tool editor :picker 3 3 3 3)
    (is (= 14 (clonsol::editor-colour editor)))))

(test select-copy-paste-and-move
  (with-sprite-editor (editor)
    (setf (clonsol::editor-colour editor) 7)
    (use-tool editor :rectangle 0 0 1 1)
    (clonsol::apply-tool editor :select 0 0 1 1)
    (clonsol::copy-to-clipboard editor)
    (clonsol::paste-clipboard editor 4 4)
    (is (equal "....77.." (fifth (sprite-rows 0))))
    (clonsol::move-selection-to editor 2 6)
    (is (equal '("........" "........") (subseq (sprite-rows 0) 0 2)) "moved away")
    (is (equal "..77...." (seventh (sprite-rows 0))))
    (clonsol::undo (clonsol::editor-undo editor))
    (is (equal "77......" (first (sprite-rows 0))) "undo puts it back")))

(test flip-rotate-and-shift
  (with-sprite-editor (editor)
    (clonsol:sset 0 0 8)
    (clonsol:sset 1 0 9)
    (flet ((key (k &optional modifiers)
             (clonsol::editor-key editor (clonsol::make-key-event k modifiers))))
      (key :h)
      (is (equal "......98" (first (sprite-rows 0))))
      (key :v)
      (is (equal "......98" (eighth (sprite-rows 0))))
      (key :t)
      (is (equal '("9......." "8.......") (subseq (sprite-rows 0) 6 8)) "turned clockwise")
      (key :right '(:shift))
      (is (equal '(".9......" ".8......") (subseq (sprite-rows 0) 6 8)))
      (key :down '(:shift))
      (is (equal ".8......" (first (sprite-rows 0))) "wraps around")
      (dotimes (i 5) (clonsol::undo (clonsol::editor-undo editor)))
      (is (equal "89......" (first (sprite-rows 0)))))))

;;; Item 064: selections at the edges.

(defun drag-select (editor x0 y0 x1 y1)
  "Two select strokes in sheet pixels: the first makes a selection, a second inside it moves it."
  (setf (clonsol::editor-tool editor) :select)
  (clonsol::start-stroke editor x0 y0)
  (clonsol::continue-stroke editor x1 y1)
  (clonsol::finish-stroke editor))

(defun selection-list (editor)
  (let ((s (clonsol::editor-selection editor)))
    (list (clonsol::selection-x s) (clonsol::selection-y s)
          (clonsol::selection-width s) (clonsol::selection-height s))))

(test a-selection-moved-past-the-sheet-stays-on-it
  (with-sprite-editor (editor :sprite 255)
    (clonsol:sset 120 120 8)
    (drag-select editor 120 120 127 127)
    (drag-select editor 120 120 127 127)
    (is (equal '(120 120 8 8) (selection-list editor)) "a full selection cannot move")
    (flet ((key (k &optional modifiers)
             (finishes (clonsol::editor-event editor (clonsol::make-key-event k modifiers)))))
      (key :c '(:ctrl)) (key :h) (key :v) (key :t) (key :right '(:shift)) (key :down '(:shift)))
    (is (equal ".8......" (first (sprite-rows 255))) "h, v, t and the shifts stayed in the sprite")
    (is (= 1 (count 8 clonsol::*sheet*)))))

(test a-moved-selection-never-takes-the-neighbours-pixels
  (with-sprite-editor (editor :sprite 1)
    (loop for x from 16 below 24 do (loop for y below 8 do (clonsol:sset x y 9)))
    (clonsol:sset 8 0 8)
    (drag-select editor 8 0 11 7)
    (drag-select editor 8 0 14 0)
    (is (equal '(12 0 4 8) (selection-list editor)) "clamped to the sprite's right edge")
    (clonsol::editor-event editor (clonsol::make-key-event :h))
    (is (equal ".......8" (first (sprite-rows 1))))
    (is (every (lambda (row) (string= row ".......") ) (mapcar (lambda (r) (subseq r 0 7)) (rest (sprite-rows 1)))))
    (is (every (lambda (row) (string= row "99999999")) (sprite-rows 2)) "sprite 2 is untouched")))

(test rotating-a-selection-that-is-not-square
  (with-sprite-editor (editor :sprite 0)
    (loop for x below 4 do (loop for y below 2 do (clonsol:sset x y 8)))
    (clonsol::select-region editor 0 0 3 1)
    (clonsol::editor-event editor (clonsol::make-key-event :t))
    (is (equal '("88......" "88......" "88......" "88......" "........")
               (subseq (sprite-rows 0) 0 5)) "the old pixels are gone")
    (is (equal '(0 0 2 4) (selection-list editor)) "the selection takes the new shape")
    (clonsol::undo (clonsol::editor-undo editor))
    (is (equal '("8888...." "8888....") (subseq (sprite-rows 0) 0 2)))
    (is (equal '(0 0 4 2) (selection-list editor)))
    (clonsol::select-region editor 0 6 3 7)
    (clonsol::editor-event editor (clonsol::make-key-event :t))
    (is (equal '(0 6 2 2) (selection-list editor)) "cut to the sprite")))

(test undoing-a-move-puts-the-selection-back
  (with-sprite-editor (editor :sprite 0)
    (clonsol:sset 0 0 8)
    (drag-select editor 0 0 1 1)
    (drag-select editor 0 0 3 3)
    (is (equal '(3 3 2 2) (selection-list editor)))
    (clonsol::undo (clonsol::editor-undo editor))
    (is (equal "8......." (first (sprite-rows 0))))
    (is (equal '(0 0 2 2) (selection-list editor)))
    (clonsol::redo (clonsol::editor-undo editor))
    (is (equal '(3 3 2 2) (selection-list editor)))))

(test a-dragged-selection-moves-before-the-release
  (with-sprite-editor (editor :sprite 0)
    (clonsol:sset 0 0 8)
    (drag-select editor 0 0 1 1)
    (clonsol::start-stroke editor 0 0)
    (clonsol::continue-stroke editor 2 1)
    (is (equal '("........" "..8.....") (subseq (sprite-rows 0) 0 2)) "seen at once")
    (is (equal '(2 1 2 2) (selection-list editor)) "the selection goes with it")
    (clonsol::continue-stroke editor 3 3)
    (is (equal "...8...." (fourth (sprite-rows 0))) "and on from where it began")
    (is (equal "........" (second (sprite-rows 0))) "leaving nothing behind")
    (clonsol::finish-stroke editor)
    (is (equal '(3 3 2 2) (selection-list editor)))
    (clonsol::undo (clonsol::editor-undo editor))
    (is (equal "8......." (first (sprite-rows 0))) "one undo takes the whole drag back")
    (is (equal '(0 0 2 2) (selection-list editor)))))

(test a-fast-pencil-stroke-leaves-no-gaps
  (with-sprite-editor (editor :sprite 0)
    (setf (clonsol::editor-tool editor) :pencil (clonsol::editor-colour editor) 8)
    (clonsol::start-stroke editor 0 0)
    (clonsol::continue-stroke editor 7 0)
    (clonsol::finish-stroke editor)
    (is (equal "88888888" (first (sprite-rows 0))))))

(test sprite-editor-flags
  (with-sprite-editor (editor :sprite 5)
    (clonsol::set-flag editor 2 t)
    (is (clonsol:fget 5 2))
    (is (clonsol::toggle-value (third (clonsol::editor-flag-toggles editor))))
    (clonsol::undo (clonsol::editor-undo editor))
    (is (not (clonsol:fget 5 2)))))

(test edits-reach-the-cart-and-the-running-game
  (with-cart-home
    (clonsol:new-cart "test-a")
    (with-test-loop
      (let ((clonsol::*sheet* (clonsol::make-sheet))
            (editor (make-instance 'clonsol::sprite-editor)))
        (clonsol::select-sprite editor 1)
        (define-test-cart-function draw () (clonsol:cls) (clonsol:spr 1 0 0))
        (clonsol::start-game '#:clonsol-test-cart)
        (clonsol::frame-step)
        (is (= 0 (clonsol:pget 2 2)))
        (setf (clonsol::editor-colour editor) 11)
        (use-tool editor :pencil 2 2 2 2)
        (clonsol::frame-step)
        (is (= 11 (clonsol:pget 2 2)) "the game shows it on the next frame")
        (is (= 11 (aref (clonsol::cart-sheet clonsol::*cart*) (+ 10 (* 2 128)))) "and the cart has it")))))

(test drawing-with-the-mouse
  (with-surface-ui (:width 900 :height 600)
    (with-sprite-editor (editor)
      (clonsol::layout-editor editor 0 30 900 570)
      (destructuring-bind (left top zoom) (clonsol::canvas-rect editor)
        (flet ((at (x y) (list (+ left (* x zoom) 1) (+ top (* y zoom) 1))))
          (setf (clonsol::editor-colour editor) 8)
          (apply #'clonsol::editor-press editor (at 1 1))
          (apply #'clonsol::editor-drag editor (at 3 1))
          (apply #'clonsol::editor-drag editor (at 3 3))
          (apply #'clonsol::editor-release editor (at 3 3))
          (is (equal '("........" ".888...." "...8...." "...8....") (subseq (sprite-rows 0) 0 4)))
          (setf (clonsol::editor-tool editor) :rectangle)
          (apply #'clonsol::editor-press editor (at 5 5))
          (apply #'clonsol::editor-drag editor (at 7 7))
          (apply #'clonsol::editor-drag editor (at 6 6))
          (apply #'clonsol::editor-release editor (at 6 6))
          (is (equal '(".....88." ".....88.") (subseq (sprite-rows 0) 5 7)) "the preview was replaced")
          (clonsol::undo (clonsol::editor-undo editor))
          (clonsol::undo (clonsol::editor-undo editor))
          (is (every #'zerop clonsol::*sheet*) "each stroke is one undo"))))))

(test choosing-tools-colours-and-sprites
  (with-surface-ui (:width 900 :height 600)
    (with-sprite-editor (editor)
      (clonsol::layout-editor editor 0 30 900 570)
      (clonsol::editor-key editor (clonsol::make-key-event :f))
      (is (eq :fill (clonsol::editor-tool editor)))
      (clonsol::editor-key editor (clonsol::make-key-event :down))
      (is (= 16 (clonsol::editor-sprite editor)) "the arrows go to the next sprite")
      (let ((palette (clonsol::editor-palette editor)))
        (clonsol::editor-press editor (+ 2 (clonsol::widget-x palette)) (+ 2 (clonsol::widget-y palette)))
        (is (= 0 (clonsol::editor-colour editor))))
      (finishes (clonsol::draw-editor editor 0 30 900 570))
      (is (inked-box)))))

(defun cart-pixel (x y)
  (aref (clonsol::cart-sheet clonsol::*cart*) (+ x (* y 128))))

(test the-game-s-changes-stay-out-of-the-cart-s-sheet
  ;; item 071: the editor reads, draws and undoes the cart's own sheet
  (with-cart-home
    (let ((clonsol::*sheet* (clonsol::make-sheet))
          (clonsol::*sprite-flags* (clonsol::make-sprite-flags)))
      (clonsol:new-cart "test-a")
      (clonsol:sset 0 0 9) (clonsol:sset 41 1 9) (clonsol:fset 5 2 t) ; as a game would
      (let ((editor (make-instance 'clonsol::sprite-editor)))
        (clonsol::select-sprite editor 5)
        (is (not (clonsol::toggle-value (third (clonsol::editor-flag-toggles editor)))) "shows the cart's flags")
        (use-tool editor :picker 1 1 1 1)
        (is (= 0 (clonsol::editor-colour editor)) "the picker reads the cart's sheet")
        (setf (clonsol::editor-colour editor) 7)
        (use-tool editor :pencil 2 2 2 2)
        (is (= 0 (cart-pixel 0 0)) "a pencil stroke copies nothing of the game's")
        (clonsol::undo (clonsol::editor-undo editor))
        (is (= 0 (cart-pixel 42 2)))
        (is (= 0 (cart-pixel 0 0)) "nor does undo")
        (is (= 9 (clonsol:sget 0 0)) "and the game keeps its pixel")
        (setf (clonsol::editor-colour editor) 3)
        (use-tool editor :fill 0 0 0 0)
        (is (= 3 (cart-pixel 41 1)) "fill goes by the cart's colours")
        (is (= 3 (clonsol:sget 41 1)) "and the game sees it")
        (clonsol::set-flag editor 1 t)
        (is (= 2 (aref (clonsol::cart-flags clonsol::*cart*) 5)) "a flag change copies only its own flag")
        (clonsol::undo (clonsol::editor-undo editor))
        (clonsol::undo (clonsol::editor-undo editor))
        (is (= 0 (cart-pixel 41 1))))
      (clonsol:save-cart)
      (clonsol:load-cart "test-a")
      (is (= 0 (clonsol:sget 0 0)) "the save wrote none of the game's changes")
      (is (not (clonsol:fget 5 2))))))

(test editor-sprite-undo-never-reaches-another-cart
  ;; item 072
  (with-cart-home
    (with-sprite-editor (editor :sprite 1)
      (clonsol:new-cart "test-a")
      (setf (clonsol::editor-colour editor) 8)
      (use-tool editor :pencil 0 0 0 0)
      (use-tool editor :pencil 1 1 1 1)
      (clonsol::undo (clonsol::editor-undo editor))
      (clonsol:new-cart "test-b")
      (is (undo-and-redo-do-nothing-p editor))
      (is (every #'zerop (clonsol::cart-sheet clonsol::*cart*))))))

;;; Item 137: the pixels, colour 0, the sheet and what is under the pointer.

(test the-status-line-names-the-pixel-and-the-sprite-under-the-pointer
  (with-surface-ui (:width 1280 :height 800 :size 17)
    (with-sprite-editor (editor :sprite 1)
      (clonsol:sset 11 5 8)
      (clonsol::layout-editor editor 0 30 1280 740)
      (destructuring-bind (left top zoom) (clonsol::canvas-rect editor)
        (clonsol::editor-hover editor (+ left (* 3 zoom) 1) (+ top (* 5 zoom) 1)))
      (is (search "x 3, y 5, farge 8" (clonsol::editor-status editor)) "~A" (clonsol::editor-status editor))
      (let ((picker (clonsol::editor-picker editor)))
        (multiple-value-bind (x y) (clonsol::sprite-cell picker 33)
          (clonsol::editor-hover editor (+ x 1) (+ y 1))))
      (is (search (clonsol::msg :sprite-hover 33) (clonsol::editor-status editor)))
      (clonsol::editor-hover editor 0 0)
      (is (null (search "x 3" (clonsol::editor-status editor))) "nothing once the pointer is elsewhere"))))

(test the-picker-is-the-sheet-and-takes-the-room
  (with-surface-ui (:width 1280 :height 800 :size 17)
    (with-sprite-editor (editor)
      (clonsol::layout-editor editor 0 30 1280 740)
      (let ((picker (clonsol::editor-picker editor)))
        (is (= 16 (clonsol::picker-rows picker)) "the whole sheet at 1280 by 800")
        (is (>= (clonsol::sprite-cell-size picker) 20))
        (is (<= (+ (clonsol::widget-x picker) (clonsol::widget-width picker)) 1280))
        (clonsol::editor-press editor (+ 2 (clonsol::widget-x picker)) (+ 2 (clonsol::widget-y picker) (* 2 (clonsol::sprite-cell-size picker))))
        (clonsol::editor-release editor (+ 2 (clonsol::widget-x picker)) (+ 2 (clonsol::widget-y picker) (* 2 (clonsol::sprite-cell-size picker))))
        (is (= 32 (clonsol::editor-sprite editor)) "a press on row 2, column 0 edits sprite 32")
        (setf (clonsol::number-field-value (clonsol::editor-block-field editor)) 2)
        (clonsol::set-block editor 2)
        (is (equal '(2 2) (list (clonsol::sprite-picker-span-width picker) (clonsol::sprite-picker-span-height picker)))
            "the frame covers the block")))))

(test the-picker-turns-to-a-sprite-chosen-by-the-keys
  ;; item 158
  (with-surface-ui (:width 900 :height 600)
    (with-sprite-editor (editor :sprite 63)
      (let ((picker (clonsol::editor-picker editor)))
        (clonsol::place picker 0 0 (+ 160 (clonsol::picker-bar-width)) 30)
        (clonsol::scroll-picker picker 0)
        (is (null (clonsol::sprite-cell picker 63)) "row 3, out of a view of 3 rows")
        (clonsol::select-sprite editor 63)
        (is (clonsol::sprite-cell picker 63) "choosing it scrolls to it")
        (clonsol::editor-key editor (clonsol::make-key-event :right))
        (is (= 64 (clonsol::editor-sprite editor)))
        (is (= 64 (clonsol::sprite-picker-selected picker)) "the next sprite is marked")
        (is (clonsol::sprite-cell picker 64) "and shown")))))

(test grid-lines-and-the-checker-of-colour-0
  (with-surface-ui (:width 900 :height 600)
    (with-sprite-editor (editor)
      (dotimes (y 8) (dotimes (x 4) (clonsol:sset x y 7)))
      (clonsol::layout-editor editor 0 30 900 570)
      (clonsol::draw-editor editor 0 30 900 570)
      (destructuring-bind (left top zoom) (clonsol::canvas-rect editor)
        (let ((pixels (clonsol::read-ui-pixels))
              (white (clonsol::color-rgb 7))
              (checker (mapcar (lambda (rgb) (logand #xffffff rgb)) clonsol::*checker-rgb*)))
          (is (>= zoom 6))
          (flet ((at (px py dx dy) (ui-pixel pixels (+ left (* px zoom) dx) (+ top (* py zoom) dy))))
            (is (= white (at 1 1 3 3)) "inside a pixel of colour 7")
            (is (/= white (at 1 1 0 3)) "the line between two pixels of colour 7")
            (is (/= (first checker) (at 6 1 0 3)) "the line between two pixels of colour 0")
            (let ((squares (list (at 6 1 2 2) (at 6 1 10 2))))
              (is (subsetp squares checker) "colour 0 is the checker's colours: ~X" squares)
              (is (= 2 (length (remove-duplicates squares))) "both of them in one pixel")))
          (setf (clonsol::toggle-value (clonsol::editor-grid-toggle editor)) nil)
          (clonsol::draw-editor editor 0 30 900 570)
          (is (= white (ui-pixel (clonsol::read-ui-pixels) (+ left zoom) (+ top zoom 3)))
              "no line with Rutenett off"))))))

;;; Item 138: every command with the pointer.

(defun sprite-key-button (editor key)
  (find key (clonsol::sprite-key-buttons editor) :key #'clonsol::key-button-key :test #'equal))

(defun click-button (editor button)
  "Press and release BUTTON as the shell would, at its middle."
  (let ((x (+ (clonsol::widget-x button) (floor (clonsol::widget-width button) 2)))
        (y (+ (clonsol::widget-y button) (floor (clonsol::widget-height button) 2))))
    (clonsol::editor-press editor x y)
    (clonsol::editor-release editor x y)))

(defun draw-test-pixels ()
  (clonsol:sset 0 0 8) (clonsol:sset 1 0 9) (clonsol:sset 2 1 10))

(test each-button-does-what-its-key-does
  (with-surface-ui (:width 1280 :height 800 :size 17)
    (dolist (key '(:h :v :t (:ctrl :x) :delete (:ctrl :c)))
      (let ((by-key nil))
        (with-sprite-editor (editor)
          (draw-test-pixels)
          (clonsol::editor-event editor (if (listp key) (clonsol::make-key-event (second key) '(:ctrl)) (clonsol::make-key-event key)))
          (setf by-key (copy-seq clonsol::*sheet*)))
        (with-sprite-editor (editor)
          (clonsol::layout-editor editor 0 30 1280 740)
          (draw-test-pixels)
          (let ((before (copy-seq clonsol::*sheet*))
                (button (sprite-key-button editor key)))
            (is-true button "a button for ~S" key)
            (click-button editor button)
            (is (equalp by-key clonsol::*sheet*) "the button for ~S does what the key does" key)
            (unless (equal key '(:ctrl :c))
              (is (= 1 (length (undo-steps editor))) "~S: one change" key)
              (clonsol::undo (clonsol::editor-undo editor))
              (is (equalp before clonsol::*sheet*) "~S: one undo takes it back" key))))))))

(test delete-and-ctrl-x-empty-the-selection-or-the-sprite
  (with-sprite-editor (editor)
    (draw-test-pixels)
    (clonsol::select-region editor 0 0 0 0)
    (clonsol::editor-event editor (clonsol::make-key-event :delete))
    (is (equal ".9......" (first (sprite-rows 0))) "Delete empties the selection")
    (setf (clonsol::editor-selection editor) nil)
    (clonsol::editor-event editor (clonsol::make-key-event :x '(:ctrl)))
    (is (every #'zerop clonsol::*sheet*) "Ctrl-X with nothing selected empties the sprite")
    (is (= 9 (aref (clonsol::editor-clipboard editor) 0 1)) "and copied it")
    (clonsol::undo (clonsol::editor-undo editor))
    (is (equal ".9......" (first (sprite-rows 0))) "one undo each")
    (clonsol::undo (clonsol::editor-undo editor))
    (is (equal "89......" (first (sprite-rows 0))))))

(test paste-waits-for-a-press-and-goes-where-it-is-pressed
  (with-surface-ui (:width 900 :height 600)
    (with-sprite-editor (editor)
      (clonsol::layout-editor editor 0 30 900 570)
      (draw-test-pixels)
      (clonsol::select-region editor 0 0 1 0)
      (clonsol::editor-event editor (clonsol::make-key-event :c '(:ctrl)))
      (setf (clonsol::editor-selection editor) nil)
      (is (clonsol::key-button-active-p (sprite-key-button editor '(:ctrl :v))) "paste lights once there is something")
      (clonsol::editor-event editor (clonsol::make-key-event :v '(:ctrl)))
      (is (equal "89......" (first (sprite-rows 0))) "nothing is pasted yet")
      (destructuring-bind (left top zoom) (clonsol::canvas-rect editor)
        (flet ((at (x y) (list (+ left (* x zoom) 1) (+ top (* y zoom) 1))))
          (apply #'clonsol::editor-hover editor (at 4 5))
          (finishes (clonsol::draw-editor editor 0 30 900 570))
          (is (search (clonsol::msg :paste-hint) (clonsol::editor-status editor)))
          (apply #'clonsol::editor-press editor (at 4 5))
          (apply #'clonsol::editor-release editor (at 4 5))))
      (is (equal "....89.." (sixth (sprite-rows 0))) "put down where it was pressed")
      (is (= 1 (length (undo-steps editor))))
      (is (not (clonsol::editor-pasting editor)) "once")
      (clonsol::select-region editor 6 6 7 7)
      (clonsol::editor-event editor (clonsol::make-key-event :v '(:ctrl)))
      (is (equal "......89" (seventh (sprite-rows 0))) "with a selection, at its corner"))))

(test the-paste-button-is-dim-with-nothing-copied
  (with-sprite-editor (editor)
    (is (not (clonsol::key-button-active-p (sprite-key-button editor '(:ctrl :v)))))))

(test the-right-button-takes-the-colour
  (with-surface-ui (:width 900 :height 600)
    (with-sprite-editor (editor)
      (clonsol::layout-editor editor 0 30 900 570)
      (clonsol:sset 3 3 12)
      (setf (clonsol::editor-tool editor) :rectangle (clonsol::editor-colour editor) 7)
      (destructuring-bind (left top zoom) (clonsol::canvas-rect editor)
        (let ((x (+ left (* 3 zoom) 2)) (y (+ top (* 3 zoom) 2))
              (clonsol::*pointer-button* 3))
          (clonsol::editor-press editor x y)
          (clonsol::editor-drag editor (+ x zoom) (+ y zoom))
          (clonsol::editor-release editor (+ x zoom) (+ y zoom))))
      (is (= 12 (clonsol::editor-colour editor)) "the colour under it")
      (is (eq :rectangle (clonsol::editor-tool editor)) "the tool stays")
      (is (= 1 (count-if-not #'zerop clonsol::*sheet*)) "nothing is drawn")
      (is (null (undo-steps editor))))))

(test the-shell-gives-the-sprite-editor-the-right-button
  (with-shell
    (clonsol::show-tab :sprites)
    (clonsol::draw-shell)
    (let ((editor (clonsol::tab-editor :sprites))
          (clonsol::*sheet* (clonsol::make-sheet)))
      (clonsol::select-sprite editor 0)
      (clonsol:sset 1 1 14)
      (destructuring-bind (left top zoom) (clonsol::canvas-rect editor)
        (clonsol::input-mouse-motion clonsol::*input* (+ left zoom 2) (+ top zoom 2))
        (clonsol::input-mouse-button clonsol::*input* 3 t :kind :pen)
        (clonsol::step-input clonsol::*input*)
        (clonsol::handle-shell-input '())
        (clonsol::input-mouse-button clonsol::*input* 3 nil :kind :pen)
        (clonsol::step-input clonsol::*input*)
        (clonsol::handle-shell-input '()))
      (is (= 14 (clonsol::editor-colour editor)) "a pen's barrel button takes the colour"))))

(test shift-or-fylt-fill-rectangles-and-circles
  (with-sprite-editor (editor)
    (setf (clonsol::toggle-value (clonsol::editor-fill-toggle editor)) t)
    (setf (clonsol::editor-colour editor) 8)
    (use-tool editor :rectangle 1 1 3 2)
    (is (equal '("........" ".888...." ".888....") (subseq (sprite-rows 0) 0 3)))
    (clonsol::undo (clonsol::editor-undo editor))
    (setf (clonsol::toggle-value (clonsol::editor-fill-toggle editor)) nil)
    (let ((clonsol::*input* (clonsol::make-input)))
      (clonsol::input-key-down clonsol::*input* :left-shift)
      (use-tool editor :circle 3 3 3 5))
    (is (equal '("........" "..888..." ".88888.." ".88888.." ".88888.." "..888...")
               (subseq (sprite-rows 0) 0 6))
        "a filled circle: ~S" (sprite-rows 0))
    (clonsol::undo (clonsol::editor-undo editor))
    (use-tool editor :circle 3 3 3 5)
    (is (equal ".8...8.." (fourth (sprite-rows 0))) "without Shift, an outline")))

(test every-sprite-widget-is-inside-the-window-at-the-narrowest-width
  (with-surface-ui (:width 2000 :height 300 :size 17)
    (let ((width (* clonsol::*narrowest-columns* (clonsol::ui-cell-width clonsol::*ui*))))
      (with-surface-ui (:width width :height 800 :size 17)
        (with-sprite-editor (editor)
          (clonsol::layout-editor editor 0 30 width 740)
          (dolist (widget (clonsol::editor-widgets editor))
            (is (<= (+ (clonsol::widget-x widget) (clonsol::widget-width widget)) width) "inside the window")
            (is (<= (+ (clonsol::widget-y widget) (clonsol::widget-height widget)) 770) "above the bottom"))
          (dolist (button (clonsol::sprite-key-buttons editor))
            (is (<= (1+ (length (clonsol::button-label button))) (clonsol::label-columns button))
                "~A is whole" (clonsol::button-label button))))))))

;;; Item 162: undo keeps the rectangle a stroke changed, not the sheet twice.

(defun kept-bytes (stack)
  "The bytes of the patches (and other vectors) STACK's changes keep."
  (let ((seen (make-hash-table :test 'eq)) (total 0))
    (labels ((walk (object)
               (unless (gethash object seen)
                 (setf (gethash object seen) t)
                 (typecase object
                   (clonsol::patch (incf total (sb-ext:primitive-object-size object))
                    (walk (clonsol::patch-cells object)))
                   (vector (incf total (sb-ext:primitive-object-size object)))
                   (cons (walk (car object)) (walk (cdr object)))))))
      (dolist (change (clonsol::undo-stack-done stack) total)
        (dolist (function (list (clonsol::change-do change) (clonsol::change-undo change)))
          (when (sb-kernel:closurep function)
            (dotimes (i (1- (sb-kernel:get-closure-length function)))
              (walk (sb-kernel:%closure-index-ref function i)))))))))

(test two-hundred-strokes-keep-well-under-a-megabyte
  (with-sprite-editor (editor)
    (clonsol::set-block editor 4)
    (setf (clonsol::editor-tool editor) :fill)
    ;; Each stroke fills the whole 32 by 32 area: the most a stroke can change.
    (dotimes (i 200)
      (setf (clonsol::editor-colour editor) (1+ (mod i 2)))
      (clonsol::start-stroke editor 3 3)
      (clonsol::finish-stroke editor))
    (let ((stack (clonsol::editor-undo editor)))
      (is (= 200 (length (undo-steps stack))))
      (let ((bytes (kept-bytes stack)))
        (is (< 0 bytes (* 1/2 1024 1024)) "~D bytes for 200 strokes" bytes))
      (clonsol::undo stack)
      (is (= 1 (clonsol::sheet-colour 31 31)) "undone"))))

;;; Item 148: one sheet canvas for each UI, uploaded only when the sheet changed.

(defmacro counting-calls ((counter function &key (when '(constantly t))) &body body)
  "Run BODY with COUNTER counting the calls of FUNCTION whose arguments WHEN accepts."
  (let ((name (gensym)))
    `(let ((,counter 0))
       (sb-int:encapsulate ',function ',name
                           (lambda (real &rest arguments)
                             (when (apply ,when arguments) (incf ,counter))
                             (apply real arguments)))
       (unwind-protect (progn ,@body)
         (sb-int:unencapsulate ',function ',name)))))

(test the-sheet-is-uploaded-once-and-again-only-when-it-changed
  (with-surface-ui (:width 900 :height 600)
    (with-sprite-editor (editor)
      (counting-calls (uploads clonsol::update-canvas
                               :when (lambda (canvas indexed &rest rest)
                                       (declare (ignore canvas rest))
                                       (eq indexed clonsol::*sheet*)))
        (clonsol::layout-editor editor 0 30 900 570)
        (clonsol::draw-editor editor 0 30 900 570)
        (clonsol::draw-editor editor 0 30 900 570)
        (is (= 1 uploads) "the canvas and the picker share one upload, and a draw without a change makes none")
        (setf (clonsol::editor-colour editor) 8)
        (clonsol::start-stroke editor 1 1)
        (clonsol::finish-stroke editor)
        (clonsol::draw-editor editor 0 30 900 570)
        (is (= 2 uploads) "a pixel drawn: one more")
        (destructuring-bind (left top zoom) (clonsol::canvas-rect editor)
          (is (= (clonsol::color-rgb 8)
                 (ui-pixel (clonsol::read-ui-pixels) (+ left zoom 1) (+ top zoom 1)))
              "and it shows"))))))

;;; In a window too low for one column of controls (item 190).

(defun sprite-widgets-inside-p (editor width bottom)
  (every (lambda (widget)
           (and (<= (+ (clonsol::widget-x widget) (clonsol::widget-width widget)) width)
                (<= (+ (clonsol::widget-y widget) (clonsol::widget-height widget)) bottom)))
         (clonsol::editor-widgets editor)))

(test a-low-window-gets-the-sprite-controls-in-two-places
  ;; A pen's rows are two lines high, and the controls in one column are
  ;; higher than a phone's screen.
  (with-surface-ui (:width 2484 :height 1800 :size 47)
    (let ((clonsol::*input* (clonsol::make-input)))
      (clonsol::input-mouse-motion clonsol::*input* 1 1 :kind :pen)
      (with-sprite-editor (editor)
        (let ((tool (first (clonsol::editor-tool-buttons editor)))
              (mirror (first (clonsol::sprite-key-buttons editor)))
              (palette (clonsol::editor-palette editor)))
          ;; On its side: beside the tools, with the canvas narrower for them.
          (clonsol::layout-editor editor 0 100 2484 1700)
          (is (sprite-widgets-inside-p editor 2484 1800))
          (is (> (clonsol::widget-x mirror) (+ (clonsol::widget-x tool) (clonsol::widget-width tool)))
              "the buttons that act at once are right of the tools")
          (is (= (clonsol::widget-y mirror) (clonsol::widget-y palette)) "from the top")
          (is (>= (clonsol::picker-rows (clonsol::editor-picker editor)) 3) "the sheet shows rows of sprites")
          (is (>= (/ (clonsol::widget-height palette) 4) (clonsol::row-height)) "a swatch is a row high")
          (is (>= (third (clonsol::canvas-rect editor)) 16) "the canvas keeps pixels large enough to hit")))))
  (with-surface-ui (:width 2232 :height 2270 :size 47)
    (let ((clonsol::*input* (clonsol::make-input)))
      (clonsol::input-mouse-motion clonsol::*input* 1 1 :kind :pen)
      (with-sprite-editor (editor)
        ;; On its end: under the canvas, which keeps its size.
        (clonsol::layout-editor editor 0 130 2232 2080)
        (let ((mirror (first (clonsol::sprite-key-buttons editor))))
          (destructuring-bind (left top zoom) (clonsol::canvas-rect editor)
            (is (sprite-widgets-inside-p editor 2232 2270))
            (is (= left (clonsol::widget-x mirror)) "under the canvas")
            (is (>= (clonsol::widget-y mirror) (+ top (* zoom 8))))
            (is (>= (* zoom 8) (- (floor 2232 2) 64)) "which is about as wide as half the window still")
            (is (>= (clonsol::picker-rows (clonsol::editor-picker editor)) 3))))))))

(test a-window-with-room-keeps-the-sprite-controls-in-one-column
  (with-surface-ui (:width 960 :height 1011 :size 17)
    (with-sprite-editor (editor)
      (clonsol::layout-editor editor 0 29 960 950)
      (let ((tool (first (clonsol::editor-tool-buttons editor)))
            (mirror (first (clonsol::sprite-key-buttons editor)))
            (palette (clonsol::editor-palette editor)))
        (is (= (clonsol::widget-x tool) (clonsol::widget-x mirror)) "the user's window: one column")
        (is (> (clonsol::widget-y mirror) (clonsol::widget-y tool)))
        (is (= 160 (clonsol::widget-width palette)) "and the palette at its 160 pixels")
        (is-true (clonsol::sprite-headings-shown editor))))))
