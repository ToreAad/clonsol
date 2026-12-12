(in-package #:cart.romskyting)

;;; Romskyting: styr skipet med piltastene og skyt med Z. Romvesenene
;;; kommer ovenfra; slipper tre av dem forbi, er spillet slutt.
;;;
;;; Skuddene, romvesenene og stjernene er lister av lister (X Y), og hvert
;;; bilde lager vi nye lister av de gamle med MAPCAR og REMOVE-IF, slik
;;; kapittel 6 og 7 i boka viser. FORMAT er fra kapittel 9, og PUSH, WHEN og
;;; INCF fra kapittel 10.
;;;
;;; FLOOR og MOD er tallfunksjoner fra Common Lisp som boka ikke bruker:
;;; (floor 13 8) er 1, hvor mange hele åttere det er i 13, og (mod 13 8)
;;; er 5, det som blir til overs.

(defvar *skip-x* 60)
(defvar *skudd* '())
(defvar *fiender* '())
(defvar *poeng* 0)
(defvar *liv* 3)

(defparameter *stjerner*
  '((10 5) (30 40) (50 90) (70 20) (90 70) (110 110) (20 100) (60 60)
    (100 30) (5 70) (80 115) (120 50))
  "Faste stjerner som ser ut til å fly forbi.")

(defun init ()
  (defsfx pang (:speed 2 :wave :noise :effect :drop) c5 c4)
  (defsfx skudd (:speed 2 :wave :square :effect :drop) c6)
  (setf *skip-x* 60 *skudd* '() *fiender* '() *poeng* 0 *liv* 3))

(defun flytt-skudd (skudd)
  (list (first skudd) (- (second skudd) 3)))

(defun flytt-fiende (fiende)
  (list (first fiende) (+ (second fiende) 1)))

(defun over-skjermen (skudd) (< (second skudd) -8))
(defun under-skjermen (fiende) (> (second fiende) 128))

(defun nær (a b)
  "Sant hvis tingene A og B, begge lister (X Y), er nær hverandre."
  (and (< (abs (- (first a) (first b))) 6)
       (< (abs (- (second a) (second b))) 6)))

(defun truffet (fiende)
  (find-if (lambda (skudd) (nær fiende skudd)) *skudd*))

(defun treffer (skudd)
  (find-if (lambda (fiende) (nær fiende skudd)) *fiender*))

(defun slutt () (<= *liv* 0))

(defun styr ()
  (if (btn :left) (setf *skip-x* (max 0 (- *skip-x* 2))))
  (if (btn :right) (setf *skip-x* (min 120 (+ *skip-x* 2))))
  (when (btnp :a)
    (push (list *skip-x* 112) *skudd*)
    (sfx 'skudd)))

(defun nye-fiender ()
  "Et nytt romvesen hvert sekund, og etter hvert oftere."
  (when (zerop (mod (frame-count) (max 10 (- 30 *poeng*))))
    (push (list (random 120) -8) *fiender*)))

(defun kollisjoner ()
  (let ((skutt (remove-if-not #'truffet *fiender*)))
    (when skutt (sfx 'pang))
    (incf *poeng* (length skutt))
    (setf *skudd* (remove-if #'treffer *skudd*))
    (setf *fiender* (set-difference *fiender* skutt))))

(defun update ()
  (cond ((slutt) (when (btnp :a) (init)))
        (t (styr)
           (nye-fiender)
           (setf *skudd* (remove-if #'over-skjermen (mapcar #'flytt-skudd *skudd*)))
           (when (evenp (frame-count))
             (setf *fiender* (mapcar #'flytt-fiende *fiender*)))
           (kollisjoner)
           (let ((forbi (remove-if-not #'under-skjermen *fiender*)))
             (setf *liv* (- *liv* (length forbi)))
             (setf *fiender* (set-difference *fiender* forbi))))))

(defun tegn-stjerne (stjerne)
  (pset (first stjerne) (mod (+ (second stjerne) (floor (frame-count) 2)) 128) 6))

(defun draw ()
  (cls 0)
  (mapcar #'tegn-stjerne *stjerner*)
  (mapcar (lambda (skudd) (spr 3 (first skudd) (second skudd))) *skudd*)
  (mapcar (lambda (fiende) (spr 2 (first fiende) (second fiende))) *fiender*)
  (spr 1 *skip-x* 116)
  (text (format nil "Poeng: ~D" *poeng*) 2 2 7)
  (text (format nil "Liv: ~D" *liv*) 96 2 8)
  (when (slutt)
    (text "Spillet er slutt" 32 56 10)
    (text "Z: spill igjen" 36 66 7)))
