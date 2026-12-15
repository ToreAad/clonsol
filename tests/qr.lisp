(in-package #:clonsol-tests)

;;; QR codes for the --web link (src/qr.lisp). Every version and mask was
;;; checked once by decoding the pictures with ZBar's zbarimg; the golden
;;; below is one of those symbols.

(def-suite qr-suite :in clonsol-suite)
(in-suite qr-suite)

(defun qr-module (matrix row column)
  "The module at ROW, COLUMN, light past the right edge."
  (if (< column (array-dimension matrix 1)) (aref matrix row column) 0))

(defun qr-hex-digit (matrix row column)
  (loop for j below 4
        sum (ash (qr-module matrix row (+ column j)) (- 3 j))))

(defun qr-rows (matrix)
  "MATRIX's rows as hex, four modules a digit, dark as 1."
  (let ((size (array-dimension matrix 0)))
    (loop for row below size
          collect (format nil "~(~{~X~}~)"
                          (loop for column from 0 below size by 4
                                collect (qr-hex-digit matrix row column))))))

(test reed-solomon-matches-the-standard-s-example
  ;; HELLO WORLD at version 1-M, the worked example of ISO/IEC 18004.
  (is (equalp #(196 35 39 119 235 215 231 226 93 23)
              (clonsol::rs-remainder #(32 91 11 120 209 114 220 77 67 64 236 17 236 17 236 17)
                                     (clonsol::rs-divisor 10)))))

(test format-and-version-bits
  (is (= #b111011111000100 (clonsol::qr-format-bits 0)) "level L, mask 0")
  (let ((modules (make-array '(45 45) :element-type 'bit :initial-element 0))
        (function (make-array '(45 45) :element-type 'bit :initial-element 0)))
    (clonsol::qr-draw-version modules function 7)
    (is (= #x07c94 (loop for i below 18
                         sum (ash (aref modules (floor i 3) (+ 34 (mod i 3))) i)))
        "version 7's information, beside the top right finder")))

(test the-smallest-version-that-holds-the-text
  (is (= 19 (clonsol::qr-data-codewords 1)))
  (is (= 2956 (clonsol::qr-data-codewords 40)))
  (is (= 1 (clonsol::qr-version-for 17)))
  (is (= 2 (clonsol::qr-version-for 18)))
  (is (= 40 (clonsol::qr-version-for 2953)))
  (signals error (clonsol::qr-version-for 2954))
  (is (= 21 (array-dimension (clonsol::qr-matrix "clonsol") 0)))
  (is (= 177 (array-dimension (clonsol::qr-matrix (make-string 2953 :initial-element #\a)) 0))))

(test every-mask-keeps-the-patterns
  (dolist (mask '(0 1 2 3 4 5 6 7))
    (let ((matrix (clonsol::qr-matrix "http://192.168.1.23:4080/" :mask mask)))
      (is (equal '("fe" "82" "ba" "ba" "ba" "82" "fe")
                 (mapcar (lambda (row) (subseq row 0 2)) (subseq (qr-rows matrix) 0 7)))
          "the top left finder with mask ~D" mask)
      (is (= 1 (aref matrix (- (array-dimension matrix 0) 8) 8)) "the dark module"))))

(test a-link-as-a-qr-code
  (let ((rows (qr-rows (clonsol::qr-matrix
                        "http://192.168.1.23:4080/?k=0123456789abcdef0123456789abcdef"))))
    (if (read-golden "qr-link")
        (is (equal (read-golden "qr-link") rows))
        (write-golden "qr-link" rows))))
