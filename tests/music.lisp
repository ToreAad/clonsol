(in-package #:clonsol-tests)

;;; Music: patterns played as songs, over rendered samples.

(def-suite music-suite :in clonsol-suite)
(in-suite music-suite)

(defmacro with-test-music ((&rest patterns) &body body)
  "Run BODY with sound effects 0-3 (four short notes each, sound effect 3
looping) and PATTERNS, plists for MAKE-PATTERN, in the banks."
  `(with-test-audio
     (let ((clonsol::*pattern-bank* (make-array 64 :initial-element nil)))
       (dotimes (i 4)
         (clonsol::install-sfx
          (clonsol::make-sfx :id i :speed 4 :loop (if (= i 3) '(0 2) nil)
                             :notes (make-list 4 :initial-element (list (+ 24 (* 3 i)) :sine 5)))))
       (dolist (plist (list ,@(mapcar (lambda (p) `(list ,@p)) patterns)))
         (clonsol::install-pattern (apply #'clonsol::make-pattern plist)))
       ,@body)))

(defun song () (clonsol::audio-song clonsol::*audio-state*))

(defun pattern-sequence (blocks)
  "The id of the pattern playing (or nil) before each of BLOCKS rendered blocks."
  (loop repeat blocks
        collect (let ((pattern (clonsol::song-pattern (song))))
                  (and pattern (clonsol::pattern-id pattern)))
        do (clonsol::render-audio-block clonsol::*audio-state*)))

(defun compress (list)
  "LIST with runs of equal elements made one."
  (loop for tail on list
        unless (and (rest tail) (equal (first tail) (second tail)))
          collect (first tail)))

(defun pattern-blocks ()
  "Blocks one pattern of four notes at speed 4 lasts."
  (/ (* 4 (clonsol::samples-per-note (clonsol::find-sfx 0))) 512.0))

