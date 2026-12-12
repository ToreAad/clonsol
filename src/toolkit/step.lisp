(in-package #:clonsol.console)

;;; STEP (the book, chapter 4, "Lisp Toolkit: STEP"). SBCL's own stepper
;;; signals a condition before each function call in code compiled with
;;; (debug 3), which cart and console code is, and when the call returns;
;;; this hook shows each call indented by how deep it is, and asks for a
;;; one-letter command, as the book describes. N goes on to the next step.

(defvar *step-base* nil "The stack depth where the outermost step began.")

(defparameter *step-commands*
  '((#\N . sb-ext:step-into) (#\S . sb-ext:step-next) (#\U . sb-ext:step-out)
    (#\F . sb-ext:step-continue))
  "Each command letter and the restart of SBCL's stepper it chooses; Q aborts, ? lists them.")

(defun stack-depth ()
  (loop for frame = (sb-di:top-frame) then (sb-di:frame-down frame)
        while frame
        count t))

(defun step-indent ()
  "One space for each call deeper than where stepping began."
  (let ((depth (stack-depth)))
    (when (or (null *step-base*) (< depth *step-base*))
      (setf *step-base* depth))
    (make-string (max 0 (- depth *step-base*)) :initial-element #\Space)))

(defun step-command ()
  "Read a command letter from the user; Enter alone means N."
  (let* ((line (or (read-line *query-io* nil) "F"))
         (letter (find-if #'graphic-char-p (string-trim " " line))))
    (if letter (char-upcase letter) #\N)))

(defun step-form (condition)
  "Show the call about to happen and do what the user asks."
  (let ((indent (step-indent))
        (form (sb-ext:step-condition-form condition)))
    (loop
      (format *query-io* "~&~A~A : " indent form)
      (finish-output *query-io*)
      (let* ((command (step-command))
             (restart (cdr (assoc command *step-commands*))))
        (cond (restart (invoke-restart restart))
              ((char= command #\Q) (invoke-restart (find-restart 'abort)))
              (t (format *query-io* "~&~A~%" (msg :step-help))))))))

(defun step-values (condition)
  "Show what a call returned, at the depth it was made."
  (format *query-io* "~&~A~{~S~^ ~}~%" (step-indent) (sb-ext:step-condition-result condition)))

(defun clonsol-stepper (condition)
  "SB-EXT:*STEPPER-HOOK*: show each step in the console and wait for a command."
  (typecase condition
    (sb-ext:step-form-condition (step-form condition))
    (sb-ext:step-values-condition (step-values condition))
    (sb-ext:step-finished-condition (setf *step-base* nil))))

(setf sb-ext:*stepper-hook* 'clonsol-stepper)

;;; GC (the book, chapter 13, "Lisp Toolkit: ROOM"): collect garbage now and
;;; say how much memory was freed.

(defun clonsol-toolkit:gc ()
  "Collect garbage now and say about how many bytes were freed."
  (let ((before (sb-kernel:dynamic-usage)))
    (sb-ext:gc :full t)
    (let ((freed (- before (sb-kernel:dynamic-usage))))
      (format t "~&~A~%" (msg :gc-done (max 0 freed))))
    nil))
