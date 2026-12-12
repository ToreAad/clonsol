(in-package #:cart.plattform)

;;; Et plattformspill: løp med piltastene, hopp med Z, plukk opp mynter og
;;; kom deg til flagget. Banen er tegnet i karteditoren (F4): figur 16 og 17
;;; har flagg 0 (fast grunn), figur 18 flagg 1 (mynt) og figur 19 flagg 2
;;; (mål).
;;;
;;; Fra boka: kapittel 1-6 (LET og lister), INCF, PUSH, WHEN og UNLESS fra
;;; kapittel 10, FORMAT fra kapittel 9 og DOLIST fra kapittel 11. Fra
;;; clonsol: MGET, MSET, FGET, TILEMAP, CAMERA, SPR, BTN, BTNP og SFX.
;;;
;;; FLOOR og MOD er tallfunksjoner fra Common Lisp som boka ikke bruker:
;;; (floor 13 8) er 1, hvor mange hele åttere det er i 13, og (mod 13 8)
;;; er 5, det som blir til overs.

(defvar *x* 8)
(defvar *y* 104)
(defvar *fart-y* 0)
(defvar *på-bakken* nil)
(defvar *mot-venstre* nil)
(defvar *mynter* 0)
(defvar *i-mål* nil)
(defvar *tatt* '() "Rutene der figuren har tatt en mynt, som lister (X Y).")

(defparameter *tyngde* 1/4 "Hvor mye fallfarten øker hvert bilde.")
(defparameter *hopp* -4 "Farten oppover når figuren hopper.")
(defparameter *banebredde* 256 "Banen er 32 ruter, 256 punkter bred.")

(defun init ()
  (defsfx mynt (:speed 4 :wave :pulse) e5 a5)
  (defsfx hopp (:speed 2 :wave :square :effect :slide) c4 g4)
  ;; Legg myntene tilbake der de ble tatt.
  (dolist (rute *tatt*)
    (mset (first rute) (second rute) 18))
  (setf *tatt* '())
  (setf *x* 8 *y* 104 *fart-y* 0 *mynter* 0 *i-mål* nil))

(defun rute (x y)
  "Figuren i kartet der punktet X, Y er."
  (mget (floor x 8) (floor y 8)))

(defun fast (x y)
  "Sant hvis punktet X, Y er inne i fast grunn."
  (fget (rute x y) 0))

(defun flytt-sidelengs ()
  (let ((ny-x *x*))
    (when (btn :left) (setf ny-x (- *x* 1) *mot-venstre* t))
    (when (btn :right) (setf ny-x (+ *x* 1) *mot-venstre* nil))
    ;; Gå bare dit det ikke er en vegg, og ikke ut av banen.
    (unless (or (fast ny-x (+ *y* 1)) (fast (+ ny-x 7) (+ *y* 1))
                (fast ny-x (+ *y* 7)) (fast (+ ny-x 7) (+ *y* 7))
                (< ny-x 0) (> ny-x (- *banebredde* 8)))
      (setf *x* ny-x))))

(defun fall ()
  (when (and *på-bakken* (btnp :a))
    (setf *fart-y* *hopp*)
    (sfx 'hopp))
  (setf *fart-y* (min 3 (+ *fart-y* *tyngde*)))
  (let ((ny-y (+ *y* *fart-y*)))
    (cond ((and (> *fart-y* 0)
                (or (fast (+ *x* 1) (+ ny-y 8)) (fast (+ *x* 6) (+ ny-y 8))))
           ;; Lander på grunnen: stå oppå ruten.
           (setf *y* (- (* 8 (floor (+ ny-y 8) 8)) 8)
                 *fart-y* 0
                 *på-bakken* t))
          ((and (< *fart-y* 0)
                (or (fast (+ *x* 1) ny-y) (fast (+ *x* 6) ny-y)))
           ;; Slår hodet i taket.
           (setf *fart-y* 0))
          (t (setf *y* ny-y *på-bakken* nil)))))

(defun plukk ()
  "Ta mynten figuren står på, og se om den er i mål."
  (let ((midt-x (+ *x* 4))
        (midt-y (+ *y* 4)))
    (when (fget (rute midt-x midt-y) 1)
      (mset (floor midt-x 8) (floor midt-y 8) 0)
      (push (list (floor midt-x 8) (floor midt-y 8)) *tatt*)
      (incf *mynter*)
      (sfx 'mynt))
    (when (fget (rute midt-x midt-y) 2)
      (setf *i-mål* t))))

(defun update ()
  (cond (*i-mål* (when (btnp :a) (init)))
        ((> *y* 128) (init))
        (t (flytt-sidelengs)
           (fall)
           (plukk))))

(defun kamera-x ()
  "Kameraet følger figuren, men går ikke utenfor banen."
  (max 0 (min (- *banebredde* 128) (- *x* 60))))

(defun draw ()
  (cls 12)
  (camera (kamera-x) 0)
  (tilemap :w 32 :h 16)
  (spr (if (and (or (btn :left) (btn :right)) *på-bakken*) (+ 1 (mod (floor (frame-count) 6) 2)) 1)
       *x* (floor *y*) :flip-x *mot-venstre*)
  (camera)
  (text (format nil "Mynter: ~D" *mynter*) 2 2 7)
  (when *i-mål*
    (rectfill 14 54 114 74 1)
    (text "Du kom i mål!" 34 57 10)
    (text "Z: spill igjen" 34 65 7)))
