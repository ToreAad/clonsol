(in-package #:cart.reveild)

;;; MUSIKK: lydene og sangene i spillet, skrevet som lister.
;;;
;;; EN STEMME er en liste av toner. Etter en tone kan det stå hvor mange
;;; steg den varer (ellers varer den ett). Et steg er en sekstendel:
;;;
;;;   (a4 4 e5 6 d5 2 c5 4)     a i fire steg, e i seks, d i to, c i fire
;;;   -                         pause
;;;   bum  tsj  tikk            stortromme, skarptromme og hi-hat
;;;   ((a3 c4 e4 a4) 2)         en akkord: fire toner spilt så fort etter
;;;                             hverandre at øret hører dem samtidig. En
;;;                             akkord tar alltid fire steg; tallet er
;;;                             hvor mange av dem som høres
;;;
;;; EN SANG er flere stemmer som spilles samtidig, hver på sin kanal.
;;; LAG-SANG deler stemmene i biter på 32 steg (to takter): én lyd for
;;; hver bit, og ett mønster for hver gang bitene spilles. Biter som er
;;; helt like, deler lyd; slik får alt plass i de 64 lydene clonsol har.
;;;
;;; Musikken bruker kanal 0, 1 og 2. Kanal 3 er ledig til lydeffekter.
;;;
;;; Sangene henger sammen: TITTEL går i a-moll. NORDLYS, som spilles når
;;; himmelen tennes, har den samme melodien, men med akkorder i C-dur
;;; under. Den samme melodien, og likevel lysere.

;;; Fra en stemme til steg.

(defun trommeslag (tegn)
  "Tonen som lager trommen TEGN, eller NIL hvis TEGN ikke er en tromme."
  (case tegn
    (bum '(c3 :wave :triangle :volume 7 :effect :drop))
    (tsj '(c5 :wave :noise :volume 4 :effect :fade-out))
    (tikk '(c7 :wave :noise :volume 2 :effect :fade-out))))

(defun tone-steg (tone lengde wave volume vibrato)
  "Stegene i én tone. Det siste steget dør ut, så neste tone får en ny
start. Lange toner får vibrato hvis VIBRATO er sann."
  (let ((steg '()))
    (dotimes (i lengde)
      (push (list tone :wave wave :volume volume
                  :effect (cond ((= i (- lengde 1)) :fade-out)
                                ((and vibrato (>= lengde 6) (>= i 2)) :vibrato)
                                (t :none)))
            steg))
    (nreverse steg)))

(defun akkord-steg (toner lengde wave volume)
  "Fire steg av en akkord, der de LENGDE første høres. Effekten
:FAST-ARPEGGIO bytter mellom de fire tonene i gruppen mange ganger i
hvert steg. De stille stegene må være med, for det er derfra effekten
vet hvilke toner akkorden har."
  (let ((steg '()))
    (dotimes (i 4)
      (push (list (nth i toner) :wave wave :volume (if (< i lengde) volume 0)
                  :effect :fast-arpeggio)
            steg))
    (nreverse steg)))

(defun pause-steg (lengde)
  (let ((steg '()))
    (dotimes (i lengde) (push '- steg))
    steg))

(defun stemme-steg (stemme wave volume vibrato)
  "Gjør en stemme om til en liste med ett element for hvert steg."
  (let ((steg '()))
    (do ((igjen stemme (rest igjen)))
        ((null igjen))
      (let* ((tone (first igjen))
             (lengde (if (integerp (second igjen)) (second igjen) 1)))
        (when (integerp (second igjen)) (setf igjen (rest igjen)))
        (setf steg
              (append steg
                      (cond ((eq tone '-) (pause-steg lengde))
                            ((trommeslag tone) (list (trommeslag tone)))
                            ((consp tone) (akkord-steg tone lengde wave volume))
                            (t (tone-steg tone lengde wave volume vibrato)))))))
    steg))

;;; Fra steg til lyder og mønstre.

(defvar *lydbiter* '() "Bitene som er laget, som lister (STEG FART NAVN): like biter deler lyd.")

(defun del-opp (liste lengde)
  "LISTE delt i biter på LENGDE elementer."
  (if (null liste)
      '()
      (cons (subseq liste 0 (min lengde (length liste)))
            (del-opp (nthcdr lengde liste) lengde))))

(defun lyd-for-bit (steg fart sang kanal nummer)
  "Navnet på lyden som spiller STEG. En lik bit som er laget før, brukes om igjen."
  (let ((kjent (find-if (lambda (bit) (and (equal steg (first bit)) (= fart (second bit))))
                        *lydbiter*)))
    (cond (kjent (third kjent))
          (t (let ((navn (intern (format nil "~A-~D-~D" sang kanal nummer))))
               (sound navn steg :speed fart)
               (push (list steg fart navn) *lydbiter*)
               navn)))))

(defun stemme-lyder (stemme fart sang kanal)
  "Lydene som til sammen spiller STEMME: én for hver bit på 32 steg."
  (let ((steg (stemme-steg (first stemme) (getf (rest stemme) :wave :square)
                           (getf (rest stemme) :volume 5) (getf (rest stemme) :vibrato)))
        (nummer 0))
    (unless (= 0 (mod (length steg) 32))
      (error "Stemme ~D i sangen ~A er ~D steg. Den må gå opp i 32." kanal sang (length steg)))
    (mapcar (lambda (bit) (lyd-for-bit bit fart sang kanal (incf nummer)))
            (del-opp steg 32))))

(defun lag-sang (navn fart &rest stemmer)
  "Lag sangen NAVN av STEMMER, som spilles samtidig. Hver stemme er en
liste (TONER :wave ... :volume ... :vibrato ...). FART er tikk per steg."
  (let ((lyder '())
        (kanal 0))
    (dolist (stemme stemmer)
      (push (stemme-lyder stemme fart navn kanal) lyder)
      (incf kanal))
    ;; LYDER er nå én liste per kanal. MAPCAR med LIST gjør det om til én
    ;; liste per mønster, slik SONG vil ha det.
    (song navn (apply #'mapcar #'list (reverse lyder)))))

;;; Byggeklosser.

(defun rytme (grunntone)
  "En takt bass og trommer på samme kanal: tromme, grunntone, oktav, kvint."
  (let ((oktav (first (transpose (list grunntone) 12)))
        (kvint (first (transpose (list grunntone) 7))))
    (list 'bum grunntone oktav 2 'tsj grunntone kvint 2
          'bum grunntone oktav 2 'tsj grunntone kvint 2)))

(defun driv (grunntone)
  "En takt bass og trommer som driver på, til fjellet."
  (let ((oktav (first (transpose (list grunntone) 12))))
    (list 'bum grunntone oktav 2 'tsj grunntone oktav 2
          'bum grunntone 'bum grunntone 'tsj grunntone oktav 2)))

(defun etterslag (akkord)
  "En takt der akkorden slås kort på slag to og fire."
  (list '- 4 akkord 2 '- 4 akkord 2))

(defun brutt (toner)
  "En takt der de fire TONER spilles etter hverandre, om og om igjen."
  (repeat-notes toner 4))

(defun harpe (toner)
  "En takt åttendeler opp og ned over de fire TONER."
  (let ((a (first toner)) (b (second toner)) (c (third toner)) (d (fourth toner)))
    (list a 2 b 2 c 2 d 2 c 2 b 2 c 2 b 2)))

(defun takter (&rest takter)
  "Sett flere takter sammen til én stemme."
  (apply #'append takter))

;;; Sangene.

(defparameter *tema*
  '(a4 4 e5 6 d5 2 c5 4          c5 2 d5 2 c5 4 a4 8
    g4 4 e5 6 d5 2 c5 4          d5 6 b4 2 g4 8
    a4 2 c5 2 e5 4 a5 6 g5 2     f5 4 e5 2 d5 2 c5 4 a4 4
    g5 6 e5 2 d5 4 b4 4)
  "Reveildens melodi: de sju første taktene. Den siste er ulik i de to sangene.")

(defun lag-tittel ()
  (lag-sang 'tittel 16
            (list (append *tema* '(a4 12 - 4)) :wave :pulse :volume 4 :vibrato t)
            (list (takter (harpe '(a3 c4 e4 a4)) (harpe '(f3 a3 c4 f4))
                          (harpe '(c4 e4 g4 c5)) (harpe '(g3 b3 d4 g4))
                          (harpe '(a3 c4 e4 a4)) (harpe '(f3 a3 c4 f4))
                          (harpe '(g3 b3 d4 g4)) (harpe '(a3 c4 e4 a4)))
                  :wave :sine :volume 5)
            (list '(a2 6 a2 2 e3 4 a3 4    f2 6 f2 2 c3 4 f3 4
                    c3 6 c3 2 g3 4 e3 4    g2 6 g2 2 d3 4 g3 4
                    a2 6 a2 2 e3 4 a3 4    f2 6 f2 2 c3 4 f3 4
                    g2 6 g2 2 d3 4 g3 4    a2 6 a2 2 e3 4 a3 4)
                  :wave :triangle :volume 6)))

(defun lag-nordlys ()
  (lag-sang 'nordlys 16
            (list (append *tema* '(c5 12 - 4)) :wave :pulse :volume 4 :vibrato t)
            (list (takter (harpe '(c4 e4 g4 c5)) (harpe '(f3 a3 c4 f4))
                          (harpe '(c4 e4 g4 c5)) (harpe '(g3 b3 d4 g4))
                          (harpe '(a3 c4 e4 a4)) (harpe '(f3 a3 c4 f4))
                          (harpe '(g3 b3 d4 g4)) (harpe '(c4 e4 g4 c5)))
                  :wave :sine :volume 5)
            (list (takter (rytme 'c3) (rytme 'f2) (rytme 'c3) (rytme 'g2)
                          (rytme 'a2) (rytme 'f2) (rytme 'g2) (rytme 'c3))
                  :wave :triangle :volume 6)))

(defun lag-skog ()
  (lag-sang 'skog 14
            (list '(g4 2 b4 2 d5 3 e5 d5 2 b4 2 d5 4      e5 2 g5 2 e5 3 d5 c5 2 e5 2 c5 4
                    d5 2 b4 2 g4 3 a4 b4 2 d5 2 g5 4      fs5 2 e5 2 d5 4 a4 6 d5 2
                    g4 2 b4 2 d5 3 e5 d5 2 b4 2 d5 4      e5 2 g5 2 e5 3 d5 c5 2 e5 2 c5 4
                    g5 2 d5 2 b4 3 d5 g5 2 b5 2 a5 4      a5 2 fs5 2 d5 2 e5 2 d5 6 - 2
                    e5 6 g5 2 fs5 4 e5 4                  g5 6 e5 2 c5 4 e5 4
                    d5 6 b4 2 g4 4 b4 4                   a4 4 d5 4 fs5 4 a5 4
                    e5 6 g5 2 fs5 4 e5 4                  g5 6 e5 2 c5 4 e5 4
                    b5 4 a5 2 g5 2 d5 4 g5 4              fs5 2 e5 2 d5 4 a4 4 - 2 d5 2)
                  :wave :square :volume 4 :vibrato t)
            (list (takter (rytme 'g2) (rytme 'c3) (rytme 'g2) (rytme 'd2)
                          (rytme 'g2) (rytme 'c3) (rytme 'g2) (rytme 'd2)
                          (rytme 'e2) (rytme 'c3) (rytme 'g2) (rytme 'd2)
                          (rytme 'e2) (rytme 'c3) (rytme 'g2) (rytme 'd2))
                  :wave :triangle :volume 6)
            (list (takter (etterslag '(g3 b3 d4 g4)) (etterslag '(g3 c4 e4 g4))
                          (etterslag '(g3 b3 d4 g4)) (etterslag '(fs3 a3 d4 fs4))
                          (etterslag '(g3 b3 d4 g4)) (etterslag '(g3 c4 e4 g4))
                          (etterslag '(g3 b3 d4 g4)) (etterslag '(fs3 a3 d4 fs4))
                          (etterslag '(g3 b3 e4 g4)) (etterslag '(g3 c4 e4 g4))
                          (etterslag '(g3 b3 d4 g4)) (etterslag '(fs3 a3 d4 fs4))
                          (etterslag '(g3 b3 e4 g4)) (etterslag '(g3 c4 e4 g4))
                          (etterslag '(g3 b3 d4 g4)) (etterslag '(fs3 a3 d4 fs4)))
                  :wave :pulse :volume 3)))

(defun lag-hule ()
  (lag-sang 'hule 22
            (list '(- 4 e5 6 fs5 2 g5 4       fs5 4 e5 4 b4 8
                    - 4 e5 6 fs5 2 g5 4       b5 6 a5 2 g5 4 fs5 4
                    g5 6 e5 2 c5 4 e5 4       ds5 6 fs5 2 b4 8
                    e5 8 g5 4 fs5 4           e5 12 - 4)
                  :wave :sine :volume 5 :vibrato t)
            (list '(e2 6 - 2 e2 2 fs2 2 g2 4  e2 6 - 2 g2 4 b2 4
                    e2 6 - 2 e2 2 fs2 2 g2 4  e2 6 - 2 g2 4 b2 4
                    c3 6 - 2 c3 2 e3 2 d3 4   b2 6 - 2 b2 2 ds3 2 b2 4
                    e2 6 - 2 e2 2 fs2 2 g2 4  e2 6 - 2 g2 4 b2 4)
                  :wave :triangle :volume 6)
            (list (repeat-notes '(bum - 9 b5 - 5 bum - 5 e6 - 5 b5 - 3) 4)
                  :wave :narrow-pulse :volume 3)))

(defun lag-fjell ()
  (lag-sang 'fjell 13
            (list '(d5 4 a4 2 d5 2 f5 4 e5 2 d5 2     a5 6 g5 2 f5 2 e5 2 d5 4
                    d5 4 f5 4 bb5 6 a5 2              g5 4 e5 4 c5 4 e5 2 g5 2
                    d5 4 a4 2 d5 2 f5 4 e5 2 d5 2     a5 6 g5 2 f5 2 e5 2 d5 4
                    bb5 4 a5 2 g5 2 f5 4 d5 4         e5 4 g5 4 c6 6 - 2
                    a5 6 c6 2 a5 4 f5 4               g5 6 e5 2 c5 4 e5 4
                    f5 4 d5 2 f5 2 bb5 6 a5 2         g5 8 e5 4 g5 4
                    a5 6 c6 2 a5 4 f5 4               g5 6 e5 2 c5 4 e5 4
                    d6 4 bb5 4 f5 4 bb5 4             c6 4 bb5 2 a5 2 g5 4 e5 4)
                  :wave :pulse :volume 4 :vibrato t)
            (list (takter (driv 'd2) (driv 'd2) (driv 'as2) (driv 'c3)
                          (driv 'd2) (driv 'd2) (driv 'as2) (driv 'c3)
                          (driv 'f2) (driv 'c3) (driv 'as2) (driv 'c3)
                          (driv 'f2) (driv 'c3) (driv 'as2) (driv 'c3))
                  :wave :triangle :volume 6)
            (list (takter (brutt '(d4 a4 f4 a4)) (brutt '(d4 a4 f4 a4))
                          (brutt '(d4 bb4 f4 bb4)) (brutt '(e4 c5 g4 c5))
                          (brutt '(d4 a4 f4 a4)) (brutt '(d4 a4 f4 a4))
                          (brutt '(d4 bb4 f4 bb4)) (brutt '(e4 c5 g4 c5))
                          (brutt '(c4 a4 f4 a4)) (brutt '(e4 c5 g4 c5))
                          (brutt '(d4 bb4 f4 bb4)) (brutt '(e4 c5 g4 c5))
                          (brutt '(c4 a4 f4 a4)) (brutt '(e4 c5 g4 c5))
                          (brutt '(d4 bb4 f4 bb4)) (brutt '(e4 c5 g4 c5)))
                  :wave :triangle :volume 5)))

;;; Lydeffektene.

(defun lag-lydeffekter ()
  (defsfx hopp (:speed 2 :wave :square :volume 4 :effect :slide) c4 g4 c5)
  (defsfx luftsprang (:speed 2 :wave :triangle :volume 6 :effect :slide) e5 a5 e6 (e6 :effect :fade-out))
  (defsfx sprang (:speed 2 :wave :noise :volume 5) c6 a5 f5 c5 (g4 :effect :fade-out))
  (defsfx knus (:speed 2 :wave :noise :volume 6) c7 g6 c7 (e6 :effect :fade-out))
  (defsfx gnist-1 (:speed 3 :wave :pulse :volume 4) d5 (a5 :effect :fade-out))
  (defsfx gnist-2 (:speed 3 :wave :pulse :volume 4) e5 (b5 :effect :fade-out))
  (defsfx gnist-3 (:speed 3 :wave :pulse :volume 4) g5 (d6 :effect :fade-out))
  (defsfx varde (:speed 5 :wave :triangle :volume 6) c4 e4 g4 c5 (e5 :effect :vibrato) (e5 :effect :fade-out))
  (defsfx fjær (:speed 2 :wave :triangle :volume 6 :effect :slide) c3 c4 c5 c6 (c6 :effect :fade-out))
  (defsfx au (:speed 4 :wave :sawtooth :volume 5 :effect :slide) e5 c5 g4 (c4 :effect :drop))
  (defsfx fanfare (:speed 6 :wave :pulse :volume 5)
    g4 c5 e5 g5 c6 c6 (c6 :effect :vibrato) (c6 :effect :fade-out)
    (e5 :effect :fast-arpeggio) (g5 :effect :fast-arpeggio)
    (c6 :effect :fast-arpeggio) (e6 :effect :fast-arpeggio)
    (e5 :effect :fast-arpeggio) (g5 :effect :fast-arpeggio)
    (c6 :effect :fast-arpeggio) (e6 :effect :fast-arpeggio)
    (e6 :effect :vibrato) (e6 :effect :vibrato) (e6 :effect :vibrato) (e6 :effect :fade-out))
  (defsfx snakk (:speed 2 :wave :square :volume 2) (a4 :effect :fade-out))
  (defsfx snakk-dyp (:speed 3 :wave :triangle :volume 6) (c3 :effect :fade-out)))

(defun lag-lyder ()
  "Lag alle lydene og sangene. Gjøres i INIT."
  (setf *lydbiter* '())
  (lag-lydeffekter)
  (lag-tittel)
  (lag-nordlys)
  (lag-skog)
  (lag-hule)
  (lag-fjell))

(defun spill-sang (navn)
  "Spill sangen NAVN på de tre første kanalene."
  (music navn :fade 300 :channels '(0 1 2)))
