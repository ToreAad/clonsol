(in-package #:clonsol.shell)

;;; The list of the sound effects there are (design.md, "Editors"), at the
;;; left of the sound effect and the music editor in a window wide enough:
;;; each with its number, its name and a small picture of its notes. A press
;;; on one chooses it, a drag up or down scrolls the list as the wheel does,
;;; and where the editor takes it, a drag out of the list carries a sound
;;; effect to where it is let go.

(defstruct (sound-list (:include widget))
  (selected nil)                        ; the sound effect marked, or nil (may be bound)
  (scroll 0)                            ; the first row shown
  (followed nil)                        ; the selected one the list last scrolled to
  (hover nil)                           ; the sound effect under the mouse, or nil
  (drag nil)                            ; while pressed: (y scroll moved id)
  (carried nil)                         ; while one is carried out of the list: (id x y)
  (on-choose nil)                       ; called with the number of the one chosen
  (on-drop nil))                        ; nil, or called with a number, x and y where a carried one is let go

(defun listed-sounds (list)
  "The numbers of the sound effects LIST shows: those there are, and the one
selected even while it has no notes."
  (let ((selected (bound-value (sound-list-selected list))))
    (loop for id from 0 below (length *sfx-bank*)
          when (or (svref *sfx-bank* id) (eql id selected)) collect id)))

(defun first-free-sound ()
  "The lowest number with no sound effect, or nil when all are taken."
  (position nil *sfx-bank*))

(defun sound-row-height ()
  (max (row-height) (round (* 5/3 (ui-line-height *ui*)))))

(defun sound-rows-shown (list)
  (max 1 (floor (widget-height list) (sound-row-height))))

(defun scroll-sounds (list row)
  "Let ROW be the first LIST shows, as far as there are rows after it."
  (let ((row (max 0 (min row (- (length (listed-sounds list)) (sound-rows-shown list))))))
    (unless (= row (sound-list-scroll list))
      (setf (sound-list-scroll list) row)
      (request-redraw))))

(defun follow-selected-sound (list)
  "Scroll LIST to the selected sound effect when another was selected; the
editor calls it once a frame."
  (let ((selected (bound-value (sound-list-selected list))))
    (when (and (plusp (widget-height list)) (not (eql selected (sound-list-followed list))))
      (setf (sound-list-followed list) selected)
      (let ((row (position selected (listed-sounds list)))
            (rows (sound-rows-shown list))
            (scroll (sound-list-scroll list)))
        (when row
          (scroll-sounds list (cond ((< row scroll) row)
                                    ((>= row (+ scroll rows)) (- row rows -1))
                                    (t scroll))))))))

(defun sound-at (list x y)
  "The sound effect whose row is at window pixel X, Y, or nil."
  (when (inside-p list x y)
    (let ((row (floor (- y (widget-y list)) (sound-row-height))))
      (and (< row (sound-rows-shown list))
           (nth (+ row (sound-list-scroll list)) (listed-sounds list))))))

(defun sound-row-rect (list id)
  "The rectangle of sound effect ID's row, or nil while it is not in view."
  (let* ((place (position id (listed-sounds list)))
         (row (and place (- place (sound-list-scroll list))))
         (height (sound-row-height)))
    (and row (< -1 row (sound-rows-shown list))
         (list (widget-x list) (+ (widget-y list) (* row height)) (widget-width list) height))))

(defmethod widget-hover ((list sound-list) x y)
  (let ((id (and x (sound-at list x y))))
    (unless (eql id (sound-list-hover list))
      (setf (sound-list-hover list) id)
      (request-redraw))))

(defmethod widget-wheel ((list sound-list) steps)
  (scroll-sounds list (- (sound-list-scroll list) steps)))

(defmethod widget-press ((list sound-list) x y)
  (setf (sound-list-drag list) (list y (sound-list-scroll list) nil (sound-at list x y))))

(defmethod widget-drag ((list sound-list) x y)
  "Within the list a drag scrolls it, once it has moved more than a little;
out at its side it carries the sound effect pressed."
  (when (sound-list-drag list)
    (destructuring-bind (y0 scroll0 moved id) (sound-list-drag list)
      (let ((out (not (< (widget-x list) x (+ (widget-x list) (widget-width list)))))
            (height (sound-row-height)))
        (cond ((and id (sound-list-on-drop list) (or out (sound-list-carried list)))
               (setf (sound-list-carried list) (list id x y))
               (request-redraw))
              ((or moved (> (abs (- y y0)) (floor height 2)))
               (setf (sound-list-drag list) (list y0 scroll0 t id))
               (scroll-sounds list (+ scroll0 (round (- y0 y) height)))))))))

(defmethod widget-release ((list sound-list) x y)
  (let ((drag (sound-list-drag list))
        (carried (sound-list-carried list)))
    (setf (sound-list-drag list) nil
          (sound-list-carried list) nil)
    (cond (carried (notify (sound-list-on-drop list) (first carried) x y))
          ((and drag (not (third drag)) (fourth drag))
           (notify (sound-list-on-choose list) (fourth drag))))))

;;; Drawing.

(defun sound-title (id)
  "Sound effect ID's name, that it is empty, or nothing."
  (let ((sfx (svref *sfx-bank* id)))
    (cond ((or (null sfx) (sfx-empty-p sfx)) (msg :empty-sound))
          ((sfx-name sfx) (format nil "~(~A~)" (sfx-name sfx)))
          (t ""))))

(defun draw-sound-row (id x y width height &key selected hot)
  "Sound effect ID as a row: its number, its name and its notes."
  (let* ((cell (ui-cell-width *ui*))
         (sfx (svref *sfx-bank* id))
         (column (max 1 (floor (* 2/5 width) +sfx-notes+)))
         (picture (* column +sfx-notes+))
         (name-x (+ x (* 7/2 cell)))
         (picture-x (- (+ x width) picture (floor cell 2)))
         (text-y (+ y (floor (- height (ui-line-height *ui*)) 2))))
    (when (or selected hot)
      (ui-round-rect x (1+ y) width (- height 2) :color (if selected :selection :control)))
    (ui-label (princ-to-string id) (+ x (floor cell 2)) text-y :color :dim)
    (ui-label (fit-label (sound-title id) (- picture-x name-x (floor cell 2))) name-x text-y
              :color (if (and sfx (not (sfx-empty-p sfx))) :text :dim))
    (when sfx
      (draw-preview-bars sfx picture-x (+ y 5) column (max 1 (- height 10))))))

(defun draw-sounds-shown (list)
  "How much of LIST is in view, as a thin line at its right edge, when not all is."
  (let ((total (length (listed-sounds list)))
        (rows (sound-rows-shown list))
        (height (widget-height list)))
    (when (> total rows)
      (ui-fill-rect (+ (widget-x list) (widget-width list) 2)
                    (+ (widget-y list) (floor (* height (sound-list-scroll list)) total))
                    3 (max 6 (floor (* height rows) total)) :dim))))

(defmethod draw-widget ((list sound-list))
  (let ((height (sound-row-height))
        (selected (bound-value (sound-list-selected list)))
        (hot (and (widget-hot-p list) (sound-list-hover list))))
    (loop for id in (nthcdr (sound-list-scroll list) (listed-sounds list))
          repeat (sound-rows-shown list)
          for y from (widget-y list) by height
          do (draw-sound-row id (widget-x list) y (widget-width list) height
                             :selected (eql id selected) :hot (eql id hot)))
    (draw-sounds-shown list)))

(defun draw-carried-sound (list)
  "The sound effect carried from LIST, under the pointer; the editor draws it last."
  (when (sound-list-carried list)
    (destructuring-bind (id x y) (sound-list-carried list)
      (let ((height (sound-row-height)) (width (widget-width list)))
        (draw-sound-row id (- x (floor width 3)) (- y (floor height 2)) width height :selected t)))))
