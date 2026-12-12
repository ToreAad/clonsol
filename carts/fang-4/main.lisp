(in-package #:cart.fang-4)

;;; Fang!, steg 4 av 5: Mange ting.
;;;
;;; Nå faller det mange ting samtidig, og noen er bomber. Hver ting er en
;;; liste (SLAGS X Y), for eksempel (EPLE 30 12), og alle tingene som faller,
;;; står i en liste. For hvert bilde lager vi nye lister av de gamle med
;;; MAPCAR, REMOVE-IF og REMOVE-IF-NOT, slik kapittel 6 og 7 i boka viser.
;;; LET er fra kapittel 5.
;;;
;;; Fanger du et eple, får du et poeng. Fanger du en bombe, er spillet slutt,
;;; og slipper du tre epler, også.
;;;
;;; MOD er en tallfunksjon fra Common Lisp som boka ikke bruker: (mod 130 128)
;;; er 2, det som blir til overs når du tar bort så mange hele 128 du kan.

(defvar *kurv-x* 60)
(defvar *ting* '())
(defvar *poeng* 0)
(defvar *bom* 0)

(defun init ()
  (setf *kurv-x* 60)
  (setf *ting* '())
  (setf *poeng* 0)
  (setf *bom* 0))

;;; En ting er en liste med tre deler.

(defun slags (ting) (first ting))
(defun ting-x (ting) (second ting))
(defun ting-y (ting) (third ting))

(defun ny-ting ()
  "Et eple, eller av og til en bombe, øverst et tilfeldig sted."
  (list (if (< (random 10) 2) 'bombe 'eple)
        (random 120)
        -8))

(defun fall (ting)
  "TING ett punkt lenger ned: en ny liste."
  (list (slags ting) (ting-x ting) (+ (ting-y ting) 1)))

(defun fanget (ting)
  (and (> (ting-y ting) 104)
       (< (ting-y ting) 116)
       (< (abs (- (ting-x ting) *kurv-x*)) 7)))

(defun borte (ting)
  (> (ting-y ting) 128))

(defun eple-p (ting)
  (eq (slags ting) 'eple))

(defun flytt-kurv ()
  (cond ((btn :left) (setf *kurv-x* (- *kurv-x* 2)))
        ((btn :right) (setf *kurv-x* (+ *kurv-x* 2))))
  (setf *kurv-x* (max 0 (min 120 *kurv-x*))))

(defun flytt-ting ()
  (if (= (mod (frame-count) 40) 0)
      (setf *ting* (cons (ny-ting) *ting*)))
  (setf *ting* (mapcar #'fall *ting*))
  (let ((tatt (remove-if-not #'fanget *ting*))
        (falt (remove-if-not #'borte *ting*)))
    (setf *poeng* (+ *poeng* (length (remove-if-not #'eple-p tatt))))
    (setf *bom* (+ *bom* (length (remove-if-not #'eple-p falt))))
    (if (remove-if #'eple-p tatt)
        (setf *bom* 3))
    (setf *ting* (remove-if #'borte (remove-if #'fanget *ting*)))))

(defun slutt () (>= *bom* 3))

(defun update ()
  (cond ((slutt) (if (btnp :a) (init)))
        (t (flytt-kurv)
           (flytt-ting))))

(defun tegn-ting (ting)
  (spr (if (eple-p ting) 2 3) (ting-x ting) (ting-y ting)))

(defun draw ()
  (cls 12)
  (rectfill 0 120 127 127 3)
  (mapcar #'tegn-ting *ting*)
  (spr 1 *kurv-x* 112)
  (text "Poeng:" 2 2 7)
  (text *poeng* 30 2 7)
  (text "Bom:" 90 2 8)
  (text *bom* 110 2 8)
  (if (slutt)
      (text "Slutt! Z: spill igjen" 22 60 1)))

;;; Prøv selv:
;;; - Skriv *ting* i konsollen mens spillet går, eller (sdraw *ting*).
;;; - Lag en tredje slags ting, en STJERNE som gir fem poeng. Tegn den som
;;;   figur 4 i figureditoren.
;;; - Bruk (dtrace fanget) i konsollen og se hvordan FANGET blir kalt.
