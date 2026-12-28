;;;; scripts/licenses.lisp — LISENSER.txt, or LICENCES.txt, for the release packages
;;;;
;;;; Loaded after linux/init.lisp or windows/init.lisp, in an image that
;;;; has loaded clonsol as build.lisp does, by linux/clonsol.sh and
;;;; windows/clonsol.ps1 `package' (design.md, "Release builds"):
;;;;
;;;;   (write-licenses "dist/.../LISENSER.txt" ".linux/licenses/" :no)
;;;;   (write-licenses "dist/.../LICENCES.txt" ".linux/licenses/" :en)
;;;;
;;;; It writes a preface in the package's language, clonsol's licence, then
;;;; each file in the native directory (SBCL, SDL, the fonts, the Quicklisp
;;;; client: whatever the platform's script gathered there, named "<what>.txt"), then the
;;;; licence of every Lisp library the executable holds, read from the
;;;; library's own source: its licence files, or else the licence section
;;;; of its README and the notice at the top of its source files, or else
;;;; the licence its system definition names. A library with none of these
;;;; stops the build, so no package goes out without its notice.

(defparameter *licence-file-names* '("licence" "license" "copying" "copyright" "unlicense" "notice"))

(defun licence-file-p (path)
  (let ((name (string-downcase (pathname-name path))))
    (some (lambda (prefix) (eql 0 (search prefix name))) *licence-file-names*)))

(defun read-text (path)
  (string-right-trim '(#\Newline #\Space #\Return)
                     (uiop:read-file-string path :external-format :utf-8)))

(defun project-root (system)
  "The directory under Quicklisp's software/ or local-projects/ (raclette)
holding SYSTEM, or nil for one that is in neither (SBCL's contribs, ASDF, clonsol)."
  (let* ((source (asdf:system-source-directory system))
         (directory (and source (pathname-directory source)))
         (at (position-if (lambda (name) (member name '("software" "local-projects") :test #'equal))
                          directory)))
    (when (and at (> (length directory) (1+ at)))
      (make-pathname :directory (subseq directory 0 (+ at 2))
                     :name nil :type nil :defaults source))))

(defun notice-block (path)
  "The comment block at the top of PATH, if it names a copyright or licence."
  (let ((lines (with-open-file (in path :external-format :utf-8)
                 (loop for line = (read-line in nil)
                       while (and line (or (zerop (length (string-trim " " line)))
                                           (char= #\; (char (string-left-trim " " line) 0))))
                       collect line))))
    (let ((text (string-trim '(#\Newline) (format nil "~{~A~%~}" lines))))
      (when (some (lambda (word) (search word text :test #'char-equal))
                  '("copyright" "licence" "license" "public domain"))
        text))))

(defun underline-p (line)
  "True of a line of - or = under a heading."
  (and (> (length line) 2) (every (lambda (char) (find char "-=")) line)))

(defun heading-at-p (lines i)
  "True if line I of LINES begins a Markdown heading, # or underlined."
  (let ((line (nth i lines)))
    (and (plusp (length line))
         (or (char= #\# (char line 0))
             (underline-p (or (nth (1+ i) lines) ""))))))

(defun readme-licence (root)
  "The licence section of ROOT's README, from its heading to the next one."
  (dolist (readme (append (directory (merge-pathnames "README*.*" root))
                          (directory (merge-pathnames "README*" root))))
    (let* ((lines (uiop:read-file-lines readme :external-format :utf-8))
           (start (position-if (lambda (line)
                                 (and (< (length line) 40)
                                      (or (search "licence" line :test #'char-equal)
                                          (search "license" line :test #'char-equal))))
                               lines)))
      (when start
        (let ((end (loop for i from (+ start 2) below (length lines)
                         when (heading-at-p lines i)
                           return i)))
          (return (string-trim '(#\Newline)
                               (format nil "~{~A~%~}" (subseq lines start end)))))))))

(defun from-copyright (text)
  "TEXT from its first copyright line on."
  (subseq text (or (search ";;; Copyright" text :test #'char-equal) 0)))

(defun source-notice (root)
  "The first notice at the top of a source file under ROOT, shallowest first."
  (let ((files (sort (append (directory (merge-pathnames "**/*.lisp" root))
                             (directory (merge-pathnames "**/*.asd" root)))
                     (lambda (a b)
                       (let ((da (length (pathname-directory a)))
                             (db (length (pathname-directory b))))
                         (if (= da db)
                             (string< (namestring a) (namestring b))
                             (< da db)))))))
    (some #'notice-block files)))

(defun declared-licence (root licences systems)
  "For a library whose source holds no licence text: what its system
definitions say."
  (when licences
    (let ((system (first systems)))
      (format nil "The source of this library has no licence text or copyright notice.~%~
                   Its system definition (~A.asd) names the licence ~{~A~^ / ~}~
                   ~@[, by ~A~]~@[; ~A~]."
              (asdf:component-name system) licences
              (asdf:system-author system) (asdf:system-homepage system)))))

(defun project-licence (root licences systems)
  "The licence text for the project in ROOT."
  (let ((files (sort (remove-if-not #'licence-file-p (uiop:directory-files root))
                     #'string< :key #'namestring)))
    (or (and files (format nil "~{~A~^~%~%~}" (mapcar #'read-text files)))
        (let ((notices (remove nil (list (readme-licence root) (source-notice root)))))
          (and notices (format nil "~{~A~^~%~%~}" notices)))
        (declared-licence root licences systems)
        (error "No licence text found for ~A." root))))

(defun loaded-projects ()
  "Each Quicklisp project a loaded system comes from: a list of its root,
the licences its systems name and the systems, by directory name."
  (let ((projects '()))
    (asdf:map-systems
     (lambda (system)
       (let ((root (and (asdf:component-loaded-p system) (project-root system))))
         (when root
           (let ((entry (or (assoc root projects :test #'equal)
                            (car (push (list root '() '()) projects))))
                 (licence (asdf:system-licence system)))
             (when licence (pushnew licence (second entry) :test #'string-equal))
             (push system (third entry)))))))
    (sort projects #'string< :key (lambda (entry) (car (last (pathname-directory (car entry))))))))

(defun section (out title text)
  (format out "~%~%~A~%~A~%~%~A~%" title (make-string (length title) :initial-element #\=) text))

(defparameter *prefaces*
  '(:no "Lisenser for clonsol og det som følger med
==========================================

clonsol er fri programvare med MIT-lisensen (under). Denne pakken har
også med seg andre programmer og biblioteker: SBCL, som clonsol er
bygget med og som er en del av programfilen, Lisp-bibliotekene som er
bygget inn i den, SDL med det som er bygget inn i den, og skriften
JetBrains Mono. Lisensene deres står under, slik forfatterne skrev dem.
Kildekoden til clonsol er på https://github.com/ToreAad/clonsol, og
design.md der sier hvor resten kommer fra.
"
    :en "Licences of clonsol and what comes with it
==========================================

clonsol is free software under the MIT licence (below). This package also
has other programs and libraries in it: SBCL, which clonsol is built with
and which is part of the executable, the Lisp libraries built into it,
SDL with what is built into that, and the typeface JetBrains Mono. Their
licences are below, as their authors wrote them.
The source of clonsol is at https://github.com/ToreAad/clonsol, and
design.md there says where the rest comes from.
")
  "How the file begins, by language.")

(defun write-licenses (target native-directory language)
  (let ((root (asdf:system-source-directory "clonsol"))
        (quicklisp (symbol-value (find-symbol "*QUICKLISP-HOME*" "QL"))))
    (with-open-file (out target :direction :output :if-exists :supersede :external-format :utf-8)
      (write-string (getf *prefaces* language) out)
      (section out "clonsol" (read-text (merge-pathnames "LICENSE" root)))
      (dolist (file (sort (uiop:directory-files native-directory "*.txt") #'string<
                          :key #'pathname-name))
        (section out (pathname-name file) (read-text file)))
      (section out "ASDF and UIOP (part of SBCL)"
               (from-copyright (notice-block (merge-pathnames "asdf.lisp" quicklisp))))
      (loop for (project licences systems) in (loaded-projects)
            for name = (car (last (pathname-directory project)))
            do (section out (format nil "~A (Lisp library~@[, ~{~A~^ / ~}~])" name licences)
                        (project-licence project licences systems))))
    (format t "Wrote ~A~%" target)))
