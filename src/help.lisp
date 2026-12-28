(in-package #:clonsol.console)

;;; HELP (design.md, "Console commands").

(defun help (&optional topic)
  "Say how clonsol works: the keys, the editors and the commands.
With TOPIC, a symbol (or its name as a keyword or string, or the function
itself), say what it does."
  (let ((topic (help-topic topic)))
    (cond ((null topic)
           (format t "~&~{~A~%~}" (uiop:split-string (msg :help-text) :separator '(#\Newline))))
          ((help-topic-p topic) (help-on (help-symbol topic) topic))
          (t (format t "~&~A~%" (msg :help-bad-topic (string-downcase (short-datum topic)))))))
  (values))

(defun help-topic (topic)
  "TOPIC, or for a function the name it has."
  (if (functionp topic)
      (let ((name (sb-kernel:%fun-name topic)))
        (if (symbolp name) name topic))
      topic))

(defun help-topic-p (topic)
  "True for a symbol or a string that could be a name."
  (or (symbolp topic)
      (and (stringp topic) (string/= "" (string-trim " " topic)))))

(defun help-symbol (topic)
  "The symbol TOPIC names: itself, or for a keyword or string the symbol of
that name in the current package, clonsol or clonsol-toolkit."
  (if (and (symbolp topic) (not (keywordp topic)))
      topic
      (let ((name (string-upcase (string topic))))
        (loop for package in (list *package* '#:clonsol '#:clonsol-toolkit)
              for symbol = (and (find-package package) (find-symbol name package))
              when symbol return symbol))))

(defun help-on (symbol topic)
  "Print SYMBOL's argument list and its documentation, in the user's language for clonsol's own."
  (let ((name (string-downcase (string topic)))
        (text (and symbol (or (symbol-description symbol)
                              (documentation symbol 'function)
                              (documentation symbol 'variable)))))
    (when (and symbol (fboundp symbol))
      (format t "~&(~(~A~)~{ ~A~})~%" (symbol-name symbol) (plain-names (operator-lambda-list symbol))))
    (format t "~&~A~%" (or text (with-suggestions (msg :no-documentation name)
                                                  (similar-names (or symbol (make-symbol (string-upcase name)))
                                                                 #'documented-p))))))

(defun documented-p (symbol)
  (or (symbol-description symbol) (fboundp symbol)))

;;; The language (design.md, "Language policy").

(defun use-language (language)
  "Remember LANGUAGE, :no or :en, as the one clonsol starts in from now on."
  (let ((known (language-named language)))
    (cond (known (setf (setting :language) known)
                 (format t "~&~A~%" (msg-in known :language-saved)))
          (t (format t "~&~A~%" (msg :language-unknown language))))
    (values)))
