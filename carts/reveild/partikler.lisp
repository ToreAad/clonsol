(in-package #:cart.reveild)

;;; PARTIKLER: gnister, snøsprut og støv. En partikkel er et punkt med
;;; fart som lever noen bilder. Stedet og farten måles i sekstendels
;;; punkter, så de kan gå saktere enn ett punkt per bilde.

(defstruct partikkel
  x y fart-x fart-y liv farge tyngde)

(defvar *partikler* '() "Alle partiklene som lever nå.")

(defparameter *flest-partikler* 90 "Flere enn dette lager vi ikke, så spillet aldri går tregt.")

(defun ny-partikkel (x y fart-x fart-y liv farge &optional (tyngde 0))
  "Lag en partikkel i punktet X, Y."
  (when (< (length *partikler*) *flest-partikler*)
    (push (make-partikkel :x (* 16 x) :y (* 16 y) :fart-x fart-x :fart-y fart-y
                          :liv liv :farge farge :tyngde tyngde)
          *partikler*)))

(defun oppdater-partikler ()
  (dolist (p *partikler*)
    (incf (partikkel-x p) (partikkel-fart-x p))
    (incf (partikkel-y p) (partikkel-fart-y p))
    (incf (partikkel-fart-y p) (partikkel-tyngde p))
    (decf (partikkel-liv p)))
  (setf *partikler* (delete-if (lambda (p) (<= (partikkel-liv p) 0)) *partikler*)))

(defun tegn-partikler ()
  (dolist (p *partikler*)
    (pset (floor (partikkel-x p) 16) (floor (partikkel-y p) 16) (partikkel-farge p))))

(defun velg (liste)
  "Et tilfeldig element i LISTE."
  (nth (tilfeldig (length liste)) liste))

(defun sprut (x y antall farger &key (fart 24) (liv 14) (tyngde 2) (opp 0))
  "ANTALL partikler som spruter ut fra X, Y i fargene FARGER."
  (dotimes (i antall)
    (ny-partikkel x y
                  (mellom-tilfeldig (- fart) fart)
                  (- (mellom-tilfeldig (- fart) fart) opp)
                  (+ liv (tilfeldig liv))
                  (velg farger)
                  tyngde)))

(defun ring (x y farger)
  "En ring av gnister rundt X, Y."
  (dotimes (i 12)
    (ny-partikkel x y (sving (* i 21) 22) (sving (+ 64 (* i 21)) 22) 12 (velg farger))))

(defun støv (x y)
  "En liten støvsky ved føttene."
  (dotimes (i 4)
    (ny-partikkel (+ x (tilfeldig 5)) y (mellom-tilfeldig -10 10) (- (tilfeldig 8)) 8 (velg '(7 6 6)))))
