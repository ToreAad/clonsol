(in-package #:clonsol.console)

;;; Seats (design.md, "Editors in a browser"; backlog item 108). A seat is
;;; one screen and its pointer: the window, or the phone the editors are
;;; served to (item 093). Both show the same tab, editors and undo, but each
;;; has its own UI surface, input, mouse, tooltip, pending pen press, tab bar
;;; and notice. Everything the shell keeps per screen is a slot here, so a
;;; new piece of it cannot be shared between the screens by mistake.

(defstruct (mouse-state (:conc-name mouse-state-))
  "The pointer at the last frame."
  (down nil) (x 0) (y 0)
  (button 1))                           ; the button held: 1, 2 or 3 (item 138)

(defstruct (hover (:conc-name hover-))
  "The widget under the pointer, since when (internal time), and whether its tooltip shows."
  (widget nil) (since 0) (shown nil))

(defstruct (pending-press (:conc-name pending-press-))
  "A pen's or finger's press not yet given to the editor (item 092), and
whether it showed a tooltip instead."
  x y time (tooltip nil))

(defstruct (seat (:conc-name seat-))
  "One screen and its pointer. The window's seat leaves UI and INPUT nil:
it uses *UI* and *INPUT* as the platform sets them."
  (ui nil)
  (input nil)
  (mouse (make-mouse-state))
  (hover (make-hover))
  (pending nil)                         ; a PENDING-PRESS, or nil
  (hidden '())                          ; tabs and buttons its tab bar leaves out: what it may not use (item 190)
  (touch-row nil)                       ; pixels a row of widgets needs for a pen or a finger, where the screen's
                                        ; pixel ratio says (the phone's); nil: two lines of the font (item 190)
  (tab-rects '())                       ; (name x0 x1 y0 y1) of the tab bar's tabs and buttons, as drawn
  (bar-columns nil)                     ; (key . columns): the fewest columns its tab bar takes as one row, and
                                        ; what that was worked out from (BAR-ONE-ROW-COLUMNS)
  (notice nil)                          ; the line shown in the status row for a while (item 129)
  (notice-since 0)                      ; when it was shown (internal time)
  (notice-sticky nil)                   ; true: it says something failed, and stays until a key or press
  (status-top nil)                      ; the top of the status row, as drawn
  (games nil)                           ; the list of games (item 126) while it is open
  (stop-rect nil)                       ; (x y width height) of the stop button over a game, or nil
  (watch-rows '()))                     ; (top bottom watch) of each watch drawn, for the mouse (item 166)

(defvar *window-seat* (make-seat) "The window's seat.")

(defvar *seat* *window-seat* "The seat the shell is drawing on and taking input from.")

(defvar *enter-seat-hook* nil
  "A function of no arguments called after a seat is entered and after it is
left, so the editors are laid out for the seat now current (editors.lisp).")

(defun call-with-seat (seat thunk)
  "Call THUNK with SEAT current: its UI and input (if it has its own) and
its shell state. The editors are laid out for SEAT on the way in, and for
the seat before it on the way out, so input meets the widgets where the
current seat shows them."
  (unwind-protect
       (let ((*seat* seat)
             (*ui* (or (seat-ui seat) *ui*))
             (*input* (or (seat-input seat) *input*)))
         (when *enter-seat-hook* (funcall *enter-seat-hook*))
         (funcall thunk))
    ;; Leaving, once the bindings above are gone: the outer seat's layout.
    (when *enter-seat-hook* (funcall *enter-seat-hook*))))

(defmacro with-seat ((seat) &body body)
  "Run BODY with SEAT current (see CALL-WITH-SEAT)."
  `(call-with-seat ,seat (lambda () ,@body)))
