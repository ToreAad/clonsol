(in-package #:cart.reveild)

;;; HJELP: små funksjoner som resten av spillet bruker.
;;;
;;; Spillet regner bare med hele tall. Da går det akkurat likt hver gang
;;; og på alle maskiner, også når spillet er laget om til en nettside med
;;; (export-web). Derfor har det sin egen terning (TILFELDIG) og sin egen
;;; sinus (BØLGE) i stedet for RANDOM og SIN fra Common Lisp.

(defun mellom (lav x høy)
  "X, men aldri lavere enn LAV og aldri høyere enn HØY."
  (max lav (min x høy)))

(defun nærmere (x mål steg)
  "X flyttet STEG nærmere MÅL, uten å gå forbi."
  (if (< x mål)
      (min mål (+ x steg))
      (max mål (- x steg))))

;;; Terningen: hvert tall lages av tallet før. Starter den med samme frø,
;;; kommer de samme tallene igjen.

(defvar *frø* 1 "Det siste tallet terningen ga.")

(defun tilfeldig (n)
  "Et tilfeldig heltall fra 0 til N - 1."
  (setf *frø* (mod (+ (* *frø* 75) 74) 65537))
  (mod *frø* n))

(defun mellom-tilfeldig (lav høy)
  "Et tilfeldig heltall fra LAV til HØY."
  (+ lav (tilfeldig (+ 1 (- høy lav)))))

;;; Bølgen: en sinus med hele tall. En hel runde er 256 steg, og svaret
;;; går fra -127 til 127. Tabellen er den første fjerdedelen av runden;
;;; resten er den samme kurven speilvendt.

(defparameter *sinus*
  #(0 3 6 9 12 16 19 22 25 28 31 34 37 40 43 46 49 51 54 57 60 63 65 68 71 73 76 78 81 83 85 88 90
    92 94 96 98 100 102 104 106 107 109 111 112 113 115 116 117 118 120 121 122 122 123 124 125
    125 126 126 126 127 127 127 127)
  "Sinus for vinklene 0 til 64 (en kvart runde), ganget med 127.")

(defun bølge (vinkel)
  "Sinus til VINKEL, der 256 er en hel runde. Svaret går fra -127 til 127."
  (let* ((v (mod vinkel 256))
         (kvart (mod v 128))
         (verdi (aref *sinus* (if (> kvart 64) (- 128 kvart) kvart))))
    (if (< v 128) verdi (- verdi))))

(defun sving (vinkel utslag)
  "En bølge som går fra -UTSLAG til UTSLAG."
  (round (* utslag (bølge vinkel)) 127))

;;; Tekst.

(defun midtstilt (tekst y farge)
  "Skriv TEKST midt på skjermen i høyden Y."
  (text tekst (- 64 (floor (text-width tekst) 2)) y farge))

(defun skyggetekst (tekst x y farge &optional (skygge 1))
  "Skriv TEKST med en mørk skygge bak, så den synes mot alt."
  (text tekst (+ x 1) (+ y 1) skygge)
  (text tekst x y farge))

(defun midtstilt-skygge (tekst y farge &optional (skygge 1))
  (skyggetekst tekst (- 64 (floor (text-width tekst) 2)) y farge skygge))

(defun to-sifre (n)
  "N som tekst med minst to sifre: 7 blir \"07\"."
  (format nil "~2,'0D" n))

(defun klokke (bilder)
  "Tiden BILDER varer, som minutter og sekunder: \"3:07\"."
  (let ((sekunder (floor bilder 30)))
    (format nil "~D:~A" (floor sekunder 60) (to-sifre (mod sekunder 60)))))

;;; Knappene. BTNP gjentar seg når knappen holdes inne; et hopp skal bare
;;; skje i det knappen trykkes ned. Derfor husker vi hvordan knappene sto
;;; i forrige bilde.

(defvar *z-nede* nil "Sant mens Z holdes nede.")
(defvar *x-nede* nil "Sant mens X holdes nede.")
(defvar *opp-nede* nil "Sant mens opp holdes nede.")
(defvar *z-ny* nil "Sant bare i det bildet Z trykkes ned.")
(defvar *x-ny* nil "Sant bare i det bildet X trykkes ned.")
(defvar *opp-ny* nil "Sant bare i det bildet opp trykkes ned.")

(defun les-knapper ()
  (let ((z (btn :a)) (x (btn :b)) (opp (btn :up)))
    (setf *z-ny* (and z (not *z-nede*))
          *x-ny* (and x (not *x-nede*))
          *opp-ny* (and opp (not *opp-nede*))
          *z-nede* z
          *x-nede* x
          *opp-nede* opp)))

(defun retning-x ()
  "-1 når venstre holdes, 1 når høyre holdes, ellers 0."
  (- (if (btn :right) 1 0) (if (btn :left) 1 0)))

;;; Meldinger. Filene i spillet snakker sammen med små beskjeder: reven
;;; sier (meld 'død), en varde sier (meld 'samtale 'ugle), og UPDATE i
;;; main.lisp leser dem og bestemmer hva som skjer. Da trenger ikke hver
;;; fil å kjenne alle de andre.

(defvar *meldinger* '() "Beskjedene som er sendt i dette bildet, den nyeste først.")

(defun meld (&rest melding)
  "Send en beskjed, for eksempel (meld 'rist 4)."
  (push melding *meldinger*))

;;; Toning. PAL kan tegne en farge som en annen. Bytter vi hver farge med
;;; en mørkere, blir hele bildet mørkere: slik toner spillet ut og inn, og
;;; slik blir det mørkt i hula. Nivå 0 er vanlige farger, nivå 4 helt svart.

(defparameter *mørkere* #(0 0 1 1 2 1 5 6 2 4 9 3 5 5 13 9)
  "For hver farge: fargen som er ett hakk mørkere.")

(defvar *toning* 0 "Hvor mange hakk mørkere alt tegnes akkurat nå.")

(defun dempet (farge &optional (nivå *toning*))
  "FARGE gjort NIVÅ hakk mørkere."
  (dotimes (i nivå farge)
    (setf farge (aref *mørkere* farge))))

(defun sett-toning (nivå)
  "Tegn alt NIVÅ hakk mørkere fra nå av."
  (setf *toning* nivå)
  (dotimes (farge 16)
    (pal farge (dempet farge nivå))))

(defun mal-som (fra til)
  "Tegn fargen FRA som fargen TIL, med toningen som gjelder nå."
  (pal fra (dempet til)))
