(in-package #:clonsol.editors)

;;; What the sound effect, music and sheet music editors share (design.md,
;;; "Editors"; item 164): a cart's lists of sound effects and patterns,
;;; names from a message, and the mixin of an editor that plays music.

(defun replace-cart-entry (data id plist)
  "DATA, a cart's list of sound effect or pattern plists, with entry ID
replaced by PLIST (or removed, if PLIST is nil), in order of id."
  (flet ((data-id (entry) (getf entry :id 0)))
    (let ((others (remove id data :key #'data-id)))
      (sort (if plist (cons plist others) others) #'< :key #'data-id))))

(defun msg-list (key)
  "The names the message KEY lists, between slashes."
  (split-at (msg key) #\/))

(defun longest-name-index (key)
  "The number of the longest name in the message KEY's list."
  (let ((names (msg-list key)))
    (position (reduce #'max names :key #'length) names :key #'length)))

;;; An editor that plays music (the music and the sheet music editor): it
;;; plays or not, follows what plays or not, and starts and stops with
;;; Space and its play button. Once a frame (EDITOR-UPDATE) it notices when
;;; the music has ended, follows it, and asks for a redraw only when what
;;; it shows of the music changed, not every frame (item 144).

(defclass plays-music ()
  ((playing :initform nil :accessor music-playing)
   (follow :initform t :accessor music-follow)
   (shown :initform nil :accessor music-shown-last))  ; MUSIC-SHOWN when last drawn
  (:documentation "The mixin of an editor that plays music and follows it."))

(defgeneric start-music (editor)
  (:documentation "Start EDITOR's music from where it is; true if it started."))

(defgeneric follow-music (editor)
  (:documentation "While EDITOR plays and follows the music: keep what plays in view.")
  (:method ((editor plays-music)) nil))

(defgeneric music-shown (editor)
  (:documentation "What EDITOR shows of the music playing, as a list that
EQUAL compares: the place, step or note playing.")
  (:method ((editor plays-music)) nil))

(defun toggle-music (editor)
  "Start or stop EDITOR's music."
  (if (music-playing editor)
      (progn (audio-command :music-stop 0)
             (setf (music-playing editor) nil))
      (setf (music-playing editor) (and (start-music editor) t)))
  (request-redraw))

(defun keep-up-with-music (editor)
  "While EDITOR plays: notice when the music has ended, else follow it when following."
  (when (music-playing editor)
    (cond ((music-ended-p)
           (setf (music-playing editor) nil)
           (request-redraw))
          ((music-follow editor) (follow-music editor)))))

(defmethod editor-update ((editor plays-music))
  (keep-up-with-music editor)
  (let ((shown (and (music-playing editor) (music-shown editor))))
    (unless (equal shown (music-shown-last editor))
      (setf (music-shown-last editor) shown)
      (request-redraw))))
