(defpackage #:clonsol-tests
  (:use #:cl #:fiveam)
  (:export #:run-tests))

(in-package #:clonsol-tests)

(def-suite clonsol-suite)
(def-suite main-suite :in clonsol-suite)

(defun run-tests ()
  "Run every clonsol test; signal an error if any fails, so CI fails too."
  (let ((results (run 'clonsol-suite)))
    (explain! results)
    (unless (results-status results)
      (error "clonsol tests failed"))))

;;; Golden framebuffers: tests/golden/NAME.hex holds the expected game screen
;;; as 128 rows of 128 hex digits, the encoding carts use for pixel data.
;;; Run the tests with CLONSOL_UPDATE_GOLDEN=1 to (re)write them, then review
;;; the diff.

(defun golden-path (name)
  (asdf:system-relative-pathname "clonsol" (format nil "tests/golden/~(~A~).hex" name)))

(defun read-golden (name)
  (with-open-file (in (golden-path name) :if-does-not-exist nil)
    (when in
      (loop for line = (read-line in nil) while line collect line))))

(defun write-golden (name rows)
  (let ((path (golden-path name)))
    (ensure-directories-exist path)
    (with-open-file (out path :direction :output :if-exists :supersede)
      (format out "~{~A~%~}" rows))))

(defun update-golden-p ()
  (equal (uiop:getenv "CLONSOL_UPDATE_GOLDEN") "1"))

(defun matches-golden-p (name &optional (rows (clonsol::screen-hex-rows)))
  "True if ROWS (by default the game screen) equal the golden image NAME."
  (when (update-golden-p)
    (write-golden name rows))
  (equal rows (read-golden name)))

(defun fresh-screen (&optional (color 0))
  "Clear the game screen and reset the draw state, for a test."
  (clonsol::reset-draw-state)
  (clonsol:cls color))

(defun screen-ascii (&key (x0 0) (y0 0) (x1 127) (y1 127))
  "The region of the screen as text, one hex digit per pixel and . for 0; for debugging."
  (with-output-to-string (out)
    (loop for y from y0 to y1
          do (loop for x from x0 to x1
                   for c = (aref clonsol::*screen* (+ x (* 128 y)))
                   do (write-char (if (zerop c) #\. (char-downcase (digit-char c 16))) out))
             (terpri out))))
