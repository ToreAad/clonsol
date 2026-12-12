(in-package #:cart.fang-3)

;;; Fang!, steg 3 av 5: Fange.
;;;
;;; Nå blir det et spill: fanger du eplet, får du et poeng, og slipper du
;;; tre epler, er spillet slutt. Et nytt eple dukker opp et tilfeldig sted.
;;; Alt her er fra kapittel 1-5 i boka: AND, ABS, RANDOM, COND og SETF.

(defvar *kurv-x* 60)
(defvar *eple-x* 30)
(defvar *eple-y* 0)
(defvar *poeng* 0)
(defvar *bom* 0)

(defun nytt-eple ()
  "Et nytt eple øverst, et tilfeldig sted bortover."
  (setf *eple-x* (random 120))
  (setf *eple-y* -8))

(defun init ()
  (setf *kurv-x* 60)
  (setf *poeng* 0)
  (setf *bom* 0)
  (nytt-eple))

(defun flytt-kurv ()
  (cond ((btn :left) (setf *kurv-x* (- *kurv-x* 2)))
        ((btn :right) (setf *kurv-x* (+ *kurv-x* 2))))
  (setf *kurv-x* (max 0 (min 120 *kurv-x*))))

(defun fanget ()
  "Sant hvis eplet er nede ved kurven og rett over den."
  (and (> *eple-y* 104)
       (< *eple-y* 116)
       (< (abs (- *eple-x* *kurv-x*)) 7)))

(defun flytt-eple ()
  (setf *eple-y* (+ *eple-y* 1))
  (cond ((fanget)
         (setf *poeng* (+ *poeng* 1))
         (nytt-eple))
        ((> *eple-y* 128)
         (setf *bom* (+ *bom* 1))
         (nytt-eple))))

(defun slutt ()
  "Sant når tre epler har falt ned."
  (>= *bom* 3))

(defun update ()
  (cond ((slutt) (if (btnp :a) (init)))
        (t (flytt-kurv)
           (flytt-eple))))

(defun draw ()
  (cls 12)
  (rectfill 0 120 127 127 3)
  (spr 2 *eple-x* *eple-y*)
  (spr 1 *kurv-x* 112)
  (text "Poeng:" 2 2 7)
  (text *poeng* 30 2 7)
  (text "Bom:" 90 2 8)
  (text *bom* 110 2 8)
  (if (slutt)
      (text "Slutt! Z: spill igjen" 22 60 1)))

;;; Prøv selv:
;;; - Gi spilleren fem epler å slippe i stedet for tre.
;;; - Gjør kurven bredere for FANGET (bytt 7 med 10). Blir det for lett?
;;; - Få eplet til å falle fortere jo flere poeng du har:
;;;   (setf *eple-y* (+ *eple-y* 1 ...)) - hva skal stå der prikkene er?
