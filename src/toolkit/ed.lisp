(in-package #:clonsol.app)

;;; ED (the book, chapter 3, "Lisp Toolkit: ED"): (ed) shows the code
;;; editor, (ed "main.lisp") one of the cart's code files, and (ed 'name)
;;; the definition of NAME: in the cart's code if it is there, else the text
;;; it was typed with in the console, added to the buffer being edited.

(defun ed-file (editor file)
  "Show the cart code FILE in EDITOR; say so if it is not one of the cart's."
  (let* ((name (file-namestring file))
         (index (position name (code-buffers editor) :key #'buffer-file :test #'equal)))
    (if index
        (progn (setf (current-index editor) index)
               (move editor #'set-cursor 0 0))
        (format t "~&~A~%" (msg :ed-not-cart-file name)))))

(defun find-definition (editor name)
  "The buffer index and line where NAME (lower case) is defined in EDITOR's buffers, or nil."
  (loop for buffer in (code-buffers editor)
        for index from 0
        for line = (definition-line buffer name)
        when line return (values index line)))

(defun add-console-definition (editor text)
  "Add TEXT at the end of the buffer being edited, with the cursor on its first line."
  (edit editor (msg :change-paste)
        (lambda (buffer)
          (let ((last (1- (line-count buffer))))
            (set-cursor buffer last (line-length buffer last))
            (insert-string buffer (format nil "~%~%~A" text))
            (set-cursor buffer (+ last 2) 0)))))

(defun ed-definition (editor symbol)
  "Show the definition of SYMBOL in EDITOR."
  (let ((name (string-downcase (symbol-name symbol)))
        (typed (gethash symbol *console-definitions*)))
    (multiple-value-bind (index line) (find-definition editor name)
      (cond (index (setf (current-index editor) index)
                   (move editor #'set-cursor line 0))
            (typed (add-console-definition editor typed))
            (t (format t "~&~A~%" (msg :ed-no-definition name)))))))

(defun clonsol-ed (thing)
  "An entry in SB-EXT:*ED-FUNCTIONS*: show THING, nil, a file or a function
name, in the code editor; true when done."
  (let ((editor (tab-editor :code)))
    (sync-with-cart editor)
    (show-tab :code)
    (typecase thing
      (null t)
      ((or string pathname) (ed-file editor thing) t)
      (symbol (ed-definition editor thing) t)
      (cons (ed-definition editor (second thing)) t))))

(pushnew 'clonsol-ed sb-ext:*ed-functions*)
