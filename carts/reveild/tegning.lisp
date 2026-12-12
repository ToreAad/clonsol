(in-package #:cart.reveild)

;;; TEGNING: himmelen, fjellene, nordlyset, banen og tallene øverst.
;;;
;;; Bildet bygges bakfra: først himmelen, så det som er langt unna, og til
;;; slutt det som er nærmest. Det som er langt unna flytter seg saktere
;;; enn banen når kameraet går. Da ser det ut som bildet har dybde.

(defvar *kamera-x* 0 "Punktet i banen som er øverst til venstre på skjermen.")
(defvar *kamera-y* 0)
(defvar *rist* 0 "Hvor mange bilder til skjermen skal riste.")

(defun kameramål-x ()
  (mellom *venstre* (+ (rev-x *rev*) -60 (* 10 (rev-vendt *rev*))) (- *høyre* 128)))

(defun kameramål-y ()
  (mellom *topp* (- (rev-y *rev*) 68) (- *bunn* 128)))

(defun gli-mot (nå mål)
  "NÅ flyttet en del av veien mot MÅL: kameraet glir etter reven."
  (let ((steg (truncate (- mål nå) 5)))
    (cond ((/= 0 steg) (+ nå steg))
          ((< nå mål) (+ nå 1))
          ((> nå mål) (- nå 1))
          (t nå))))

(defun oppdater-kamera (&optional straks)
  "La kameraet følge reven. Med STRAKS hopper det rett dit."
  (setf *kamera-x* (if straks (kameramål-x) (gli-mot *kamera-x* (kameramål-x)))
        *kamera-y* (if straks (kameramål-y) (gli-mot *kamera-y* (kameramål-y))))
  (when (> *rist* 0) (decf *rist*)))

;;; Himmelen.

(defvar *stjerner* '() "Stjernene, som lister (X Y BLINK).")
(defvar *fjell* (make-array 256 :initial-element 0) "Høyden på fjellene langt borte.")

(defparameter *tinder* '((10 34) (44 56) (78 30) (112 62) (150 38) (188 58) (226 40))
  "Fjelltoppene langt borte, som lister (X HØYDE).")

(defun avstand-rundt (a b)
  "Avstanden mellom A og B langs en ring som er 256 lang."
  (let ((d (mod (- a b) 256)))
    (min d (- 256 d))))

(defun fjellhøyde (x)
  "Høyden på fjellene i X: den høyeste av tindene, som alle skråner nedover."
  (let ((høyest 6))
    (dolist (tind *tinder*)
      (setf høyest (max høyest (- (second tind) (avstand-rundt x (first tind))))))
    (+ høyest (sving (* x 29) 2))))

(defun lag-himmel ()
  "Regn ut fjellene og strø ut stjernene. Gjøres én gang, i INIT."
  (dotimes (x 256)
    (setf (aref *fjell* x) (fjellhøyde x)))
  (setf *stjerner* '())
  (dotimes (i 46)
    (push (list (tilfeldig 128) (tilfeldig 84) (tilfeldig 64)) *stjerner*)))

(defun tegn-striper (y0 y1 steg farge)
  "Vannrette streker i FARGE på hver STEG-te linje fra Y0 til Y1. Tett med
streker ser mørkt ut og få ser lyst ut: slik blandes to farger til en
overgang, uten at det koster mer enn noen få streker."
  (do ((y y0 (+ y steg)))
      ((> y y1))
    (line 0 y 127 y farge)))

(defun tegn-natthimmel ()
  "Svart øverst som glir over i nattblått."
  (cls (dempet 1))
  (rectfill 0 0 127 19 0)
  (tegn-striper 20 29 2 0)
  (tegn-striper 31 42 3 0)
  (tegn-striper 45 57 4 0))

(defun tegn-stjerner ()
  (dolist (stjerne *stjerner*)
    (let ((blink (mod (+ (third stjerne) (floor (frame-count) 4)) 64)))
      (unless (< blink 4)
        (pset (first stjerne) (second stjerne) (if (< blink 40) 6 7))))))

(defun tegn-måne (x y)
  (circfill x y 9 7)
  (circfill (- x 3) (- y 2) 2 6)
  (circfill (+ x 3) (+ y 4) 1 6)
  (pset (+ x 4) (- y 4) 6)
  (pset (- x 4) (+ y 4) 6))

(defun tegn-fjell (grunn farge snøfarge)
  "Fjellene langt borte, med snø på de høyeste toppene. De tegnes som
søyler på to punkter i bredden."
  (let ((start (floor *kamera-x* 8)))
    (dotimes (i 64)
      (let* ((x (* 2 i))
             (høyde (aref *fjell* (mod (+ x start) 256)))
             (topp (- grunn høyde)))
        (rectfill x topp (+ x 1) 127 farge)
        (when (> høyde 34)
          (rectfill x topp (+ x 1) (+ topp (floor (- høyde 34) 3)) snøfarge))))))

(defun tegn-granskygge (x grunn)
  "En mørk gran med toppen 22 punkter over GRUNN: tre lag med greiner,
hvert bredere nederst enn øverst."
  (dotimes (rad 21)
    (let ((halv (+ 1 (floor rad 4) (floor (mod rad 7) 2))))
      (line (- x halv) (+ (- grunn 22) rad) (+ x halv) (+ (- grunn 22) rad) 0))))

(defun tegn-granskog (grunn)
  "Mørke graner et stykke unna. De flytter seg halvparten så fort som banen."
  (let ((start (mod (floor *kamera-x* 2) 44)))
    (dotimes (i 4)
      (tegn-granskygge (+ 8 (- (* 44 i) start)) (- grunn (mod (* i 5) 7))))
    (rectfill 0 (- grunn 2) 127 127 0)))

(defvar *vinddrift* 0 "Hvor langt vinden har blåst snøen bortover.")

(defun tegn-snøvær (antall)
  "Snøfnugg som daler. Hvert fnugg har sin egen fart, og vinden tar dem med."
  (let ((tid (frame-count))
        (x0 (- (floor *vinddrift* 2) (floor *kamera-x* 2)))
        (y0 (- (floor *kamera-y* 2))))
    (dotimes (i antall)
      (let ((fart (+ 2 (mod i 3))))
        (pset (mod (+ x0 (* i 53) (floor (* tid fart) 8)) 128)
              (mod (+ y0 (* i 37) (floor (* tid fart) 3)) 128)
              (if (= 0 (mod i 3)) 6 7))))))

(defun tegn-vindkast ()
  "Streker som farer forbi når vinden tar tak, så du ser hvilken vei den blåser."
  (let ((tid (frame-count)))
    (dotimes (i 7)
      (let ((x (- (mod (- (* i 47) (* tid 6)) 160) 16))
            (y (mod (+ (* i 29) (floor tid 2)) 128)))
        (line x y (+ x 5 (mod i 3)) y (if (evenp i) 6 13))))))

;;; Nordlyset. Et teppe er 64 stråler ved siden av hverandre. Underkanten
;;; bølger, og strålene er lange og korte om hverandre: nederst et lyst
;;; bånd, og over det en tynn, mørkere strek som blir borte oppover.
;;;
;;; Å regne ut en stråle tar tid. Derfor regnes bare ett av de tre teppene
;;; ut i hvert bilde, og svarene spares i tabeller som tegningen leser
;;; fra. Nordlys beveger seg sakte, så ingen ser forskjell.

(defparameter *tepper* '((40 90 13 2) (58 170 14 2) (76 0 11 3))
  "Teppene: høyden til underkanten, en fase som gjør dem ulike, og den lyse
og den mørke fargen. Først det fiolette, så det rosa, så det grønne.")

(defvar *stråle-y* (make-array 192 :initial-element 0) "Underkanten til hver stråle.")
(defvar *stråle-lengde* (make-array 192 :initial-element 0) "Lengden til hver stråle; 0 er ingen.")

(defun regn-ut-teppe (nummer styrke)
  "Fyll tabellene for teppe NUMMER. STYRKE går fra 0 til 100: jo sterkere,
jo flere og lengre stråler."
  (let* ((teppe (nth nummer *tepper*))
         (y0 (first teppe))
         (fase (second teppe))
         (tid (floor (frame-count) 3)))
    (dotimes (i 64)
      (let* ((vinkel (+ (* i 4) fase))
             (fold (+ (bølge (+ (* i 22) (* tid 3) fase)) (bølge (- (* i 8) tid fase))))
             (plass (+ i (* 64 nummer))))
        (setf (aref *stråle-y* plass)
              (+ y0 (sving (+ vinkel tid) 7) (sving (- (* vinkel 3) (* tid 2)) 2)))
        (setf (aref *stråle-lengde* plass)
              (if (and (< (mod (* i 37) 100) styrke) (> fold -150))
                  (floor (* (+ 40 styrke) (+ 5 (floor (+ fold 254) 18))) 140)
                  0))))))

(defun tegn-teppe (nummer)
  "Tegn teppe NUMMER fra tabellene."
  (let ((lys (third (nth nummer *tepper*)))
        (mørk (fourth (nth nummer *tepper*))))
    (dotimes (i 64)
      (let ((lengde (aref *stråle-lengde* (+ i (* 64 nummer))))
            (y (aref *stråle-y* (+ i (* 64 nummer))))
            (x (* 2 i)))
        (when (> lengde 0)
          (line x (- y lengde) x y mørk)
          (rectfill x (- y (floor lengde 4)) (+ x 1) y lys))))))

(defun tegn-nordlys (styrke)
  "Nordlyset: ett teppe for hver flamme."
  (when (> styrke 0)
    (regn-ut-teppe (mod (frame-count) 3) styrke)
    (dotimes (nummer 3)
      (tegn-teppe nummer))))

;;; Himmeltind selv: fjellet reven klatrer på. Det er smalt øverst og
;;; bredt nederst, og hyllene i banen stikker ut fra det. Hvor bredt det
;;; er i hver høyde, regnes ut én gang og spares i en tabell.

(defvar *tindbredde* (make-array 384 :initial-element 0)
  "Halve bredden av Himmeltind for hver linje nedover fra toppen.")

(defun lag-himmeltind ()
  (dotimes (høyde 384)
    (setf (aref *tindbredde* høyde)
          (+ 22 (floor høyde 5) (sving (* høyde 7) 5)))))

(defun tegn-himmeltind ()
  "Fjellet tegnes på annenhver linje. Da blandes det med nattehimmelen
og ser ut til å ligge langt bak hyllene."
  (let ((midt (- (+ *venstre* 92) *kamera-x*))
        (øverst (- *kamera-y* *topp*)))
    (do ((y (mod *kamera-y* 2) (+ y 2)))
        ((> y 127))
      (let ((halv (aref *tindbredde* (mellom 0 (+ øverst y) 383))))
        (line (- midt halv) y (+ midt halv) y 2)))))

;;; Bakgrunnen i hvert område.

(defvar *nordlys* 0 "Hvor sterkt nordlyset er på Tinden, fra 0 til 100.")

(defun tegn-bakgrunn ()
  (case *område*
    (skog (tegn-natthimmel)
          (tegn-stjerner)
          (tegn-måne 98 24)
          (tegn-fjell 104 2 13)
          (tegn-granskog 112))
    (hule (cls 0))
    (fjell (tegn-natthimmel)
           (tegn-himmeltind)
           (tegn-stjerner)
           (tegn-måne 20 26))
    (tind (tegn-natthimmel)
          (tegn-stjerner)
          (tegn-nordlys *nordlys*)
          (tegn-fjell 132 2 13))))

;;; Banen, tingene og reven.

(defvar *rev-figur* nil "Figuren reven skal tegnes med i en scene, eller NIL for den vanlige.")
(defvar *rev-synlig* t "Usant mens reven er borte etter et fall.")

(defun tegn-rev ()
  (when *rev-synlig*
    (let ((r *rev*))
      (spr (or *rev-figur* (rev-bilde r)) (rev-x r) (rev-y r) :flip-x (< (rev-vendt r) 0)))))

(defun tegn-banen ()
  "Rutene som er på skjermen. Bare ruter med flagg 7 tegnes."
  (let* ((rx (max (floor *kamera-x* 8) (floor *venstre* 8)))
         (ry (max (floor *kamera-y* 8) (floor *topp* 8)))
         (bredde (min 17 (- (floor *høyre* 8) rx)))
         (høyde (min 17 (- (floor *bunn* 8) ry))))
    (tilemap :cx rx :cy ry :x (* 8 rx) :y (* 8 ry) :w bredde :h høyde :layer 128)))

(defun ristet (x fase)
  "X flyttet litt hit eller dit mens skjermen rister."
  (if (> *rist* 0) (+ x (sving (+ fase (* 90 (frame-count))) 1)) x))

(defun tegn-fyll ()
  "Fjellet inni bakken: brede rektangler i stedet for én figur per rute.
Se LAG-FYLL i verden.lisp."
  (let ((første (max 0 (floor (- *kamera-y* *topp*) 8)))
        (siste (min (- (length *fyll*) 1) (floor (- (+ *kamera-y* 127) *topp*) 8))))
    (do ((rad første (+ rad 1)))
        ((> rad siste))
      (let ((y (+ *topp* (* 8 rad))))
        (dolist (bit (aref *fyll* rad))
          (when (and (<= (first bit) (+ *kamera-x* 127)) (>= (second bit) *kamera-x*))
            (rectfill (first bit) y (second bit) (+ y 7) (third bit))))))))

(defun tegn-verden ()
  (camera (ristet *kamera-x* 0) (ristet *kamera-y* 64))
  (tegn-fyll)
  (tegn-banen)
  (tegn-ting)
  (tegn-rev)
  (tegn-partikler)
  (camera))

;;; Mørket i hula. Hula tegnes som vanlig. Så legges mørket over som
;;; svarte streker på annenhver linje, med et rundt hull der reven lyser.
;;; Når trollet har gitt fra seg flammen sin, lyser den opp hele hula.

(defun tegn-hulevegg ()
  "Veggen innerst i hula: brede søyler ovenfra og nedenfra."
  (rectfill 0 0 127 127 0)
  (let ((start (floor *kamera-x* 12)))
    (dotimes (i 32)
      (let ((høyde (aref *fjell* (mod (* 4 (+ i start)) 256)))
            (x (* 4 i)))
        (rectfill x 0 (+ x 3) (floor høyde 2) 1)
        (rectfill x (- 127 (floor høyde 3)) (+ x 3) 127 1)))))

(defun lysradius ()
  "Hvor langt reven lyser. Lyset blafrer litt."
  (+ 34 (sving (* 9 (frame-count)) 1)))

(defun tegn-mørke (x y radius)
  "Svarte streker på annenhver linje, unntatt i en sirkel rundt X, Y.
På hver linje regner ISQRT ut hvor bred sirkelen er akkurat der."
  (do ((linje (mod *kamera-y* 2) (+ linje 2)))
      ((> linje 127))
    (let ((dy (abs (- linje y))))
      (cond ((>= dy radius) (line 0 linje 127 linje 0))
            (t (let ((halv (isqrt (- (* radius radius) (* dy dy)))))
                 (line 0 linje (- x halv) linje 0)
                 (line (+ x halv) linje 127 linje 0)))))))

(defun tegn-hule ()
  (tegn-hulevegg)
  (tegn-verden)
  (unless *kan-luftsprang*
    (tegn-mørke (- (+ (rev-x *rev*) 4) *kamera-x*)
                (- (+ (rev-y *rev*) 4) *kamera-y*)
                (lysradius))))

;;; Tallene øverst.

(defun tegn-liten-flamme (x farge har)
  (let ((f (if har farge 5)))
    (line x 3 x 6 f)
    (line (- x 1) 4 (- x 1) 6 f)
    (line (+ x 1) 5 (+ x 1) 6 f)
    (when har (pset x 5 7))))

(defun tegn-oversikt ()
  "Gnistene og flammene reven har."
  (spr 14 1 1)
  (skyggetekst (to-sifre *gnister*) 9 2 7)
  (tegn-liten-flamme 112 11 *kan-ildsprang*)
  (tegn-liten-flamme 117 14 *kan-luftsprang*)
  (tegn-liten-flamme 122 13 *fritt-ildsprang*))

;;; Store bokstaver til tittelen. Hver bokstav er sju rader med fem tegn,
;;; og hvert tegn som ikke er punktum blir en liten firkant.

(defparameter *store-bokstaver*
  '((#\R "####." "#...#" "#...#" "####." "#.#.." "#..#." "#...#")
    (#\E "#####" "#...." "#...." "####." "#...." "#...." "#####")
    (#\V "#...#" "#...#" "#...#" "#...#" ".#.#." ".#.#." "..#..")
    (#\I "#####" "..#.." "..#.." "..#.." "..#.." "..#.." "#####")
    (#\L "#...." "#...." "#...." "#...." "#...." "#...." "#####")
    (#\D "####." "#...#" "#...#" "#...#" "#...#" "#...#" "####.")
    (#\S "#####" "#...." "#...." "#####" "....#" "....#" "#####")
    (#\U "#...#" "#...#" "#...#" "#...#" "#...#" "#...#" "#####")
    (#\T "#####" "..#.." "..#.." "..#.." "..#.." "..#.." "..#.."))
  "Bokstavene vi trenger, som ruter.")

(defun rekker-i-rad (tekst rad)
  "Rekkene av fylte ruter i RAD av bokstavene i TEKST, som lister
(KOLONNE RAD BREDDE). Kolonnene telles bortover hele teksten, seks for
hver bokstav."
  (let ((rekker '())
        (start nil))
    (dotimes (i (length tekst))
      (let ((ruter (nth (+ rad 1) (assoc (char tekst i) *store-bokstaver*))))
        (dotimes (kolonne 6)
          (let ((her (+ kolonne (* 6 i))))
            (cond ((and (< kolonne 5) (char= #\# (char ruter kolonne)))
                   (unless start (setf start her)))
                  (start
                   (push (list start rad (- her start)) rekker)
                   (setf start nil)))))))
    rekker))

(defvar *rekker* '() "Rekkene i tekstene som er tegnet, så de bare regnes ut én gang.")

(defun store-rekker (tekst)
  "Alle rekkene i TEKST. Første gang regnes de ut; siden huskes de."
  (let ((kjent (assoc tekst *rekker* :test #'string=)))
    (unless kjent
      (setf kjent (cons tekst (mapcan (lambda (rad) (rekker-i-rad tekst rad)) '(0 1 2 3 4 5 6))))
      (push kjent *rekker*))
    (rest kjent)))

(defun tegn-stor-tekst (tekst y størrelse farger)
  "Skriv TEKST med store bokstaver midt på skjermen: først et mørkt omriss
(hver rekke ett punkt større til alle kanter), så rekkene i farger."
  (let ((x0 (- 64 (floor (* størrelse (- (* 6 (length tekst)) 1)) 2)))
        (rekker (store-rekker tekst)))
    (dolist (rekke rekker)
      (let ((x (+ x0 (* størrelse (first rekke))))
            (y1 (+ y (* størrelse (second rekke)))))
        (rectfill (- x 1) (- y1 1) (+ x (* størrelse (third rekke))) (+ y1 størrelse 1) 1)))
    (dolist (rekke rekker)
      (let ((x (+ x0 (* størrelse (first rekke))))
            (y1 (+ y (* størrelse (second rekke)))))
        (rectfill x y1 (+ x (* størrelse (third rekke)) -1) (+ y1 størrelse -1)
                  (nth (second rekke) farger))))))

;;; Tittelbildet.

(defun ildfarger ()
  "Fargene nedover bokstavene i tittelen. De flytter seg sakte, som flammer."
  (let ((farger '(7 10 10 9 9 8 8 9 10))
        (start (mod (floor (frame-count) 6) 3)))
    (subseq farger start (+ start 7))))

(defun tegn-snøhaug ()
  "Haugen reven sitter på i tittelbildet, med en blå skygge i kanten."
  (circfill 32 198 92 7)
  (circ 32 198 92 13)
  (circ 32 198 93 13)
  (circfill 124 192 70 6)
  (circ 124 192 70 13))

(defun tegn-tittelbakgrunn (styrke)
  (tegn-natthimmel)
  (tegn-stjerner)
  (tegn-nordlys styrke)
  (tegn-fjell 140 2 13))

(defun tegn-tittel ()
  (tegn-tittelbakgrunn 100)
  (tegn-snøhaug)
  (sspr 80 0 8 8 34 91 :dw 16 :dh 16)
  (tegn-stor-tekst "REVEILD" 8 3 (ildfarger))
  (midtstilt-skygge "et eventyr om nordlyset" 33 7 0)
  (when (< (mod (frame-count) 30) 20)
    (midtstilt-skygge "Trykk Z" 112 10)))

(defun tegn-rekord (beste)
  "Det beste resultatet hittil, hvis det er noe: BESTE er (GNISTER BILDER)."
  (when beste
    (midtstilt-skygge (format nil "Beste: ~D gnister på ~A" (first beste) (klokke (second beste)))
                      41 6 0)))
