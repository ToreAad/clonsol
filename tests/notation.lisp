(in-package #:clonsol-tests)

;;; Music as Lisp data: melodies as lists, made with ordinary list functions.

(def-suite notation-suite :in clonsol-suite)
(in-suite notation-suite)

(defmacro with-empty-banks (&body body)
  `(with-test-audio
     (let ((clonsol::*sfx-bank* (make-array 64 :initial-element nil))
           (clonsol::*pattern-bank* (make-array 64 :initial-element nil))
           (clonsol::*songs* '()))
       ,@body)))

(test note-helpers
  (is (equal '(e4 fs4 - (gs4 :wave :sine)) (clonsol:transpose '(d4 e4 - (fs4 :wave :sine)) 2)))
  (is (equal '(b3) (clonsol:transpose '(c4) -1)))
  (is (equal '(c4 d4 c4 d4 c4 d4) (clonsol:repeat-notes '(c4 d4) 3)))
  (is (eq 'cs4 (clonsol::pitch-note 25))))

(test a-tune-made-with-mapcar-reverse-and-recursion
  (with-empty-banks
    (with-quiet-console
      (let ((console (clonsol::make-console)))
        (dolist (line '("(defparameter *frase* '(c4 e4 g4))"
                        "(defun trapp (noter n) (if (zerop n) nil (append noter (trapp (transpose noter 2) (1- n)))))"
                        "(defparameter *melodi* (append (trapp *frase* 3) (reverse (mapcar (lambda (n) (first (transpose (list n) 12))) *frase*))))"
                        "(sound 'melodi *melodi* :speed 6)"
                        "(sfx 'melodi)"))
          (eval-in-console line console))
        (let ((sfx (clonsol::find-sfx 'melodi)))
          (is (= 12 (length (clonsol::sfx-notes sfx))))
          (is (equal '(c4 e4 g4 d4 fs4 a4 e4 gs4 b4 g5 e5 c5)
                     (map 'list #'clonsol::note-code (clonsol::sfx-notes sfx))))
          (is (member (clonsol::sfx-id sfx) (channel-sfx-ids)) "it plays")
          (is (> (reduce #'max (clonsol::render-audio-block clonsol::*audio-state*)) 1000)))))))

(test defsfx-and-settings
  (with-empty-banks
    (is (= 63 (clonsol:defsfx hopp (:speed 4 :wave :pulse) c4 (e4 :effect :slide) - g4)))
    (is (= 62 (clonsol:defsfx pling () c6)))
    (is (= 63 (clonsol:defsfx hopp (:speed 4) c4)) "defining it again keeps its id")
    (let ((sfx (clonsol::find-sfx 'pling)))
      (is (= 8 (clonsol::sfx-speed sfx)))
      (is (= 2 (clonsol::sfx-note-waveform (aref (clonsol::sfx-notes sfx) 0))) "square by default"))
    (clonsol:defsfx gjenta (:loop t) c4 d4)
    (is (clonsol::loops-p (clonsol::find-sfx 'gjenta)))))

(test songs-from-lists-of-sound-effects
  (with-empty-banks
    (clonsol:defsfx a (:speed 4) c4 d4)
    (clonsol:defsfx b (:speed 4) e4 f4)
    (let ((start (clonsol:defsong vise () (a b) (b nil a))))
      (is (= 62 start))
      (is (equal '(:id 62 :channels (63 62 nil nil) :flags (:loop-start))
                 (clonsol::pattern-to-data (svref clonsol::*pattern-bank* 62))))
      (is (equal '(:loop-end) (clonsol::pattern-flags (svref clonsol::*pattern-bank* 63))))
      (clonsol:music 'vise)
      (is (eq (svref clonsol::*pattern-bank* 62) (clonsol::song-pattern (song))))
      (is (= 61 (clonsol:song 'vise '((a) (b) (a b)) :loop nil)) "redefining reuses its own patterns")
      (is (equal '(:stop) (clonsol::pattern-flags (svref clonsol::*pattern-bank* 63))))
      (signals error (clonsol:song 'feil '((finnes-ikke)))))))

(test redefining-a-melody-while-the-song-loops
  (with-empty-banks
    (clonsol:defsfx melodi (:speed 4) c4 e4 g4 c5)
    (clonsol:defsong sang () (melodi))
    (clonsol:music 'sang)
    (let ((player (aref (clonsol::mixer-players (clonsol::audio-mixer clonsol::*audio-state*)) 0))
          (old (clonsol::find-sfx 'melodi)))
      (clonsol::render-audio-block clonsol::*audio-state*)
      (clonsol:defsfx melodi (:speed 4 :wave :sine) a4 a4 a4 a4)
      (is (eq old (clonsol::sfx-player-sfx player)) "this round keeps the old melody")
      (dotimes (i 8) (clonsol::render-audio-block clonsol::*audio-state*))
      (is (eq (clonsol::find-sfx 'melodi) (clonsol::sfx-player-sfx player)) "the next round has the new one")
      (is (clonsol::song-pattern (song)) "the song goes on"))))

(test a-sound-effect-prints-back-as-code
  (with-empty-banks
    (clonsol:defsfx tone (:speed 6 :wave :triangle :volume 6 :loop (1 3)) c4 (e4 :effect :vibrato) - g4)
    (let ((code (clonsol:sfx-code 'tone))
          (data (clonsol::sfx-to-data (clonsol::find-sfx 'tone))))
      (is (eq 'clonsol:defsfx (first code)))
      (is (equal '(c4 (e4 :wave :triangle :volume 6 :effect :vibrato) - g4) (nthcdr 3 code)))
      (eval code)
      (is (equal data (clonsol::sfx-to-data (clonsol::find-sfx 'tone))) "evaluating it gives the same sound"))
    ;; One made from cart data, with no name, prints with a made-up name.
    (clonsol::install-sfx (clonsol::make-sfx :id 3 :notes '((24 :noise 7 :drop))))
    (is (string= "LYD-3" (symbol-name (second (clonsol:sfx-code 3)))))))

(test music-made-by-cart-code-survives-running-the-cart
  ;; Running a cart fills the banks from its data files; sound effects and
  ;; songs its code made are put back, and forgotten when another cart opens.
  (with-cart-home
    (with-test-loop
      (with-test-audio
        (let ((clonsol::*pattern-bank* (make-array 64 :initial-element nil)))
          (clonsol:new-cart "test-a")
          (set-code "(in-package #:cart.test-a)
(defsfx pip () c5 e5)
(defsong pipsang () (pip))
(defun init ())")
          (clonsol:save-cart)
          (clonsol:load-cart "test-a")
          (clonsol:run-cart)
          (is (clonsol::find-sfx 'pip) "the sound effect is still there")
          (is (clonsol::song-start 'pipsang) "and the song")
          (is (not (clonsol::pattern-empty-p (svref clonsol::*pattern-bank* (clonsol::song-start 'pipsang)))))
          (clonsol:new-cart "test-b")
          (clonsol:run-cart)
          (is (null (clonsol::find-sfx 'pip)) "another cart does not get it"))))))

;;; Item 073: mistakes in music made by code.

(test malformed-notes-are-explained
  (with-empty-banks
    (signals-message (:note-without-octave 'c) (clonsol:sound 'x '(c4 c)))
    (signals-message (:bad-note-options '(d4 :wav :sine)) (clonsol:sound 'x '(c4 (d4 :wav :sine))))
    (signals-message (:bad-note-options '(d4 :wave)) (clonsol:sound 'x '((d4 :wave))))
    (signals-message (:note-out-of-range 'c1) (clonsol:sound 'x '(c1)))
    (is (null (clonsol::find-sfx 'x)) "nothing was made")))

(test sound-data-is-saved-as-written
  (with-empty-banks
    (let* ((id (clonsol:sound 'lav '(c2 ds7 (e4 :volume 3.5)) :speed 2.6 :loop '(0 5)))
           (data (clonsol::sfx-to-data (clonsol::find-sfx id))))
      (is (equal '(0 63 28 nil nil) (mapcar #'first (getf data :notes))))
      (is (equal '(5 5 4) (mapcar #'third (subseq (getf data :notes) 0 3))))
      (is (= 3 (getf data :speed)))
      (is (equal data (clonsol::sfx-to-data (clonsol::sfx-from-data data)))))))

(test a-song-with-an-unknown-sound-effect-changes-nothing
  (with-empty-banks
    (clonsol:sound 'a '(c4))
    (clonsol:sound 'b '(e4))
    (let* ((start (clonsol:song 'tune '((a) (a) (a) (a))))
           (before (subseq clonsol::*pattern-bank* 0))
           (songs clonsol::*songs*))
      (signals-message (:no-such-sfx 'oops) (clonsol:song 'tune '((b) (b) (oops) (b))))
      (is (every #'eq before clonsol::*pattern-bank*) "no pattern was replaced")
      (is (equal songs clonsol::*songs*))
      (is (= start (clonsol::song-start 'tune))))))
