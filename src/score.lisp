(in-package #:clonsol.runtime)

;;; Sheet music (item 048, design.md "Editors"): pieces written as notes on
;;; staves with a key, a time signature and bars, one staff per instrument,
;;; turned into the sound effects and patterns the tracker plays. A piece is
;;; a plist, as the cart stores it, and is never changed in place: every
;;; edit makes a new one, so undo keeps the plists before and after.
;;;
;;; Time is counted in sixteenths ("steps"). A bar is a list of events
;;; (note length) whose lengths add up to the bar's steps; a note is a
;;; symbol such as c4, fs4 or bb3, and - is a rest. An event (note length
;;; :tie) is tied to the next one: when that is the same pitch, the two are
;;; heard as one note. A note never crosses a bar line; a longer one is
;;; written as notes tied over it (item 051).

(defconstant +steps-per-whole+ 16)

(defparameter *time-signatures* '((4 4) (3 4) (2 4) (6 8) (2 2) (3 8))
  "The time signatures a piece can have, in the order the editor steps through them.")

(defparameter *instruments*
  '((:flute :wave :sine)
    (:clarinet :wave :square)
    (:oboe :wave :pulse)
    (:trumpet :wave :narrow-pulse)
    (:violin :wave :sawtooth :vibrato t)
    (:bass :wave :triangle)
    (:drum :wave :noise :hit t))
  "Each instrument: its name, its waveform, and how it plays: VIBRATO from
the third sixteenth of a note on, HIT a short noise at the note's start.")

(defparameter *note-lengths* '(16 12 8 6 4 3 2 1)
  "Lengths in sixteenths that are written as one note: whole, dotted half,
half, dotted quarter, quarter, dotted eighth, eighth, sixteenth.")

(defparameter *dynamics* #("" "ppp" "pp" "p" "mp" "mf" "f" "ff")
  "The dynamic written for each volume, 1 to 7.")

(defparameter *first-tempo* 100 "Quarter notes a minute in a new piece.")
(defparameter *tempo-range* '(30 240))

;;; Notes as letters, accidentals and octaves.

(defparameter *letters* "cdefgab")
(defparameter *letter-semitones* #(0 2 4 5 7 9 11))

(defun data-package ()
  "The package symbols in cart data are read into (see READ-DATA-STRING)."
  (or (find-package '#:clonsol.cart-data) *package*))

(defun data-symbol (name)
  (intern (string-upcase name) (data-package)))

(defun rest-symbol () (data-symbol "-"))

(defun rest-p (note)
  (or (null note) (string= (string note) "-")))

(defvar *note-parts* (make-hash-table :test 'eq)
  "NOTE-PARTS of each note symbol read so far, so a name is read once (item 149).")

(defun note-parts (note)
  "The letter (0 for c to 6 for b), the accidental (-1, 0 or 1) and the octave of NOTE."
  (let ((known (and (symbolp note) (gethash note *note-parts*))))
    (if known
        (values-list known)
        (let* ((name (string-downcase (string note)))
               (letter (position (char name 0) *letters*)))
          (unless letter (not-a-note note))
          (multiple-value-bind (accidental start) (note-accidental name)
            (let ((parts (list letter accidental (parse-integer name :start start))))
              (when (symbolp note) (setf (gethash note *note-parts*) parts))
              (values-list parts)))))))

(defun make-note (letter accidental octave)
  "The note symbol for LETTER (0-6), ACCIDENTAL (-1, 0, 1) and OCTAVE."
  (data-symbol (format nil "~A~A~D" (char *letters* letter)
                       (case accidental (1 "s") (-1 "b") (t ""))
                       octave)))

(defun spelled-pitch (letter accidental octave)
  (+ (aref *letter-semitones* letter) accidental (* 12 (- octave 2))))

(defun pitch-in-range-p (pitch)
  (and pitch (<= 0 pitch (1- +pitches+))))

(defun note-step (note)
  "Where NOTE sits on a staff: one step for each letter, 7 an octave."
  (multiple-value-bind (letter accidental octave) (note-parts note)
    (declare (ignore accidental))
    (+ letter (* 7 octave))))

;;; Bars.

(defun bar-steps (time)
  "The sixteenths in a bar of TIME, such as (3 4)."
  (* (first time) (/ +steps-per-whole+ (second time))))

(defun bars-per-pattern (time)
  "How many whole bars of TIME fit in one sound effect of 32 notes."
  (max 1 (floor +sfx-notes+ (bar-steps time))))

(defun empty-bar (steps)
  (list (list (rest-symbol) steps)))

(defun bar-cells (bar steps &optional (offset 0))
  "BAR as a vector of STEPS cells: nil for a rest, else (note . start), where
START is the step the note began on, counted from OFFSET."
  (let ((cells (make-array steps :initial-element nil))
        (time 0))
    (loop for (note length) in bar
          do (loop for i from time below (min steps (+ time length))
                   unless (rest-p note)
                     do (setf (svref cells i) (cons note (+ offset time))))
             (incf time length))
    cells))

(defun cells-bar (cells &optional ties)
  "The events of a bar from its CELLS (see BAR-CELLS); an event whose
(start . end) is in TIES is tied to the next."
  (let ((events '()))
    (loop with i = 0
          while (< i (length cells))
          do (let* ((cell (svref cells i))
                    (end (position-if-not (lambda (other) (same-cell-run-p cell other))
                                          cells :start (1+ i)))
                    (end (or end (length cells))))
               (push (if (and cell (member (cons i end) ties :test #'equal))
                         (list (car cell) (- end i) :tie)
                         (list (if cell (car cell) (rest-symbol)) (- end i)))
                     events)
               (setf i end)))
    (nreverse events)))

(defun event-tied-p (event)
  (eq (third event) :tie))

(defun bar-ties (bar)
  "The (start . end) of each event of BAR that is tied to the next."
  (loop with start = 0
        for event in bar
        for end = (+ start (second event))
        when (event-tied-p event) collect (cons start end)
        do (setf start end)))

(defun same-cell-run-p (cell other)
  "True if OTHER goes on from CELL: both rests, or the same note begun at the same step."
  (if cell
      (and other (eql (cdr cell) (cdr other)))
      (null other)))

(defun normal-bar (bar steps)
  "BAR made exactly STEPS long: cut short or filled up with rest; a note cut short loses its tie."
  (cells-bar (bar-cells bar steps) (bar-ties bar)))

(defun put-in-bar (bar steps time note length &optional tie)
  "BAR with NOTE (or - for a rest) LENGTH sixteenths long at TIME, cut at the
bar line, and tied to the next note if TIE. What it covers is replaced; the
part of a longer note after it becomes rest."
  (let* ((cells (bar-cells bar steps))
         (end (min steps (+ time length)))
         (ties (remove-if (lambda (span) (and (< (car span) (max end (1+ time))) (> (cdr span) time)))
                          (bar-ties bar))))
    (loop for i from time below end
          do (setf (svref cells i) (if (rest-p note) nil (cons note time))))
    (loop for i from end below steps
          for cell = (svref cells i)
          while (and cell (< (cdr cell) end))
          do (setf (svref cells i) nil))
    (cells-bar cells (if (and tie (not (rest-p note))) (cons (cons time end) ties) ties))))

(defun with-tie (bar time tie)
  "BAR with the event at TIME tied to the next one, or not."
  (loop with start = 0
        for event in bar
        collect (if (and (= start time) (not (rest-p (first event))))
                    (if tie (list (first event) (second event) :tie) (list (first event) (second event)))
                    event)
        do (incf start (second event))))

(defun event-at (bar time)
  "The event of BAR playing at TIME: its note, its start and its length."
  (loop with start = 0
        for (note length) in bar
        when (< time (+ start length))
          return (values note start length)
        do (incf start length)
        finally (return (values nil start 0))))

(defun event-starts (bar)
  (loop with start = 0
        for (nil length) in bar
        collect start
        do (incf start length)))

(defun written-lengths (length)
  "LENGTH sixteenths as the lengths of the notes it is written with, tied."
  (loop while (plusp length)
        collect (let ((piece (find-if (lambda (piece) (<= piece length)) *note-lengths*)))
                  (decf length piece)
                  piece)))

;;; Pieces and staves, as plists.

(defun with-key (plist key value)
  "A copy of PLIST with KEY set to VALUE, in its place, or at the end if it is new."
  (if (get-properties plist (list key))
      (loop for (k v) on plist by #'cddr
            append (list k (if (eq k key) value v)))
      (append plist (list key value))))

(defun score-name (score) (getf score :name))
(defun score-key (score) (getf score :key 0))
(defun score-time (score) (getf score :time '(4 4)))
(defun score-tempo (score) (getf score :tempo *first-tempo*))
(defun score-loop (score) (getf score :loop))
(defun score-parts (score) (getf score :parts))
(defun score-steps (score) (bar-steps (score-time score)))
(defun score-bar-count (score) (length (part-bars (first (score-parts score)))))

(defun part-instrument (part) (getf part :instrument :flute))
(defun part-clef (part) (getf part :clef :treble))
(defun part-volume (part) (getf part :volume 5))
(defun part-bars (part) (getf part :bars))

(defparameter *new-parts*
  '((:instrument :flute :clef :treble)
    (:instrument :bass :clef :bass)
    (:instrument :clarinet :clef :treble)
    (:instrument :violin :clef :treble))
  "The instrument and clef a new staff gets, by its number.")

(defun new-part (index bars steps)
  (append (nth (min index 3) *new-parts*)
          (list :volume 5 :bars (loop repeat bars collect (empty-bar steps)))))

(defun new-score (name &key (bars 4) (parts 2))
  "A new piece called NAME: C major, 4/4, BARS empty bars on PARTS staves."
  (list :name name :key 0 :time (list 4 4) :tempo *first-tempo* :loop nil
        :parts (loop for i below parts collect (new-part i bars 16))))

(defun normal-part (part bars steps)
  "PART with known settings and exactly BARS bars of STEPS sixteenths."
  (let ((given (part-bars part)))
    (list :instrument (if (assoc (part-instrument part) *instruments*) (part-instrument part) :flute)
          :clef (if (eq (part-clef part) :bass) :bass :treble)
          :volume (clamp (part-volume part) 1 7)
          :bars (loop for i below bars
                      collect (normal-bar (nth i given) steps)))))

(defun normal-score (score)
  "SCORE with every setting in range and every staff the same number of
whole bars, as read from a cart or after a change of time signature."
  (let* ((time (if (member (score-time score) *time-signatures* :test #'equal)
                   (score-time score)
                   (list 4 4)))
         (steps (bar-steps time))
         (parts (subseq (score-parts score) 0 (min +channels+ (length (score-parts score)))))
         (bars (max 1 (reduce #'max parts :key (lambda (part) (length (part-bars part))) :initial-value 0))))
    (list :name (string (or (score-name score) (msg :score-default-name 1)))
          :key (clamp (score-key score) -7 7)
          :time time
          :tempo (clamp (score-tempo score) (first *tempo-range*) (second *tempo-range*))
          :loop (and (score-loop score) t)
          :parts (if parts
                     (mapcar (lambda (part) (normal-part part bars steps)) parts)
                     (list (new-part 0 bars steps)))
          :sfx (getf score :sfx)
          :patterns (getf score :patterns))))

(defun map-parts (score function)
  "SCORE with each staff replaced by what FUNCTION makes of it."
  (with-key score :parts (mapcar function (score-parts score))))

(defun change-part (score index function)
  "SCORE with staff INDEX replaced by what FUNCTION makes of it."
  (with-key score :parts (loop for part in (score-parts score)
                               for i from 0
                               collect (if (= i index) (funcall function part) part))))

(defun change-bar (score part-index bar-index function)
  "SCORE with bar BAR-INDEX of staff PART-INDEX replaced by what FUNCTION makes of it."
  (change-part score part-index
               (lambda (part)
                 (with-key part :bars (loop for bar in (part-bars part)
                                            for i from 0
                                            collect (if (= i bar-index) (funcall function bar) bar))))))

(defun score-bar (score part-index bar-index)
  (nth bar-index (part-bars (nth part-index (score-parts score)))))

(defun part-events (part steps)
  "Every event of PART as (place note length tied), PLACE counted from the start of the piece."
  (loop for bar in (part-bars part)
        for offset from 0 by steps
        append (loop for event in bar
                     for start in (event-starts bar)
                     collect (list (+ offset start) (first event) (second event) (event-tied-p event)))))

(defun tied-on-p (event next)
  "True if EVENT is tied to NEXT and they are the same pitch, so they sound as one note."
  (destructuring-bind (place note length tied) event
    (and tied next
         (not (rest-p note)) (not (rest-p (second next)))
         (= (first next) (+ place length))
         (eql (note-pitch note) (note-pitch (second next))))))

;;; Turning a piece into sound effects and patterns.

(defun tempo-speed (tempo)
  "Ticks per sixteenth for TEMPO quarter notes a minute (a tick is 1/120 s)."
  (clamp (round (* +ticks-per-second+ 60) (* 4 tempo)) 1 255))

(defun part-cells (part steps)
  "All the bars of PART as one vector of cells, starts counted from the first
bar; notes tied together get the start of the first, so they are one note."
  (let ((cells (apply #'concatenate 'simple-vector
                      (loop for bar in (part-bars part)
                            for offset from 0 by steps
                            collect (bar-cells bar steps offset)))))
    (loop for (event next) on (part-events part steps)
          with start = nil
          do (when start
               (loop for i from (first event) below (+ (first event) (third event))
                     do (setf (cdr (svref cells i)) start)))
             (setf start (and (tied-on-p event next) (tie-start cells event start))))
    cells))

(defun tie-start (cells event start)
  "The start of the note EVENT is part of: that in its first cell when it is
tied from one before (START is then not nil), else its own."
  (or (and start (cdr (svref cells (first event))))
      (first event)))

(defun step-spec (cells i instrument volume &optional wrap)
  "The sound effect note for sixteenth I of a staff's CELLS; with WRAP, the
last sixteenth is followed by the first, as in a piece that repeats."
  (let* ((cell (svref cells i))
         (settings (rest (assoc instrument *instruments*)))
         (wave (getf settings :wave)))
    (if (null cell)
        (list nil wave volume :none)
        (let* ((pitch (note-pitch (car cell)))
               (into (- i (cdr cell)))
               (next (cond ((< (1+ i) (length cells)) (svref cells (1+ i)))
                           (wrap (svref cells 0))))
               (last (not (and next (= (cdr next) (cdr cell))))))
          (cond ((getf settings :hit)
                 (if (zerop into) (list pitch wave volume :fade-out) (list nil wave volume :none)))
                ((and last next (eql (note-pitch (car next)) pitch))
                 (list pitch wave volume :fade-out))      ; the same note again: let it be heard
                ((and (getf settings :vibrato) (>= into 2))
                 (list pitch wave volume :vibrato))
                (t (list pitch wave volume :none)))))))

(defun score-chunks (score)
  "For each pattern of SCORE, its length in sixteenths and a list with each
staff's notes for it: a list of sound effect notes, or nil when the staff
only rests there."
  (let* ((steps (score-steps score))
         (chunk (* steps (bars-per-pattern (score-time score))))
         (total (* steps (score-bar-count score)))
         (staves (mapcar (lambda (part) (cons part (part-cells part steps))) (score-parts score))))
    (loop for from from 0 below total by chunk
          for to = (min total (+ from chunk))
          collect (cons (- to from)
                        (loop for (part . cells) in staves
                              for notes = (loop for i from from below to
                                                collect (step-spec cells i (part-instrument part) (part-volume part)
                                                                   (score-loop score)))
                              collect (and (some #'first notes) notes))))))

(define-condition score-full (error)
  ((what :initarg :what :reader score-full-what))
  (:report (lambda (condition stream)
             (write-string (msg (if (eq (score-full-what condition) :sfx) :score-sfx-full :score-patterns-full))
                           stream))))

(defun owned-ids (scores)
  "The sound effect ids and the pattern ids SCORES made the last time."
  (values (loop for score in scores append (getf score :sfx))
          (loop for score in scores
                for (start count) = (getf score :patterns)
                when start append (loop for id from start below (+ start count) collect id))))

(defun data-id (plist) (getf plist :id))

(defun compile-scores (scores sfx-data music-data &key (previous scores) taken-sfx taken-patterns reuse)
  "Turn SCORES into sound effects and patterns. SFX-DATA and MUSIC-DATA are
the cart's lists; what PREVIOUS, the pieces before, made in them is
replaced. TAKEN-SFX and TAKEN-PATTERNS are ids to leave alone besides.
With REUSE, a piece that is one of PREVIOUS (EQ, so not changed) keeps its
sound effects and patterns, and only the pieces that changed are compiled
(item 149). Returns the pieces (with the ids they now have), the new sound
effect list and the new pattern list, or signals SCORE-FULL."
  (if reuse
      (compile-changed-scores scores sfx-data music-data previous taken-sfx taken-patterns)
      (compile-all-scores scores sfx-data music-data previous taken-sfx taken-patterns)))

(defun compile-changed-scores (scores sfx-data music-data previous taken-sfx taken-patterns)
  "COMPILE-SCORES for the pieces of SCORES not among PREVIOUS; the others keep what they own."
  (let* ((kept (remove-if-not (lambda (score) (member score previous :test #'eq)) scores))
         (gone (set-difference previous kept :test #'eq)))
    (multiple-value-bind (kept-sfx kept-patterns) (owned-ids kept)
      (multiple-value-bind (compiled sfx-out music-out)
          (compile-all-scores (remove-if (lambda (score) (member score kept :test #'eq)) scores)
                              sfx-data music-data gone
                              (append kept-sfx taken-sfx) (append kept-patterns taken-patterns))
        (values (mapcar (lambda (score) (if (member score kept :test #'eq) score (pop compiled))) scores)
                sfx-out music-out)))))

(defun compile-all-scores (scores sfx-data music-data previous taken-sfx taken-patterns)
  (multiple-value-bind (old-sfx old-patterns) (owned-ids previous)
    (let* ((sfx-left (remove-if (lambda (plist) (member (data-id plist) old-sfx)) sfx-data))
           (music-left (remove-if (lambda (plist) (member (data-id plist) old-patterns)) music-data))
           (free-sfx (loop for id from (1- +sfx-count+) downto 0
                           unless (or (member id taken-sfx) (find id sfx-left :key #'data-id))
                             collect id))
           (used-patterns (append taken-patterns (mapcar #'data-id music-left)))
           (new-sfx '()) (new-patterns '()))
      (let ((compiled
              (loop for score in scores
                    collect (multiple-value-bind (score sfx patterns) (compile-score score free-sfx used-patterns)
                              (setf free-sfx (remove-if (lambda (id) (member id (getf score :sfx))) free-sfx)
                                    used-patterns (append (mapcar #'data-id patterns) used-patterns)
                                    new-sfx (append new-sfx sfx)
                                    new-patterns (append new-patterns patterns))
                              score))))
        (values compiled
                (sort (append sfx-left new-sfx) #'< :key #'data-id)
                (sort (append music-left new-patterns) #'< :key #'data-id))))))

(defun compile-score (score free-sfx used-patterns)
  "SCORE's sound effects (taking ids from FREE-SFX, highest first) and its
patterns (in the highest block of ids not in USED-PATTERNS)."
  (let* ((chunks (score-chunks score))
         (speed (tempo-speed (score-tempo score)))
         (made (make-hash-table :test 'equal)) ; notes -> id, the sound effects so far
         (sfx-data '()))
    (flet ((sfx-for (notes)
             (or (gethash notes made)
                 (let ((id (or (pop free-sfx) (error 'score-full :what :sfx))))
                   (setf (gethash notes made) id)
                   (push (list :id id :name (format nil "~A-~D" (score-name score) (hash-table-count made))
                               :speed speed :loop (list 0 0) :notes notes)
                         sfx-data)
                   id))))
      (let* ((slots (loop for (length . staves) in chunks
                          collect (if (every #'null staves)
                                      (list (sfx-for (rests length)))
                                      (mapcar (lambda (notes) (and notes (sfx-for notes))) staves))))
             (count (length slots))
             (start (pattern-block count used-patterns))
             (patterns (loop for channels in slots
                             for index from 0
                             collect (list :id (+ start index) :channels channels
                                           :flags (pattern-flags-at index count (score-loop score))))))
        (values (with-key (with-key score :sfx (reverse (mapcar #'data-id sfx-data))) :patterns (list start count))
                (nreverse sfx-data)
                patterns)))))

(defun rests (length)
  "LENGTH sixteenths of rest, for a pattern where every staff rests: it still lasts its time."
  (loop repeat length collect (list nil :square 0 :none)))

(defun pattern-block (count used)
  "The first of COUNT pattern ids in a row that are not in USED, from the top."
  (or (loop for start from (- +pattern-count+ count) downto 0
            unless (loop for id from start below (+ start count) thereis (member id used))
              return start)
      (error 'score-full :what :patterns)))

(defun score-songs (scores)
  "The songs SCORES make, as (name first-pattern count)."
  (loop for score in scores
        for (start count) = (getf score :patterns)
        when start collect (list (score-name score) start count)))

(defun bar-pattern (score bar)
  "The pattern id that plays BAR of SCORE, as last turned into patterns; nil if none."
  (let ((start (first (getf score :patterns))))
    (and start (+ start (floor bar (bars-per-pattern (score-time score)))))))
