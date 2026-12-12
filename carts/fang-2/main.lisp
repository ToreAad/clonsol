(in-package #:cart.fang-2)

;;; Fang!, steg 2 av 5: Flytte.
;;;
;;; Nå husker spillet hvor kurven og eplet er, i globale variabler, og
;;; piltastene flytter kurven. Det er det kapittel 4 og 5 i boka viser: COND,
;;; IF og SETF.
;;;
;;; clonsol kaller INIT én gang når spillet starter, og så UPDATE og DRAW
;;; for hvert bilde: UPDATE regner ut hva som skjer, DRAW tegner det.
;;; DEFVAR lager en global variabel (en variabel alle funksjonene ser), som
;;; SETF i kapittel 5. Navnet har stjerner rundt seg, slik man pleier.

(defvar *kurv-x* 60)
(defvar *eple-x* 30)
(defvar *eple-y* 0)

(defun init ()
  (setf *kurv-x* 60)
  (setf *eple-x* 30)
  (setf *eple-y* 0))

(defun flytt-kurv ()
  "Piltastene flytter kurven to punkter til siden, men ikke ut av skjermen."
  (cond ((btn :left) (setf *kurv-x* (- *kurv-x* 2)))
        ((btn :right) (setf *kurv-x* (+ *kurv-x* 2))))
  (setf *kurv-x* (max 0 (min 120 *kurv-x*))))

(defun flytt-eple ()
  "Eplet faller ett punkt, og begynner på toppen igjen når det er nede."
  (setf *eple-y* (+ *eple-y* 1))
  (if (> *eple-y* 128)
      (setf *eple-y* 0)))

(defun update ()
  (flytt-kurv)
  (flytt-eple))

(defun draw ()
  (cls 12)
  (rectfill 0 120 127 127 3)
  (spr 2 *eple-x* *eple-y*)
  (spr 1 *kurv-x* 112))

;;; Prøv selv:
;;; - Skriv *kurv-x* i konsollen (F1) mens spillet går, og se hvor kurven er.
;;; - Skriv (setf *eple-x* 100) i konsollen: eplet hopper bort.
;;; - La kurven gå fortere.
;;; - Kan du få eplet til å falle fortere og fortere?