(test a-song-loops-at-its-markers
  (with-test-music ((:id 0 :channels '(0 1 nil nil))
                    (:id 1 :channels '(1 nil nil nil) :flags '(:loop-start))
                    (:id 2 :channels '(2 0 nil nil))
                    (:id 3 :channels '(0 nil nil nil) :flags '(:loop-end))
                    (:id 4 :channels '(1 nil nil nil)))
    (clonsol:music 0)
    (is (equal '(0 1 2 3 1 2 3 1 2) (subseq (compress (pattern-sequence (round (* 9.5 (pattern-blocks))))) 0 9)))))

(test a-song-stops-at-its-stop-marker-or-an-empty-pattern
  (with-test-music ((:id 0 :channels '(0 nil nil nil))
                    (:id 1 :channels '(1 nil nil nil) :flags '(:stop))
                    (:id 2 :channels '(2 nil nil nil))
                    (:id 5 :channels '(2 nil nil nil)))
    (clonsol:music 0)
    (is (equal '(0 1 nil) (compress (pattern-sequence (round (* 4 (pattern-blocks)))))))
    (is (null (clonsol::audio-reserved clonsol::*audio-state*)) "the channels are free again")
    (clonsol:music 5)
    (is (equal '(5 nil) (compress (pattern-sequence (round (* 3 (pattern-blocks))))))
        "pattern 6 is empty, so the song ends")))

(test a-pattern-lasts-until-its-first-non-looping-sound-effect-ends
  (with-test-music ((:id 0 :channels '(3 0 nil nil) :flags '(:stop)))
    (clonsol:music 0)
    (let ((blocks (count 0 (pattern-sequence (round (* 3 (pattern-blocks)))))))
      (is (<= (floor (pattern-blocks)) blocks (ceiling (pattern-blocks)))))))

(test music-holds-its-channels-and-sound-effects-use-the-rest
  (with-test-music ((:id 0 :channels '(0 1 nil nil) :flags '(:loop-start :loop-end)))
    (clonsol:music 0 :channels '(0 1))
    (dotimes (i 3) (clonsol:sfx 2))
    (is (equal '(0 1 2 2) (channel-sfx-ids)))
    (dotimes (i 4) (clonsol::render-audio-block clonsol::*audio-state*))
    (is (equal '(0 1) (subseq (channel-sfx-ids) 0 2)) "game sounds never cut the music off")
    (clonsol:music-stop)
    (clonsol:sfx 2)
    (is (eql 2 (first (channel-sfx-ids))) "stopped music frees its channels")))

(test fading-in-and-out
  (with-test-music ((:id 0 :channels '(3 nil nil nil) :flags '(:loop-start :loop-end)))
    (clonsol:music 0 :fade 200)
    (let ((gains (loop repeat 6
                       collect (clonsol::song-gain (song))
                       do (clonsol::render-audio-block clonsol::*audio-state*))))
      (is (every #'< gains (rest gains)) "fading in: ~S" gains))
    (dotimes (i 10) (clonsol::render-audio-block clonsol::*audio-state*))
    (is (= 1.0 (clonsol::song-gain (song))))
    (clonsol:music-stop :fade 100)
    (dotimes (i 3) (clonsol::render-audio-block clonsol::*audio-state*))
    (is (< (clonsol::song-gain (song)) 1.0))
    (dotimes (i 5) (clonsol::render-audio-block clonsol::*audio-state*))
    (is (null (clonsol::song-pattern (song))) "the fade-out ended the music")))

(test music-data-and-errors
  (let ((pattern (clonsol::pattern-from-data '(:id 4 :channels (0 1 nil nil) :flags (:loop-start :bogus)))))
    (is (equal '(:id 4 :channels (0 1 nil nil) :flags (:loop-start))
               (clonsol::pattern-to-data pattern))))
  (with-test-music ()
    (signals error (clonsol:music 7))
    (clonsol::install-pattern (clonsol::make-pattern :id 7 :channels '(0)))
    (signals error (clonsol:music 7 :channels '(0 9)))
    (finishes (clonsol:music 7))))

;;; Item 193: a game's sound effect is heard though music holds every channel.

(defun lent-channels ()
  (loop for channel below clonsol::+channels+
        when (svref (clonsol::song-lent (song)) channel) collect channel))

(defun render-blocks (count)
  (dotimes (i count) (clonsol::render-audio-block clonsol::*audio-state*)))

(test a-sound-effect-borrows-a-channel-the-pattern-leaves-silent
  (with-test-music ((:id 0 :channels '(0 1 nil nil) :flags '(:loop-start :loop-end)))
    (clonsol:music 0)
    (clonsol:sfx 2)
    (is (equal '(0 1 2 nil) (channel-sfx-ids)) "the first channel the pattern does not play on")
    (clonsol:sfx 2)
    (is (equal '(0 1 2 2) (channel-sfx-ids)) "then the next")
    (is (equal '(2 3) (lent-channels)))
    (render-blocks 2)
    (clonsol:sfx 1)
    (is (equal '(0 1 1 2) (channel-sfx-ids)) "then the one whose sound began longest ago, never the music's")
    (render-blocks (ceiling (* 2 (pattern-blocks))))
    (is (equal '(0 1 nil nil) (channel-sfx-ids)) "the music played on, and the channels are silent again")
    (is (null (lent-channels)))))

(test a-sound-effect-borrows-the-last-channel-of-a-song-that-uses-all-four
  (with-test-music ((:id 0 :channels '(0 1 0 1) :flags '(:loop-start :loop-end)))
    (clonsol:music 0)
    (render-blocks 2)
    (clonsol:sfx 2)
    (is (equal '(0 1 0 2) (channel-sfx-ids)) "the highest channel, and the other three play on")
    (is (equal '(3) (lent-channels)))
    (clonsol:sfx 2)
    (is (equal '(0 1 0 2) (channel-sfx-ids)) "a second sound effect takes the same channel")
    ;; The borrower is as long as the pattern and began two blocks into it,
    ;; so the pattern starts again while it plays, and leaves it alone.
    (render-blocks (- (ceiling (pattern-blocks)) 1))
    (is (> (* 512 (+ 1 (ceiling (pattern-blocks)))) (clonsol::song-length (song)))
        "the pattern has started again")
    (is (equal '(0 1 0 2) (channel-sfx-ids)) "a new pattern does not cut it off")
    (render-blocks 3)
    (is (equal '(0 1 0 1) (channel-sfx-ids)) "when it has ended the song has its channel back")
    (is (null (lent-channels)))
    (let ((players (clonsol::mixer-players (clonsol::audio-mixer clonsol::*audio-state*))))
      (is (= (clonsol::sfx-player-index (aref players 1)) (clonsol::sfx-player-index (aref players 3)))
          "at the note the pattern has reached")
      (is (= (clonsol::sfx-player-elapsed (aref players 1)) (clonsol::sfx-player-elapsed (aref players 3)))
          "to the sample"))))

(test a-borrowed-channel-is-heard-and-outlives-the-song
  (with-test-music ((:id 0 :channels '(0 1 0 1) :flags '(:loop-start :loop-end)))
    (clonsol:music 0 :fade 500)
    (clonsol::audio-command :mute '(3))
    (clonsol:sfx 2)
    (render-blocks 1)
    (let ((gains (clonsol::audio-gains clonsol::*audio-state*)))
      (is (= 1.0 (aref gains 3)) "at full gain while the music fades in, and though the channel is muted")
      (is (< (aref gains 0) 1.0)))
    (clonsol:music-stop)
    (is (equal '(nil nil nil 2) (channel-sfx-ids)) "stopping the music does not stop it")
    (is (null (clonsol::audio-reserved clonsol::*audio-state*)))
    (is (null (lent-channels)))))

(test a-sound-effect-on-a-music-channel-gives-it-back
  (with-test-music ((:id 0 :channels '(0 1 nil nil) :flags '(:loop-start :loop-end)))
    (clonsol:music 0 :channels '(0 1))
    (render-blocks 1)
    (clonsol:sfx 5 :channel 1)          ; one note at speed 8: two blocks and a bit
    (is (equal '(0 5) (subseq (channel-sfx-ids) 0 2)))
    (render-blocks 4)
    (is (equal '(0 1) (subseq (channel-sfx-ids) 0 2)) "the song's sound effect is back before the pattern ends")
    (clonsol:sfx 5 :channel 1)
    (clonsol:sfx-stop 1)
    (render-blocks 1)
    (is (equal '(0 1) (subseq (channel-sfx-ids) 0 2)) "and at once when the borrower is stopped")))
