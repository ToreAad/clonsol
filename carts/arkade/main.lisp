(in-package #:cart.arkade)

;;; Arkade: spillmusikk og lydeffekter laget i lydeditoren (F5) og
;;; musikkeditoren (F6), slik de gamle spillmaskinene gjorde det.
;;;
;;; Trykk Z for å hoppe, X for en mynt, venstre for en laser, høyre for en
;;; eksplosjon og opp for en power-up. Ned slår musikken av og på.
;;;
;;; HVORFOR LYDEDITOREN OG IKKE NOTER?
;;; Alt her er lyd som ikke står i noter: en tone som glir opp (hoppet), en
;;; tone som faller til ingenting (laseren), støy (trommene og
;;; eksplosjonen), og akkorder som egentlig er fire toner spilt så fort
;;; etter hverandre at øret hører dem som én akkord. Slikt lager du med
;;; effektene i lydeditoren, tone for tone. Melodier med takt og tonart er
;;; lettere å skrive i noteeditoren (F7): se spillet «notestykker».
;;;
;;; LYDENE (åpne lydeditoren med F5 og bla med Ctrl-venstre og Ctrl-høyre)
;;;
;;;   Lyd  Navn        Hvordan den er laget
;;;   0    hopp        firkant; tonene c4 e4 g4 c5 e5 med effekten «gli»,
;;;                    så hver tone glir opp fra den før
;;;   1    mynt        puls; h5 og så e6, som dør ut («ut») på slutten
;;;   2    eksplosjon  støy med «fall»; lavere og svakere for hver tone
;;;   3    laser       sagtann med «fall»: tonen faller til ingenting
;;;   4    power-up    trekant; en brutt akkord som går fort oppover
;;;
;;;   8    trommer     støy: lav tone med «fall» er stortromme, en høy
;;;                    tone med «ut» er skarptromme, en veldig høy og
;;;                    svak tone er hi-hat
;;;   9    trommevirvel   de samme trommene, med en virvel på slutten
;;;   10   bass        trekant; grunntonen, oktaven over, og en «gli» ned
;;;                    til kvinten på slutten av hver akkord
;;;   11   akkorder    puls; fire og fire toner (a c e a, f a c f, c e g c,
;;;                    g h d g) med «rask arp»: de fire spilles om og om
;;;                    igjen så fort at de høres som akkordene Am F C G
;;;   12   melodi-a    firkant; melodien første gang, med vibrato på de
;;;                    lange tonene
;;;   13   melodi-b    firkant; melodien andre gang
;;;
;;; Lydene 8 til 13 har farten 8: hver tone varer 8 tikk, 1/15 sekund.
;;; Én lyd er 32 toner, fire akkorder på åtte toner hver.
;;;
;;; MØNSTRENE (åpne musikkeditoren med F6)
;;;
;;;   Mønster  Kanal 0   Kanal 1  Kanal 2    Flagg
;;;   0        trommer   bass     akkorder   |: start
;;;   1        trommer   bass     melodi-a
;;;   2        trommer   bass     melodi-b
;;;   3        trommevirvel bass  akkorder   :| slutt
;;;
;;; Etter mønster 3 går sangen tilbake til mønster 0, om og om igjen.
;;; Bassen og trommene er de samme lydene i alle mønstrene: i
;;; musikkeditoren kan én lyd brukes så mange ganger du vil.
;;;
;;; Musikken spiller bare på kanalene 0, 1 og 2. Kanal 3 er ledig, så
;;; lydeffektene i spillet ikke stjeler en kanal fra musikken. Derfor står
;;; det :channels '(0 1 2) når musikken starter, og :channel 3 når
;;; lydeffektene spilles.
;;;
;;; PRØV SELV
;;; - Åpne lyd 0 i lydeditoren og gi tonene en annen bølgeform eller effekt.
;;;   Trykk Z i spillet og hør forskjellen.
;;; - Bytt akkorder i mønster 1 og 2, så det spilles akkorder under melodien
;;;   også (da må melodien over på kanal 3, og lydeffektene må dele kanal).
;;; - Lag en ny lyd i lydeditoren og spill den med (sfx 5) i konsollen.

(defvar *musikk-på* t "Sant når musikken spiller.")
(defvar *hopp* 0 "Hvor høyt figuren er i luften.")
(defvar *fart* 0 "Hvor fort figuren går opp (eller ned, når den er negativ).")
(defvar *sist* "" "Navnet på den siste lyden som ble spilt.")
(defvar *blink* 0 "Hvor mange bilder til blinket fra den siste lyden er borte.")

(defun start-musikk ()
  (music 0 :channels '(0 1 2)))

(defun init ()
  (setf *musikk-på* t *hopp* 0 *fart* 0 *sist* "" *blink* 0)
  (start-musikk))

(defun spill (lyd navn)
  "Spill lydeffekten LYD på kanal 3 og vis NAVN."
  (sfx lyd :channel 3)
  (setf *sist* navn *blink* 15))

(defun hopp ()
  (when (= *hopp* 0)
    (setf *fart* 4)
    (spill 'hopp "hopp")))

(defun flytt-figur ()
  "Figuren går opp så lenge farten er positiv, og faller ned igjen."
  (setf *hopp* (max 0 (+ *hopp* *fart*)))
  (setf *fart* (if (> *hopp* 0) (- *fart* 0.4) 0)))

(defun bytt-musikk ()
  (if *musikk-på* (music-stop :fade 500) (start-musikk))
  (setf *musikk-på* (not *musikk-på*)))

(defun update ()
  (when (btnp :a) (hopp))
  (when (btnp :b) (spill 'mynt "mynt"))
  (when (btnp :left) (spill 'laser "laser"))
  (when (btnp :right) (spill 'eksplosjon "eksplosjon"))
  (when (btnp :up) (spill 'power-up "power-up"))
  (when (btnp :down) (bytt-musikk))
  (flytt-figur)
  (when (> *blink* 0) (decf *blink*)))

(defun tegn-figur ()
  (let ((y (- 88 (round *hopp*))))
    (rectfill 58 y 69 (+ y 11) 12)
    (rectfill 61 (+ y 3) 62 (+ y 4) 7)
    (rectfill 65 (+ y 3) 66 (+ y 4) 7)))

(defun tegn-takt ()
  "Fire blinkende ruter, én for hver akkord i et mønster: de følger musikken."
  (when *musikk-på*
    (let ((akkord (mod (floor (frame-count) 16) 4)))
      (dotimes (i 4)
        (rectfill (+ 40 (* i 12)) 20 (+ 48 (* i 12)) 24 (if (= i akkord) 10 5))))))

(defun draw ()
  (cls 1)
  (text "Arkade" 48 6 10)
  (tegn-takt)
  (rectfill 0 100 127 127 3)
  (tegn-figur)
  (when (> *blink* 0) (text *sist* 50 36 9))
  (text "Z hopp  X mynt" 2 104 7)
  (text "venstre laser" 2 111 7)
  (text "høyre eksplosjon" 2 118 7)
  (text (if *musikk-på* "ned: musikk av" "ned: musikk på") 70 104 6)
  (text "opp: power-up" 70 111 6))
