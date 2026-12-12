(in-package #:clonsol-tests)

;;; The list of games (src/games.lisp, backlog item 126).

(def-suite games-suite :in clonsol-suite)
(in-suite games-suite)

(defun install-pong-example ()
  "The real example cart pong in the examples directory."
  (let ((from (asdf:system-relative-pathname "clonsol" "carts/pong/"))
        (to (clonsol::cart-home "pong" (clonsol::examples-directory))))
    (dolist (file (uiop:directory-files from))
      (uiop:copy-file file (ensure-directories-exist (merge-pathnames (file-namestring file) to))))))

(defun make-example (name title)
  "An example cart NAME with TITLE in the examples directory."
  (let ((directory (clonsol::cart-home name (clonsol::examples-directory))))
    (ensure-directories-exist directory)
    (with-open-file (out (merge-pathnames "cart.lisp" directory) :direction :output)
      (format out "(:format 1 :name ~S :author \"\" :fps 30 :code (\"main.lisp\"))~%" title))
    (with-open-file (out (merge-pathnames "main.lisp" directory) :direction :output)
      (format out "(in-package #:~(~A~))~%" (clonsol::cart-package-name name)))))

(defmacro with-games (() &body body)
  "BODY in a shell with own games banan and eple and examples pong and eple."
  `(with-cart-home
     (with-surface-ui (:width 1600 :height 600)
      (with-test-loop
       (let ((clonsol::*console* (clonsol::make-console))
             (clonsol::*tab* :console)
             (clonsol::*editors* '())
             (clonsol::*seat* (clonsol::make-seat)))
       (install-pong-example)
       (make-example "eple" "Eksempel-eple")
       (clonsol:new-cart "eple" :title "Mitt eple")
       (clonsol:new-cart "banan")
       ,@body)))))

(defun games () (clonsol::seat-games clonsol::*seat*))

(defun row-names ()
  (mapcar (lambda (row) (list (first row) (second row))) (clonsol::game-list-rows (games))))

(test the-rows-show-own-games-first-then-examples
  (with-games ()
    (clonsol::open-games-list)
    (is (equal '((:new nil) (:own "banan") (:own "eple") (:heading nil) (:example "pong"))
               (row-names)))
    (is (equal "Mitt eple" (third (third (clonsol::game-list-rows (games))))) "with its title")
    (is (= 1 (clonsol::game-list-selected (games))) "the open game, banan, is selected")
    (finishes (clonsol::draw-shell))))

(test enter-opens-a-game-and-keeps-unsaved-work
  (with-games ()
    (setf (clonsol::cart-dirty clonsol::*cart*) t)
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 9)
    (clonsol::handle-shell-input (list (key :o '(:ctrl))))
    (is-true (games))
    (clonsol::handle-shell-input (list (key :down)))
    (clonsol::handle-shell-input (list (key :return)))
    (is (equal "eple" (clonsol::cart-name clonsol::*cart*)))
    (is (null (games)) "the list closed")
    (is (search "eple" (clonsol::notice)))
    (is (probe-file (merge-pathnames "cart.lisp" (clonsol::autosave-directory "banan")))
        "the game left was autosaved")))

(test the-arrows-skip-the-heading
  (with-games ()
    (clonsol::open-games-list)
    (dotimes (i 5) (clonsol::handle-shell-input (list (key :down))))
    (is (equal '(:example "pong") (subseq (nth (clonsol::game-list-selected (games))
                                              (clonsol::game-list-rows (games)))
                                         0 2)))
    (clonsol::handle-shell-input (list (key :return)))
    (is (equal "pong" (and clonsol::*cart* (clonsol::cart-name clonsol::*cart*)))
        "an example is opened (and copied): ~A" (and (games) (clonsol::game-list-problem (games))))))

(defun press-at (x y &optional (kind :mouse))
  (clonsol::input-mouse-motion clonsol::*input* x y)
  (clonsol::input-mouse-button clonsol::*input* 1 t :kind kind)
  (clonsol::step-input clonsol::*input*)
  (clonsol::handle-shell-input '())
  (clonsol::input-mouse-button clonsol::*input* 1 nil :kind kind)
  (clonsol::step-input clonsol::*input*)
  (clonsol::handle-shell-input '()))

(defun row-point (name)
  "The middle of the row for game NAME, as drawn."
  (clonsol::draw-shell)
  (let* ((index (position name (clonsol::game-list-rows (games)) :key #'second :test #'equal))
         (rect (find index (clonsol::game-list-row-rects (games)) :key #'third)))
    (list (+ 40 (first (clonsol::game-list-box (games)))) (floor (+ (first rect) (second rect)) 2))))

(test a-click-on-the-name-opens-the-list-and-a-click-opens-a-game
  (with-games ()
    (clonsol::draw-shell)
    (destructuring-bind (name x0 x1 &rest row) (find :games (clonsol::seat-tab-rects clonsol::*seat*) :key #'first)
      (declare (ignore name row))
      (press-at (floor (+ x0 x1) 2) 5))
    (is-true (games) "the name in the bar opens the list")
    (apply #'press-at (row-point "eple"))
    (is (equal "eple" (clonsol::cart-name clonsol::*cart*)))
    (is (null (games)))))

(test a-finger-taps-a-game
  (with-games ()
    (clonsol::open-games-list)
    (destructuring-bind (x y) (row-point "eple")
      (press-at x y :touch))
    (is (eq :touch (clonsol::pointer-kind)))
    (is (equal "eple" (clonsol::cart-name clonsol::*cart*)))))

(test a-press-outside-closes-the-list
  (with-games ()
    (clonsol::open-games-list)
    (clonsol::draw-shell)
    (press-at 2 (- (clonsol::ui-height clonsol::*ui*) 2))
    (is (null (games)))
    (is (equal "banan" (clonsol::cart-name clonsol::*cart*)))))

(defun type-text (text)
  (clonsol::handle-shell-input
   (loop for char across text collect (clonsol::make-key-event :text-input '() nil (string char)))))

(test a-new-game-from-a-typed-name
  (with-games ()
    (clonsol::open-games-list)
    (setf (clonsol::game-list-selected (games)) 0)
    (clonsol::handle-shell-input (list (key :return)))
    (is (equal "" (clonsol::game-list-naming (games))))
    (type-text "Eple")
    (is (search "finnes allerede" (clonsol::game-list-problem (games))) "a name taken is explained")
    (clonsol::handle-shell-input (list (key :return)))
    (is-true (games) "and the list stays")
    (dotimes (i 4) (clonsol::handle-shell-input (list (key :backspace))))
    (type-text "1x")
    (is (search "kan ikke være navnet" (clonsol::game-list-problem (games))))
    (dotimes (i 2) (clonsol::handle-shell-input (list (key :backspace))))
    (type-text "kirsebær")
    (is (null (clonsol::game-list-problem (games))))
    (finishes (clonsol::draw-shell))
    (clonsol::handle-shell-input (list (key :return)))
    (is (equal "kirsebær" (clonsol::cart-name clonsol::*cart*)))
    (is (null (games)))))

(test esc-ends-the-name-then-closes-the-list
  (with-games ()
    (clonsol::open-games-list)
    (setf (clonsol::game-list-naming (games)) "ny")
    (is-true (clonsol::shell-escape))
    (is (null (clonsol::game-list-naming (games))))
    (is-true (games))
    (is-true (clonsol::shell-escape))
    (is (null (games)))))

;;; The console follows the game opened, however it was opened (item 168).

(defun console-package-name ()
  (package-name (clonsol::console-package clonsol::*console*)))

(test the-console-works-in-the-game-opened-from-the-list
  (with-games ()
    (is (string= "CART.BANAN" (console-package-name)) "new-cart outside the console's own evaluation")
    (clonsol::handle-shell-input (list (key :o '(:ctrl))))
    (clonsol::handle-shell-input (list (key :down)))
    (clonsol::handle-shell-input (list (key :return)))
    (is (equal "eple" (clonsol::cart-name clonsol::*cart*)))
    (is (string= "CART.EPLE" (console-package-name)))
    (is (search "cart.eple" (clonsol::tab-status)) "and the status line says so")))

(test the-list-says-that-a-newer-autosave-waits
  (with-games ()
    ;; banan is open: change it, autosave it by opening eple, and open it again.
    (setf (aref (clonsol::cart-sheet clonsol::*cart*) 0) 9
          (clonsol::cart-dirty clonsol::*cart*) t)
    (sleep 1.1)                         ; the autosave must be newer than the saved files
    (clonsol:load-cart "eple")
    (clonsol::open-games-list)
    (let ((banan (position "banan" (clonsol::game-list-rows (games)) :key #'second :test #'equal)))
      (clonsol::games-list-result (clonsol::choose-game-row (games) banan)))
    (is (equal "banan" (clonsol::cart-name clonsol::*cart*)))
    (is (search "restore-autosave" (clonsol::notice)) "the notice: ~A" (clonsol::notice))
    (is (some (lambda (text) (search "restore-autosave" text)) (console-texts clonsol::*console*))
        "and the console")))
