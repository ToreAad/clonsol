(in-package #:clonsol.runtime)

;;; The player: a finished cart run one frame at a time from outside, as a
;;; browser page does (design.md, "Games in a browser"; backlog item 098).
;;; No threads, window or console: PLAYER-LOAD takes a .cart bundle as text,
;;; each PLAYER-FRAME runs UPDATE and DRAW once and renders exactly that
;;; frame's samples, and the page reads the screen and the samples back.

(defvar *player-error* nil
  "The Norwegian text of the error that stopped the game, or nil while it runs.")
(defvar *player-running* nil "True while a cart is loaded and has not failed.")

(deftype sample-vector () '(simple-array (signed-byte 16) (*)))

(defvar *player-pending* (make-array 32768 :element-type '(signed-byte 16))
  "Samples rendered but not yet given out, oldest first: the first
*PLAYER-PENDING-COUNT* of them.")
(defvar *player-pending-count* 0)
(defvar *player-samples* (make-array 22050 :element-type '(signed-byte 16) :fill-pointer 0)
  "The samples of the last frame. Its storage never moves: the page reads it
in place (player_samples).")
(defvar *player-sample-debt* 0
  "Sample periods owed times the frame rate, so frames give exactly 22050 samples a second.")
(defvar *player-pixels* (make-array (* 4 +screen-pixels+) :element-type '(unsigned-byte 8))
  "The screen as RGBA bytes, filled by PLAYER-PIXELS.")
(defvar *player-rgba* (make-array (* 4 16) :element-type '(unsigned-byte 8))
  "The palette as RGBA bytes, four to a colour.")

;;; Measuring where a frame goes (item 152): with timing on, each frame
;;; adds the internal real time UPDATE, DRAW, the sound and PLAYER-PIXELS
;;; take to *PLAYER-TIMING*. The page reads it through player_eval.

(defvar *player-timing* nil
  "Nil, or while measuring a vector of the internal real time UPDATE, DRAW,
the sound and PLAYER-PIXELS took, and the frames run.")

(defmacro timed ((part) &body body)
  "Run BODY, adding the time it takes to PART of *PLAYER-TIMING* when measuring."
  (let ((index (position part '(:update :draw :sound :pixels))))
    `(let ((timing *player-timing*))
       (if timing
           (let ((start (get-internal-real-time)))
             (multiple-value-prog1 (progn ,@body)
               (incf (aref timing ,index) (- (get-internal-real-time) start))))
           (progn ,@body)))))

(defun player-timing (&optional (on nil on-p))
  "With ON, start measuring each frame's parts from nothing; with ON nil,
stop. With no argument, the milliseconds a frame's UPDATE, DRAW, sound and
PLAYER-PIXELS took on average so far, as a plist with the frames counted."
  (if on-p
      (setf *player-timing* (and on (make-array 5 :initial-element 0)))
      (let ((timing *player-timing*))
        (when timing
          (let ((frames (max 1 (aref timing 4))))
            (flet ((ms (i) (/ (round (* 100000 (aref timing i)) (* frames internal-time-units-per-second))
                              100.0)))
              (list :update (ms 0) :draw (ms 1) :sound (ms 2) :pixels (ms 3)
                    :frames (aref timing 4))))))))

(defun bundle-cart-name (text)
  "The cart's name from the first line of bundle TEXT, which EXPORT-CART
writes as \";;; clonsol cart NAME, format 1\"."
  (let* ((prefix ";;; clonsol cart ")
         (line (subseq text 0 (or (position #\Newline text) (length text))))
         (end (position #\, line)))
    (if (and end (> end (length prefix)) (string= prefix line :end2 (length prefix)))
        (subseq line (length prefix) end)
        (cart-error :player-no-name))))

(defun show-player-error (heading condition)
  "Stop the game and put HEADING and CONDITION on the screen."
  (stop-game-sounds)
  (setf *player-running* nil
        *player-error* (format nil "~A~%~A" heading (condition-text condition)))
  (ignore-errors
    (reset-draw-state)
    (cls 0)
    (text heading 2 2 8 124)
    (text (condition-text condition) 2 12 7 124))
  *player-error*)

(defun load-code-text (text package)
  "Load the Lisp source TEXT in PACKAGE (its IN-PACKAGE form says the same)."
  (let ((*package* package))
    (with-input-from-string (stream text)
      (load stream))))

(defun reset-player-sound ()
  (setf *player-pending-count* 0
        (fill-pointer *player-samples*) 0
        *player-sample-debt* 0
        *audio-send* nil)
  (setf *audio-state* (make-audio-state)))

(defun player-load (text)
  "Load and start the cart in bundle TEXT. Returns true if it started; else
the game shows why, and PLAYER-ERROR returns it."
  (setf *player-error* nil *player-running* nil)
  (reset-player-sound)
  (input-release-all *input*)
  (handler-case
      (let* ((name (bundle-cart-name text))
             (cart (read-cart-files (make-cart :name name) (parse-bundle text)))
             (package (ensure-cart-package name)))
        (setf *cart* cart)
        (forget-code-music)
        (copy-cart-data-to-runtime cart)
        (dolist (file (cart-code cart))
          (load-code-text (cdr file) package))
        (setf *cart-package* package
              *cart-frames* 0
              *mode* :game)
        (set-frame-rate (cart-fps cart))
        (reset-draw-state)
        (setf *player-running* t))
    (error (condition)
      (show-player-error (msg :player-error-load) condition)
      (return-from player-load nil)))
  (run-player-callback "INIT")
  *player-running*)

(defun run-player-callback (name)
  "Call the cart's callback NAME; an error stops the game and shows it."
  (handler-case (progn (call-callback name) t)
    (error (condition)
      (show-player-error (msg :player-error-callback (string-downcase name)) condition)
      nil)))

(defun player-error ()
  "The Norwegian text of the error that stopped the game, or nil."
  *player-error*)

(defun player-key (key down)
  "A key went down (DOWN true) or up: KEY is a keyword such as :left or :z,
as the console's default buttons name them."
  (if down
      (input-key-down *input* key)
      (input-key-up *input* key)))

(defun player-pad (player button down)
  "Game controller PLAYER's BUTTON (:dpad-left, :a, ...) went down or up."
  (input-pad-button *input* player button down))

(defun frame-sample-count ()
  "How many samples this frame gives, so a second has exactly 22050."
  (incf *player-sample-debt* +sample-rate+)
  (multiple-value-bind (count rest) (floor *player-sample-debt* *frame-rate*)
    (setf *player-sample-debt* rest)
    count))

(defun room-for-samples (count)
  "Make *PLAYER-PENDING* and *PLAYER-SAMPLES* big enough for a frame of
COUNT samples (more than a second's only at less than a frame a second)."
  (let ((chunk (length (audio-samples *audio-state*))))
    (when (> (+ count chunk) (length *player-pending*))
      (setf *player-pending* (replace (make-array (* 2 (+ count chunk)) :element-type '(signed-byte 16))
                                      *player-pending* :end2 *player-pending-count*)))
    (when (> count (array-dimension *player-samples* 0))
      (setf *player-samples* (make-array count :element-type '(signed-byte 16) :fill-pointer 0)))))

(defun render-player-samples (count)
  "Fill *PLAYER-SAMPLES* with the next COUNT samples."
  (room-for-samples count)
  (let ((pending *player-pending*)
        (have *player-pending-count*)
        (out *player-samples*))
    (declare (type sample-vector pending) (type fixnum have count))
    (loop while (< have count)
          do (let ((chunk (render-safely *audio-state*)))
               (declare (type sample-vector chunk))
               (replace pending chunk :start1 have)
               (incf have (length chunk))))
    (setf (fill-pointer out) count)
    (replace out pending :end2 count)
    (replace pending pending :start2 count :end2 have)
    (setf *player-pending-count* (- have count))
    out))

(defun player-frame (&optional (draw t) (sound t))
  "Run one frame of the game: the buttons move on, UPDATE and DRAW run once,
and this frame's samples are rendered. Returns the number of samples, which
PLAYER-SAMPLES gives; after an error, the game stands still and gives none.
Without DRAW the screen is left as it was: a page that has fallen behind
catches up with such frames, which cost much less, and draws only the last.
Without SOUND no samples are rendered: the page takes them from the audio
state itself, as they are played."
  (cond (*player-running*
         (step-input *input*)
         (when (and (timed (:update) (run-player-callback "UPDATE")) draw)
           (timed (:draw) (run-player-callback "DRAW")))
         (incf *cart-frames*)
         (when *player-timing* (incf (aref *player-timing* 4)))
         (if (and *player-running* sound)
             (length (timed (:sound) (render-player-samples (frame-sample-count))))
             (setf (fill-pointer *player-samples*) 0)))
        (t (setf (fill-pointer *player-samples*) 0)
           0)))

(defun player-samples ()
  "The last frame's samples, signed 16-bit at 22050 Hz."
  *player-samples*)

(defun player-pixels ()
  "The screen as 128x128 RGBA bytes, row by row."
  (timed (:pixels) (screen->rgba)))

(defun palette->rgba (rgba)
  "Fill RGBA with the palette's colours as four bytes each. The ARGB values
are taken apart here, 16 times a frame, not once a pixel: on wasm32 they
are not fixnums, so each would make a bignum (item 152)."
  (let ((palette *argb-palette*))
    (dotimes (c 16 rgba)
      (let ((argb (aref palette c)))
        (setf (aref rgba (* 4 c)) (ldb (byte 8 16) argb)
              (aref rgba (+ (* 4 c) 1)) (ldb (byte 8 8) argb)
              (aref rgba (+ (* 4 c) 2)) (ldb (byte 8 0) argb)
              (aref rgba (+ (* 4 c) 3)) 255)))))

(defun screen->rgba ()
  (let ((pixels *player-pixels*)
        (rgba (palette->rgba *player-rgba*))
        (screen *screen*))
    (declare (type (simple-array (unsigned-byte 8) (*)) pixels rgba) (type framebuffer screen)
             (optimize (speed 3) (safety 0)))
    (dotimes (i +screen-pixels+ pixels)
      (let ((c (* 4 (logand (aref screen i) 15)))
            (j (* 4 i)))
        (declare (type fixnum c j))
        (setf (aref pixels j) (aref rgba c)
              (aref pixels (+ j 1)) (aref rgba (+ c 1))
              (aref pixels (+ j 2)) (aref rgba (+ c 2))
              (aref pixels (+ j 3)) (aref rgba (+ c 3)))))))
