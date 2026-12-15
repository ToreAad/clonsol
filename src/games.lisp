(in-package #:clonsol.shell)

;;; The list of games (backlog item 126): open one of the user's games or an
;;; example, or make a new one, from a list in a box over the current tab,
;;; with the keys, the mouse, a pen or a finger. The console commands stay
;;; as they are; the list calls them. The shell (editors.lisp) opens it from
;;; the open game's name in the tab bar and with Ctrl-O, gives it the keys
;;; and the pointer while it is open, and draws it.

(defstruct (game-list (:conc-name game-list-))
  "The list of games one seat shows."
  (rows '())          ; each (kind name title): kind :new, :own, :example or :heading
  (selected 0)        ; index into ROWS of the row under the keyboard
  (top 0)             ; the first row shown
  (naming nil)        ; the name being typed for a new game, or nil
  (problem nil)       ; a Norwegian line: why a name cannot be used, or a game not opened
  (row-rects '())     ; (y0 y1 index) of the rows as drawn
  (box nil))          ; (x y width height) of the box as drawn

(defun cart-title (directory)
  "The title in the cart.lisp of DIRECTORY, or nil."
  (ignore-errors
   (getf (read-data-string (file-text (merge-pathnames "cart.lisp" directory)) "cart.lisp")
         :name)))

(defun game-rows ()
  "The rows of the list: a new game, the user's own games, then the examples
not yet among them."
  (let* ((own (sort (cart-names (carts-directory)) #'cart-name<))
         (examples (sort (set-difference (cart-names (examples-directory)) own :test #'string=)
                         #'cart-name<)))
    (append (list (list :new nil (msg :games-new)))
            (loop for name in own
                  collect (list :own name (cart-title (cart-home name))))
            (and examples (list (list :heading nil (msg :games-examples))))
            (loop for name in examples
                  collect (list :example name (cart-title (cart-home name (examples-directory))))))))

(defun selectable-row-p (row)
  (not (eq (first row) :heading)))

(defun make-games-list ()
  "A list of the games, with the open one selected."
  (let* ((rows (game-rows))
         (open (and *cart* (position (cart-name *cart*) rows :key #'second :test #'equal))))
    (make-game-list :rows rows :selected (or open 0))))

(defun move-game-selection (list delta)
  "Select the next selectable row DELTA rows away, staying inside the list."
  (let ((rows (game-list-rows list)))
    (loop with index = (game-list-selected list)
          repeat (length rows)
          do (setf index (max 0 (min (1- (length rows)) (+ index (signum delta)))))
             (when (selectable-row-p (nth index rows))
               (setf (game-list-selected list) index)
               (return)))
    (unless (= (abs delta) 1)
      (move-game-selection list (- delta (signum delta))))))

;;; Choosing a row: open the game, or begin typing a new one's name.

(defun cart-error-text (condition)
  (if (typep condition 'cart-error)
      (princ-to-string condition)
      (msg :games-failed (failure-reason condition))))

(defun call-opening-game (list thunk)
  "Call THUNK, which opens a game, with what it prints (the compiler's notes
on the game's code) in the console, as when the game is opened from there.
The problem goes in LIST and nil is returned if it cannot be opened."
  (handler-case (if *console*
                    (with-console-io ((console-io *console*)) (funcall thunk))
                    (let ((*standard-output* (make-broadcast-stream))) (funcall thunk)))
    (error (condition)
      (setf (game-list-problem list) (cart-error-text condition))
      nil)))

(defun opened-notice (key name)
  "The notice for the game NAME just opened: message KEY, and that a newer
autosave waits, which the console says as well (item 168)."
  (if (and *cart* (autosave-newer-p *cart*))
      (format nil "~A ~A" (msg key name) (msg :autosave-found name))
      (msg key name)))

(defun open-game (list name)
  "Open the game NAME as LOAD-CART does (unsaved work of the game left is
autosaved first); the notice to show, or nil with the problem in LIST."
  (and (call-opening-game list (lambda () (load-cart name)))
       (opened-notice :games-opened name)))

(defun name-problem (name)
  "Why NAME cannot be the name of a new game, in Norwegian, or nil."
  (cond ((string= name "") nil)
        ((not (valid-cart-name-p name)) (msg :games-bad-name))
        ((probe-file (merge-pathnames "cart.lisp" (cart-home name))) (msg :cart-exists name))))

(defun make-game (list)
  "Make and open a new game with the name typed; the notice to show, or nil
with the problem in LIST."
  (let ((name (game-list-naming list)))
    (cond ((string= name "") nil)
          ((name-problem name) (setf (game-list-problem list) (name-problem name)) nil)
          (t (and (call-opening-game list (lambda () (new-cart name)))
                  (msg :games-made name))))))

(defun choose-game-row (list index)
  "Choose row INDEX: begin a new game's name, or open the game. Return the
notice to show when a game was opened, else nil."
  (let ((row (nth index (game-list-rows list))))
    (setf (game-list-selected list) index
          (game-list-problem list) nil)
    (case (first row)
      (:new (setf (game-list-naming list) "") nil)
      ((:own :example) (open-game list (second row))))))

;;; Keys and typed text. Each returns :close when the list should close, a
;;; notice (a string) when a game was opened (and the list should close), or
;;; nil.

(defun game-list-key (list event)
  "A key for LIST."
  (let ((key (key-event-key event)))
    (request-redraw)
    (if (game-list-naming list)
        (case key
          ((:return :keypad-enter) (make-game list))
          (:backspace (let ((name (game-list-naming list)))
                        (setf (game-list-naming list) (subseq name 0 (max 0 (1- (length name))))
                              (game-list-problem list) (name-problem (game-list-naming list))))
                      nil))
        (case key
          (:up (move-game-selection list -1) nil)
          (:down (move-game-selection list 1) nil)
          (:pageup (move-game-selection list -10) nil)
          (:pagedown (move-game-selection list 10) nil)
          ((:return :keypad-enter) (choose-game-row list (game-list-selected list)))))))

(defun game-list-text (list text)
  "Typed TEXT: the new game's name, while one is typed; true if it was used."
  (when (game-list-naming list)
    (let ((name (concatenate 'string (game-list-naming list) (string-downcase text))))
      (setf (game-list-naming list) (subseq name 0 (min 40 (length name)))
            (game-list-problem list) (name-problem (game-list-naming list))))
    (request-redraw)
    t))

(defun game-list-cancel (list)
  "Esc: stop typing a name, if one is typed; true if it was."
  (when (game-list-naming list)
    (setf (game-list-naming list) nil (game-list-problem list) nil)
    (request-redraw)
    t))

(defun game-list-press (list x y)
  "A press at X, Y: :outside when it is not on the box, else what choosing
the row under it gives."
  (destructuring-bind (&optional (left 0) (top 0) (width 0) (height 0)) (game-list-box list)
    (if (not (and (<= left x (+ left width -1)) (<= top y (+ top height -1))))
        :outside
        (let ((hit (find-if (lambda (rect) (<= (first rect) y (second rect))) (game-list-row-rects list))))
          (request-redraw)
          (when hit
            (choose-game-list-row list (third hit)))))))

(defun choose-game-list-row (list index)
  "Row INDEX pressed: make the game being named when it is the new game's row,
else stop naming and choose the row."
  (if (and (game-list-naming list) (eq :new (first (nth index (game-list-rows list)))))
      (make-game list)
      (progn (setf (game-list-naming list) nil)
             (choose-game-row list index))))

(defun game-list-wheel (list steps)
  (setf (game-list-top list)
        (max 0 (min (max 0 (1- (length (game-list-rows list)))) (- (game-list-top list) steps))))
  (request-redraw))

;;; Drawing: a box over the tab, its title, the rows, and a line at the
;;; bottom with the name being typed or the problem.

(defun game-row-text (list row)
  (destructuring-bind (kind name title) row
    (case kind
      (:new (if (game-list-naming list)
                (msg :games-naming (game-list-naming list))
                (format nil "+ ~A" title)))
      (:heading title)
      (t (format nil "~:[  ~;▸ ~]~A~@[ – ~A~]"
                 (and *cart* (equal name (cart-name *cart*)))
                 name (and title (string/= title name) title))))))

(defun game-row-colour (row)
  (case (first row)
    (:new :accent)
    (:heading :dim)
    (t (if (and *cart* (equal (second row) (cart-name *cart*))) :ok :text))))

(defun game-list-rows-shown (list room)
  "Scroll LIST so the selected row is among the ROOM rows shown."
  (let ((selected (game-list-selected list)))
    (setf (game-list-top list)
          (max 0 (min (game-list-top list) selected)
               (- selected room -1)))
    (game-list-top list)))

(defun draw-game-list (list left top width height)
  "LIST in a box over the rectangle at LEFT, TOP."
  (let* ((margin 8)
         (cell (ui-cell-width *ui*))
         (line (ui-line-height *ui*))
         (item-height (max line (if (eq (pointer-kind) :mouse) line (* 2 line))))
         (box-left (+ left margin)) (box-top (+ top margin))
         (box-width (- width (* 2 margin)))
         (box-height (- height (* 2 margin)))
         (columns (max 10 (- (floor box-width cell) 2)))
         (footer (or (game-list-problem list)
                     (msg (if (game-list-naming list) :games-naming-help :games-help))))
         (footer-lines (word-breaks footer columns))
         (room (max 1 (floor (- box-height (* line (+ 3 (length footer-lines)))) item-height)))
         (first (game-list-rows-shown list room)))
    (setf (game-list-box list) (list box-left box-top box-width box-height)
          (game-list-row-rects list) '())
    (ui-fill-rect box-left box-top box-width box-height :panel)
    (ui-rect box-left box-top box-width box-height :accent)
    (with-ui-clip (box-left box-top box-width box-height)
      (ui-text (msg :games-title) (+ box-left cell) (+ box-top (floor line 2)) :color :accent)
      (loop for row in (nthcdr first (game-list-rows list))
            for index from first
            for y from (+ box-top (* 2 line)) by item-height
            repeat room
            do (when (= index (game-list-selected list))
                 (ui-fill-rect (1+ box-left) y (- box-width 2) item-height :selection))
               (when (selectable-row-p row)
                 (push (list y (+ y item-height -1) index) (game-list-row-rects list)))
               (ui-text (truncate-text (game-row-text list row) columns) (+ box-left cell)
                        (+ y (floor (- item-height line) 2)) :color (game-row-colour row)))
      (loop for (start . end) in footer-lines
            for y from (+ box-top box-height (- (* line (1+ (length footer-lines))))) by line
            do (ui-text (subseq footer start end) (+ box-left cell) y
                        :color (if (game-list-problem list) :warning :dim))))))
