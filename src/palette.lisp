(in-package #:clonsol.runtime)

;;; The 16-colour palette (design.md, "Palette") and conversion of palette
;;; indices to the 32-bit pixels that the platform layer uploads.

(defparameter *palette-colors*
  #((:black    #x000000) (:night    #x1d2240) (:plum     #x6b2d5c)
    (:forest   #x1f6b3a) (:bark     #x8a4b2a) (:slate    #x5a5f6e)
    (:silver   #xb8bcc8) (:white    #xf4f1e8) (:red      #xe23c3c)
    (:orange   #xf28a2e) (:yellow   #xf5d63d) (:green    #x5fcf4f)
    (:sky      #x3fa7e8) (:lavender #x8f7ee0) (:pink     #xf08cb8)
    (:peach    #xf5c9a0))
  "Name and 24-bit RGB value of each palette colour, indexed by colour number.")

(deftype color-index () '(integer 0 15))

(deftype argb-palette () '(simple-array (unsigned-byte 32) (16)))

(defun color-rgb (index)
  "The 24-bit RGB value of palette colour INDEX."
  (second (aref *palette-colors* index)))

(defun color-name (index)
  "The keyword naming palette colour INDEX."
  (first (aref *palette-colors* index)))

(defun color-number (name)
  "The palette index of the colour called NAME (a keyword), or nil."
  (position name *palette-colors* :key #'first))

(defun rgb-components (rgb)
  "Red, green and blue of the 24-bit value RGB, each 0-255."
  (values (ldb (byte 8 16) rgb) (ldb (byte 8 8) rgb) (ldb (byte 8 0) rgb)))

(defun make-argb-palette ()
  "A vector of the 16 colours as opaque 32-bit #xAARRGGBB pixels."
  (let ((argb (make-array 16 :element-type '(unsigned-byte 32))))
    (dotimes (i 16 argb)
      (setf (aref argb i) (logior #xff000000 (color-rgb i))))))

(defvar *argb-palette* (make-argb-palette)
  "The palette as 32-bit pixels, used when the game screen is presented.")
