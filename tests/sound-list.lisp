(in-package #:clonsol-tests)

;;; The list of the sound effects there are (src/sound-list.lisp).

(def-suite sound-list-suite :in clonsol-suite)
(in-suite sound-list-suite)

(defmacro with-sound-list ((list ids &rest initargs) &body body)
  "Run BODY with LIST, at 10, 20 and five rows high, over a bank with sound effects IDS."
  `(with-surface-ui (:width 600 :height 600 :size 17)
     (let ((clonsol::*sfx-bank* (make-array 64 :initial-element nil))
           (,list (clonsol::make-sound-list ,@initargs)))
       (dolist (id ,ids)
         (clonsol::install-sfx (clonsol::make-sfx :id id :name (if (= id 3) 'hopp nil) :notes '((24 :sine 5)))))
       (clonsol::place ,list 10 20 300 (* 5 (clonsol::sound-row-height)))
       ,@body)))

(defun sound-point (list id)
  "A window point on sound effect ID's row."
  (destructuring-bind (x y width height) (clonsol::sound-row-rect list id)
    (list (+ x (floor width 2)) (+ y (floor height 2)))))

(test the-list-shows-the-sounds-there-are
  (with-sound-list (list '(3 40) :selected 7)
    (is (equal '(3 7 40) (clonsol::listed-sounds list)) "and the one selected, though it is empty")
    (is (string= "hopp" (clonsol::sound-title 3)))
    (is (string= "tom" (clonsol::sound-title 7)))
    (is (string= "" (clonsol::sound-title 40)))
    (is (= 0 (clonsol::first-free-sound)))
    (finishes (clonsol::draw-widget list))
    (is (inked-box))
    (is (= 40 (apply #'clonsol::sound-at list (sound-point list 40))))
    (is (null (clonsol::sound-at list 20 (+ 20 (* 4 (clonsol::sound-row-height)) 3))) "no sound below the last")))

(test a-press-chooses-and-a-drag-scrolls
  (let ((chosen '()))
    (with-sound-list (list (loop for id below 12 collect id) :on-choose (lambda (id) (push id chosen)))
      (destructuring-bind (x y) (sound-point list 2)
        (clonsol::widget-press list x y)
        (clonsol::widget-release list x y)
        (is (equal '(2) chosen))
        (clonsol::widget-press list x y)
        (clonsol::widget-drag list x (- y (* 3 (clonsol::sound-row-height))))
        (clonsol::widget-release list x y)
        (is (equal '(2) chosen) "a drag chooses none")
        (is (= 3 (clonsol::sound-list-scroll list)))
        (clonsol::widget-wheel list -20)
        (is (= 7 (clonsol::sound-list-scroll list)) "no further than to the last")
        (finishes (clonsol::draw-widget list))
        (clonsol::widget-wheel list 20)
        (is (= 0 (clonsol::sound-list-scroll list)))))))

(test the-list-follows-the-selected-sound
  (let ((selected 0))
    (with-sound-list (list (loop for id below 12 collect id) :selected (lambda () selected))
      (clonsol::follow-selected-sound list)
      (setf selected 9)
      (clonsol::follow-selected-sound list)
      (is (= 5 (clonsol::sound-list-scroll list)) "the selected one is the last shown")
      (clonsol::widget-wheel list 20)
      (clonsol::follow-selected-sound list)
      (is (= 0 (clonsol::sound-list-scroll list)) "and the wheel is left alone until another is selected"))))

(test a-sound-is-carried-out-of-the-list
  (let ((dropped nil))
    (with-sound-list (list '(3 4) :on-drop (lambda (&rest place) (setf dropped place)))
      (destructuring-bind (x y) (sound-point list 4)
        (clonsol::widget-press list x y)
        (clonsol::widget-drag list 400 y)
        (is (equal (list 4 400 y) (clonsol::sound-list-carried list)))
        (finishes (clonsol::draw-carried-sound list))
        (clonsol::widget-release list 420 90)
        (is (equal '(4 420 90) dropped))
        (is (null (clonsol::sound-list-carried list))))))
  (with-sound-list (list '(3 4))
    (destructuring-bind (x y) (sound-point list 4)
      (clonsol::widget-press list x y)
      (clonsol::widget-drag list 400 y)
      (is (null (clonsol::sound-list-carried list)) "not where the editor has no use for it"))))
