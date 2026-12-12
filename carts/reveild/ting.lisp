(in-package #:cart.reveild)

;;; TING: alt som står i banen og gjør noe: gnister, varder, istapper,
;;; mørkekryp, greiner som svikter, flammene og dem du møter.
;;;
;;; Hver ting lages av et merke i kartet (se verden.lisp). OPPDATER-TING
;;; lar hver ting gjøre sitt i hvert bilde, og TEGN-TING tegner dem.

(defstruct ting
  slag                        ; hva det er: GNIST, VARDE, ISTAPP ...
  x y                         ; øverste venstre hjørne, i punkter
  merke                       ; merket i kartet den kom fra
  (tilstand 'venter)
  (teller 0)
  (fart 0)
  (rest 0)
  (borte nil))                ; sant når den ikke skal være med lenger

(defvar *ting* '() "Tingene i området reven er i.")
(defvar *tatt* '() "Merkene til gnistene og flammene som er tatt.")
(defvar *tente* '() "Merkene til vardene som er tent.")
(defvar *snakket* '() "Dem reven har snakket med.")
(defvar *gnister* 0 "Hvor mange gnister reven har samlet.")
(defvar *gnist-rekke* 0 "Hvor mange gnister som er tatt rett etter hverandre.")
(defvar *gnist-klokke* 0 "Bilder til rekken av gnister er brutt.")

(defun lag-ting ()
  "Lag tingene i området på nytt fra merkene. Gnister og flammer som er
tatt, kommer ikke tilbake."
  (setf *ting* '())
  (dolist (merke *merker*)
    (when (and (merke-i-område-p merke)
               (not (eq 'start (first merke)))
               (not (member merke *tatt*)))
      (push (make-ting :slag (first merke) :merke merke
                       :x (* 8 (second merke)) :y (* 8 (third merke)))
            *ting*))))

(defun rører-p (ting dx dy bredde høyde)
  "Sant hvis reven rører rektangelet som begynner DX, DY fra tingens
hjørne og er BREDDE ganger HØYDE punkter."
  (let ((x (+ (ting-x ting) dx))
        (y (+ (ting-y ting) dy))
        (r *rev*))
    (and (< (+ (rev-x r) 1) (+ x bredde)) (> (+ (rev-x r) 7) x)
         (< (+ (rev-y r) 1) (+ y høyde)) (> (+ (rev-y r) 8) y))))

;;; Gnister.

(defun gnistlyd ()
  "Hver gnist i en rekke klinger litt lysere enn den før."
  (setf *gnist-rekke* (if (> *gnist-klokke* 0) (min 3 (+ *gnist-rekke* 1)) 1)
        *gnist-klokke* 40)
  (nth (- *gnist-rekke* 1) '(gnist-1 gnist-2 gnist-3)))

(defun oppdater-gnist (ting)
  (when (rører-p ting 1 1 6 6)
    (push (ting-merke ting) *tatt*)
    (setf (ting-borte ting) t)
    (incf *gnister*)
    (sprut (+ (ting-x ting) 4) (+ (ting-y ting) 4) 8 '(10 10 7 9) :fart 20 :tyngde 0)
    (sfx (gnistlyd))))

;;; Varder: der reven begynner igjen etter et fall.

(defun tent-p (ting)
  (member (ting-merke ting) *tente*))

(defun oppdater-varde (ting)
  (when (and (not (tent-p ting)) (rører-p ting 0 0 8 8))
    (push (ting-merke ting) *tente*)
    (sprut (+ (ting-x ting) 4) (ting-y ting) 14 '(10 9 7) :fart 18 :opp 16)
    (sfx 'varde)
    (meld 'varde (ting-x ting) (ting-y ting))))

;;; Istapper: henger i ro til reven går under, rister litt og faller.

(defun under-istapp-p (ting)
  (let ((r *rev*))
    (and (< (abs (- (+ (rev-x r) 4) (+ (ting-x ting) 4))) 11)
         (> (rev-y r) (ting-y ting))
         (< (- (rev-y r) (ting-y ting)) 72))))

(defun istapp-faller (ting)
  (setf (ting-fart ting) (min 64 (+ (ting-fart ting) 5)))
  (multiple-value-bind (steg rest) (truncate (+ (ting-rest ting) (ting-fart ting)) 16)
    (setf (ting-rest ting) rest)
    (incf (ting-y ting) steg))
  (when (or (fast-p (+ (ting-x ting) 4) (+ (ting-y ting) 7))
            (> (ting-y ting) *bunn*))
    (sprut (+ (ting-x ting) 4) (+ (ting-y ting) 6) 6 '(7 12 6) :fart 16)
    (sfx 'knus)
    (setf (ting-tilstand ting) 'knust (ting-teller ting) 50)))

(defun istapp-tilbake (ting)
  (setf (ting-y ting) (* 8 (third (ting-merke ting)))
        (ting-fart ting) 0 (ting-rest ting) 0
        (ting-tilstand ting) 'venter))

(defun oppdater-istapp (ting)
  (case (ting-tilstand ting)
    (venter (when (under-istapp-p ting)
              (setf (ting-tilstand ting) 'rister (ting-teller ting) 9)))
    (rister (when (= 0 (decf (ting-teller ting)))
              (setf (ting-tilstand ting) 'faller)))
    (faller (istapp-faller ting))
    (knust (when (= 0 (decf (ting-teller ting)))
             (istapp-tilbake ting))))
  (when (and (not (eq 'knust (ting-tilstand ting))) (rører-p ting 2 1 4 6))
    (meld 'død)))

;;; Mørkekryp: tasser fram og tilbake. Et ildsprang jager dem.

(defun kryp-snur-p (ting)
  "Sant hvis krypet har en vegg foran seg eller ingen grunn å gå på."
  (let ((foran (+ (ting-x ting) (if (> (ting-fart ting) 0) 8 -1))))
    (or (fast-p foran (+ (ting-y ting) 4))
        (not (or (fast-p foran (+ (ting-y ting) 9))
                 (rute-har-p foran (+ (ting-y ting) 9) 1))))))

(defun oppdater-kryp (ting)
  (when (= 0 (ting-fart ting)) (setf (ting-fart ting) -6))
  (when (kryp-snur-p ting)
    (setf (ting-fart ting) (- (ting-fart ting)) (ting-rest ting) 0))
  (multiple-value-bind (steg rest) (truncate (+ (ting-rest ting) (ting-fart ting)) 16)
    (setf (ting-rest ting) rest)
    (incf (ting-x ting) steg))
  (when (rører-p ting 1 2 6 6)
    (cond ((> (rev-sprang-tid *rev*) 0)
           (setf (ting-borte ting) t)
           (sprut (+ (ting-x ting) 4) (+ (ting-y ting) 4) 12 '(2 2 13 10) :fart 26)
           (sfx 'knus)
           (setf (rev-ildsprang *rev*) 1)
           (meld 'rist 3))
          (t (meld 'død)))))

;;; Greiner som svikter og sender reven til værs.

(defun oppdater-fjær (ting)
  (when (> (ting-teller ting) 0) (decf (ting-teller ting)))
  (when (and (>= (rev-fart-y *rev*) 0) (rører-p ting 0 4 8 4))
    (let ((r *rev*))
      (setf (rev-fart-y r) (- *fjærfart*) (rev-rest-y r) 0
            (rev-hopper r) nil (rev-sprang-tid r) 0)
      (setf (rev-luftsprang r) (if *kan-luftsprang* 1 0)
            (rev-ildsprang r) (if *kan-ildsprang* 1 0)))
    (setf (ting-teller ting) 8)
    (sprut (+ (ting-x ting) 4) (+ (ting-y ting) 4) 5 '(7 6 11) :fart 14 :opp 10)
    (sfx 'fjær)))

;;; Flammene og utgangen.

(defun flamme-fri-p ()
  "Trollet gir ikke fra seg flammen før reven har snakket med det."
  (or (not (eq *område* 'hule)) (member 'troll *snakket*)))

(defun oppdater-flamme (ting)
  (when (and (flamme-fri-p) (rører-p ting 3 3 10 12))
    (push (ting-merke ting) *tatt*)
    (setf (ting-borte ting) t)
    (meld 'flamme (+ (ting-x ting) 8) (+ (ting-y ting) 8))))

(defun oppdater-utgang (ting)
  (when (rører-p ting 0 -8 8 16)
    (meld 'utgang)))

;;; Dem du møter. Første gang begynner de å snakke selv; siden kan du
;;; snakke med dem igjen med pil opp.

(defparameter *figurstørrelse*
  '((bestemor 16 16) (ugle 8 8) (hare 8 8) (rein 16 16) (troll 24 24))
  "Hvor mange punkter bred og høy hver av dem er.")

(defun figur-nær-p (ting)
  (let ((mål (rest (assoc (ting-slag ting) *figurstørrelse*))))
    (rører-p ting -10 (- (second mål) 16) (+ (first mål) 20) 20)))

(defun oppdater-figur (ting)
  (let ((slag (ting-slag ting)))
    (setf (ting-tilstand ting) 'venter)
    (when (and (figur-nær-p ting) (rev-på-bakken *rev*))
      (cond ((not (member slag *snakket*))
             (push slag *snakket*)
             (meld 'samtale slag))
            (t (setf (ting-tilstand ting) 'kan-snakke)
               (when *opp-ny*
                 (meld 'samtale (list slag 'igjen))))))))

;;; Alle sammen.

(defun på-skjermen-p (ting)
  "Sant hvis tingen er på skjermen eller like utenfor."
  (and (< (abs (- (ting-x ting) (rev-x *rev*))) 150)
       (< (abs (- (ting-y ting) (rev-y *rev*))) 150)))

(defun oppdater-en-ting (ting)
  (case (ting-slag ting)
    (gnist (oppdater-gnist ting))
    (varde (oppdater-varde ting))
    (istapp (oppdater-istapp ting))
    (kryp (oppdater-kryp ting))
    (fjær (oppdater-fjær ting))
    (flamme (oppdater-flamme ting))
    (utgang (oppdater-utgang ting))
    (t (oppdater-figur ting))))

(defun oppdater-ting ()
  (when (> *gnist-klokke* 0) (decf *gnist-klokke*))
  (dolist (ting *ting*)
    (when (på-skjermen-p ting)
      (oppdater-en-ting ting)))
  (setf *ting* (delete-if #'ting-borte *ting*)))

;;; Snø som raser. Ruter med flagg 5 tåler reven bare en liten stund.
;;; Hvert ras er en liste (RUTE-X RUTE-Y TELLER).

(defvar *ras* '() "Rutene som holder på å rase, eller er rast og skal komme igjen.")

(defun start-ras (rx ry)
  (unless (find-if (lambda (ras) (and (= rx (first ras)) (= ry (second ras)))) *ras*)
    (push (list rx ry 0) *ras*)
    (endre-rute rx ry 30)))

(defun sjekk-ras ()
  "Start et ras under reven hvis hun står på skjør snø."
  (let ((r *rev*))
    (when (rev-på-bakken r)
      (dolist (dx '(1 6))
        (let ((x (+ (rev-x r) dx)) (y (+ (rev-y r) 8)))
          (when (rute-har-p x y 5)
            (start-ras (floor x 8) (floor y 8))))))))

(defun rev-i-rute-p (rx ry)
  (let ((r *rev*))
    (and (< (rev-x r) (+ 8 (* 8 rx))) (> (+ (rev-x r) 8) (* 8 rx))
         (< (rev-y r) (+ 8 (* 8 ry))) (> (+ (rev-y r) 8) (* 8 ry)))))

(defun oppdater-ett-ras (ras)
  "Tell opp. Etter 12 bilder raser snøen; etter 100 legger den seg igjen."
  (let ((rx (first ras)) (ry (second ras)))
    (incf (third ras))
    (cond ((= 12 (third ras))
           (mset rx ry 0)
           (sprut (+ 4 (* 8 rx)) (+ 2 (* 8 ry)) 6 '(7 6 6) :fart 10 :tyngde 3))
          ((and (>= (third ras) 100) (not (rev-i-rute-p rx ry)))
           (mset rx ry 29)
           (setf (third ras) -1)))))

(defun oppdater-ras ()
  (sjekk-ras)
  (dolist (ras *ras*)
    (oppdater-ett-ras ras))
  (setf *ras* (delete-if (lambda (ras) (< (third ras) 0)) *ras*)))

;;; Tegning.

(defun tegn-flamme (x y farge)
  "Den store flammen i X, Y, i fargen FARGE med en lys kjerne."
  (let ((figur (if (< (mod (frame-count) 12) 6) 120 122)))
    (mal-som 7 farge)
    (spr figur x y :w 2 :h 2)
    (mal-som 7 7)
    (circfill (+ x 7) (+ y 11) 2 7)))

(defun flammefarge (&optional (område *område*))
  (case område (skog 11) (hule 14) (t 13)))

(defun tegn-figur (ting)
  (let ((x (ting-x ting)) (y (ting-y ting))
        (snu (< (rev-x *rev*) (ting-x ting))))
    (case (ting-slag ting)
      (bestemor (spr 112 x y :w 2 :h 2 :flip-x snu))
      (ugle (spr (if (< (mod (frame-count) 90) 6) 17 16) x y))
      (hare (spr (if (< (mod (frame-count) 40) 20) 18 19) x y :flip-x snu))
      (rein (spr 130 x y :w 2 :h 2 :flip-x snu))
      (troll (spr 141 x (+ y (if (< (mod (frame-count) 60) 30) 0 1)) :w 3 :h 3)))
    (when (eq 'kan-snakke (ting-tilstand ting))
      (skyggetekst "^" (+ x 2) (- y 8 (mod (floor (frame-count) 8) 2)) 10))))

(defun tegn-en-ting (ting)
  (let ((x (ting-x ting)) (y (ting-y ting)))
    (case (ting-slag ting)
      (gnist (spr (nth (mod (floor (+ (frame-count) x) 5) 4) '(12 14 13 14))
                  x (+ y (sving (+ (* 6 (frame-count)) (* 9 x)) 1))))
      (varde (spr (cond ((not (tent-p ting)) 25)
                        ((< (mod (frame-count) 8) 4) 26)
                        (t 27))
                  x y))
      (istapp (unless (eq 'knust (ting-tilstand ting))
                (spr 22 (+ x (if (eq 'rister (ting-tilstand ting)) (- (mod (frame-count) 3) 1) 0)) y)))
      (kryp (spr (if (< (mod (frame-count) 16) 8) 20 21) x y :flip-x (> (ting-fart ting) 0)))
      (fjær (spr (if (> (ting-teller ting) 0) 24 23) x y))
      (flamme (tegn-flamme x (+ y (sving (* 5 (frame-count)) 1)) (flammefarge)))
      (utgang nil)
      (t (tegn-figur ting)))))

(defun tegn-ting ()
  (dolist (ting *ting*)
    (when (på-skjermen-p ting)
      (tegn-en-ting ting))))
