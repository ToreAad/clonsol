(in-package #:cart.reveild)

;;; VERDEN: områdene i kartet, hva rutene er laget av, og tingene som
;;; står i dem.
;;;
;;; Hele spillet ligger i ett kart (F4). Hvert område er et rektangel av
;;; ruter. Figurene har flagg (F3) som sier hva en rute gjør:
;;;
;;;   flagg 0  fast grunn          flagg 4  kan knuses med ildsprang
;;;   flagg 1  bru og sky: fast    flagg 5  skjør: raser når du står på den
;;;            bare ovenfra        flagg 7  tegnes som en del av banen
;;;   flagg 2  farlig (pigger)
;;;   flagg 3  glatt (is)
;;;
;;; Ruter uten flagg 7 tegnes ikke av TILEMAP. De er merker: der står det
;;; en gnist, en varde, en istapp eller en av dem du møter. Slik kan du
;;; flytte på alt i karteditoren uten å endre koden.

(defparameter *områder*
  '((skog :navn "Bjørkeskogen" :x 0 :y 0 :bredde 64 :høyde 16 :sang skog :neste hule)
    (hule :navn "Trollhula" :x 64 :y 0 :bredde 64 :høyde 32 :sang hule :neste fjell)
    (fjell :navn "Himmeltind" :x 0 :y 16 :bredde 24 :høyde 48 :sang fjell :neste tind)
    (tind :navn "Tinden" :x 24 :y 48 :bredde 64 :høyde 16 :sang nordlys :neste nil))
  "Områdene: navnet, og så hvor i kartet de ligger (i ruter) og hva som hører til.")

