(in-package #:cart.fang-1)

;;; Fang! Et kurs i å lage et spill, steg 1 av 5: Tegne.
;;;
;;; Dette steget bruker bare det kapittel 1-3 i boka har vist: DEFUN og
;;; regning med tall. Et eple faller over skjermen, og en kurv står nederst.
;;;
;;; clonsol kaller funksjonen DRAW mange ganger i sekundet (30 bilder i
;;; sekundet), og (FRAME-COUNT) er hvor mange bilder som er tegnet siden
;;; spillet startet. Kjør spillet med Ctrl-R, og stopp det med Esc.
;;;
;;; MOD er en tallfunksjon fra Common Lisp som boka ikke bruker: (mod 130 128)
;;; er 2, det som blir til overs når du tar bort så mange hele 128 du kan.

(defun eple-y ()
  "Hvor langt ned eplet er: 2 punkter lenger ned for hvert bilde, og så
fra toppen igjen når det har falt ut av skjermen."
  (mod (* 2 (frame-count)) 128))

(defun draw ()
  (cls 12)                     ; himmelen: farge 12 over hele skjermen
  (rectfill 0 120 127 127 3)   ; gresset: et fylt rektangel i farge 3
  (spr 2 60 (eple-y))          ; eplet er figur 2 i figureditoren (F3)
  (spr 1 60 112))              ; kurven er figur 1

;;; Prøv selv (endre, og trykk Ctrl-R igjen):
;;; - Bytt 12 i CLS med et annet tall fra 0 til 15.
;;; - La eplet falle fortere: bytt 2 med 3 i EPLE-Y.
;;; - Flytt kurven: bytt 60 i det siste SPR-kallet.
;;; - Tegn eplet om i figureditoren (F3).
