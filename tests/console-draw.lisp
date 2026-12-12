(in-package #:clonsol-tests)

;;; Drawing the console (src/console-draw.lisp; item 165 moved it from console.lisp).

(def-suite console-draw-suite :in clonsol-suite)
(in-suite console-draw-suite)

(test wrapping-runs
  (is (equal '((("abc" :a)) (("de" :a) ("f" :b)))
             (clonsol::wrap-runs '(("abcde" :a) ("f" :b)) 3)))
  (is (equal '(nil) (clonsol::wrap-runs '() 10))))

(defun line-texts (lines)
  (mapcar (lambda (runs) (format nil "~{~A~}" (mapcar #'first runs))) lines))

(test word-wrapping-breaks-prose-at-spaces
  (let ((lines (line-texts (clonsol::word-wrap-runs
                            '(("Skriv Lisp og trykk Enter. Esc bytter mellom spillet og konsollen." :text))
                            20))))
    (is (equal '("Skriv Lisp og trykk" "Enter. Esc bytter" "mellom spillet og" "konsollen.") lines))
    (is (every (lambda (line) (<= (length line) 20)) lines))
    (is (notany (lambda (line) (char= #\Space (char line 0))) lines) "no wrapped line begins with a space")))

(test word-wrapping-breaks-a-word-longer-than-a-line
  (is (equal '("ab" "abcdef" "ghij" "kl")
             (line-texts (clonsol::word-wrap-runs '(("ab abcdefghij kl" :text)) 6))))
  (is (equal '("abcd" "efgh" "ij") (line-texts (clonsol::word-wrap-runs '(("abcdefghij" :text)) 4)))))

(test word-wrapping-keeps-colours-and-indentation
  (is (equal '((("Feil: " :error) ("ikke" :text)) (("funnet" :text)))
             (clonsol::word-wrap-runs '(("Feil: " :error) ("ikke funnet" :text)) 11)))
  (is (equal '((("ab" :a)) (("cdef" :b)) (("g" :b) (" h" :a)))
             (clonsol::word-wrap-runs '(("ab " :a) ("cdefg" :b) (" h" :a)) 4))
      "a word longer than the line is broken inside, across runs")
  (is (equal '("  en to" "tre fire")
             (line-texts (clonsol::word-wrap-runs '(("  en to tre fire" :text)) 8)))
      "the first line keeps its indentation")
  (is (equal '(nil) (clonsol::word-wrap-runs '() 10)))
  (is (equal '((("kort" :a))) (clonsol::word-wrap-runs '(("kort" :a)) 10))))

(test the-console-draws
  (with-surface-ui (:width 400 :height 200)
    (let ((console (clonsol::make-console)))
      (dotimes (i 30) (clonsol::console-say console :text "line ~D ~A" i (make-string 70 :initial-element #\x)))
      (clonsol::insert-text console (format nil "(defun f (x)~%  (* x x))"))
      (finishes (clonsol::draw-console console))
      (is (inked-box))
      (clonsol::scroll-console console 1000)
      (finishes (clonsol::draw-console console))
      (is (plusp (clonsol::console-scroll console))))))

;;; Item 147: only the lines shown are wrapped.

(defmacro counting-calls ((counter function) &body body)
  "Run BODY counting in COUNTER the calls of the global FUNCTION."
  `(progn
     (sb-int:encapsulate ',function 'count-calls
                         (lambda (next &rest arguments) (incf ,counter) (apply next arguments)))
     (unwind-protect (progn ,@body)
       (sb-int:unencapsulate ',function 'count-calls))))

(test drawing-wraps-only-the-lines-shown
  (with-surface-ui (:width 400 :height 200)
    (let ((console (clonsol::make-console)) (wrapped 0)
          (rows (floor 200 (clonsol::ui-line-height clonsol::*ui*))))
      (dotimes (i clonsol::*scrollback-limit*)
        (clonsol::console-say console :text "linje ~D ~A" i (make-string 70 :initial-element #\x)))
      (is (= clonsol::*scrollback-limit* (length (clonsol::console-lines console))))
      (counting-calls (wrapped clonsol::word-wrap-runs)
        (clonsol::draw-console console))
      (is (<= wrapped (+ rows 1)) "a screen's lines (and the hint's), not ~D" wrapped)
      (setf wrapped 0)
      (clonsol::scroll-console console 30)
      (counting-calls (wrapped clonsol::word-wrap-runs)
        (clonsol::draw-console console))
      (is (<= wrapped (+ rows 30 1)) "a screen's and the scroll's, not ~D" wrapped))))

(defun old-console-view (console columns rows scroll)
  "The lines shown at SCROLL, worked out from every line wrapped, as before item 147."
  (let* ((lines (clonsol::console-screen-lines console columns))
         (count (length lines))
         (scroll (min scroll (max 0 (- count rows))))
         (top (max 0 (- count rows scroll))))
    (subseq lines top (min count (+ top rows)))))

(test scrolling-shows-the-same-lines-as-wrapping-them-all
  (let ((console (clonsol::make-console)) (columns 20) (rows 7))
    (dotimes (i 40)
      (clonsol::console-say console :text "~D~A" i (make-string (mod (* i 7) 45) :initial-element #\y)))
    (clonsol::insert-text console (format nil "(list 1~%  2)"))
    (let ((first-row (first (clonsol::word-wrap-runs (aref (clonsol::console-lines console) 0) columns))))
      (loop for scroll from 0 to 200 by 3
            do (setf (clonsol::console-scroll console) scroll)
               (is (equal (old-console-view console columns rows scroll)
                          (clonsol::console-view console columns rows))
                   "the same lines at scroll ~D" scroll))
      (setf (clonsol::console-scroll console) 100000)
      (is (equal first-row (first (clonsol::console-view console columns rows)))
          "scrolling back reaches the first line")
      (setf (clonsol::console-scroll console) 0)
      (is (equal (old-console-view console columns rows 0) (clonsol::console-view console columns rows))
          "and comes back"))))

(test output-without-a-newline-goes-on-new-lines
  (with-quiet-console
    (let* ((console (clonsol::make-console))
           (stream (clonsol::streams-output (clonsol::console-io console)))
           (rest (- 10000 (* 2 clonsol::*longest-line*))))
      (dotimes (i 10000) (write-char #\z stream))
      (is (equal (list clonsol::*longest-line* clonsol::*longest-line*)
                 (mapcar #'length (console-texts console)))
          "full lines of the longest length")
      (is (= rest (clonsol::console-output-column console)))
      (is (equal "3" (car (last (eval-in-console "(+ 1 2)" console)))) "the console goes on")
      (is (= rest (length (third (reverse (console-texts console)))))
          "after the rest of the unfinished line"))))

(test a-long-unfinished-line-draws
  (with-surface-ui (:width 400 :height 200)
    (let ((console (clonsol::make-console)))
      (clonsol::console-write-string console (make-string 3000 :initial-element #\z))
      (clonsol::insert-text console "(car")
      (finishes (clonsol::draw-console console)))))

(test an-empty-input-still-shows-the-prompt
  (let ((console (clonsol::make-console)))
    (is (equal '((("clonsol-user> " :dim))) (clonsol::input-lines console)))))

;;; The book's "Lisp Toolkit" sections that need nothing but the console
;;; (item 029; see backlog/book-toolkit-checklist.org).

;;; What was written since a mark (item 187).

(test the-lines-written-since-a-mark
  (let ((console (clonsol::make-console)))
    (clonsol::console-say console :text "før")
    (let ((mark (clonsol::console-mark console)))
      (is (null (clonsol::console-lines-since console mark)) "nothing written yet")
      (clonsol::console-write-string console (format nil "en~%to~%"))
      (clonsol::console-write-string console "tre" :warning)
      (is (equal '("en" "to" "tre") (line-texts (clonsol::console-lines-since console mark))))
      (is (equal '(("tre" :warning)) (third (clonsol::console-lines-since console mark)))
          "the unfinished line is last, with its colours")
      (is (equal '("to" "tre") (line-texts (clonsol::console-lines-since console mark :limit 1)))
          "the newest whole lines, and the unfinished one"))))

(test only-the-new-part-of-an-unfinished-line-is-since-the-mark
  (let ((console (clonsol::make-console)))
    (clonsol::console-write-string console "svar: ")
    (let ((mark (clonsol::console-mark console)))
      (clonsol::console-write-string console "42")
      (is (equal '("42") (line-texts (clonsol::console-lines-since console mark)))))))

(test a-mark-in-an-empty-console-and-one-the-scrollback-dropped
  (let* ((console (clonsol::make-console))
         (mark (clonsol::console-mark console)))
    (clonsol::console-say console :text "første")
    (is (equal '("første") (line-texts (clonsol::console-lines-since console mark))))
    (let ((clonsol::*scrollback-limit* 10)
          (mark (clonsol::console-mark console)))
      (dotimes (i 40) (clonsol::console-say console :text "linje ~D" i))
      (let ((lines (line-texts (clonsol::console-lines-since console mark :limit 3))))
        (is (equal '("linje 37" "linje 38" "linje 39") lines) "all that is left is new")))))
