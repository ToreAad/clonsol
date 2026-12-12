(in-package #:clonsol-tests)

;;; Frames and sound blocks for the phone (src/web-frames.lisp, item 165).

(def-suite web-frames-suite :in clonsol-suite)
(in-suite web-frames-suite)

(defun pixels (width height &optional (value 0))
  (make-array (* width height) :element-type '(unsigned-byte 32) :initial-element value))

(test only-the-bands-that-changed-are-sent
  (let ((old (pixels 100 80)) (new (pixels 100 80)))
    (is (equal '((0 0 100 80)) (clonsol::changed-bands nil new 100 80)) "all of it the first time")
    (is (null (clonsol::changed-bands old new 100 80)) "nothing when nothing changed")
    (setf (aref new (+ (* 10 100) 30)) 1
          (aref new (+ (* 12 100) 40)) 1)
    (is (equal '((30 10 11 3)) (clonsol::changed-bands old new 100 80)) "near rows join one band")
    (setf (aref new (+ (* 70 100) 5)) 1)
    (is (equal '((30 10 11 3) (5 70 1 1)) (clonsol::changed-bands old new 100 80)) "far ones make two")))

(test a-band-packs-the-same-as-zpngs-own-array
  ;; Item 150: the flat fill gives the PNG the three-dimensional array gave.
  (let ((pixels (pixels 50 40)))
    (dotimes (i (length pixels))
      (setf (aref pixels i) (logior #xFF000000 (mod (* i 2654435761) #x1000000))))
    (let* ((png (make-instance 'zpng:png :width 7 :height 9 :color-type :truecolor))
           (data (zpng:data-array png)))
      (dotimes (row 9)
        (dotimes (column 7)
          (let ((pixel (aref pixels (+ (* (+ 11 row) 50) 13 column))))
            (setf (aref data row column 0) (ldb (byte 8 16) pixel)
                  (aref data row column 1) (ldb (byte 8 8) pixel)
                  (aref data row column 2) (ldb (byte 8 0) pixel)))))
      (is (equalp (flexi-streams:with-output-to-sequence (out) (zpng:write-png-stream png out))
                  (clonsol::band-png pixels 50 13 11 7 9))))))

(test a-band-is-a-png-behind-a-header
  (let ((pixels (pixels 40 30 #xFF102030)))
    (let ((message (clonsol::band-message pixels 40 5 6 7 8 t)))
      (is (equalp #(0 0 5 0 6 0 7 0 8 1) (subseq message 0 10)) "a band, where, how large, the last")
      (is (equalp #(137 80 78 71) (subseq message 10 14)) "PNG"))
    (is (= 0 (aref (clonsol::band-message pixels 40 0 0 1 1 nil) 9)) "not the last band")))

(test a-sound-block-is-sixteen-bit-samples-behind-a-type
  (let ((message (clonsol::audio-message
                  (make-array 3 :element-type '(signed-byte 16) :initial-contents '(1 -1 256)))))
    (is (equalp #(1 1 0 255 255 0 1) message) "1 for sound, then little-endian samples")))
