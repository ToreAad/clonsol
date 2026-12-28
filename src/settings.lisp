(in-package #:clonsol.runtime)

;;; User settings, kept as one plist in $XDG_CONFIG_HOME/clonsol/settings.lisp
;;; (design.md, "Display"). Read with *read-eval* off; a damaged file gives
;;; the defaults.

(defvar *settings* :unloaded
  "The settings plist, read from the file the first time it is needed.")

(defun settings-path ()
  (uiop:xdg-config-home "clonsol" "settings.lisp"))

(defun read-settings-file (path)
  "The plist in PATH, or nil if it is missing or not a plist of plain values.
A damaged file is kept beside it as settings-damaged.lisp and said on
standard error, so the next change, which writes the defaults over it,
loses nothing (item 166)."
  (multiple-value-bind (form failure)
      (ignore-errors
       (with-standard-io-syntax
         (let ((*read-eval* nil))
           (read-from-string (file-text path)))))
    (if (and (not (typep failure 'condition))
             (listp form) (evenp (length form)) (every #'atom form))
        form
        (progn (keep-damaged-settings path) nil))))

(defun keep-damaged-settings (path)
  (let ((copy (merge-pathnames "settings-damaged.lisp" path)))
    (ignore-errors (uiop:copy-file path copy))
    (format *error-output* "~&clonsol: the settings in ~A could not be read; the defaults are used and the file is kept as ~A~%"
            (namestring path) (namestring copy))))

(defun settings ()
  (when (eq *settings* :unloaded)
    (let ((path (settings-path)))
      (setf *settings* (and (probe-file path) (read-settings-file path)))))
  *settings*)

(defun setting (key &optional default)
  "The value of setting KEY, or DEFAULT."
  (getf (settings) key default))

(defun write-settings ()
  (write-file-atomically (settings-path)
                         (with-standard-io-syntax
                           (format nil "~S~%" *settings*))))

(defvar *settings-unwritten* nil
  "The settings plist when CHANGE-SETTING changed it and it is not yet
written; a plist bound in its place since (a test's) is not written.")

(defun (setf setting) (value key)
  "Change setting KEY to VALUE and save the settings."
  (settings)
  (setf (getf *settings* key) value)
  (write-settings)
  (setf *settings-unwritten* nil)
  value)

(defun change-setting (key value)
  "Change setting KEY to VALUE now, and write the settings later, with
WRITE-UNWRITTEN-SETTINGS: for a key held down, whose every repeat changes
it (Ctrl-+, item 153)."
  (settings)
  (unless (equal value (getf *settings* key))
    (setf (getf *settings* key) value
          *settings-unwritten* *settings*))
  value)

(defun write-unwritten-settings ()
  "Write the settings if CHANGE-SETTING changed them since they were written."
  (let ((unwritten *settings-unwritten*))
    (setf *settings-unwritten* nil)
    (when (and unwritten (eq unwritten *settings*))
      (write-settings)
      t)))

;;; The language clonsol starts in (design.md, "Language policy").

(defun start-language (&optional chosen)
  "Use the language CHOSEN on the command line, or else the one named in
CLONSOL_LANGUAGE, the one USE-LANGUAGE saved, or the one this clonsol was
made for. A name that is no language is passed over."
  (set-language (or (language-named chosen)
                    (language-named (uiop:getenv "CLONSOL_LANGUAGE"))
                    (language-named (setting :language))
                    *default-language*)))
