(in-package #:clonsol-tests)

;;; The watchdog's decisions (src/watchdog.lisp), without its thread;
;;; backlog item 115.

(def-suite watchdog-suite :in clonsol-suite)
(in-suite watchdog-suite)

(test a-main-thread-that-does-not-beat-is-stuck
  (let ((clonsol::*heartbeat* 0) (clonsol::*watchdog-delay* 1))
    (clonsol::beat)
    (is (not (clonsol::stuck-p)) "just beaten")
    (setf clonsol::*heartbeat* (- (get-internal-real-time) (* 2 internal-time-units-per-second)))
    (is (clonsol::stuck-p))))

(test a-beat-clears-the-request-to-stop
  (let ((clonsol::*stop-requested* t))
    (clonsol::beat)
    (is (null clonsol::*stop-requested*))))

(test a-safe-point-outside-clonsols-debugger-leaves-the-code-alone
  ;; From Emacs, say: SLY's debugger, not the panel, is in charge.
  (let* ((clonsol::*stop-requested* t)
         (asked nil)
         (clonsol::*interrupt-check* (lambda () (setf asked t) t))
         (sb-ext:*invoke-debugger-hook* nil))
    (clonsol::stop-at-safe-point)
    (is (null clonsol::*stop-requested*))
    (is (not asked))))

(test a-safe-point-in-a-critical-section-leaves-the-code-alone
  (let* ((asked nil)
         (clonsol::*interrupt-check* (lambda () (setf asked t) t))
         (sb-ext:*invoke-debugger-hook* 'clonsol::clonsol-debugger-hook))
    (clonsol::critical-section (clonsol::stop-at-safe-point))
    (is (not asked))))

(test without-esc-a-busy-safe-point-goes-on
  (let* ((asked nil)
         (clonsol::*platform* nil)
         (clonsol::*interrupt-check* (lambda () (setf asked t) nil))
         (sb-ext:*invoke-debugger-hook* 'clonsol::clonsol-debugger-hook))
    (finishes (clonsol::stop-at-safe-point))
    (is-true asked "it looked for Esc")))
