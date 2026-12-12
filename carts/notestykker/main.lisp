(in-package #:cart.notestykker)

;;; Notestykker: tre stykker skrevet med noter i noteeditoren (F7).
;;;
;;; Velg et stykke med opp og ned, spill det med Z og stopp med X.
;;;
;;; HVORFOR NOTER?
;;; Disse stykkene er musikk du kunne spilt fra et notehefte: de har en
;;; tonart, en taktart, noter med forskjellig lengde, og flere instrumenter
;;; som spiller sammen. Det er lettest å skrive og lese som noter, med
;;; instrumentene under hverandre som i et partitur. Lyder som glir, faller
;;; eller er støy, lages heller i lydeditoren (F5): se spillet «arkade».
;;;
;;; STYKKENE (åpne noteeditoren med F7, og velg stykke øverst til venstre)
;;;
;;; 1. fader-jakob: «Fader Jakob» som kanon for fire instrumenter.
;;;    F-dur (én ♭, på h-linjen), 4/4. Fløyten begynner; klarinetten
;;;    begynner på den samme melodien to takter senere, fiolinen en
;;;    oktav høyere to takter etter den, og bassen en oktav lavere til
;;;    slutt. Se hvordan de samme taktene kommer igjen nedover i
;;;    partituret, to takter til høyre for hver linje.
;;;
;;; 2. ode-til-gleden: Beethovens «Ode til gleden» (fra 9. symfoni).
;;;    D-dur (to ♯: fiss og ciss), 4/4. Trompeten spiller melodien, med en
;;;    punktert fjerdedel og en åttendel i slutten av hver linje. Bassen
;;;    spiller halvnoter i F-nøkkel, og trommen slår annethvert slag lavt
;;;    (stortromme) og høyt (skarptromme). Stykket gjentas.
;;;
;;; 3. liten-vals: en liten vals i 3/4, Ess-dur (tre ♭). Fiolinen spiller
;;;    melodien, og bassen spiller grunntone, ters og kvint i hver takt,
;;;    som en vals skal. I takt 4 står en a med ♮ (oppløsningstegn): den
;;;    går utenom tonarten, og tegnet gjelder bare ut takten.
;;;
;;; HVORDAN NOTENE BLIR TIL LYD
;;; clonsol gjør notene om til lyder og mønstre hver gang du endrer dem.
;;; Et mønster er to takter (i 4/4 og 3/4), og hver notelinje blir én lyd
;;; i mønsteret, på sin egen kanal: første linje på kanal 0, andre på
;;; kanal 1 og så videre. Takter som er like, deler lyd, så kanonen bruker
;;; færre lyder enn du skulle tro. Lydene og mønstrene ligger øverst i
;;; lydeditoren (F5) og musikkeditoren (F6), med navn som «fader-jakob-1».
;;; Der kan du se hvordan en fjerdedel blir fire like toner, og hvordan
;;; tempoet blir farten til lyden. Men endringer der blir skrevet over
;;; neste gang du endrer notene, så det er notene du skal endre.
;;;
;;; Spillet trenger bare navnet på stykket: (music 'fader-jakob).
;;;
;;; PRØV SELV
;;; - Bytt instrument på en notelinje i noteeditoren og spill stykket igjen.
;;; - Velg en annen tonart over «ode-til-gleden»: notene beholder tonehøyden,
;;;   men nye noter du skriver, får den nye tonartens ♯ og ♭.
;;; - Trykk «Nytt stykke», skriv en melodi, og legg den til i *stykker*
;;;   nedenfor med navnet nederst i noteeditoren, for eksempel stykke-4.

(defparameter *stykker*
  '((fader-jakob "Fader Jakob" "kanon, F-dur, 4/4")
    (ode-til-gleden "Ode til gleden" "Beethoven, D-dur, 4/4")
    (liten-vals "Liten vals" "vals, Ess-dur, 3/4"))
  "Stykkene du kan velge: navnet i noteeditoren, tittelen og en beskrivelse.")

(defvar *valgt* 0 "Stykket som er valgt i lista.")
(defvar *spiller* nil "Stykket som spiller, eller NIL.")

(defun init ()
  (setf *valgt* 0 *spiller* nil))

(defun update ()
  (when (btnp :up) (setf *valgt* (mod (- *valgt* 1) (length *stykker*))))
  (when (btnp :down) (setf *valgt* (mod (+ *valgt* 1) (length *stykker*))))
  (when (btnp :a)
    (music (first (nth *valgt* *stykker*)))
    (setf *spiller* *valgt*))
  (when (btnp :b)
    (music-stop :fade 300)
    (setf *spiller* nil)))

(defun tegn-notelinjer ()
  "Fem notelinjer, med en note som hopper mens musikken spiller."
  (dotimes (i 5)
    (line 8 (+ 84 (* i 4)) 120 (+ 84 (* i 4)) 6))
  (when *spiller*
    (let* ((slag (floor (frame-count) 8))
           (x (+ 12 (* 12 (mod slag 9))))
           (y (+ 82 (* 2 (mod (* slag 5) 7)))))
      (circfill x y 2 0)
      (line (+ x 2) y (+ x 2) (- y 9) 0))))

(defun tegn-stykke (stykke nummer)
  (let ((y (+ 22 (* nummer 18))))
    (when (= nummer *valgt*) (rectfill 4 (- y 2) 123 (+ y 13) 2))
    (text (second stykke) 8 y (if (eql nummer *spiller*) 10 7))
    (text (third stykke) 8 (+ y 7) 6)))

(defun draw ()
  (cls 1)
  (text "Notestykker" 38 6 10)
  (let ((nummer 0))
    (dolist (stykke *stykker*)
      (tegn-stykke stykke nummer)
      (incf nummer)))
  (rectfill 4 78 123 104 7)
  (tegn-notelinjer)
  (text "Opp og ned: velg stykke" 2 112 6)
  (text "Z: spill   X: stopp" 2 120 6))
