(in-package #:cart.fang-5)

;;; Fang!, steg 5 av 5: Et ferdig spill.
;;;
;;; Det siste steget gjør spillet ferdig: en startskjerm, lyder, et nivå som
;;; blir vanskeligere jo flere poeng du har, og en rekord som huskes mens
;;; clonsol er åpent. Nytt her: FORMAT fra kapittel 9, og INCF, WHEN og
;;; UNLESS fra kapittel 10. Lydene lages med DEFSFX: noter som C5 og E5,
;;; med en bølgeform og en effekt (prøv å endre dem, eller se dem i
;;; lydeditoren med F5).
;;;
;;; MOD er en tallfunksjon fra Common Lisp som boka ikke bruker: (mod 130 128)
;;; er 2, det som blir til overs når du tar bort så mange hele 128 du kan.
;;; FLOOR deler og runder ned: (floor 25 10) er 2.

(defvar *kurv-x* 60)
(defvar *ting* '())
(defvar *poeng* 0)
(defvar *bom* 0)
(defvar *rekord* 0)
(defvar *i-gang* nil "Sant mens det spilles, NIL på startskjermen og etter slutt.")

(defun init ()
  (defsfx nam (:speed 3 :wave :pulse) e5 g5)
  (defsfx plopp (:speed 6 :wave :triangle :effect :drop) c3)
  (defsfx pang (:speed 4 :wave :noise :effect :fade-out) c4 c3)
  (setf *kurv-x* 60 *ting* '() *poeng* 0 *bom* 0 *i-gang* nil))

(defun slags (ting) (first ting))
(defun ting-x (ting) (second ting))
(defun ting-y (ting) (third ting))
(defun eple-p (ting) (eq (slags ting) 'eple))

(defun nivå ()
  "Nivå 1 til å begynne med, ett mer for hvert tiende poeng."
  (+ 1 (floor *poeng* 10)))

(defun ny-ting ()
  (list (if (< (random 10) 2) 'bombe 'eple) (random 120) -8))

(defun fall (ting)
  "TING lenger ned, fortere jo høyere nivået er."
  (list (slags ting) (ting-x ting) (+ (ting-y ting) (nivå))))

(defun fanget (ting)
  (and (> (ting-y ting) 104)
       (< (ting-y ting) 116)
       (< (abs (- (ting-x ting) *kurv-x*)) 7)))

(defun borte (ting) (> (ting-y ting) 128))

(defun flytt-kurv ()
  (when (btn :left) (decf *kurv-x* 2))
  (when (btn :right) (incf *kurv-x* 2))
  (setf *kurv-x* (max 0 (min 120 *kurv-x*))))

(defun ny-ting-nå-p ()
  "Sant når det er tid for en ny ting: oftere jo høyere nivået er."
  (= 0 (mod (frame-count) (max 10 (- 40 (* 5 (nivå)))))))

(defun ta-imot (tatt falt)
  "Poeng for eplene som ble TATT, bom for eplene som FALT, og slutt for en bombe."
  (let ((epler (remove-if-not #'eple-p tatt))
        (bomber (remove-if #'eple-p tatt)))
    (when epler (sfx 'nam))
    (incf *poeng* (length epler))
    (let ((sluppet (length (remove-if-not #'eple-p falt))))
      (when (> sluppet 0) (sfx 'plopp))
      (incf *bom* sluppet))
    (when bomber
      (sfx 'pang)
      (setf *bom* 3))))

(defun flytt-ting ()
  (when (ny-ting-nå-p) (push (ny-ting) *ting*))
  (setf *ting* (mapcar #'fall *ting*))
  (ta-imot (remove-if-not #'fanget *ting*) (remove-if-not #'borte *ting*))
  (setf *ting* (remove-if #'borte (remove-if #'fanget *ting*))))

(defun slutt-p () (>= *bom* 3))

(defun start ()
  (setf *ting* '() *poeng* 0 *bom* 0 *i-gang* t))

(defun update ()
  (cond ((not *i-gang*) (when (btnp :a) (start)))
        ((slutt-p) (setf *rekord* (max *rekord* *poeng*))
                   (setf *i-gang* nil))
        (t (flytt-kurv)
           (flytt-ting))))

(defun tegn-ting (ting)
  (spr (if (eple-p ting) 2 3) (ting-x ting) (ting-y ting)))

(defun tegn-startskjerm ()
  (rectfill 6 36 121 92 1)
  (text "FANG!" 52 42 10)
  (text "Fang eplene, ikke bombene." 12 56 7)
  (text (format nil "Rekord: ~D" *rekord*) 38 68 6)
  (text "Z: start" 48 80 11))

(defun draw ()
  (cls 12)
  (rectfill 0 120 127 127 3)
  (mapcar #'tegn-ting *ting*)
  (spr 1 *kurv-x* 112)
  (text (format nil "Poeng: ~D" *poeng*) 2 2 7)
  (text (format nil "Nivå ~D" (nivå)) 52 2 1)
  (text (format nil "Bom: ~D" *bom*) 98 2 8)
  (unless *i-gang* (tegn-startskjerm)))

;;; Prøv selv:
;;; - Lag en egen lyd for et nytt nivå, og spill den når NIVÅ øker.
;;; - Gi spilleren et ekstra liv for hvert 25. poeng.
;;; - Lag en bakgrunn i karteditoren (F4) og tegn den med (tilemap) i DRAW.
;;; - Gi spillet et nytt navn, og vis det frem!
