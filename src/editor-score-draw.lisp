(in-package #:clonsol.editors)

;;; Laying out and drawing the sheet music editor (design.md, "Editors";
;;; backlog items 112 and 125): the rows of widgets, the piano, the systems
;;; of a piece and their notes, where the pointer is on them, the cursor,
;;; and the status line. The shapes are in editor-score-shapes.lisp, the
;;; pieces, writing notes and the keys in editor-score.lisp, and what the
;;; pointer does in editor-score-mouse.lisp.

;;; Systems: as many bars as fit the width, one staff for each instrument.

(defun bar-width (score step)
  "The width of a bar whose sixteenths are STEP pixels wide."
  (+ (bar-lead) (* (score-steps score) step)))

(defun system-lead (score first)
  "The room at the start of a system for its clef, key and, on the FIRST, time signature."
  (let ((space (staff-space)))
    (+ (* 4 space) (round (* 9 space (abs (score-key score))) 10) (floor space 2)
       (if first (round (* 5 space) 2) 0))))

(defun system-height (score)
  (+ (* (length (score-parts score)) (staff-slot)) (staff-space)))

(defun score-spacing (score width)
  "The width of a sixteenth and of the room for the instruments' names, for
systems WIDTH pixels wide. Where not even one bar fits, as on a phone on end,
the names are cut shorter and the notes set closer, so that it does."
  (let* ((step (step-width))
         (names (names-width))
         (lead (system-lead score t)))
    (if (<= (+ names lead (bar-width score step)) width)
        (values step names)
        (let* ((names (short-names-width))
               (room (- width names lead (bar-lead) (editor-gap))))
          (values (clamp (floor room (score-steps score)) 2 step) names)))))

(defun system-ranges (score width)
  "The bars of each system, (first . end), for systems WIDTH pixels wide."
  (multiple-value-bind (step names) (score-spacing score width)
    (let ((count (score-bar-count score))
          (bar (bar-width score step)))
      (loop with first = 0
            while (< first count)
            collect (let* ((room (- width names (system-lead score (zerop first))))
                           (fits (max 1 (floor room bar)))
                           (end (min count (+ first fits))))
                      (prog1 (cons first end) (setf first end)))))))

(defstruct (system-layout (:conc-name system-))
  first end            ; the bars shown, from FIRST to before END
  left                 ; where the staves start
  y                    ; the top of the system
  names                ; the room for the instruments' names, left of LEFT
  step                 ; the width of a sixteenth
  bars-x)              ; the left of each bar

(defun reveal-bar (editor bar)
  "Scroll at the next layout so BAR is in view."
  (setf (notes-reveal editor) bar)
  (request-redraw))

(defun keep-in-view (editor ranges visible)
  "The first system to show, so the bar to reveal (if any) is among the VISIBLE shown."
  (let* ((reveal (notes-reveal editor))
         (bar (if (integerp reveal) reveal (notes-bar editor)))
         (wanted (or (position-if (lambda (range) (< bar (cdr range))) ranges) 0))
         (top (clamp (notes-top editor) 0 (max 0 (- (length ranges) visible)))))
    (cond ((null reveal) top)
          ((< wanted top) wanted)
          ((>= wanted (+ top visible)) (- wanted visible -1))
          (t top))))

;;; The widgets in rows: the piece and what is changed most on top, then,
;;; while «Mer» is on, everything a piece is set up with once and the keys'
;;; buttons, and nearest the staves the palette: tools, note values, rest,
;;; accidentals and delete.

(defun more-row (editor)
  "The row «Mer» shows, as groups."
  (let ((keys (nthcdr (length *palette-key-buttons*) (score-key-buttons editor))))
    (list (with-cells (list (rename-score-button editor) (delete-score-button editor) (score-follow-toggle editor))
            '(6 13 10))
          (with-cells (list (key-field editor) (time-field editor)) '(20 13))
          (with-cells (list (dynamic-field editor)) 15)
          (key-button-group (subseq keys 0 7))
          (key-button-group (subseq keys 7 9))
          (key-button-group (subseq keys 9)))))

(defun palette-keys (editor)
  "The buttons that always show: rest, sharp, flat and delete."
  (subseq (score-key-buttons editor) 0 (length *palette-key-buttons*)))

(defun palette-height ()
  "The height of the buttons with notes on them: two rows, or little more than one of a finger's."
  (max (row-height) (* 2 (+ 6 (ui-line-height *ui*)))))

(defun score-rows (editor)
  "The widgets above the staves in a wide window, from the top: each row its
height and its groups, a group a list of (widget cells)."
  (let ((palette (palette-keys editor)))
    (append
     (list (list (row-height)
                 (with-cells (list (score-play-button editor) (score-field editor) (new-score-button editor))
                   '(10 13 12))
                 (with-cells (list (add-part-button editor) (tempo-field editor) (score-loop-toggle editor))
                   '(14 14 12))
                 (with-cells (list (more-toggle editor)) 9)))
     (and (notes-more editor) (list (cons (row-height) (more-row editor))))
     (list (list (palette-height)
                 (with-cells (tool-picks editor) 7)
                 (with-cells (append (length-toggles editor) (list (dot-toggle editor))) 6)
                 (with-cells (butlast palette) 6)
                 (with-cells (last palette) 7))))))

(defun score-widgets (editor)
  "The widgets shown above the staves."
  (loop for (nil . groups) in (score-rows editor)
        append (loop for group in groups append (mapcar #'first group))))

(defun place-score-rows (editor x y right)
  "Place the widgets above the staves (see SCORE-ROWS); return the y below
them. A row a little too long is made narrower rather than broken in two."
  (loop for (height . groups) in (score-rows editor)
        for items = (reduce #'append groups)
        for needed = (+ (* (ui-cell-width *ui*) (+ (length groups) (reduce #'+ items :key #'second)))
                        (* 2 (length items)))
        do (setf y (if (< (- right x) needed (* 5/4 (- right x)))
                       (place-row items x y (- right x) :height height)
                       (place-groups groups x y right height))))
  y)

(defun place-tall-score-rows (editor x y width)
  "Place the widgets above the staves in a window higher than it is wide:
rows that fill WIDTH, so that few are needed and a finger hits what is in them."
  (let ((palette (palette-keys editor)))
    (flet ((fill-row (items height)
             (setf y (place-row items x y width :height height :most nil))))
      (fill-row (with-cells (list (score-play-button editor) (score-field editor) (new-score-button editor))
                  '(10 13 12))
                (row-height))
      (fill-row (with-cells (list (add-part-button editor) (tempo-field editor) (score-loop-toggle editor)
                                  (more-toggle editor))
                  '(14 14 10 8))
                (row-height))
      (when (notes-more editor)
        (setf y (place-groups (more-row editor) x y (+ x width) (row-height))))
      (fill-row (append (with-cells (tool-picks editor) 7) (with-cells (butlast palette) 5) (with-cells (last palette) 7))
                (palette-height))
      (fill-row (with-cells (append (length-toggles editor) (list (dot-toggle editor))) 6)
                (palette-height)))))

(defun whole-systems (height system)
  "How many systems SYSTEM pixels high are whole in a staves area HEIGHT pixels
high: there is a staff space above the first, and the one SYSTEM has below it
is not needed under the last."
  (max 0 (floor height system)))

(defun score-piano-height (room system)
  "The piano's height when ROOM pixels are left below the widgets and a
system of the piece is SYSTEM pixels high: four lines of text, or three or
two where that keeps two whole systems above it, or as many as there would
be without it; else none."
  (let ((line (ui-line-height *ui*))
        (without (whole-systems room system)))
    (or (loop for lines from 4 downto 2
              for height = (* lines line)
              for with = (whole-systems (- room height (ui-cell-width *ui*)) system)
              when (and (plusp with) (or (= with without) (>= with 2)))
                return height)
        0)))

(defun place-score-piano (editor left bottom room height)
  "The piano HEIGHT pixels high above BOTTOM, in the middle of the ROOM
pixels from LEFT, its white keys at most five cells wide."
  (let ((width (min room (* (piano-white-count) 5 (ui-cell-width *ui*)))))
    (place (score-piano editor) (+ left (floor (- room width) 2)) (- bottom height) width height)))

(defmethod layout-editor ((editor score-editor) x y width height)
  ;; The music is followed in EDITOR-UPDATE, before laying out, so the
  ;; systems drawn this frame hold the bar playing (items 144 and 160).
  (forget-panels editor)
  (let* ((gap (editor-gap))
         (left (+ x gap))
         (room (max 1 (- width gap gap)))
         (inner (max 1 (- room gap gap)))
         (panel-top (+ y gap))
         (below (+ gap (if (< width (* 4/5 height))
                           (place-tall-score-rows editor (+ left gap) (+ panel-top gap) inner)
                           (place-score-rows editor (+ left gap) (+ panel-top gap) (+ left gap inner)))))
         (top (+ below gap))
         (bottom (- (+ y height) gap))
         (piano (score-piano-height (- bottom top) (system-height (shown-score editor))))
         (area (list left top room (max 1 (- bottom top (if (plusp piano) (+ piano gap) 0))))))
    (add-panel editor left panel-top room (- below panel-top))
    (place-score-piano editor left bottom room piano)
    (setf (editor-widgets editor) (append (score-widgets editor) (and (plusp piano) (list (score-piano editor))))
          (notes-area editor) area)
    (lay-out-systems editor area)
    (open-due-staff-menu editor)))

(defun lay-out-systems (editor area)
  (destructuring-bind (left top width height) area
    (let* ((score (shown-score editor))
           (ranges (system-ranges score width))
           (tall (system-height score))
           (visible (max 1 (whole-systems height tall)))
           (first (keep-in-view editor ranges visible))
           (shown (max 0 (ceiling (- height (staff-space)) tall))))   ; the last one perhaps cut off
      (setf (notes-top editor) first
            (notes-reveal editor) nil
            (notes-systems editor)
            (loop for (bar . end) in (subseq ranges first (min (length ranges) (+ first shown)))
                  for system-y from (+ top (staff-space)) by tall
                  collect (lay-out-system score bar end left system-y width))))))

(defun lay-out-system (score first end left y width)
  "The system with the bars from FIRST to before END, its names from LEFT and its top at Y."
  (multiple-value-bind (step names) (score-spacing score width)
    (let* ((staves (+ left names))
           (bars (+ staves (system-lead score (zerop first)))))
      (make-system-layout :first first :end end :left staves :y y :names names :step step
                          :bars-x (loop repeat (- end first)
                                        for x from bars by (bar-width score step)
                                        collect x)))))

(defun staff-top (system part)
  (+ (system-y system) (* part (staff-slot)) (staff-pad)))

(defun bar-tied-in-p (part bar-index)
  "True if the first note of bar BAR-INDEX of PART goes on from a note tied to it over the bar line."
  (and (plusp bar-index)
       (let ((last (car (last (nth (1- bar-index) (part-bars part)))))
             (first (first (nth bar-index (part-bars part)))))
         (and (event-tied-p last) (same-pitch-p (first last) (first first))))))

;;; A bar's glyphs are laid out once and kept until the bar (a piece is
;;; immutable, so EQ) or what they depend on changes; each draw only gives
;;; them their colours (item 149).

(defvar *bar-glyph-cache* (make-hash-table :test 'eq :weakness :key)
  "For each bar drawn: ((layout key) . glyphs) for the places it was drawn at.")

(defvar *bar-glyph-builds* 0 "How many times a bar's glyphs were laid out; for tests.")

(defun laid-out-glyphs (bar bar-x step clef key steps tied-in)
  "BAR's glyphs at BAR-X, each with its event's (start . length) in place of a colour."
  (let* ((layout (list bar-x step clef key steps tied-in (bar-lead)))
         (known (assoc layout (gethash bar *bar-glyph-cache*) :test #'equal)))
    (if known
        (cdr known)
        (let ((glyphs (bar-glyphs bar bar-x step clef key steps #'cons tied-in)))
          (incf *bar-glyph-builds*)
          (push (cons layout glyphs) (gethash bar *bar-glyph-cache*))
          glyphs))))

(defun coloured-glyphs (glyphs color-of)
  "Copies of GLYPHS with the colour COLOR-OF gives their event's start and length."
  (mapcar (lambda (glyph)
            (let ((copy (copy-mark glyph))
                  (event (mark-color glyph)))
              (setf (mark-color copy) (funcall color-of (car event) (cdr event)))
              copy))
          glyphs))

(defvar *edited-place* nil "(part bar time) of the note edited, worked out once per draw.")
(defvar *eraser-place* nil "(part bar start) of the note under the eraser, once per draw.")

(defun draw-bar-notes (glyphs part-index bar-index top score)
  "The notes of one bar of one staff, laid out as GLYPHS; returns the last
glyph if it is tied into the next bar."
  (destructuring-bind (edited-part edited-bar edited-time) *edited-place*
    (let* ((at-cursor (and (= part-index edited-part) (= bar-index edited-bar)))
           (doomed *eraser-place*)
           (doomed-start (and doomed (= part-index (first doomed)) (= bar-index (second doomed)) (third doomed))))
      (draw-glyphs (coloured-glyphs glyphs
                                    (lambda (start length)
                                      (cond ((eql start doomed-start) *score-playing*)
                                            ((and at-cursor (<= start edited-time (+ start length -1)))
                                             *score-cursor*)
                                            (t *ink*))))
                   top (score-time score)))))

(defun draw-staff-notes (editor score system part-index)
  "The notes of one staff through SYSTEM, with the ties that go over its bar lines."
  (declare (ignore editor))
  (let* ((top (staff-top system part-index))
         (part (nth part-index (score-parts score)))
         (bars (coerce (part-bars part) 'vector))
         (incoming (and (bar-tied-in-p part (system-first system)) :from-left)))
    (loop for bar from (system-first system) below (system-end system)
          for bar-x in (system-bars-x system)
          for glyphs = (laid-out-glyphs (aref bars bar) bar-x (system-step system) (part-clef part) (score-key score)
                                        (score-steps score) (bar-tied-in-p part bar))
          do (let ((first (first glyphs)))
               (multiple-value-bind (rx) (head-radii)
                 (cond ((eq incoming :from-left)
                        (draw-tie (+ bar-x 2) (- (mark-x first) rx) (position-y top (mark-position first))
                                  (> (mark-position first) 4) *ink*))
                       ((and incoming (same-pitch-p (mark-note incoming) (mark-note first)))
                        (draw-mark-tie incoming first top)))))
             (setf incoming (draw-bar-notes glyphs part-index bar top score)))
    (when (and incoming (< (system-end system) (score-bar-count score)))
      (multiple-value-bind (rx) (head-radii)
        (draw-tie (+ (mark-x incoming) rx) (system-right score system)
                  (position-y top (mark-position incoming)) (mark-up incoming) (mark-color incoming))))))

;;; Drawing systems.

(defun system-right (score system)
  (+ (car (last (system-bars-x system))) (bar-width score (system-step system))))

(defun draw-staff-lines (left right top)
  (loop for p from 0 to 8 by 2
        for y = (position-y top p)
        do (ui-line left y right y *ink*)))

(defun staff-name-text (part names)
  "What is written left of the staff PART, in NAMES pixels: its instrument, and the ▾ of its menu (item 170)."
  (format nil "~A ▾" (fit-label (instrument-name (part-instrument part))
                                (- names (editor-gap) (floor (staff-space) 2) (label-pixels " ▾")))))

(defun staff-name-place (editor part)
  "Where the menu of staff PART opens, x and y: under its name in the system
that holds the cursor's bar, as the staves are laid out."
  (destructuring-bind (left top width height) (notes-area editor)
    (declare (ignore width))
    (let ((system (or (place-system editor (notes-bar editor)) (first (notes-systems editor)))))
      (values left
              (if system
                  (clamp (position-y (staff-top system part) 8) top (+ top height))
                  top)))))

(defun open-due-staff-menu (editor)
  "Open the menu of the staff «+ Instrument» just added, now that the staves
are laid out with it."
  (let ((part (staff-menu-due editor)))
    (when part
      (setf (staff-menu-due editor) nil)
      (when (< part (length (score-parts (shown-score editor))))
        (multiple-value-bind (x y) (staff-name-place editor part)
          (open-staff-menu editor part x y :title (msg :staff-menu-new-title)))))))

(defun draw-system (editor score system)
  (let* ((parts (score-parts score))
         (left (system-left system))
         (right (system-right score system))
         (first-top (staff-top system 0))
         (last-bottom (position-y (staff-top system (1- (length parts))) 8))
         (space (staff-space)))
    (loop for part in parts
          for index from 0
          for top = (staff-top system index)
          do (ui-label (staff-name-text part (system-names system))
                       (+ (- left (system-names system)) (editor-gap)) (- (position-y top 4) (floor (ui-line-height *ui*) 2))
                       :color (if (= index (notes-part editor)) *score-cursor* *ink*))
             (draw-staff-lines left right top)
             (draw-clef (part-clef part) (+ left (round (* 3 space) 2)) top)
             (draw-key-signature (score-key score) (part-clef part) (+ left (* 4 space)) top)
             (when (zerop (system-first system))
               (draw-time-signature (score-time score) (- (first (system-bars-x system)) (round (* 6 space) 5)) top)))
    ;; The bracket that joins the staves, and the bar lines through them all.
    (ui-fill-rect (- left (floor space 2)) first-top (max 2 (floor space 3)) (- last-bottom first-top -1) *ink*)
    (ui-line left first-top left last-bottom *ink*)
    (dotimes (index (length parts))
      (draw-staff-notes editor score system index))
    (loop for bar from (system-first system) below (system-end system)
          for bar-x in (system-bars-x system)
          do (draw-bar-line (+ bar-x (bar-width score (system-step system))) first-top last-bottom
                            (= bar (1- (score-bar-count (stored-score editor)))) (score-loop score)))))

(defun draw-bar-line (x top bottom last loop)
  "A bar line from TOP to BOTTOM; the last bar ends with a double bar, or a repeat when the piece loops."
  (let ((space (staff-space)))
    (cond ((not last) (ui-line x top x bottom *ink*))
          (t (ui-line (- x (floor space 2)) top (- x (floor space 2)) bottom *ink*)
             (ui-fill-rect (- x (floor space 4)) top (max 2 (floor space 3)) (- bottom top -1) *ink*)
             (when loop
               (draw-repeat-dots x top bottom space))))))

(defun draw-repeat-dots (x top bottom space)
  "The two dots of a repeat sign left of the bar line at X, on each staff from TOP to BOTTOM."
  (let ((dot-x (- x (round (* 3 space) 2)))
        (radius (max 1 (floor space 4))))
    (loop for y from top below bottom by (staff-slot)
          do (dolist (position '(3 5))
               (fill-dot dot-x (+ y (round (* position space) 2)) radius *ink*)))))

(defparameter *score-ghost* 13 "The colour of the note the mouse would write.")
(defparameter *score-selection* 15 "The colour behind a passage selected.")

(defun draw-selection (editor score)
  "The colour behind the passage selected, on each staff and bar of it shown."
  (multiple-value-bind (first-part last-part from to) (score-selection editor)
    (when first-part
      (let ((steps (score-steps score)))
        (dolist (system (notes-systems editor))
          (loop for bar from (system-first system) below (system-end system)
                for bar-x in (system-bars-x system)
                for start = (max from (* bar steps))
                for end = (min to (* (1+ bar) steps))
                when (< start end)
                  do (draw-bar-selection system first-part last-part
                                         (step-x bar-x (- start (* bar steps)) (system-step system))
                                         (* (- end start) (system-step system)))))))))

(defun draw-bar-selection (system first-part last-part x width)
  "The selection's colour from X, WIDTH wide, on staves FIRST-PART to LAST-PART of SYSTEM."
  (let ((space (staff-space)))
    (loop for part from first-part to last-part
          for top = (staff-top system part)
          do (ui-fill-rect x (- top space) width (* 6 space) *score-selection*))))

;;; Where the pointer is on the staves, and what a press there would do: the
;;; grey note and the eraser's red one show it before the press
;;; (editor-score-mouse.lisp) does it.

(defun score-place-at (editor x y)
  "The staff, bar, sixteenth and staff position at X, Y, or nil."
  (let ((score (shown-score editor)))
    (dolist (system (notes-systems editor))
      (let ((part (floor (- y (system-y system)) (staff-slot))))
        (when (< -1 part (length (score-parts score)))
          (loop for bar from (system-first system)
                for bar-x in (system-bars-x system)
                when (<= bar-x x (+ bar-x (bar-width score (system-step system)) -1))
                  do (let* ((time (clamp (floor (- x bar-x (bar-lead)) (system-step system)) 0 (1- (score-steps score))))
                            (top (staff-top system part))
                            (clef (part-clef (nth part (score-parts score)))))
                       (return-from score-place-at
                         (list part bar time (staff-step top clef y))))))))))

(defun staff-step (top clef y)
  "The staff position (as NOTE-STEP counts them) at Y on the staff of CLEF whose top line is at TOP."
  (- (top-line-step clef) (round (* 2 (- y top)) (staff-space))))

(defun mouse-place (editor)
  "The staff, bar, sixteenth and staff position under the mouse, or nil."
  (when *input*
    (let ((x (round (in-window-x *input*)))
          (y (round (in-window-y *input*))))
      (and (inside-p (score-staff-view editor) x y)
           (score-place-at editor x y)))))

(defun pencil-target (editor place)
  "What the pencil does at PLACE (as SCORE-PLACE-AT gives it), and the
sixteenth and length of the note it is done to. On a rest it is :write: a
new note of the chosen value, begun on that value's grid in the bar (a
quarter on a beat) but never before the rest begins. On a note it is :hold
where PLACE is on the note's head, and :move, to the height of PLACE,
above and below it; the note is the fourth value."
  (destructuring-bind (part bar time step) place
    (multiple-value-bind (note start length) (event-at (score-bar (shown-score editor) part bar) time)
      (cond ((rest-p note)
             (let ((grid (notes-length editor)))
               (values :write (max start (* grid (floor time grid))) (input-steps editor) nil)))
            ((<= (abs (- step (note-step note))) 1) (values :hold start length note))
            (t (values :move start length note))))))

(defun eraser-place (editor)
  "The staff, bar and start of the note the eraser is over, which a press takes away; nil if none."
  (let ((place (and (eq (notes-tool editor) :erase) (notes-hover editor))))
    (when place
      (destructuring-bind (part bar time step) place
        (declare (ignore step))
        (multiple-value-bind (note start) (event-at (score-bar (shown-score editor) part bar) time)
          (unless (rest-p note) (list part bar start)))))))

(defun place-system (editor bar)
  "The system shown that holds BAR, or nil."
  (find-if (lambda (system) (<= (system-first system) bar (1- (system-end system))))
           (notes-systems editor)))

(defun draw-ghost-note (editor score part bar time note length)
  "NOTE, LENGTH sixteenths long, in grey at TIME in BAR of staff PART, with its name."
  (let ((system (place-system editor bar)))
    (when system
      (let* ((top (staff-top system part))
             (position (- (top-line-step (part-clef (nth part (score-parts score)))) (note-step note)))
             (step (system-step system))
             (cx (+ (step-x (nth (- bar (system-first system)) (system-bars-x system)) time step)
                    (floor step 2)))
             (y (position-y top position))
             (value (first (written-lengths (min length (- (score-steps score) time)))))
             (glyph (make-mark note time value cx position *score-ghost* nil nil)))
        (draw-mark glyph top *score-ghost*)
        (when (< value 16)
          (draw-stem-and-flags cx y value (> position 4) *score-ghost*))
        (multiple-value-bind (rx) (head-radii)
          (ui-text (norwegian-note-name note) (+ cx rx (staff-space)) (- y (ui-line-height *ui*))
                   :color *score-ghost*))))))

(defun draw-mouse-ghost (editor score)
  "A grey note where the pencil is, with its name: the note a press there
writes, or where the note already there would move to. None on a note's
own head, where a press takes hold of it, nor while a press lasts."
  (let ((place (and (eq (notes-tool editor) :write) (null (notes-gesture editor)) (notes-hover editor))))
    (when place
      (destructuring-bind (part bar time step) place
        (declare (ignore time))
        (multiple-value-bind (what start length) (pencil-target editor place)
          (let ((note (note-at-step step (score-key score))))
            (when (and note (not (eq what :hold)))
              (draw-ghost-note editor score part bar start note length))))))))

(defparameter *score-hint* 5 "The colour of the words on the paper of an empty piece.")

(defun score-empty-p (score)
  "True if SCORE has no note yet."
  (loop for part in (score-parts score)
        always (loop for bar in (part-bars part)
                     always (every (lambda (event) (rest-p (first event))) bar))))

(defun draw-empty-hint (editor score)
  "How to begin, on the paper under the staves of a piece with no notes yet, where there is room."
  (let ((system (car (last (notes-systems editor))))
        (lines (split-at (msg :score-empty-hint) #\Newline))
        (line (ui-line-height *ui*)))
    (when (and system (score-empty-p score))
      (destructuring-bind (left top width height) (notes-area editor)
        ;; Each line is broken to fit the paper (item 170).
        (let* ((y (+ (system-y system) (system-height score)))
               (room (- width (system-names system) (ui-cell-width *ui*)))
               (lines (loop for text in lines append (status-lines text room))))
          (when (<= (+ y (* line (length lines))) (+ top height))
            (loop for text in lines
                  for text-y from y by line
                  do (ui-label text (+ left (system-names system)) text-y :color *score-hint*))))))))

(defun draw-score-cursor (editor score)
  "A frame round the sixteenths the next note covers, on the staff at the cursor."
  (let ((system (find-if (lambda (system) (< (notes-bar editor) (system-end system))) (notes-systems editor))))
    (when (and system (<= (system-first system) (notes-bar editor)))
      (let* ((bar-x (nth (- (notes-bar editor) (system-first system)) (system-bars-x system)))
             (top (staff-top system (notes-part editor)))
             (time (notes-time editor))
             (end (min (score-steps score) (+ time (input-steps editor))))
             (space (staff-space))
             (x (step-x bar-x time (system-step system)))
             (width (* (- end time) (system-step system))))
        (ui-rect x (- top space) width (+ (* 6 space) 1) *score-cursor*)
        (ui-rect (1+ x) (- top space -1) (- width 2) (- (* 6 space) 1) *score-cursor*)))))

(defun draw-playing-line (editor score)
  (multiple-value-bind (bar time) (playing-place score)
    (let ((system (and bar (place-system editor bar))))
      (when system
        (let ((x (+ (step-x (nth (- bar (system-first system)) (system-bars-x system)) time (system-step system))
                    (floor (system-step system) 2))))
          (ui-fill-rect (1- x) (system-y system) 3 (- (system-height score) (staff-space)) *score-playing*))))))

(defun beat-text (score time)
  "Which beat sixteenth TIME is on, counting from 1, with + between beats."
  (let ((beat (/ +steps-per-whole+ (second (score-time score)))))
    (multiple-value-bind (count rest) (floor time beat)
      (format nil "~D~:[~;+~]" (1+ count) (plusp rest)))))

(defparameter *little-room* 8 "The status line says how many sound effects and patterns are free when fewer than this are.")

(defun score-room ()
  "How many sound effects and patterns are free, for the status line, when
few are; else nil."
  (let ((sounds (count nil *sfx-bank*))
        (patterns (count nil *pattern-bank*)))
    (when (< (min sounds patterns) *little-room*)
      (msg :score-room sounds patterns))))

(defun tool-hint (editor)
  "What the pointer does on the staves with the tool chosen."
  (msg (score-tool-message (notes-tool editor) "-HINT")))

(defun selection-text (editor)
  (multiple-value-bind (first-part last-part from to) (score-selection editor)
    (let ((steps (score-steps (shown-score editor))))
      (msg :score-selected (1+ (floor from steps)) (1+ (floor (1- to) steps)) (1+ (- last-part first-part))))))

(defmethod editor-status ((editor score-editor))
  (score-status editor))

(defun score-status (editor)
  (cond ((staff-menu-shown editor) (msg :staff-menu-status))
        ((notes-naming editor) (msg :score-naming (notes-naming editor)))
        ((notes-anchor editor) (format nil "~A~@[   ~A~]" (selection-text editor) (score-room)))
        (t (score-place-status editor))))

(defun score-place-status (editor)
  (or (notes-message editor)
      (let ((score (shown-score editor)))
        (multiple-value-bind (note start length part bar) (edited-event editor)
          (let ((instrument (instrument-name (part-instrument (nth part (score-parts score))))))
            (format nil "~A   ~A   ~A~@[   ~A~]   ~A"
                    (msg :score-status instrument (1+ bar) (beat-text score start)
                         (event-status-text note length (score-bar score part bar) start))
                    (tool-hint editor) (msg :score-game (string-downcase (score-name score)))
                    (score-room) (msg :help-hint)))))))

(defun event-status-text (note length bar start)
  "The note or pause NOTE starting at START in BAR: its name, its length, and
whether it is tied to the next."
  (if (rest-p note)
      (format nil "~A (~A)" (msg :score-pause) (length-name length))
      (format nil "~A (~A)~:[~; ~A~]" (norwegian-note-name note) (length-name length)
              (event-tied-p (event-starting-at bar start)) (msg :score-tied))))

(defmethod draw-editor ((editor score-editor) x y width height)
  (declare (ignorable x y width height))
  (draw-panels editor)
  (mapc #'draw-widget (editor-widgets editor))
  (let ((score (shown-score editor)))
    (destructuring-bind (left top area-width area-height) (notes-area editor)
      (ui-fill-rect left top area-width area-height *paper*)
      (with-ui-clip (left top area-width area-height)
        (draw-selection editor score)
        (let ((*edited-place* (multiple-value-list (edited-place editor)))
              (*eraser-place* (eraser-place editor)))
          (dolist (system (notes-systems editor))
            (draw-system editor score system)))
        (draw-score-cursor editor score)
        (draw-empty-hint editor score)
        (draw-mouse-ghost editor score)
        (when (music-playing editor) (draw-playing-line editor score)))))
  (when (staff-menu-shown editor)
    (draw-widget (staff-menu editor))))
