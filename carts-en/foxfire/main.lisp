(in-package #:cart.foxfire)

;;; FOXFIRE: a tale of the northern lights.
;;;
;;; You are Spark, a little fox. The sky is dark, and only you can light the
;;; northern lights again. Run with the arrow keys, jump with Z. On the way
;;; you learn the fire dash (X) and the air jump (Z in the air).
;;;
;;; HOW THE GAME IS PUT TOGETHER
;;; The code lies in several files. Each file has its own job, and they are
;;; loaded in this order:
;;;
;;;   helpers.lisp     small helpers: dice, wave, text, buttons, fading
;;;   music-data.lisp  all sound and music, written as lists of notes
;;;   world.lisp       the areas on the map and what the tiles are made of
;;;   particles.lisp   sparks, sprays of snow and dust
;;;   fox.lisp         how the fox runs, jumps and dashes
;;;   things.lisp      embers, cairns, icicles, gloombugs and those you meet
;;;   story.lisp       everything that is said
;;;   drawing.lisp     the sky, the mountains, the northern lights and the level
;;;   main.lisp        this file: INIT, UPDATE and DRAW
;;;
;;; The level is drawn in the map editor (F4) and the sprites in the sprite
;;; editor (F3). Embers, cairns and everyone you meet are marks on the map,
;;; so you can move them wherever you like.
;;;
;;; The game is always in a MODE: title, beginning, play, talk, flame,
;;; travel (between two areas), ending or result. UPDATE and DRAW look at
;;; the mode and do what belongs to it.
;;;
;;; From the book: DEFUN, LET, COND, CASE, lists and ASSOC (chapters 1-6),
;;; MAPCAR, REMOVE-IF and FIND-IF (7), FORMAT (9), SETF, INCF, PUSH (10),
;;; DOLIST and DOTIMES (11), DEFSTRUCT (12) and arrays (13).
;;;
;;; TRY IT YOURSELF
;;; - Change *JUMP-SPEED* or *GRAVITY* in fox.lisp, and feel the difference.
;;; - Move an ember in the map editor (F4), or draw a new piece of the level.
;;; - Rewrite a talk in story.lisp.
;;; - Change the waveform of the melody in music-data.lisp (:wave :sawtooth).
;;; - Give the northern lights other colours in *CURTAINS* in drawing.lisp.

(defvar *mode* 'title "What the game is doing right now.")
(defvar *clock* 0 "How many frames the game has been in this mode.")
(defvar *play-time* 0 "How many frames the game itself has lasted.")
(defvar *falls* 0 "How many times the fox has fallen.")
(defvar *start-x* 0 "Where the fox starts again after a fall.")
(defvar *start-y* 0)
(defvar *fall-clock* 0 "Frames until the fox is back after a fall; 0 when she is alive.")
(defvar *next-area* nil "The area the game is on its way to.")
(defvar *page* 0 "Which page of the beginning or the ending is shown.")
(defvar *best* nil "The best result so far, as a list (EMBERS FRAMES).")

(defun set-mode (mode)
  (setf *mode* mode *clock* 0))

;;; Start.

(defun clear-game ()
  "Get everything ready for a new game."
  (restore-map)
  (setf *taken* '() *lit* '() *talked-to* '() *slides* '() *particles* '()
        *embers* 0 *play-time* 0 *falls* 0 *fall-clock* 0 *northern-lights* 0
        *can-fire-dash* nil *can-air-jump* nil *endless-fire-dash* nil
        *wind* 0 *wind-drift* 0 *fox-sprite* nil *fox-visible* t
        *messages* '() *talk* '()))

(defun init ()
  (setf *seed* 1)
  (make-sounds)
  (read-marks)
  (make-sky)
  (make-skypeak)
  (clear-game)
  (set-fade 0)
  (set-area 'forest)
  (set-mode 'title)
  (play-song 'title))

;;; Areas.

(defun enter (area)
  "Move the fox to the start of AREA and make the things there."
  (set-area area)
  (let ((start (find-mark 'start)))
    (setf *start-x* (* 8 (second start)) *start-y* (* 8 (third start))))
  (setf *slides* '() *particles* '())
  (make-things)
  (place-fox *start-x* *start-y*)
  (update-camera t))

(defun travel-to (area)
  "Fade out, and go on to AREA."
  (setf *next-area* area)
  (music-stop :fade 400)
  (set-mode 'travel))

(defun update-travel ()
  "Frames 0-8 fade out, 8-50 show the name of the area, 50-58 fade in."
  (cond ((= *clock* 8)
         (enter *next-area*)
         (when (about-area :tune)
           (play-song (about-area :tune))))
        ((>= *clock* 58)
         (set-fade 0)
         (set-mode 'play))))

;;; Falls: the fox becomes a cloud of sparks and starts again at the cairn.

(defun start-fall ()
  (when (= 0 *fall-clock*)
    (setf *fall-clock* 26 *fox-visible* nil *shake* 6)
    (incf *falls*)
    (burst (+ (fox-x *fox*) 4) (+ (fox-y *fox*) 4) 18 '(9 9 10 7) :speed 30 :gravity 1)
    (sfx 'ouch)))

(defun update-fall ()
  (decf *fall-clock*)
  (when (= 0 *fall-clock*)
    (restore-slides)
    (make-things)
    (place-fox *start-x* *start-y*)
    (setf *fox-visible* t)
    (ring (+ *start-x* 4) (+ *start-y* 4) '(10 9 7))
    (update-camera t)))

(defun restore-slides ()
  "Put back the snow that has slid. Ice that is smashed stays gone."
  (dolist (slide *slides*)
    (mset (first slide) (second slide) 29))
  (setf *slides* '()))

;;; The wind on the mountain comes in gusts: three seconds still, then two with wind.

(defun update-wind ()
  (let ((time (mod *play-time* 150)))
    (setf *wind* (if (and (eq *area* 'mountain) (>= time 90)) -9 0))
    (incf *wind-drift* (floor *wind* 3))))

;;; The flames.

(defun take-flame (x y)
  "The fox has reached a flame: stop everything and let it shine for a little while."
  (music-stop)
  (sfx 'fanfare :channel 0)
  (dotimes (i 3) (ring x y (list (flame-colour) 7 10)))
  (setf *fox-sprite* 11 (fox-speed-x *fox*) 0)
  (set-mode 'flame))

(defun learn-from-flame ()
  (case *area*
    (forest (setf *can-fire-dash* t))
    (cave (setf *can-air-jump* t))
    (mountain (setf *endless-fire-dash* t)))
  (refill-leaps *fox*))

(defun update-flame-scene ()
  "Sparks rise around the fox; then comes the explanation."
  (when (= 0 (mod *clock* 3))
    (new-particle (+ (fox-x *fox*) (roll 8)) (+ (fox-y *fox*) 8)
                  (roll-between -6 6) -20 20 (pick (list (flame-colour) 7 10))))
  (when (= *clock* 55)
    (learn-from-flame)
    (start-talk (case *area* (forest 'flame-forest) (cave 'flame-cave) (t 'flame-mountain)))
    (set-mode 'talk)))

;;; Messages from the other files.

(defun after-talk (name)
  "What happens when the talk NAME is over."
  (setf *fox-sprite* nil)
  (cond ((eq name 'flame-mountain) (travel-to 'summit))
        ((member name '(flame-forest flame-cave))
         (play-song (about-area :tune))
         (set-mode 'play))
        (t (set-mode 'play))))

(defun leave ()
  "The fox has reached the exit of the area."
  (cond ((null (about-area :next)) (start-ending))
        ((member (find-mark 'flame) *taken*) (travel-to (about-area :next)))))

(defun handle (message)
  (case (first message)
    (died (start-fall))
    (shake (setf *shake* (max *shake* (second message))))
    (cairn (setf *start-x* (second message) *start-y* (third message)))
    (talk (setf (fox-speed-x *fox*) 0)
          (start-talk (second message))
          (set-mode 'talk))
    (talk-over (after-talk (second message)))
    (flame (take-flame (second message) (third message)))
    (exit (leave))))

(defun handle-messages ()
  (let ((messages (reverse *messages*)))
    (setf *messages* '())
    (dolist (message messages)
      (handle message))))

;;; The ending.

(defun full-lights ()
  "How strong the northern lights can get: 40 without a single ember, 100
with all of them. Each ember the fox has found makes the sky a little richer."
  (+ 40 (floor (* 60 *embers*) (max 1 (count-marks 'ember)))))

(defun start-ending ()
  (setf *fox-sprite* 11 *page* 0 (fox-speed-x *fox*) 0 *northern-lights* (full-lights))
  (set-mode 'ending))

(defun remember-result ()
  (when (or (null *best*) (> *embers* (first *best*))
            (and (= *embers* (first *best*)) (< *play-time* (second *best*))))
    (setf *best* (list *embers* *play-time*))))

(defun update-ending ()
  "Show the pages of the ending, one at a time."
  (when (or (and *z-pressed* (> *clock* 20)) (> *clock* 210))
    (incf *page*)
    (setf *clock* 0)
    (when (>= *page* (length *ending*))
      (remember-result)
      (set-mode 'result))))

;;; UPDATE.

(defun update-title ()
  (when (and *z-pressed* (> *clock* 10))
    (sfx 'ember-3)
    (setf *page* 0)
    (set-mode 'beginning)))

(defun update-beginning ()
  (when *x-pressed* (setf *page* (length *beginning*)))
  (when (and *z-pressed* (> *clock* 8))
    (incf *page*)
    (setf *clock* 0))
  (when (>= *page* (length *beginning*))
    (clear-game)
    (travel-to 'forest)))

(defun update-northern-lights ()
  "On the Summit the northern lights grow stronger the further the fox has run."
  (when (eq *area* 'summit)
    (let ((run (clamp 0 (floor (* 100 (- (fox-x *fox*) *left* 40)) (- *right* *left* 160))
                      100)))
      (setf *northern-lights* (max *northern-lights* (floor (* run (full-lights)) 100))))))

(defun update-play ()
  (incf *play-time*)
  (update-wind)
  (cond ((> *fall-clock* 0) (update-fall))
        (t (update-fox *fox*)
           (update-things)
           (update-slides)
           (update-northern-lights)))
  (update-particles)
  (update-camera)
  (handle-messages))

(defun update-result ()
  (when (and *z-pressed* (> *clock* 30))
    (init)))

(defun update ()
  (read-buttons)
  (incf *clock*)
  (case *mode*
    (title (update-title))
    (beginning (update-beginning))
    (play (update-play))
    (talk (update-talk) (update-particles) (handle-messages))
    (flame (update-flame-scene) (update-particles))
    (travel (update-travel))
    (ending (update-ending) (update-particles))
    (result (update-result))))

;;; DRAW.

(defun draw-play ()
  (draw-background)
  (if (eq *area* 'cave) (draw-cave) (draw-world))
  (when (member *area* '(forest mountain summit))
    (draw-snowfall (if (eq *area* 'mountain) 40 22)))
  (when (/= 0 *wind*)
    (draw-gust)))

(defun draw-page (pages y)
  "The lines on page *PAGE* of PAGES, in the middle of the screen from the height Y."
  (dolist (line (nth *page* pages))
    (centred-shadow line y 7 0)
    (incf y 8)))

(defun draw-beginning ()
  (draw-title-background (nth (min *page* 3) '(20 100 100 0)))
  (draw-snowdrift)
  (draw-page *beginning* 40)
  (shadow-text "Z: next   X: skip" 30 119 6 0))

(defun travel-fade ()
  "How dark the picture is while the game goes from one area to the next."
  (cond ((< *clock* 8) (floor *clock* 2))
        ((< *clock* 50) 4)
        (t (- 4 (floor (- *clock* 50) 2)))))

(defun draw-travel ()
  (cond ((<= 8 *clock* 50)
         (set-fade 0)
         (cls 0)
         (centred (about-area :name) 58 7)
         (line 44 67 84 67 13))
        (t (set-fade (clamp 0 (travel-fade) 4))
           (if (and (< *clock* 8) (= 0 *play-time*))
               (draw-beginning)
               (draw-play))
           (set-fade 0))))

(defun draw-ending ()
  (draw-play)
  (when (> *clock* 15)
    ;; A dark band behind the text, so it shows against the northern lights.
    (draw-stripes 15 45 2 0)
    (draw-page *ending* 20)))

(defun verdict ()
  "A sentence about how many embers the fox found."
  (let ((all (count-marks 'ember)))
    (cond ((= *embers* all) "The whole sky is aglow!")
          ((>= (* 3 *embers*) (* 2 all)) "The sky is dancing.")
          (t "Did you find them all?"))))

(defun draw-result ()
  (draw-title-background *northern-lights*)
  (draw-snowdrift)
  (sspr 80 0 8 8 34 91 :dw 16 :dh 16)
  (draw-big-text "THE END" 8 3 (fire-colours))
  (draw-frame 14 36 113 72)
  (spr 14 22 40)
  (text (format nil "Embers   ~D of ~D" *embers* (count-marks 'ember)) 32 41 10)
  (text (format nil "Time     ~A" (clock *play-time*)) 32 49 7)
  (text (format nil "Falls    ~D" *falls*) 32 57 7)
  (centred (verdict) 65 14)
  (when (and (> *clock* 30) (< (mod (frame-count) 30) 20))
    (centred-shadow "Z: play again" 116 10)))

(defun draw ()
  (case *mode*
    (title (draw-title) (draw-record *best*))
    (beginning (draw-beginning))
    (travel (draw-travel))
    (ending (draw-ending))
    (result (draw-result))
    (t (draw-play)
       (draw-overview)
       (when (eq *mode* 'talk) (draw-talk)))))
