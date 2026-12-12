(in-package #:clonsol-tests)

(def-suite font-suite :in clonsol-suite)
(in-suite font-suite)

(defparameter *norwegian-letters*
  (coerce '(#\LATIN_CAPITAL_LETTER_AE #\LATIN_CAPITAL_LETTER_O_WITH_STROKE
            #\LATIN_CAPITAL_LETTER_A_WITH_RING_ABOVE #\LATIN_SMALL_LETTER_AE
            #\LATIN_SMALL_LETTER_O_WITH_STROKE #\LATIN_SMALL_LETTER_A_WITH_RING_ABOVE)
          'string))

(defun printable-ascii ()
  (coerce (loop for code from 32 to 126 collect (code-char code)) 'string))

(test font-covers-ascii-and-norwegian-letters
  (loop for char across (concatenate 'string (printable-ascii) *norwegian-letters*)
        do (is (gethash char clonsol::*font*) "no glyph for ~S" char)))

(test glyphs-fit-their-cell
  (loop for glyph being the hash-values of clonsol::*font*
        do (is (<= (clonsol::glyph-width glyph) 4))
           (loop for (y . xs) in (clonsol::glyph-rows glyph)
                 do (is (< -1 y 6))
                    (is (every (lambda (x) (< -1 x 4)) xs)))))

(test plain-glyphs-are-three-by-five
  ;; Only lowercase descenders, commas and the Norwegian letters use the
  ;; fourth column or the sixth row.
  (let ((full-cell (concatenate 'string "gjpqy," *norwegian-letters*)))
    (loop for char across (printable-ascii)
          for glyph = (gethash char clonsol::*font*)
          unless (find char full-cell)
            do (is (<= (clonsol::glyph-width glyph) 3))
               (is (every (lambda (row) (< (car row) 5)) (clonsol::glyph-rows glyph))
                   "~S uses the sixth row" char))))

(test glyphs-are-distinct
  (let ((seen (make-hash-table :test #'equal)))
    (loop for glyph being the hash-values of clonsol::*font*
          for key = (clonsol::glyph-rows glyph)
          do (is (null (gethash key seen)) "~S looks like ~S"
                 (clonsol::glyph-char glyph) (gethash key seen))
             (setf (gethash key seen) (clonsol::glyph-char glyph)))))

(test every-glyph-golden
  (fresh-screen)
  (clonsol:text (printable-ascii) 0 0 7 128)
  (clonsol:text *norwegian-letters* 0 24 10)
  (clonsol:text (format nil "Bl~Ab~Arsyltet~Ay p~A br~Adskiva"
                        (char *norwegian-letters* 5) (char *norwegian-letters* 3)
                        (char *norwegian-letters* 4) (char *norwegian-letters* 5)
                        (char *norwegian-letters* 4))
                0 36 11)
  (clonsol:text "(defun dobbel (x) (* 2 x))" 0 48 12)
  (clonsol:text "'(a b) `(,c #'d) [e] {f} |g|" 0 54 9)
  (is (matches-golden-p "font")))

(test text-returns-the-x-after-it
  (fresh-screen)
  (is (= 22 (clonsol:text "hello" 2 2)))
  (is (= 20 (clonsol:text-width "hello")))
  (is (= 0 (clonsol:text-width "")))
  (is (= 2 (clonsol:text "" 2 2))))

(test text-prints-other-objects
  (fresh-screen)
  (is (= 12 (clonsol:text 123 0 0 7)))
  (is (= 12 (clonsol:text-width :abc)) "printed as ABC")
  (is (= 7 (clonsol:pget 1 0)) "the top of the 1"))

(test text-uses-colour-camera-and-palette
  (fresh-screen)
  (clonsol:camera -10 -20)
  (is (= 4 (clonsol:text "I" 0 0 8)))
  (clonsol:camera)
  (is (= 8 (clonsol:pget 10 20)))
  (clonsol:pal 8 9)
  (clonsol:text "I" 0 0 8)
  (is (= 9 (clonsol:pget 0 0))))

(test newlines-start-new-lines
  (fresh-screen)
  (clonsol:text (format nil "I~%II") 0 0 7)
  (is (= 7 (clonsol:pget 0 6)))
  (is (= 7 (clonsol:pget 4 6)))
  (is (= 0 (clonsol:pget 4 0)))
  (is (= 8 (clonsol:text-width (format nil "I~%II")))))

(test text-wraps-at-spaces
  (is (equal '("one two" "three") (clonsol::layout-lines "one two three" 32)))
  (is (equal '("abcd" "efgh" "ij") (clonsol::layout-lines "abcdefghij" 16)))
  (is (equal '("a" "" "b") (clonsol::layout-lines (format nil "a~%~%b") 40))))

(test unknown-characters-show-as-question-marks
  (is (eq (gethash #\? clonsol::*font*)
          (clonsol::find-glyph #\GREEK_SMALL_LETTER_LAMDA))))

(test text-off-screen-never-signals
  (fresh-screen)
  (finishes
    (clonsol:text "hello" -1000 -1000)
    (clonsol:text "hello" 126 126)
    (clonsol:text (make-string 500 :initial-element #\W) -100 64 7 20)))

(test text-of-a-long-list-is-one-line
  ;; The console prints prettily within a margin; TEXT must not (item 057).
  (fresh-screen)
  (let ((*print-pretty* t)
        (*print-right-margin* 80)
        (list (loop for i below 40 collect i)))
    (is (= 1 (length (clonsol::layout-lines list nil))))
    (clonsol:text list 0 0 7)
    (is (loop for x below 128 never (plusp (clonsol:pget x 6))) "nothing on a second line")))

(test glyph-bytes-are-the-glyphs
  ;; Item 152: TEXT draws from bytes found by character code.
  (loop for glyph being the hash-values of clonsol::*font*
        for bits = (clonsol::char-glyph-bits (clonsol::glyph-char glyph))
        do (loop for y below 6
                 for xs = (cdr (assoc y (clonsol::glyph-rows glyph)))
                 do (is (equal xs (loop for x below 4 when (logbitp x (aref bits y)) collect x))
                        "~S row ~D" (clonsol::glyph-char glyph) y)))
  (is (eq (clonsol::char-glyph-bits #\?) (clonsol::char-glyph-bits #\GREEK_SMALL_LETTER_LAMDA)))
  (is (equalp (clonsol::char-glyph-bits #\?) (clonsol::char-glyph-bits (code-char 200)))))

(test one-line-text-draws-as-wrapped-text-does
  (fresh-screen 0)
  (is (= 44 (clonsol:text "Hei, æøå!" 8 10 7)))
  (let ((direct (copy-seq clonsol::*screen*)))
    (fresh-screen 0)
    (is (= 44 (clonsol:text "Hei, æøå!" 8 10 7 1000)) "a width wide enough takes the other way")
    (is (equalp direct clonsol::*screen*))))
