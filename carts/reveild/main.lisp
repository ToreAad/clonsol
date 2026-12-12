(in-package #:cart.reveild)

;;; REVEILD: et eventyr om nordlyset.
;;;
;;; Du er Gnist, en liten rev. Himmelen er mørk, og bare du kan tenne
;;; nordlyset igjen. Løp med piltastene, hopp med Z. Underveis lærer du
;;; ildsprang (X) og luftsprang (Z i lufta).
;;;
;;; SLIK ER SPILLET SATT SAMMEN
;;; Koden ligger i flere filer. Hver fil har sin oppgave, og de lastes i
;;; denne rekkefølgen:
;;;
;;;   hjelp.lisp       små hjelpere: terning, bølge, tekst, knapper, toning
;;;   musikk.lisp      all lyd og musikk, skrevet som lister av toner
;;;   verden.lisp      områdene i kartet og hva rutene er laget av
;;;   partikler.lisp   gnister, snøsprut og støv
;;;   rev.lisp         hvordan reven løper, hopper og spretter
;;;   ting.lisp        gnister, varder, istapper, mørkekryp og dem du møter
;;;   fortelling.lisp  alt som blir sagt
;;;   tegning.lisp     himmelen, fjellene, nordlyset og banen
;;;   main.lisp        denne fila: INIT, UPDATE og DRAW
;;;
;;; Banen er tegnet i karteditoren (F4) og figurene i figureditoren (F3).
;;; Gnister, varder og alle du møter er merker i kartet, så du kan flytte
;;; dem dit du vil.
;;;
;;; Spillet er alltid i en MODUS: tittel, innledning, spill, samtale,
;;; flamme, bytte (mellom to områder), slutt eller resultat. UPDATE og
;;; DRAW ser på modusen og gjør det som hører til.
;;;
;;; Fra boka: DEFUN, LET, COND, CASE, lister og ASSOC (kapittel 1-6),
;;; MAPCAR, REMOVE-IF og FIND-IF (7), FORMAT (9), SETF, INCF, PUSH (10),
;;; DOLIST og DOTIMES (11), DEFSTRUCT (12) og tabeller (13).
;;;
;;; PRØV SELV
;;; - Endre *HOPPFART* eller *TYNGDE* i rev.lisp, og kjenn forskjellen.
;;; - Flytt en gnist i karteditoren (F4), eller tegn en ny bit av banen.
;;; - Skriv om en samtale i fortelling.lisp.
;;; - Bytt bølgeform på melodien i musikk.lisp (:wave :sawtooth).
;;; - Gi nordlyset andre farger i *TEPPER* i tegning.lisp.

(defvar *modus* 'tittel "Hva spillet holder på med akkurat nå.")
(defvar *klokke* 0 "Hvor mange bilder spillet har vært i denne modusen.")
(defvar *spilletid* 0 "Hvor mange bilder selve spillet har vart.")
(defvar *fall* 0 "Hvor mange ganger reven har falt.")
(defvar *start-x* 0 "Der reven begynner igjen etter et fall.")
(defvar *start-y* 0)
(defvar *død-klokke* 0 "Bilder til reven er tilbake etter et fall; 0 når hun lever.")
(defvar *neste-område* nil "Området spillet er på vei til.")
(defvar *side* 0 "Hvilken side av innledningen eller avslutningen som vises.")
(defvar *beste* nil "Det beste resultatet hittil, som en liste (GNISTER BILDER).")

(defun sett-modus (modus)
  (setf *modus* modus *klokke* 0))

;;; Start.

(defun nullstill ()
  "Gjør alt klart til et nytt spill."
  (tilbakestill-kartet)
  (setf *tatt* '() *tente* '() *snakket* '() *ras* '() *partikler* '()
        *gnister* 0 *spilletid* 0 *fall* 0 *død-klokke* 0 *nordlys* 0
        *kan-ildsprang* nil *kan-luftsprang* nil *fritt-ildsprang* nil
        *vind* 0 *vinddrift* 0 *rev-figur* nil *rev-synlig* t
        *meldinger* '() *samtale* '()))

(defun init ()
  (setf *frø* 1)
  (lag-lyder)
  (les-merker)
  (lag-himmel)
  (lag-himmeltind)
  (nullstill)
  (sett-toning 0)
  (sett-område 'skog)
  (sett-modus 'tittel)
  (spill-sang 'tittel))

;;; Områder.

(defun gå-inn-i (område)
  "Flytt reven til starten av OMRÅDE og lag tingene der."
  (sett-område område)
  (let ((start (finn-merke 'start)))
    (setf *start-x* (* 8 (second start)) *start-y* (* 8 (third start))))
  (setf *ras* '() *partikler* '())
  (lag-ting)
  (sett-rev *start-x* *start-y*)
  (oppdater-kamera t))

(defun bytt-område (område)
  "Ton ut, og gå videre til OMRÅDE."
  (setf *neste-område* område)
  (music-stop :fade 400)
  (sett-modus 'bytte))

(defun oppdater-bytte ()
  "Bilde 0-8 toner ut, 8-50 viser navnet på området, 50-58 toner inn."
  (cond ((= *klokke* 8)
         (gå-inn-i *neste-område*)
         (when (om-området :sang)
           (spill-sang (om-området :sang))))
        ((>= *klokke* 58)
         (sett-toning 0)
         (sett-modus 'spill))))

;;; Fall: reven blir til en sky av gnister og begynner igjen ved varden.

(defun start-fall ()
  (when (= 0 *død-klokke*)
    (setf *død-klokke* 26 *rev-synlig* nil *rist* 6)
    (incf *fall*)
    (sprut (+ (rev-x *rev*) 4) (+ (rev-y *rev*) 4) 18 '(9 9 10 7) :fart 30 :tyngde 1)
    (sfx 'au)))

(defun oppdater-fall ()
  (decf *død-klokke*)
  (when (= 0 *død-klokke*)
    (tilbakestill-ras)
    (lag-ting)
    (sett-rev *start-x* *start-y*)
    (setf *rev-synlig* t)
    (ring (+ *start-x* 4) (+ *start-y* 4) '(10 9 7))
    (oppdater-kamera t)))

(defun tilbakestill-ras ()
  "Legg snøen som har rast tilbake. Is som er knust, blir borte."
  (dolist (ras *ras*)
    (mset (first ras) (second ras) 29))
  (setf *ras* '()))

;;; Vinden på fjellet kommer i kast: tre sekunder stille, så to med vind.

(defun oppdater-vind ()
  (let ((tid (mod *spilletid* 150)))
    (setf *vind* (if (and (eq *område* 'fjell) (>= tid 90)) -9 0))
    (incf *vinddrift* (floor *vind* 3))))

;;; Flammene.

(defun ta-flamme (x y)
  "Reven har nådd en flamme: stans alt og la den lyse en liten stund."
  (music-stop)
  (sfx 'fanfare :channel 0)
  (dotimes (i 3) (ring x y (list (flammefarge) 7 10)))
  (setf *rev-figur* 11 (rev-fart-x *rev*) 0)
  (sett-modus 'flamme))

(defun lær-av-flammen ()
  (case *område*
    (skog (setf *kan-ildsprang* t))
    (hule (setf *kan-luftsprang* t))
    (fjell (setf *fritt-ildsprang* t)))
  (fyll-sprang *rev*))

(defun oppdater-flammescene ()
  "Gnister stiger rundt reven; så kommer forklaringen."
  (when (= 0 (mod *klokke* 3))
    (ny-partikkel (+ (rev-x *rev*) (tilfeldig 8)) (+ (rev-y *rev*) 8)
                  (mellom-tilfeldig -6 6) -20 20 (velg (list (flammefarge) 7 10))))
  (when (= *klokke* 55)
    (lær-av-flammen)
    (start-samtale (case *område* (skog 'flamme-skog) (hule 'flamme-hule) (t 'flamme-fjell)))
    (sett-modus 'samtale)))

;;; Meldinger fra de andre filene.

(defun etter-samtale (navn)
  "Det som skjer når samtalen NAVN er ferdig."
  (setf *rev-figur* nil)
  (cond ((eq navn 'flamme-fjell) (bytt-område 'tind))
        ((member navn '(flamme-skog flamme-hule))
         (spill-sang (om-området :sang))
         (sett-modus 'spill))
        (t (sett-modus 'spill))))

(defun gå-ut ()
  "Reven har nådd utgangen av området."
  (cond ((null (om-området :neste)) (start-slutt))
        ((member (finn-merke 'flamme) *tatt*) (bytt-område (om-området :neste)))))

(defun behandle (melding)
  (case (first melding)
    (død (start-fall))
    (rist (setf *rist* (max *rist* (second melding))))
    (varde (setf *start-x* (second melding) *start-y* (third melding)))
    (samtale (setf (rev-fart-x *rev*) 0)
             (start-samtale (second melding))
             (sett-modus 'samtale))
    (samtale-slutt (etter-samtale (second melding)))
    (flamme (ta-flamme (second melding) (third melding)))
    (utgang (gå-ut))))

(defun behandle-meldinger ()
  (let ((meldinger (reverse *meldinger*)))
    (setf *meldinger* '())
    (dolist (melding meldinger)
      (behandle melding))))

;;; Slutten.

(defun fullt-nordlys ()
  "Hvor sterkt nordlyset kan bli: 40 uten en eneste gnist, 100 med alle.
Hver gnist reven har funnet, gjør himmelen litt rikere."
  (+ 40 (floor (* 60 *gnister*) (max 1 (tell-merker 'gnist)))))

(defun start-slutt ()
  (setf *rev-figur* 11 *side* 0 (rev-fart-x *rev*) 0 *nordlys* (fullt-nordlys))
  (sett-modus 'slutt))

(defun husk-resultat ()
  (when (or (null *beste*) (> *gnister* (first *beste*))
            (and (= *gnister* (first *beste*)) (< *spilletid* (second *beste*))))
    (setf *beste* (list *gnister* *spilletid*))))

(defun oppdater-slutt ()
  "Vis sidene i avslutningen, én om gangen."
  (when (or (and *z-ny* (> *klokke* 20)) (> *klokke* 210))
    (incf *side*)
    (setf *klokke* 0)
    (when (>= *side* (length *avslutning*))
      (husk-resultat)
      (sett-modus 'resultat))))

;;; UPDATE.

(defun oppdater-tittel ()
  (when (and *z-ny* (> *klokke* 10))
    (sfx 'gnist-3)
    (setf *side* 0)
    (sett-modus 'innledning)))

(defun oppdater-innledning ()
  (when *x-ny* (setf *side* (length *innledning*)))
  (when (and *z-ny* (> *klokke* 8))
    (incf *side*)
    (setf *klokke* 0))
  (when (>= *side* (length *innledning*))
    (nullstill)
    (bytt-område 'skog)))

(defun oppdater-nordlys ()
  "På Tinden blir nordlyset sterkere jo lenger reven har løpt."
  (when (eq *område* 'tind)
    (let ((løpt (mellom 0 (floor (* 100 (- (rev-x *rev*) *venstre* 40)) (- *høyre* *venstre* 160))
                        100)))
      (setf *nordlys* (max *nordlys* (floor (* løpt (fullt-nordlys)) 100))))))

(defun oppdater-spill ()
  (incf *spilletid*)
  (oppdater-vind)
  (cond ((> *død-klokke* 0) (oppdater-fall))
        (t (oppdater-rev *rev*)
           (oppdater-ting)
           (oppdater-ras)
           (oppdater-nordlys)))
  (oppdater-partikler)
  (oppdater-kamera)
  (behandle-meldinger))

(defun oppdater-resultat ()
  (when (and *z-ny* (> *klokke* 30))
    (init)))

(defun update ()
  (les-knapper)
  (incf *klokke*)
  (case *modus*
    (tittel (oppdater-tittel))
    (innledning (oppdater-innledning))
    (spill (oppdater-spill))
    (samtale (oppdater-samtale) (oppdater-partikler) (behandle-meldinger))
    (flamme (oppdater-flammescene) (oppdater-partikler))
    (bytte (oppdater-bytte))
    (slutt (oppdater-slutt) (oppdater-partikler))
    (resultat (oppdater-resultat))))

;;; DRAW.

(defun tegn-spill ()
  (tegn-bakgrunn)
  (if (eq *område* 'hule) (tegn-hule) (tegn-verden))
  (when (member *område* '(skog fjell tind))
    (tegn-snøvær (if (eq *område* 'fjell) 40 22)))
  (when (/= 0 *vind*)
    (tegn-vindkast)))

(defun tegn-sider (sider y)
  "Linjene på siden *SIDE* i SIDER, midt på skjermen fra høyden Y."
  (dolist (linje (nth *side* sider))
    (midtstilt-skygge linje y 7 0)
    (incf y 8)))

(defun tegn-innledning ()
  (tegn-tittelbakgrunn (nth (min *side* 3) '(20 100 100 0)))
  (tegn-snøhaug)
  (tegn-sider *innledning* 40)
  (skyggetekst "Z: videre   X: hopp over" 16 119 6 0))

(defun bytte-toning ()
  "Hvor mørkt bildet er mens spillet går fra ett område til det neste."
  (cond ((< *klokke* 8) (floor *klokke* 2))
        ((< *klokke* 50) 4)
        (t (- 4 (floor (- *klokke* 50) 2)))))

(defun tegn-bytte ()
  (cond ((<= 8 *klokke* 50)
         (sett-toning 0)
         (cls 0)
         (midtstilt (om-området :navn) 58 7)
         (line 44 67 84 67 13))
        (t (sett-toning (mellom 0 (bytte-toning) 4))
           (if (and (< *klokke* 8) (= 0 *spilletid*))
               (tegn-innledning)
               (tegn-spill))
           (sett-toning 0))))

(defun tegn-slutt ()
  (tegn-spill)
  (when (> *klokke* 15)
    ;; Et mørkt bånd bak teksten, så den synes mot nordlyset.
    (tegn-striper 15 45 2 0)
    (tegn-sider *avslutning* 20)))

(defun dom ()
  "En setning om hvor mange gnister reven fant."
  (let ((alle (tell-merker 'gnist)))
    (cond ((= *gnister* alle) "Hele himmelen brenner!")
          ((>= (* 3 *gnister*) (* 2 alle)) "Nordlyset danser.")
          (t "Fant du alle gnistene?"))))

(defun tegn-resultat ()
  (tegn-tittelbakgrunn *nordlys*)
  (tegn-snøhaug)
  (sspr 80 0 8 8 34 91 :dw 16 :dh 16)
  (tegn-stor-tekst "SLUTT" 8 3 (ildfarger))
  (tegn-ramme 14 36 113 72)
  (spr 14 22 40)
  (text (format nil "Gnister  ~D av ~D" *gnister* (tell-merker 'gnist)) 32 41 10)
  (text (format nil "Tid      ~A" (klokke *spilletid*)) 32 49 7)
  (text (format nil "Fall     ~D" *fall*) 32 57 7)
  (midtstilt (dom) 65 14)
  (when (and (> *klokke* 30) (< (mod (frame-count) 30) 20))
    (midtstilt-skygge "Z: spill igjen" 116 10)))

(defun draw ()
  (case *modus*
    (tittel (tegn-tittel) (tegn-rekord *beste*))
    (innledning (tegn-innledning))
    (bytte (tegn-bytte))
    (slutt (tegn-slutt))
    (resultat (tegn-resultat))
    (t (tegn-spill)
       (tegn-oversikt)
       (when (eq *modus* 'samtale) (tegn-samtale)))))
