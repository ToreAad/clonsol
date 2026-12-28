(in-package #:clonsol-tests)

;;; The sheet music editor's own widgets (src/editor-score-widgets.lisp),
;;; with the helpers of tests/editor-score.lisp; backlog item 125.

(def-suite editor-score-widgets-suite :in clonsol-suite)
(in-suite editor-score-widgets-suite)

(test the-palette-buttons-show-notes
  (with-score-editor (editor)
    (clonsol::draw-editor editor 0 30 960 670)
    (let ((pixels (clonsol::read-ui-pixels))
          (text (clonsol::ui-color-rgb :text)))
      (flet ((drawn (widget)
               (loop for y from (clonsol::widget-y widget) below (+ (clonsol::widget-y widget) (clonsol::widget-height widget))
                     sum (loop for x from (clonsol::widget-x widget)
                                 below (+ (clonsol::widget-x widget) (clonsol::widget-width widget))
                               count (= text (ui-pixel pixels x y))))))
        (dolist (pick (append (clonsol::length-toggles editor) (list (clonsol::dot-toggle editor))))
          (is (< 8 (drawn pick)) "a note on the button for ~S" (clonsol::pick-picture pick)))
        (let ((quarter (drawn (third (clonsol::length-toggles editor))))
              (sixteenth (drawn (fifth (clonsol::length-toggles editor)))))
          (is (< quarter sixteenth) "the sixteenth has flags"))
        (dolist (key '(:|0| "+" "-"))
          (is (< 10 (drawn (key-button editor key))) "a sign on the button for ~S" key))
        (is (= (clonsol::widget-height (first (clonsol::length-toggles editor)))
               (* 2 (clonsol::row-height)))
            "twice as high as other buttons")))))


(test a-pick-is-lit-while-chosen
  (with-surface-ui (:width 200 :height 100)
    (let ((pick (clonsol::place (clonsol::make-pick :label "Visk") 10 10 60 40))
          (chosen nil))
      (setf (clonsol::toggle-on-change pick) (lambda (on) (setf chosen on)))
      (clonsol::draw-widget pick)
      (is (= (clonsol::ui-color-rgb :control) (ui-pixel (clonsol::read-ui-pixels) 15 44)))
      (clonsol::widget-press pick 12 12)
      (is (eq t chosen) "a press chooses it")
      (clonsol::draw-widget pick)
      (is (= (clonsol::ui-color-rgb :selection) (ui-pixel (clonsol::read-ui-pixels) 15 44)) "and it is lit")
      (is (< 20 (ink-count 15 15 50 30 :selection)) "its label is drawn"))))

(test every-key-has-a-button
  (let ((buttons (clonsol::make-score-key-buttons)))
    (is (= 16 (length buttons)))
    (is (equal '(:rest :sharp :flat nil) (mapcar #'clonsol::picture-button-picture (subseq buttons 0 4)))
        "the palette's show a rest, a sharp and a flat, and Slett its word")
    (is (every #'clonsol::widget-tooltip buttons))
    (is (equal '("Helnote" "Sekstendelsnote")
               (list (string-capitalize (clonsol::length-name 16)) (string-capitalize (clonsol::length-name 1)))))
    (is (equal "punktert halvnote" (clonsol::length-name 12)))))
