(in-package #:clonsol.console)

;;; Watching values while the game runs (backlog item 089). WATCH adds a
;;; form; after each frame of the game the forms are evaluated in the cart's
;;; package and shown in a strip of the UI below the game screen. A watch
;;; never opens the restart panel or stops the game: its error is shown in
;;; the strip, and it is not evaluated again until it is watched again.
;;; Each form is compiled once, when it is first evaluated and when it is
;;; read again in a new package, and the compiled function is called each
;;; frame (item 153): EVAL would compile a LOOP or DOLIST anew every time.

(defparameter *watch-limit* 8 "Watches shown at once.")
(defparameter *watch-timeout* 0.1 "Seconds a watch may take each frame.")

(defstruct watch
  text                 ; the form as typed, read again in the cart's package
  (form nil)
  (package nil)        ; the package FORM was read in
  (function nil)       ; FORM compiled, or nil until it is
  (value nil)
  (error nil)          ; the Norwegian text of what went wrong, or nil
  (shown nil))         ; (value . line) of the line last made for the strip


(defun watching-package ()
  (or *cart-package* (and *console* (console-package *console*)) *package*))

(defun form-text (form)
  (let ((*package* (watching-package)) (*print-readably* nil) (*print-pretty* nil))
    (prin1-to-string form)))

(defun clonsol:watch (form)
  "Show FORM's value below the game screen while the game runs, every frame."
  (let ((text (form-text form)))
    (setf *watches* (append (remove text *watches* :key #'watch-text :test #'string=)
                            (list (make-watch :text text :form form :package (watching-package)))))
    (request-redraw)
    (mapcar #'watch-text *watches*)))

(defun clonsol:unwatch (&optional (form nil form-p))
  "Stop showing FORM's value, or every watched value without FORM."
  (setf *watches* (if form-p
                      (remove (form-text form) *watches* :key #'watch-text :test #'string=)
                      '()))
  (request-redraw)
  (mapcar #'watch-text *watches*))

(defun current-form (watch)
  "WATCH's form, read again when the cart's package changed (after reset-cart
or with another cart open); nil, with the error noted, if it cannot be read."
  (let ((package (watching-package)))
    (unless (eq package (watch-package watch))
      (setf (watch-package watch) package
            (watch-error watch) nil
            (watch-function watch) nil
            (watch-form watch) (handler-case (let ((*package* package) (*read-eval* nil))
                                               (values (read-from-string (watch-text watch))))
                                 (error () (setf (watch-error watch) (msg :watch-unreadable)) nil))))
    (watch-form watch)))

(defun compile-watch-form (form package)
  "FORM, read in PACKAGE, as a compiled function of no arguments. The
compiler's warnings (a variable the cart has not defined yet, say) are not
shown: calling the function signals what is really wrong."
  (let ((*package* package)
        (*error-output* (make-broadcast-stream)))
    (handler-bind ((warning #'muffle-warning))
      (values (compile nil `(lambda () ,form))))))

(defun watch-function-of (watch form)
  "WATCH's compiled FORM, compiled the first time it is asked for."
  (or (watch-function watch)
      (setf (watch-function watch) (compile-watch-form form (watch-package watch)))))

(defun update-watch (watch)
  "Evaluate WATCH's form once, unless it failed before."
  (let ((form (current-form watch)))
    (unless (watch-error watch)
      (handler-case
          (let* ((*package* (watch-package watch))
                 (function (watch-function-of watch form)))
            (setf (watch-value watch) (sb-ext:with-timeout *watch-timeout* (funcall function))))
        (sb-ext:timeout () (setf (watch-error watch) (msg :watch-too-slow)))
        (serious-condition (condition)
          (setf (watch-error watch) (msg :watch-error (condition-text condition))))))))

(defun update-watches ()
  "Evaluate every watch (after a frame of the game)."
  (dolist (watch (subseq *watches* 0 (min *watch-limit* (length *watches*))))
    (update-watch watch)))

(defun make-watch-line (watch)
  (format nil "~A = ~A" (watch-text watch)
          (or (watch-error watch)
              (let ((*print-length* 8) (*print-level* 3) (*print-circle* t) (*print-lines* 1))
                (or (ignore-errors (prin1-to-string (watch-value watch))) "?")))))

(defun watch-line (watch)
  "The line the strip shows for WATCH. A number, character or symbol EQL to
the one last shown is not printed again; any other value may have changed
inside, so it is."
  (let ((value (watch-value watch)) (shown (watch-shown watch)))
    (if (and shown (not (watch-error watch)) (eql value (car shown))
             (typep value '(or number character symbol)))
        (cdr shown)
        (let ((line (make-watch-line watch)))
          (setf (watch-shown watch) (and (not (watch-error watch)) (cons value line)))
          line))))

;;; The strip below the game screen.

(defun watch-strip-height ()
  "The pixels the strip takes at the bottom of the window (0 without watches)."
  (if (and *ui* *watches*)
      (+ 4 (* (ui-line-height *ui*) (min *watch-limit* (length *watches*))))
      0))

(defun draw-watches ()
  "Draw the watches in the strip at the bottom of the window."
  (setf (seat-watch-rows *seat*) '())
  (let* ((height (ui-line-height *ui*))
         (top (- (ui-height *ui*) (watch-strip-height))))
    (ui-fill-rect 0 top (ui-width *ui*) (watch-strip-height) :panel)
    (loop for watch in *watches*
          for y from (+ top 2) by height
          repeat *watch-limit*
          do (push (list y (+ y height -1) watch) (seat-watch-rows *seat*))
             (ui-text (truncate-text (watch-line watch) (ui-columns)) (ui-cell-width *ui*) y
                      :color (if (watch-error watch) :warning :text)))))

(defun watch-click ()
  "A click on a watched value opens the inspector on it (the game waits)."
  (when (and (seat-watch-rows *seat*) (mouse-buttonp 1))
    (let* ((y (in-window-y *input*))
           (row (find-if (lambda (row) (<= (first row) y (second row))) (seat-watch-rows *seat*))))
      (when (and row (not (watch-error (third row))))
        (inspect-value (watch-value (third row)))))))
