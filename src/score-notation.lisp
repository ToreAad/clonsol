(in-package #:clonsol.editors)

;;; Notation and editing for the sheet music editor (design.md, "Editors";
;;; item 165 moved them out of score.lisp, which the browser's player loads):
;;; writing notes and spans into a piece, bars and staves added and taken
;;; away, key signatures and their names, notes named for the user, the note
;;; a letter or a piano key writes, moving a note, and the accidentals
;;; written in a bar.

(defun step-letter-octave (step)
  "The letter and octave of the staff position STEP."
  (multiple-value-bind (octave letter) (floor step 7)
    (values letter octave)))

;;; Key signatures: from 7 flats (-7) to 7 sharps (7).

(defparameter *sharp-order* '(3 0 4 1 5 2 6) "F C G D A E B, as letters.")
(defparameter *flat-order* '(6 2 5 1 4 0 3) "B E A D G C F, as letters.")

(defun key-accidental (key letter)
  "The accidental KEY gives LETTER."
  (cond ((and (plusp key) (member letter (subseq *sharp-order* 0 key))) 1)
        ((and (minusp key) (member letter (subseq *flat-order* 0 (- key)))) -1)
        (t 0)))

(defun key-name (key)
  "The name of the major key with KEY's signature, from 7 flats (-7): Ess-dur, or E♭ major."
  (msg :key-major (nth (+ key 7) (split-at (msg :major-keys) #\Space))))

(defun note-display-name (note)
  "NOTE as the user's language has it: in Norwegian c4, ciss4, dess4, h4 and b4 (for
B flat), in English c4, c♯4, d♭4, b4 and b♭4."
  (multiple-value-bind (letter accidental octave) (note-parts note)
    (let ((base (nth letter (split-at (msg :note-letters) #\Space))))
      (format nil "~A~D"
              (cond ((and (= letter 6) (= accidental -1)) (msg :note-b-flat))
                    ((= accidental 1) (msg :note-sharp base))
                    ((= accidental 0) base)
                    ((member letter '(2 5)) (msg :note-flat-vowel base))   ; ess, ass
                    (t (msg :note-flat base)))
              octave))))

(defun score-new-name (scores)
  "The first name stykke-N (piece-N) that none of SCORES has."
  (loop for n from 1
        for name = (msg :score-default-name n)
        unless (find name scores :key #'score-name :test #'string-equal)
          return name))

(defun clef-first-step (clef)
  "Where a staff's first note is found near: f4 in the G clef and f3 in the
F clef, so the letters give c4 to h4 (or c3 to h3) to begin with."
  (if (eq clef :bass) (+ 3 (* 7 3)) (+ 3 (* 7 4))))

(defun nearest-note (letter key near-step)
  "The note LETTER, with KEY's accidental, in the octave nearest the staff position NEAR-STEP."
  (let ((octave (round (- near-step letter) 7)))
    (make-in-range letter (key-accidental key letter) octave)))

(defun make-in-range (letter accidental octave)
  "The note, octaves up or down if it would be outside the 64 pitches."
  (loop while (< (spelled-pitch letter accidental octave) 0) do (incf octave))
  (loop while (> (spelled-pitch letter accidental octave) (1- +pitches+)) do (decf octave))
  (make-note letter accidental octave))

(defun note-before (score part bar time)
  "The last note before TIME in BAR of staff PART, or in the bars before it; nil if none."
  (let ((bars (part-bars (nth part (score-parts score)))))
    (loop for index from bar downto 0
          for events = (nth index bars)
          do (loop with found = nil
                   for (note) in events
                   for start in (event-starts events)
                   when (and (not (rest-p note)) (or (< index bar) (< start time)))
                     do (setf found note)
                   finally (when found (return-from note-before found))))))

(defun letter-note (score part bar time letter)
  "The note the letter key LETTER (0-6) writes at TIME in BAR of staff PART."
  (let ((before (note-before score part bar time)))
    (nearest-note letter (score-key score)
                  (if before
                      (note-step before)
                      (clef-first-step (part-clef (nth part (score-parts score))))))))

(defun moved-note (note key how)
  "NOTE moved by HOW: :up or :down a step on the staff (in KEY), :sharper
or :flatter a semitone, :octave-up or :octave-down; nil if outside the 64 pitches."
  (multiple-value-bind (letter accidental octave) (note-parts note)
    (multiple-value-bind (letter accidental octave)
        (ecase how
          ((:up :down)
           (multiple-value-bind (new-letter new-octave)
               (step-letter-octave (+ letter (* 7 octave) (if (eq how :up) 1 -1)))
             (values new-letter (key-accidental key new-letter) new-octave)))
          (:sharper (semitone-spelling letter accidental octave 1))
          (:flatter (semitone-spelling letter accidental octave -1))
          (:octave-up (values letter accidental (1+ octave)))
          (:octave-down (values letter accidental (1- octave))))
      (and (pitch-in-range-p (spelled-pitch letter accidental octave))
           (make-note letter accidental octave)))))

(defun semitone-spelling (letter accidental octave direction)
  "The note a semitone up (DIRECTION 1) or down (-1) from LETTER, ACCIDENTAL
and OCTAVE, spelled as a musician would: a flat raised is natural, e raised
is f, f sharp raised is g, and otherwise the same letter sharp; and the
other way round going down."
  (let ((target (+ (spelled-pitch letter accidental octave) direction)))
    (multiple-value-bind (next next-octave) (step-letter-octave (+ letter (* 7 octave) direction))
      (cond ((= accidental (- direction)) (values letter 0 octave))
            ((= target (spelled-pitch next 0 next-octave)) (values next 0 next-octave))
            ((= accidental 0) (values letter direction octave))
            (t (values next (- target (spelled-pitch next 0 next-octave)) next-octave))))))

(defun note-at-step (step key)
  "The note at the staff position STEP, with KEY's accidental; nil outside the pitches."
  (multiple-value-bind (letter octave) (step-letter-octave step)
    (let ((accidental (key-accidental key letter)))
      (and (pitch-in-range-p (spelled-pitch letter accidental octave))
           (make-note letter accidental octave)))))

(defun pitch-in-key (pitch key)
  "The note of PITCH as a piano key gives it in KEY: a white key plain, a
black key sharp in C major and the keys with sharps, flat in those with flats."
  (multiple-value-bind (octave semitone) (floor pitch 12)
    (let* ((white (position semitone *letter-semitones*))
           (accidental (cond (white 0) ((minusp key) -1) (t 1)))
           (letter (or white (position (- semitone accidental) *letter-semitones*))))
      (make-note letter accidental (+ octave 2)))))

;;; Accidentals as they are written: the key's, until the bar says otherwise.

(defun bar-accidentals (bar key &optional tied-in)
  "For each event of BAR, the accidental to write before it: :sharp, :flat,
:natural or nil. An accidental holds for that staff position to the end of
the bar. With TIED-IN, the first note goes on from a note tied to it over
the bar line, and has none written, though it holds."
  (let ((in-force (make-hash-table)))
    (loop for (note) in bar
          for first = t then nil
          collect (unless (rest-p note)
                    (multiple-value-bind (letter accidental octave) (note-parts note)
                      (let* ((step (+ letter (* 7 octave)))
                             (now (gethash step in-force (key-accidental key letter))))
                        (setf (gethash step in-force) accidental)
                        (unless (or (= now accidental) (and first tied-in))
                          (case accidental (1 :sharp) (-1 :flat) (t :natural)))))))))

;;; Editing a piece.

(defun put-note (score part bar time note length &optional tie)
  "SCORE with NOTE (or - for a rest) LENGTH sixteenths long at TIME in BAR of
staff PART, cut at the bar line, and tied to the next note if TIE."
  (let ((steps (score-steps score)))
    (change-bar score part bar (lambda (old) (put-in-bar old steps time note length tie)))))

;;; A staff as one line of time: places counted in sixteenths from the
;;; start of the piece, notes that go over bar lines written as tied notes.

(defun put-long-note (score part place note length &optional tie)
  "SCORE with NOTE (or a rest) LENGTH sixteenths long from PLACE on staff
PART: a note longer than what is left of its bar goes on in the next, tied,
and bars are added at the end as needed. TIE ties its last piece to the next note."
  (let ((steps (score-steps score)))
    (loop while (plusp length)
          do (multiple-value-bind (bar time) (floor place steps)
               (let ((piece (min length (- steps time))))
                 (loop while (>= bar (score-bar-count score))
                       do (setf score (insert-bar score (score-bar-count score))))
                 (setf score (put-note score part bar time note piece (or (> length piece) tie)))
                 (incf place piece)
                 (decf length piece))))
    score))

(defun put-span (score part place events)
  "SCORE with EVENTS, (note length) or (note length :tie), written one after
another from PLACE on staff PART."
  (dolist (event events score)
    (destructuring-bind (note length &optional tie) event
      (setf score (put-long-note score part place note length (eq tie :tie)))
      (incf place length))))

(defun tie-chain (score part place)
  "The events of staff PART that sound as one note with the one at PLACE (counted in
sixteenths from the start): that one and those tied after it, as (place note length tied)."
  (let ((events (part-events (nth part (score-parts score)) (score-steps score))))
    (loop for rest on (member place events :key #'first)
          for (event next) = rest
          collect event
          while (tied-on-p event next))))

(defun span-events (score part from to)
  "The notes and rests of staff PART from sixteenth FROM to TO (counted from
the start), tied notes as one long note, cut where the span cuts them."
  (let* ((cells (part-cells (nth part (score-parts score)) (score-steps score)))
         (slice (subseq cells (min from (length cells)) (min to (length cells)))))
    (cells-bar (map 'simple-vector (lambda (cell) (and cell (cons (car cell) (max from (cdr cell))))) slice))))

(defun insert-bar (score index)
  "SCORE with an empty bar before bar INDEX on every staff."
  (let ((steps (score-steps score)))
    (map-parts score (lambda (part)
                       (let ((bars (part-bars part)))
                         (with-key part :bars (append (subseq bars 0 index)
                                                      (list (empty-bar steps))
                                                      (subseq bars index))))))))

(defun delete-bar (score index)
  "SCORE without bar INDEX on any staff; the last bar is never removed."
  (if (<= (score-bar-count score) 1)
      score
      (map-parts score (lambda (part)
                         (with-key part :bars (remove-if (constantly t) (part-bars part)
                                                         :start index :count 1))))))

(defun set-part-count (score count)
  "SCORE with COUNT staves (1 to 4): new ones are empty, removed ones go from the bottom."
  (let* ((parts (score-parts score))
         (count (clamp count 1 +channels+))
         (bars (score-bar-count score))
         (steps (score-steps score)))
    (with-key score :parts (loop for i below count
                                 collect (or (nth i parts) (new-part i bars steps))))))

(defun part-empty-p (part)
  "True if the staff PART has no note yet, only rests."
  (loop for bar in (part-bars part)
        always (every (lambda (event) (rest-p (first event))) bar)))

(defun new-part-index (score)
  "Which of *NEW-PARTS* the next staff of SCORE begins as: the first whose
instrument no staff has yet, else the one of its number."
  (let ((used (mapcar #'part-instrument (score-parts score))))
    (or (position-if-not (lambda (new) (member (getf new :instrument) used)) *new-parts*)
        (length (score-parts score)))))

(defun add-part (score)
  "SCORE with one more staff, empty, below the others; a piece has at most
four, one for each channel, and is returned as it is when it has them."
  (let ((parts (score-parts score)))
    (if (>= (length parts) +channels+)
        score
        (with-key score :parts
          (append parts (list (new-part (new-part-index score) (score-bar-count score) (score-steps score))))))))

(defun remove-part (score index)
  "SCORE without staff INDEX and its notes; a piece keeps at least one staff."
  (let ((parts (score-parts score)))
    (if (and (rest parts) (< -1 index (length parts)))
        (with-key score :parts (append (subseq parts 0 index) (nthcdr (1+ index) parts)))
        score)))

(defun set-part-instrument (score index instrument)
  "SCORE with staff INDEX played by INSTRUMENT. A staff with no notes yet
gets the clef the instrument is written in: the F clef for the bass, the G
clef for the others."
  (change-part score index
               (lambda (part)
                 (let ((part (with-key part :instrument instrument)))
                   (if (part-empty-p part)
                       (with-key part :clef (if (eq instrument :bass) :bass :treble))
                       part)))))

(defun set-time-signature (score time)
  "SCORE in TIME: every bar is cut short or filled up to the new length."
  (normal-score (with-key score :time time)))
