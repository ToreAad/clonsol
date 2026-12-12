(in-package #:cart.reveild)

;;; FORTELLING: alt som blir sagt i spillet, og boksen det står i.
;;;
;;; En samtale er en liste av sider. En side er hvem som snakker og opptil
;;; tre linjer på høyst 25 tegn. Vil du endre fortellingen, er det bare å
;;; skrive noe annet her.

(defparameter *talere*
  '((bestemor "Bestemor" snakk)
    (gnist "Gnist" snakk)
    (ugle "Ugla" snakk)
    (hare "Haren" snakk)
    (troll "Trollet" snakk-dyp)
    (rein "Reinen" snakk)
    (ingen "" snakk))
  "Hvem som kan snakke: navnet som vises, og lyden av stemmen.")

(defparameter *samtaler*
  '((bestemor
     (bestemor "Gnist, lille venn." "Ser du hvor mørk" "himmelen er i natt?")
     (bestemor "Stormen tok reveilden" "min. Gnistene ligger" "strødd over fjellet.")
     (bestemor "Og de tre flammene er" "borte. Uten dem blir" "det ikke noe nordlys.")
     (gnist "Jeg kan finne dem," "bestemor! Jeg er rask!")
     (bestemor "Det er du. Løp med" "pilene og hopp med Z." "Lykke til, lille venn!"))
    ((bestemor igjen)
     (bestemor "Følg vardene østover." "Jeg venter her og ser" "på himmelen."))
    (ugle
     (ugle "Hoo-hoo! En revunge" "ute i mørketida?")
     (ugle "Vardene viser vei. Tenn" "dem, så husker de hvor" "du har vært.")
     (ugle "Den grønne flammen falt" "ned ved trollhula, helt" "øst i skogen."))
    ((ugle igjen)
     (ugle "Hold Z lenge for å hoppe" "høyt, og kort for å" "hoppe lavt. Hoo!"))
    (hare
     (hare "Psst! Noen gnister har" "gjemt seg. Let høyt og" "lavt!"))
    ((hare igjen)
     (hare "Harer hopper høyest." "Nesten alltid."))
    (flamme-skog
     (ingen "Den grønne flammen!" "Det kribler helt ut i" "halen.")
     (ingen "Nå kan du ILDSPRANG:" "trykk X. Hold opp for å" "sprange oppover.")
     (ingen "Et ildsprang knuser is" "og jager mørkekryp."))
    (troll
     (troll "HVEM tasser i hula mi?")
     (gnist "Jeg heter Gnist. Jeg" "leter etter flammene" "til bestemor.")
     (troll "Den rosa er MIN! Den" "falt ned til meg. Den" "lyser så fint ...")
     (troll "... og jeg er redd for" "mørket. Ikke si det til" "noen.")
     (gnist "Blir det nordlys, lyser" "det for alle. Helt inn" "hit også!")
     (troll "For alle? Også for et" "gammelt troll?")
     (troll "Ta den, da. Men løp" "fort, lille rev!"))
    ((troll igjen)
     (troll "Løp, lille rev! Jeg" "sitter her og venter" "på lyset."))
    (flamme-hule
     (ingen "Den rosa flammen!" "Du kjenner deg lett" "som et snøfnugg.")
     (ingen "Nå kan du LUFTSPRANG:" "trykk Z en gang til" "mens du er i lufta."))
    (rein
     (rein "Det blåser kaldt på" "Himmeltind. Vinden" "kommer i kast.")
     (rein "Vent til snøen faller" "rett ned. Da er det" "trygt å hoppe.")
     (rein "Den siste flammen" "brenner helt øverst."))
    ((rein igjen)
     (rein "Opp, opp, opp! Du er" "snart ved toppen."))
    (flamme-fjell
     (ingen "Den fiolette flammen!" "Nå brenner hele halen.")
     (ingen "ILDSPRANG så ofte du" "vil! Løp over Tinden," "Gnist. Løp!")))
  "Samtalene: navnet, og så sidene.")

(defparameter *innledning*
  '(("Langt mot nord, under" "fjellet Himmeltind," "bor revene.")
    ("Hver vinter løp Ildreven" "over viddene. Halen sveipet" "snøen, og gnistene føk" "til himmels.")
    ("Slik ble nordlyset til." "Folk kalte det reveild.")
    ("Men Ildreven ble gammel." "Og en natt kom stormen ..."))
  "Sidene som forteller hvordan alt begynte.")

(defparameter *avslutning*
  '(("Gnistene føk til himmels," "og nordlyset danset igjen" "over Himmeltind.")
    ("Nede i hula så et troll opp" "og var ikke redd lenger.")
    ("Og hver vinter siden" "har en liten rev løpt" "over fjellet."))
  "Sidene som forteller hvordan det gikk.")

;;; Samtalen som pågår.

(defvar *samtale* '() "Sidene som er igjen av samtalen; den første vises nå.")
(defvar *samtalenavn* nil "Navnet på samtalen som pågår.")
(defvar *tegn* 0 "Hvor mange tegn av siden som er skrevet fram.")

(defun start-samtale (navn)
  (setf *samtalenavn* navn
        *samtale* (rest (assoc navn *samtaler* :test #'equal))
        *tegn* 0))

(defun sidelengde (side)
  "Hvor mange tegn det er på SIDE i alt."
  (reduce #'+ (mapcar #'length (rest side))))

(defun neste-side ()
  (pop *samtale*)
  (setf *tegn* 0)
  (when (null *samtale*)
    (meld 'samtale-slutt *samtalenavn*)))

(defun oppdater-samtale ()
  "Skriv fram ett tegn til. Z viser hele siden, og så neste side."
  (let* ((side (first *samtale*))
         (lengde (sidelengde side)))
    (cond ((< *tegn* lengde)
           (incf *tegn*)
           (when (= 1 (mod *tegn* 3))
             (sfx (third (assoc (first side) *talere*))))
           (when *z-ny* (setf *tegn* lengde)))
          (*z-ny* (neste-side)))))

;;; Boksen.

(defun tegn-ramme (x0 y0 x1 y1)
  "En mørk boks med lys kant."
  (rectfill x0 y0 x1 y1 1)
  (rect x0 y0 x1 y1 13)
  (pset x0 y0 1) (pset x1 y0 1) (pset x0 y1 1) (pset x1 y1 1))

(defun tegn-linjer (linjer x y farge antall-tegn)
  "Skriv LINJER under hverandre, men bare de ANTALL-TEGN første tegnene."
  (dolist (linje linjer)
    (when (> antall-tegn 0)
      (text (subseq linje 0 (min (length linje) antall-tegn)) x y farge))
    (decf antall-tegn (length linje))
    (incf y 7)))

(defun tegn-samtale ()
  (let* ((side (first *samtale*))
         (navn (second (assoc (first side) *talere*))))
    (when side
      (tegn-ramme 4 4 123 34)
      (unless (string= navn "")
        (rectfill 8 1 (+ 11 (text-width navn)) 8 13)
        (text navn 10 2 1))
      (tegn-linjer (rest side) 12 11 7 *tegn*)
      (when (and (>= *tegn* (sidelengde side)) (< (mod (frame-count) 20) 12))
        (text "z" 116 27 10)))))