(defvar *område* 'skog "Navnet på området reven er i.")
(defvar *venstre* 0 "Venstre kant av området, i punkter.")
(defvar *høyre* 512 "Høyre kant av området, i punkter.")
(defvar *topp* 0 "Øverste kant av området, i punkter.")
(defvar *bunn* 128 "Nederste kant av området, i punkter.")

(defun om-området (egenskap &optional (område *område*))
  "Slå opp EGENSKAP for et område, for eksempel (om-området :navn)."
  (getf (rest (assoc område *områder*)) egenskap))

(defun sett-område (navn)
  "Gjør NAVN til området reven er i, og regn ut kantene."
  (setf *område* navn
        *venstre* (* 8 (om-området :x))
        *topp* (* 8 (om-området :y))
        *høyre* (+ *venstre* (* 8 (om-området :bredde)))
        *bunn* (+ *topp* (* 8 (om-området :høyde))))
  (lag-fyll))

;;; Fyll. De fleste rutene i en bane er fjell uten noe oppå: figur 32
;;; (stein) og 48 (hulestein), som er ensfarget. De har ikke flagg 7, så
;;; TILEMAP hopper over dem. I stedet finner vi én gang, når reven kommer
;;; til et område, hvor de ligger på rekke, og tegner hver rekke som ett
;;; rektangel. Ett rektangel er mye raskere å tegne enn mange figurer, og
;;; det merkes når spillet går som nettside.

(defvar *fyll* (make-array 0)
  "For hver rad med ruter i området: rekkene med fyll, som lister
(X0 X1 FARGE) i punkter.")

(defun fyllfarge (figur)
  "Fargen en rute med fyll tegnes i, eller NIL for alle andre figurer."
  (case figur (32 5) (48 2)))

(defun fyll-i-rad (ry)
  "Rekkene med fyll i kartrad RY, fra venstre mot høyre i området."
  (let ((rekker '())
        (start nil)
        (farge nil)
        (rx0 (om-området :x))
        (bredde (om-området :bredde)))
    (dotimes (i (+ bredde 1))
      (let ((ny (and (< i bredde) (fyllfarge (mget (+ rx0 i) ry)))))
        (unless (eql ny farge)
          (when farge
            (push (list (* 8 (+ rx0 start)) (- (* 8 (+ rx0 i)) 1) farge) rekker))
          (setf start i farge ny))))
    rekker))

(defun lag-fyll ()
  "Finn fyllet i området reven er i."
  (let ((høyde (om-området :høyde)))
    (setf *fyll* (make-array høyde))
    (dotimes (i høyde)
      (setf (aref *fyll* i) (fyll-i-rad (+ (om-området :y) i))))))

;;; Rutene.

(defun rute (x y)
  "Figuren i kartet der punktet X, Y er."
  (mget (floor x 8) (floor y 8)))

(defun inne-p (x y)
  "Sant hvis punktet X, Y er inne i området."
  (and (>= x *venstre*) (< x *høyre*) (>= y *topp*) (< y *bunn*)))

(defun fast-p (x y)
  "Sant hvis punktet X, Y er inne i fast grunn. Kantene til venstre og
høyre er vegger; over og under området er det luft."
  (cond ((or (< x *venstre*) (>= x *høyre*)) t)
        ((or (< y *topp*) (>= y *bunn*)) nil)
        (t (fget (rute x y) 0))))

(defun rute-har-p (x y flagg)
  "Sant hvis ruten i punktet X, Y er i området og har FLAGG."
  (and (inne-p x y) (fget (rute x y) flagg)))

(defun farlig-p (x y)
  "Sant hvis punktet X, Y treffer selve piggene i en farlig rute. SGET
ser i figurarket om akkurat det punktet i figuren er tegnet."
  (and (rute-har-p x y 2)
       (let ((n (rute x y)))
         (/= 0 (sget (+ (* 8 (mod n 16)) (mod x 8))
                     (+ (* 8 (floor n 16)) (mod y 8)))))))

;;; Endringer i kartet. Is som knuses og snø som raser blir tatt bort med
;;; MSET. Vi husker hva som sto der, så alt kan settes tilbake.

(defvar *endret* '() "Rutene spillet har endret, som lister (X Y FIGUR-FØR).")

(defun endre-rute (rx ry figur)
  "Legg FIGUR i rute RX, RY, og husk hva som sto der."
  (unless (find-if (lambda (e) (and (= rx (first e)) (= ry (second e)))) *endret*)
    (push (list rx ry (mget rx ry)) *endret*))
  (mset rx ry figur))

(defun tilbakestill-kartet ()
  "Sett alle endrede ruter tilbake til det de var."
  (dolist (e *endret*)
    (mset (first e) (second e) (third e)))
  (setf *endret* '()))

;;; Merkene: hvilke figurer i kartet som er ting, og hvor de står.

(defparameter *merkefigurer*
  '((12 gnist) (25 varde) (22 istapp) (20 kryp) (23 fjær)
    (16 ugle) (18 hare) (112 bestemor) (130 rein) (141 troll)
    (120 flamme) (224 start) (225 utgang) (166 utgang) (167 utgang))
  "Figurnummer og hva slags ting som står der.")

(defvar *merker* '() "Alle merkene i kartet, som lister (SLAG RUTE-X RUTE-Y).")

(defun les-merker ()
  "Gå gjennom hele kartet og finn merkene."
  (let ((funnet '()))
    (dotimes (ry 64)
      (dotimes (rx 128)
        (let ((slag (second (assoc (mget rx ry) *merkefigurer*))))
          (when slag
            (push (list slag rx ry) funnet)))))
    (setf *merker* (nreverse funnet))))

(defun merke-i-område-p (merke &optional (område *område*))
  (let ((rx (second merke))
        (ry (third merke))
        (x (om-området :x område))
        (y (om-området :y område)))
    (and (>= rx x) (< rx (+ x (om-området :bredde område)))
         (>= ry y) (< ry (+ y (om-området :høyde område))))))

(defun finn-merke (slag &optional (område *område*))
  "Det første merket av SLAG i området, eller NIL."
  (find-if (lambda (merke) (and (eq slag (first merke)) (merke-i-område-p merke område)))
           *merker*))

(defun tell-merker (slag)
  (count slag *merker* :key #'first))
