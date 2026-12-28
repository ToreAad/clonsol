(in-package #:clonsol-tests)

;;; The English texts (src/messages-en.lisp): that they are the Norwegian
;;; table's match, text for text, and what choosing English changes.

(def-suite messages-en-suite :in clonsol-suite)
(in-suite messages-en-suite)

(defmacro in-language ((language) &body body)
  "Run BODY with clonsol in LANGUAGE, and in the language of before after it."
  `(let ((clonsol::*messages* clonsol::*messages*)
         (clonsol::*descriptions* clonsol::*descriptions*)
         (clonsol::*language* clonsol::*language*))
     (clonsol::set-language ,language)
     ,@body))

(defun table-keys (table)
  (loop for (key nil) on table by #'cddr collect key))

(defun directives (control)
  "The FORMAT directives of CONTROL, in order, each as a string without its ~."
  (loop with start = 0
        for tilde = (position #\~ control :start start)
        while tilde
        collect (let ((end (position-if (lambda (char) (or (alpha-char-p char) (find char "%&~[]{}();^*" :test #'char=)))
                                        control :start (1+ tilde))))
                  (setf start (1+ end))
                  (string-upcase (subseq control (1+ tilde) (1+ end))))))

(test the-tables-have-the-same-keys
  (loop for (norwegian english) in (list (list clonsol::*norwegian-messages* clonsol::*english-messages*)
                                         (list clonsol::*norwegian-descriptions* clonsol::*english-descriptions*))
        do (is (null (set-difference (table-keys norwegian) (table-keys english))) "not in English: ~S"
               (set-difference (table-keys norwegian) (table-keys english)))
           (is (null (set-difference (table-keys english) (table-keys norwegian))) "only in English: ~S"
               (set-difference (table-keys english) (table-keys norwegian)))
           (is (= (length (table-keys english)) (length (remove-duplicates (table-keys english))))
               "a key is there twice")))

(test the-texts-take-the-same-arguments
  (loop for (key norwegian) on clonsol::*norwegian-messages* by #'cddr
        for english = (getf clonsol::*english-messages* key)
        do (is (equal (directives norwegian) (directives english)) "~S: ~S and ~S" key
               (directives norwegian) (directives english))))

(test lists-in-a-text-are-as-long
  (loop for (key separator) in '((:wave-names #\/) (:effect-names #\/) (:effect-short-names #\/)
                                 (:sfx-band-names #\/) (:note-length-names #\/) (:web-sound-choices #\/)
                                 (:web-button-names #\/) (:major-keys #\Space) (:note-letters #\Space))
        do (is (= (count separator (getf clonsol::*norwegian-messages* key))
                  (count separator (getf clonsol::*english-messages* key)))
               "~S" key))
  (is (= 7 (length (getf clonsol::*english-messages* :piano-letters)))))

(test the-english-texts-are-not-norwegian
  (loop for table in (list clonsol::*english-messages* clonsol::*english-descriptions*)
        do (loop for (key text) on table by #'cddr
                 do (is (notany (lambda (char) (find char "æøåÆØÅ«»")) text) "~S: ~A" key text))))

(test a-language-is-named-in-many-ways
  (loop for (name language) in '(("en" :en) ("EN" :en) (:en :en) ("no" :no) ("nb" :no)
                                 ("" nil) ("sv" nil) (nil nil) (7 nil))
        do (is (eq language (clonsol::language-named name)) "~S" name)))

(test english-is-used-everywhere-once-chosen
  (in-language (:en)
    (is (string= "; no values" (clonsol::msg :no-values)))
    (is (search "Clears the whole screen" (clonsol::symbol-description 'clonsol:cls)))
    (is (string= "en" (clonsol::language-code)))
    (is (search "carts-en/" (namestring (let ((saved (uiop:getenv "CLONSOL_EXAMPLES_DIR")))
                                          (setf (uiop:getenv "CLONSOL_EXAMPLES_DIR") "")
                                          (unwind-protect (clonsol::examples-directory)
                                            (setf (uiop:getenv "CLONSOL_EXAMPLES_DIR") (or saved "")))))))
    (is (string= "clonsol er på norsk fra neste gang du starter den." (clonsol::msg-in :no :language-saved))))
  (is (string= "; ingen verdier" (clonsol::msg :no-values)) "and Norwegian is back"))

(test notes-and-keys-have-english-names
  (in-language (:en)
    (is (equal '("E♭ major" "C major" "F♯ major")
               (mapcar #'clonsol::key-name '(-3 0 6))))
    (is (= 6 (clonsol::letter-of-key :b)) "b writes B")
    (is (null (clonsol::letter-of-key :h)))
    (is (string= "piece-1" (clonsol::score-new-name '()))))
  (is (= 6 (clonsol::letter-of-key :h)) "h writes B in Norwegian")
  (is (null (clonsol::letter-of-key :b)) "where b is B flat")
  (is (null (clonsol::letter-of-key :space))))

(test the-language-is-chosen-by-the-nearest-word
  (with-cart-home
    (let ((clonsol::*settings* '()) (clonsol::*default-language* :no))
      (flet ((chosen (&optional option)
               (in-language (:no)
                 (clonsol::start-language option)
                 clonsol::*language*)))
        (with-environment-variable ("CLONSOL_LANGUAGE" "")
          (is (eq :no (chosen)) "what clonsol was made for")
          (let ((clonsol::*default-language* :en)) (is (eq :en (chosen))))
          (is (search "English from the next time"
                      (with-output-to-string (*standard-output*) (clonsol:use-language :en))))
          (is (eq :en (chosen)) "what was saved")
          (is (eq :no (chosen :no)) "the command line comes first")
          (is (search "ikke et språk"
                      (with-output-to-string (*standard-output*) (clonsol:use-language :fr))))
          (is (eq :en (chosen)) "a language there is not changes nothing"))
        (with-environment-variable ("CLONSOL_LANGUAGE" "no")
          (is (eq :no (chosen)) "the environment comes before what was saved"))))))
