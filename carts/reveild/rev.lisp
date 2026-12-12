(in-package #:cart.reveild)

;;; REVEN: hvordan Gnist løper, hopper og spretter av gårde.
;;;
;;; Stedet (X og Y) er hele punkter. Farten måles i sekstendels punkter
;;; per bilde: farten 24 er halvannet punkt i hvert bilde. Det som ikke
;;; blir et helt punkt, spares i REST-X og REST-Y til neste bilde. Reven
;;; flyttes ett punkt om gangen og stopper i det punktet før hun ville
;;; stått inne i en vegg. Slik kan hun aldri gå gjennom noe.

(defstruct rev
  (x 0) (y 0)                 ; øverste venstre hjørne av figuren
  (rest-x 0) (rest-y 0)
  (fart-x 0) (fart-y 0)
  (vendt 1)                   ; 1 mot høyre, -1 mot venstre
  (på-bakken nil)
  (nåde 0)                    ; bilder hun ennå kan hoppe etter å ha gått utfor en kant
  (hoppønske 0)               ; bilder et trykk på Z huskes før hun lander
  (hopper nil)                ; sant på vei opp i et hopp
  (luftsprang 0)              ; hopp hun har igjen i lufta
  (ildsprang 0)               ; ildsprang hun har igjen
  (sprang-tid 0)              ; bilder igjen av ildspranget som pågår
  (slipp 0))                  ; bilder hun faller gjennom bruer

(defvar *rev* (make-rev) "Gnist.")

;;; Tallene som bestemmer hvordan reven kjennes å styre. Prøv å endre dem!

(defparameter *løpsfart* 24 "Farten hun løper i.")
(defparameter *bakke-aksel* 6 "Hvor fort hun får opp farten på bakken.")
(defparameter *luft-aksel* 4 "Hvor fort hun kan snu i lufta.")
(defparameter *is-aksel* 1 "Hvor fort hun får opp farten (og bremser) på is.")
(defparameter *tyngde* 5 "Hvor mye fallfarten øker hvert bilde.")
(defparameter *største-fall* 60 "Fortere enn dette faller hun aldri.")
(defparameter *hoppfart* 64 "Farten oppover i et hopp.")
(defparameter *luftsprangfart* 56 "Farten oppover i et luftsprang.")
(defparameter *sprangfart* 56 "Farten i et ildsprang rett fram eller rett opp.")
(defparameter *skrå-sprangfart* 40 "Farten hver vei i et ildsprang på skrå.")
(defparameter *sprang-bilder* 7 "Hvor mange bilder et ildsprang varer.")
(defparameter *fjærfart* 100 "Farten oppover fra en grein som svikter.")

;;; Det hun har lært. Flammene gir henne nye sprang.

(defvar *kan-ildsprang* nil "Sant når hun har den grønne flammen.")
(defvar *kan-luftsprang* nil "Sant når hun har den rosa flammen.")
(defvar *fritt-ildsprang* nil "Sant når hun har den fiolette flammen: ildsprang uten stopp.")
(defvar *vind* 0 "Hvor hardt vinden skyver henne mot høyre akkurat nå (negativt: mot venstre).")

;;; Kollisjon. Reven er litt smalere enn figuren: 6 punkter bred, 7 høy.

(defun krasjer-p (x y)
  "Sant hvis reven, med figuren i X, Y, ville stått inne i fast grunn."
  (or (fast-p (+ x 1) (+ y 1)) (fast-p (+ x 6) (+ y 1))
      (fast-p (+ x 1) (+ y 7)) (fast-p (+ x 6) (+ y 7))))

(defun bru-under-p (x y)
  "Sant hvis føttene akkurat når toppen av en bru eller en sky i X, Y."
  (and (= 0 (mod (+ y 7) 8))
       (or (rute-har-p (+ x 1) (+ y 7) 1) (rute-har-p (+ x 6) (+ y 7) 1))))

(defun stopper-ned-p (r y)
  "Sant hvis noe stopper reven R på vei ned til Y."
  (or (krasjer-p (rev-x r) y)
      (and (= 0 (rev-slipp r)) (bru-under-p (rev-x r) y))))

(defun under-føttene-p (r flagg)
  "Sant hvis ruten under en av føttene har FLAGG."
  (let ((y (+ (rev-y r) 8)))
    (or (rute-har-p (+ (rev-x r) 1) y flagg) (rute-har-p (+ (rev-x r) 6) y flagg))))

;;; Is som knuses.

(defun knus-rute (rx ry)
  "Knus isblokken i rute RX, RY."
  (endre-rute rx ry 0)
  (sprut (+ 4 (* 8 rx)) (+ 4 (* 8 ry)) 10 '(7 12 12 6) :fart 30 :tyngde 3)
  (sfx 'knus)
  (meld 'rist 3))

(defun knus-rundt (x y)
  "Knus isblokkene reven ville truffet med figuren i X, Y."
  (dolist (hjørne '((1 1) (6 1) (1 7) (6 7)))
    (let ((px (+ x (first hjørne)))
          (py (+ y (second hjørne))))
      (when (rute-har-p px py 4)
        (knus-rute (floor px 8) (floor py 8))))))

;;; Flytting, ett punkt om gangen.

(defun hele-steg (rest fart)
  "Legg FART til REST. Svaret er to verdier: hvor mange hele punkter det
ble, og den nye resten."
  (truncate (+ rest fart) 16))

(defun flytt-x (r)
  (multiple-value-bind (steg rest) (hele-steg (rev-rest-x r) (rev-fart-x r))
    (setf (rev-rest-x r) rest)
    (dotimes (i (abs steg))
      (let ((ny (+ (rev-x r) (signum steg))))
        (when (> (rev-sprang-tid r) 0)
          (knus-rundt ny (rev-y r)))
        (when (krasjer-p ny (rev-y r))
          (setf (rev-fart-x r) 0 (rev-rest-x r) 0)
          (return))
        (setf (rev-x r) ny)))))

(defun land (r)
  "Reven R treffer bakken."
  (when (> (rev-fart-y r) 36)
    (støv (rev-x r) (+ (rev-y r) 7))))

(defun smett-forbi (r y)
  "Reven R slo hodet i et hjørne på vei opp til Y. Er det fritt to
punkter til siden, smetter hun forbi. Sant hvis det gikk."
  (dolist (dx '(1 -1 2 -2))
    (unless (krasjer-p (+ (rev-x r) dx) y)
      (incf (rev-x r) dx)
      (return t))))

(defun flytt-opp (r steg)
  (dotimes (i steg)
    (let ((ny (- (rev-y r) 1)))
      (when (> (rev-sprang-tid r) 0)
        (knus-rundt (rev-x r) ny))
      (when (and (krasjer-p (rev-x r) ny) (not (smett-forbi r ny)))
        (setf (rev-fart-y r) 0 (rev-rest-y r) 0)
        (return))
      (setf (rev-y r) ny))))

(defun flytt-ned (r steg)
  (dotimes (i steg)
    (let ((ny (+ (rev-y r) 1)))
      (when (stopper-ned-p r ny)
        (land r)
        (setf (rev-fart-y r) 0 (rev-rest-y r) 0)
        (return))
      (setf (rev-y r) ny))))

(defun flytt-y (r)
  (multiple-value-bind (steg rest) (hele-steg (rev-rest-y r) (rev-fart-y r))
    (setf (rev-rest-y r) rest)
    (if (< steg 0)
        (flytt-opp r (- steg))
        (flytt-ned r steg))))

;;; Bakken, hopp og fall.

(defun fyll-sprang (r)
  "Gi reven sprangene sine tilbake, som når hun lander."
  (setf (rev-luftsprang r) (if *kan-luftsprang* 1 0))
  (when (= 0 (rev-sprang-tid r))
    (setf (rev-ildsprang r) (if *kan-ildsprang* 1 0))))

(defun kjenn-bakken (r)
  "Finn ut om reven står på noe."
  (cond ((and (>= (rev-fart-y r) 0) (stopper-ned-p r (+ (rev-y r) 1)))
         (setf (rev-på-bakken r) t (rev-nåde r) 5)
         (fyll-sprang r))
        (t (setf (rev-på-bakken r) nil)
           (when (> (rev-nåde r) 0) (decf (rev-nåde r))))))

(defun sats (r fart)
  "Send reven oppover med FART."
  (setf (rev-fart-y r) (- fart) (rev-rest-y r) 0
        (rev-hopper r) t (rev-nåde r) 0 (rev-hoppønske r) 0
        (rev-på-bakken r) nil))

(defun prøv-hopp (r)
  "Hopp hvis Z nettopp ble trykket og reven har noe å hoppe fra."
  (when *z-ny* (setf (rev-hoppønske r) 5))
  (when (> (rev-hoppønske r) 0)
    (decf (rev-hoppønske r))
    (cond ((and (btn :down) (rev-på-bakken r) (under-føttene-p r 1)
                (not (krasjer-p (rev-x r) (+ (rev-y r) 1))))
           (setf (rev-slipp r) 8 (rev-hoppønske r) 0))
          ((> (rev-nåde r) 0)
           (sats r *hoppfart*)
           (støv (rev-x r) (+ (rev-y r) 7))
           (sfx 'hopp))
          ((> (rev-luftsprang r) 0)
           (decf (rev-luftsprang r))
           (sats r *luftsprangfart*)
           (ring (+ (rev-x r) 4) (+ (rev-y r) 6) '(14 14 7))
           (sfx 'luftsprang)))))

(defun fall (r)
  "Tyngden drar reven ned. Slipper du Z på vei opp, snur hun fortere:
slik blir et kort trykk et lite hopp og et langt trykk et høyt."
  (unless (rev-på-bakken r)
    (let ((tyngde (if (and (rev-hopper r) (not *z-nede*)) (* 3 *tyngde*) *tyngde*)))
      (setf (rev-fart-y r) (min *største-fall* (+ (rev-fart-y r) tyngde)))))
  (when (>= (rev-fart-y r) 0)
    (setf (rev-hopper r) nil)))

(defun styr (r)
  "Venstre og høyre: farten nærmer seg løpsfarten litt for hvert bilde."
  (let ((retning (retning-x))
        (aksel (cond ((not (rev-på-bakken r)) *luft-aksel*)
                     ((under-føttene-p r 3) *is-aksel*)
                     (t *bakke-aksel*))))
    (unless (= 0 retning) (setf (rev-vendt r) retning))
    (setf (rev-fart-x r) (nærmere (rev-fart-x r) (* retning *løpsfart*) aksel))))

;;; Ildsprang: et kort, raskt sprang rett fram, rett opp eller på skrå.

(defun start-ildsprang (r)
  (let ((dx (retning-x))
        (dy (if (btn :up) -1 0)))
    (when (and (= 0 dx) (= 0 dy)) (setf dx (rev-vendt r)))
    (unless (= 0 dx) (setf (rev-vendt r) dx))
    (let ((fart (if (or (= 0 dx) (= 0 dy)) *sprangfart* *skrå-sprangfart*)))
      (setf (rev-fart-x r) (* dx fart) (rev-fart-y r) (* dy fart)
            (rev-rest-x r) 0 (rev-rest-y r) 0
            (rev-sprang-tid r) *sprang-bilder*
            (rev-hopper r) nil))
    (unless *fritt-ildsprang* (decf (rev-ildsprang r)))
    (sfx 'sprang)
    (meld 'rist 2)))

(defun prøv-ildsprang (r)
  (when (and *x-ny* *kan-ildsprang* (> (rev-ildsprang r) 0) (= 0 (rev-sprang-tid r)))
    (start-ildsprang r)))

(defun fortsett-ildsprang (r)
  "Ett bilde av et ildsprang: full fart, ingen tyngde og en hale av gnister."
  (ny-partikkel (+ (rev-x r) 4 (mellom-tilfeldig -2 2)) (+ (rev-y r) 4 (mellom-tilfeldig -2 2))
                0 0 (+ 6 (tilfeldig 8)) (velg (flammefarger)))
  (decf (rev-sprang-tid r))
  (when (= 0 (rev-sprang-tid r))
    (setf (rev-fart-x r) (mellom (- *løpsfart*) (rev-fart-x r) *løpsfart*)
          (rev-fart-y r) (if (< (rev-fart-y r) 0) -24 0))))

(defun flammefarger ()
  "Fargene på gnistene fra halen: flere jo flere flammer reven har."
  (append '(10 9)
          (if *kan-ildsprang* '(11 11) '())
          (if *kan-luftsprang* '(14 14) '())
          (if *fritt-ildsprang* '(13 13 7) '())))

;;; Farer.

(defun sjekk-farer (r)
  "Si fra hvis reven har falt ut av banen eller truffet noe farlig."
  (let ((x (rev-x r)) (y (rev-y r)))
    (when (or (> y (+ *bunn* 8))
              (farlig-p (+ x 2) (+ y 3)) (farlig-p (+ x 5) (+ y 3))
              (farlig-p (+ x 2) (+ y 7)) (farlig-p (+ x 5) (+ y 7)))
      (meld 'død))))

;;; Ett bilde av reven.

(defun oppdater-rev (r)
  (kjenn-bakken r)
  (when (> (rev-slipp r) 0) (decf (rev-slipp r)))
  (prøv-ildsprang r)
  (cond ((> (rev-sprang-tid r) 0)
         (fortsett-ildsprang r))
        (t (styr r)
           (prøv-hopp r)
           (fall r)))
  (incf (rev-rest-x r) (if (rev-på-bakken r) (floor *vind* 2) *vind*))
  (flytt-x r)
  (flytt-y r)
  (sjekk-farer r))

(defun rev-bilde (r)
  "Hvilken figur som viser reven akkurat nå."
  (cond ((> (rev-sprang-tid r) 0) 9)
        ((not (rev-på-bakken r)) (if (< (rev-fart-y r) 0) 7 8))
        ((> (abs (rev-fart-x r)) 6) (+ 3 (mod (floor (frame-count) 3) 4)))
        (t (+ 1 (mod (floor (frame-count) 24) 2)))))

(defun sett-rev (x y)
  "Sett reven i ro i punktet X, Y."
  (setf *rev* (make-rev :x x :y y))
  (fyll-sprang *rev*))
