(in-package #:cart.foxfire)

;;; STORY: everything that is said in the game, and the box it stands in.
;;;
;;; A talk is a list of pages. A page is who is speaking and up to three
;;; lines of at most 25 characters. If you want to change the story, just
;;; write something else here.

(defparameter *speakers*
  '((grandma "Grandma" voice)
    (spark "Spark" voice)
    (owl "The Owl" voice)
    (hare "The Hare" voice)
    (troll "The Troll" deep-voice)
    (reindeer "The Reindeer" voice)
    (nobody "" voice))
  "Who can speak: the name that is shown, and the sound of the voice.")

(defparameter *talks*
  '((grandma
     (grandma "Spark, my little one." "Do you see how dark" "the sky is tonight?")
     (grandma "The storm took my" "foxfire. Its embers are" "spread over the mountain.")
     (grandma "And the three flames are" "gone. Without them there" "are no northern lights.")
     (spark "I can find them," "Grandma! I am fast!")
     (grandma "That you are. Run with" "the arrows, jump with Z." "Good luck, little one!"))
    ((grandma again)
     (grandma "Follow the cairns east." "I will wait here and" "watch the sky."))
    (owl
     (owl "Hoo-hoo! A fox cub out" "in the dark of winter?")
     (owl "The cairns show the way." "Light them, and they" "remember where you were.")
     (owl "The green flame fell by" "the troll cave, far east" "in the forest."))
    ((owl again)
     (owl "Hold Z long to jump high," "and tap it to jump low." "Hoo!"))
    (hare
     (hare "Psst! Some embers are" "hiding. Look high and" "low!"))
    ((hare again)
     (hare "Hares jump the highest." "Nearly always."))
    (flame-forest
     (nobody "The green flame!" "It tingles all the way" "out to your tail.")
     (nobody "Now you can FIRE DASH:" "press X. Hold up to dash" "upwards.")
     (nobody "A fire dash smashes ice" "and chases gloombugs off."))
    (troll
     (troll "WHO patters in my cave?")
     (spark "My name is Spark. I am" "looking for Grandma's" "flames.")
     (troll "The pink one is MINE! It" "fell down to me. It" "glows so nicely ...")
     (troll "... and I am scared of" "the dark. Do not tell" "anyone.")
     (spark "If the sky lights up, it" "shines for everyone. Even" "in here!")
     (troll "For everyone? Even for an" "old troll?")
     (troll "Take it, then. But run" "fast, little fox!"))
    ((troll again)
     (troll "Run, little fox! I will" "sit here and wait for" "the light."))
    (flame-cave
     (nobody "The pink flame!" "You feel as light" "as a snowflake.")
     (nobody "Now you can AIR JUMP:" "press Z once more" "while you are in the air."))
    (reindeer
     (reindeer "The wind is cold on" "Skypeak. It comes" "in gusts.")
     (reindeer "Wait until the snow falls" "straight down. Then it is" "safe to jump.")
     (reindeer "The last flame burns" "at the very top."))
    ((reindeer again)
     (reindeer "Up, up, up! You are" "almost at the top."))
    (flame-mountain
     (nobody "The violet flame!" "Now your tail is ablaze.")
     (nobody "FIRE DASH as often as you" "like! Run across the" "Summit, Spark. Run!")))
  "The talks: the name, and then the pages.")

(defparameter *beginning*
  '(("Far to the north, under" "the mountain Skypeak," "live the foxes.")
    ("Every winter the Fire Fox" "ran over the wide plains." "Its tail swept the snow, and"
     "the sparks flew to the sky.")
    ("That is how the northern" "lights began. People called" "them foxfire.")
    ("But the Fire Fox grew old." "And one night, the storm ..."))
  "The pages that tell how it all began.")

(defparameter *ending*
  '(("The sparks flew to the sky," "and the northern lights" "danced again over Skypeak.")
    ("Down in the cave a troll" "looked up, and was not" "afraid any more.")
    ("And every winter since," "a little fox has run" "over the mountain."))
  "The pages that tell how it went.")

;;; The talk that is going on.

(defvar *talk* '() "The pages left of the talk; the first is shown now.")
(defvar *talk-name* nil "The name of the talk that is going on.")
(defvar *letters* 0 "How many characters of the page have been written out.")

(defun start-talk (name)
  (setf *talk-name* name
        *talk* (rest (assoc name *talks* :test #'equal))
        *letters* 0))

(defun page-length (page)
  "How many characters there are on PAGE in all."
  (reduce #'+ (mapcar #'length (rest page))))

(defun next-page ()
  (pop *talk*)
  (setf *letters* 0)
  (when (null *talk*)
    (tell 'talk-over *talk-name*)))

(defun update-talk ()
  "Write out one more character. Z shows the whole page, and then the next page."
  (let* ((page (first *talk*))
         (length (page-length page)))
    (cond ((< *letters* length)
           (incf *letters*)
           (when (= 1 (mod *letters* 3))
             (sfx (third (assoc (first page) *speakers*))))
           (when *z-pressed* (setf *letters* length)))
          (*z-pressed* (next-page)))))

;;; The box.

(defun draw-frame (x0 y0 x1 y1)
  "A dark box with a light edge."
  (rectfill x0 y0 x1 y1 1)
  (rect x0 y0 x1 y1 13)
  (pset x0 y0 1) (pset x1 y0 1) (pset x0 y1 1) (pset x1 y1 1))

(defun draw-lines (lines x y colour how-many)
  "Write LINES below each other, but only the first HOW-MANY characters."
  (dolist (line lines)
    (when (> how-many 0)
      (text (subseq line 0 (min (length line) how-many)) x y colour))
    (decf how-many (length line))
    (incf y 7)))

(defun draw-talk ()
  (let* ((page (first *talk*))
         (name (second (assoc (first page) *speakers*))))
    (when page
      (draw-frame 4 4 123 34)
      (unless (string= name "")
        (rectfill 8 1 (+ 11 (text-width name)) 8 13)
        (text name 10 2 1))
      (draw-lines (rest page) 12 11 7 *letters*)
      (when (and (>= *letters* (page-length page)) (< (mod (frame-count) 20) 12))
        (text "z" 116 27 10)))))
