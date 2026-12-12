(in-package #:clonsol-tests)

;;; The editors in a phone's browser (item 093).

(def-suite web-suite :in clonsol-suite)
(in-suite web-suite)

(test the-link-is-shown-as-a-qr-code
  (let ((lines (clonsol::qr-lines "http://192.168.1.23:4080/?k=0123456789abcdef0123456789abcdef")))
    (is (< 10 (length lines) 40))
    (is (= 1 (length (remove-duplicates (mapcar #'length lines)))) "every line as long")
    (is (every (lambda (line) (every (lambda (char) (find char " █▀▄")) line)) lines))
    (is (every (lambda (char) (char= char #\FULL_BLOCK)) (first lines)) "a light quiet zone")))

;;; The phone's seat, driven without a network.

(defvar *phone-packer* nil "The sender's state for the test's phone, packed by PHONE-FRAMES.")

(defmacro with-web-seat ((web &key (width 1200) (height 600) (dpr 100)) &body body)
  "Run BODY with the shell on a test surface and WEB as a phone connected to
it, WIDTH by HEIGHT pixels; its frames go to WEB's outbox, and PHONE-FRAMES
does there what the sender thread does."
  `(with-shell
     (let* ((,web (clonsol::make-web :token "t"))
            (clonsol::*web* ,web)
            (clonsol::*cart* nil)
            (clonsol::*seat* (clonsol::make-seat))
            (*phone-packer* (clonsol::make-web-packer))
            (*phone-text-sizes* '()))
       (setf (clonsol::web-client ,web) :phone
             (clonsol::web-outbox ,web) (sb-concurrency:make-mailbox))
       (unwind-protect
            (progn (post ,web :size ,width ,height ,dpr)
                   (clonsol::web-frame)
                   ,@body)
         (clonsol::free-web-ui ,web)))))

(defun post (web &rest event)
  (sb-concurrency:send-message (clonsol::web-inbox web) event))

(defvar *phone-text-sizes* '() "The text sizes the phone was told it got, the latest first (item 190).")

(defun text-size-message-p (message)
  (= 2 (aref message 0)))

(defun phone-frames (web)
  "The frames sent to the phone since the last call, each a list of
messages, as the sender packs them; and acknowledge them. The text sizes
it was told on the way are kept in *PHONE-TEXT-SIZES*."
  (prog1 (loop for message in (sb-concurrency:receive-pending-messages (clonsol::web-outbox web))
               for messages = (clonsol::web-messages *phone-packer* message)
               do (dolist (size (remove-if-not #'text-size-message-p messages))
                    (push (+ (* 256 (aref size 1)) (aref size 2)) *phone-text-sizes*))
               when (remove-if #'text-size-message-p messages)
                 collect (remove-if #'text-size-message-p messages))
    (post web :ack)))

(defun phone-jobs (web)
  "How many frames the phone's shell was drawn for since the last call,
changed or not; they are packed and acknowledged."
  (let ((messages (sb-concurrency:receive-pending-messages (clonsol::web-outbox web))))
    (dolist (message messages)
      (clonsol::web-messages *phone-packer* message))
    (post web :ack)
    (count-if #'clonsol::web-job-p messages)))

(defun phone-layout (web &optional (kind :pen))
  "Lay out the current tab for the phone as it is with KIND pointing (a pen
or a finger gets rows two lines high), to find where it shows a widget."
  (let ((clonsol::*ui* (clonsol::web-ui web))
        (clonsol::*input* (clonsol::web-input web)))
    (clonsol::input-mouse-motion clonsol::*input* (clonsol::in-window-x clonsol::*input*)
                                 (clonsol::in-window-y clonsol::*input*) :kind kind)
    (clonsol::layout-shell)))

(defun phone-tap (web x y &optional (kind :pen))
  (post web :down x y kind)
  (clonsol::web-frame)
  (post web :up x y kind)
  (clonsol::web-frame)
  (clonsol::web-frame))

(defun phone-bar-point (web name)
  (let ((rect (find name (clonsol::web-tab-rects web) :key #'first)))
    (list (floor (+ (second rect) (third rect)) 2) (+ 5 (fourth rect)))))

(test the-phone-gets-its-own-frames-at-its-own-size
  (with-web-seat (web :width 1500 :height 700 :dpr 250)
    (let ((ui (clonsol::web-ui web)))
      (is (= 1500 (clonsol::ui-width ui)))
      (is (>= (floor (clonsol::ui-width ui) (clonsol::ui-cell-width ui)) clonsol::*web-columns*)
          "the font leaves the editors their columns")
      (is (>= (floor (clonsol::ui-height ui) (clonsol::ui-line-height ui)) clonsol::*web-rows*)
          "and their lines")
      (is (/= (clonsol::ui-width ui) (clonsol::ui-width clonsol::*ui*)) "not the window's UI"))
    (let ((frame (first (phone-frames web))))
      (is (= 1 (length frame)) "the first frame is one band: everything")
      (is (equalp #(0 0 0 0 5 220 2 188 1) (subseq (first frame) 1 10)) "1500 by 700, the last band"))
    (clonsol::web-frame)
    (is (null (phone-frames web)) "nothing changed, nothing sent")))

(test the-phone-edits-the-same-editors
  (with-web-seat (web)
    (phone-frames web)
    (destructuring-bind (x y) (phone-bar-point web :score)
      (phone-tap web x y :touch))
    (is (eq :score clonsol::*tab*) "a tab chosen on the phone is the window's too")
    (phone-layout web)
    (let* ((editor (clonsol::tab-editor :score))
           (button (find :insert (clonsol::score-key-buttons editor) :key #'clonsol::key-button-key))
           (x (progn (clonsol::show-more editor t)
                     (phone-layout web)
                     (+ 3 (clonsol::widget-x button))))
           (y (+ 3 (clonsol::widget-y button))))
      (phone-tap web x y)
      (is (= 1 (length (undo-steps editor))) "a pen tap pressed the button")
      (is (clonsol::ui-dirty clonsol::*ui*) "and the window draws again")
      (phone-frames web)
      (post web :char #\c)
      (setf (clonsol::web-last-frame web) 0)
      (clonsol::web-frame)
      (is (equal "c4" (first (first (bar-names (clonsol::score-bar (clonsol::shown-score editor) 0 0)))))
          "a letter typed on the phone writes a note")
      (is (phone-frames web) "the phone was sent the change"))))

(test the-phone-cannot-reach-the-console-the-code-or-run
  (with-web-seat (web)
    (phone-frames web)
    (clonsol::show-tab :sprites)
    (clonsol::web-frame)
    (phone-frames web)
    (dolist (name '(:console :code :run))
      (is (null (find name (clonsol::web-tab-rects web) :key #'first))
          "the phone's bar leaves ~A out (item 190)" name))
    (is (equal '(:sprites :map :sfx :music :score)
               (remove-if-not (lambda (name) (assoc name clonsol::*tabs*))
                              (mapcar #'first (reverse (clonsol::web-tab-rects web)))))
        "and shows the editors")
    ;; Were they in the bar, as in the window's, a press on them is dropped.
    (setf (clonsol::seat-hidden (clonsol::web-seat web)) '())
    (dolist (name '(:console :code :run))
      (clonsol::show-tab :sprites)
      (clonsol::with-seat ((clonsol::web-seat web)) (clonsol::draw-shell))
      (destructuring-bind (x y) (phone-bar-point web name)
        (phone-tap web x y :touch))
      (is (eq :sprites clonsol::*tab*) "~A is refused" name)
      (is (eq :idle clonsol::*mode*)))
    (clonsol::show-tab :console)
    (post web :char #\a)
    (post web :key :return '())
    (clonsol::web-frame)
    (is (string= "" (clonsol::take-text (clonsol::web-input web))) "nothing typed into the console")
    (destructuring-bind (x y) (phone-bar-point web :sprites)
      (phone-tap web x y :touch))
    (is (eq :sprites clonsol::*tab*) "but the phone can leave it for an editor")))

(test a-lost-connection-lets-go
  (with-web-seat (web)
    (clonsol::show-tab :sprites)
    (post web :down 300 300 :pen)
    (clonsol::web-frame)
    (is (plusp (clonsol::in-mouse-buttons (clonsol::web-input web))) "held")
    (post web :disconnected :phone)
    (clonsol::web-frame)
    (is (null (clonsol::web-client web)))
    (is (zerop (clonsol::in-mouse-buttons (clonsol::web-input web))) "the pen is released")))

(test each-seat-has-its-own-notice
  ;; Item 108: a notice belongs to the seat that caused it.
  (with-web-seat (web)
    (clonsol::show-tab :sprites)
    (clonsol::web-frame)
    (destructuring-bind (x y) (phone-bar-point web :save)
      (phone-tap web x y :touch))
    (is (clonsol::seat-notice (clonsol::web-seat web)) "the phone says why it could not save")
    (is (null (clonsol::notice)) "the window does not")
    (clonsol::save-key)
    (is (clonsol::notice) "Ctrl-S in the window says so in the window")
    (clonsol::with-seat ((clonsol::web-seat web))
      (clonsol::show-notice "x")
      (is (equal "x" (clonsol::notice))))
    (is (not (equal "x" (clonsol::notice))) "and the phone's stays on the phone")))

(test leaving-the-phones-seat-lays-the-editors-out-for-the-window
  (with-web-seat (web :width 1500 :height 700)
    (clonsol::show-tab :sprites)
    (clonsol::draw-shell)
    (let* ((field (clonsol::editor-block-field (clonsol::tab-editor :sprites)))
           (x (clonsol::widget-x field)))
      (clonsol::with-seat ((clonsol::web-seat web))
        (is (/= x (clonsol::widget-x field)) "in the phone's seat, the phone's layout"))
      (is (= x (clonsol::widget-x field)) "after it, the window's again"))))

;;; The server itself, on a port of the loopback interface.

(defun http-status (port path &optional headers (host "localhost"))
  "The status code of GET PATH from localhost PORT, sending HEADERS too."
  (let ((socket (usocket:socket-connect "127.0.0.1" port :element-type 'character))
        (crlf (format nil "~C~C" #\Return #\Linefeed)))
    (unwind-protect
         (let ((stream (usocket:socket-stream socket)))
           (format stream "GET ~A HTTP/1.1~AHost: ~A~A~{~A~}~A" path crlf host crlf
                   (loop for header in headers collect (concatenate 'string header crlf)) crlf)
           (force-output stream)
           (parse-integer (second (uiop:split-string (read-line stream) :separator " "))))
      (usocket:socket-close socket))))

(test the-page-needs-the-token
  ;; *WEB* is global here, not bound: the server's threads read it.
  (let ((port (+ 40000 (random 20000))))
    (is (null clonsol::*web*))
    (with-output-to-string (*standard-output*)
      (clonsol:web-start :port port))
    (unwind-protect
         (let ((token (clonsol::web-token clonsol::*web*)))
           (is (search (format nil ":~D/?k=~A" port token) (clonsol::web-url clonsol::*web*)))
           (is (= 403 (http-status port "/")) "no token")
           (is (= 403 (http-status port "/?k=wrong")))
           (is (= 200 (http-status port (format nil "/?k=~A" token))))
           (is (= 404 (http-status port (format nil "/other?k=~A" token)))))
      (with-output-to-string (*standard-output*)
        (clonsol:web-stop)))
    (is (null clonsol::*web*))))

;;; The page places the pen by the canvas's box, not by the window, so a
;;; canvas the browser sizes otherwise (100vh behind a phone's address bar)
;;; still puts the arrow under the pen.

(test the-page-sizes-and-places-by-the-canvas-box
  (let ((page (clonsol::web-page)))
    (is (search "height:100dvh" page))
    (is (search "w=Math.round(r.width*dpr), h=Math.round(r.height*dpr)" page))
    (is (search "(e.clientY-r.top)*c.height/r.height" page))
    (is (not (search "innerHeight*dpr" page)))))

(test the-page-sends-sideways-scrolling-and-the-other-buttons
  ;; Items 138 and 139: two fingers move the map both ways; a pen's barrel
  ;; button and the right mouse button reach the editors.
  (let ((page (clonsol::web-page))
        (web (clonsol::make-web)))
    (is (search "send('wheel '+steps+' '+(-side))" page) "two fingers send both directions")
    (is (search "Math.sign(e.deltaX)" page) "and a touchpad its sideways turns")
    (is (search "send('down '+at(e)+' '+e.pointerType+' '+button(e))" page))
    (is (search "(e.buttons&2)" page) "a pen's barrel button is the right button")
    (clonsol::apply-web-event web (clonsol::parse-web-message "wheel 1 -2"))
    (clonsol::step-input (clonsol::web-input web))
    (let ((clonsol::*input* (clonsol::web-input web)))
      (is (= 1 (clonsol::mouse-wheel)))
      (is (= -2 (clonsol::mouse-wheel-x)) "the phone's input has the sideways steps"))))

;;; Behind tailscale serve (items 123 and 124).

(test the-link-behind-a-proxy-is-at-its-address
  (is (string= "https://pc.example.ts.net:5080/?k=0f"
               (clonsol::web-link 5080 "https://pc.example.ts.net:5080/" "0f")))
  (is (string= "https://pc.example.ts.net:5080/"
               (clonsol::web-link 5080 "https://pc.example.ts.net:5080" "0f" "eier@example.org"))
      "no token when the owner is let in instead")
  (is (search ":4080/?k=0f" (clonsol::web-link 4080 nil "0f"))))

(test behind-a-proxy-the-link-is-the-proxys-and-only-this-machine-is-heard
  (let ((port (+ 40000 (random 20000))))
    (is (null clonsol::*web*))
    (with-output-to-string (*standard-output*)
      (clonsol:web-start :port port :url "https://pc.example.ts.net:5080"))
    (unwind-protect
         (let ((token (clonsol::web-token clonsol::*web*)))
           (is (string= (format nil "https://pc.example.ts.net:5080/?k=~A" token)
                        (clonsol::web-url clonsol::*web*)))
           (is (equal "127.0.0.1" (hunchentoot:acceptor-address
                                   (clonsol::web-acceptor clonsol::*web*))))
           (is (= 200 (http-status port (format nil "/?k=~A" token))))
           (is (= 403 (http-status port "/")))
           (is (= 403 (http-status port "/" '("Tailscale-User-Login: eier@example.org")))
               "without an owner, a login is not a token"))
      (with-output-to-string (*standard-output*)
        (clonsol:web-stop)))
    (is (null clonsol::*web*))))

(test behind-tailscale-only-the-owner-comes-in-without-a-token
  (let ((port (+ 40000 (random 20000)))
        (url "https://pc.example.ts.net:5080"))
    (let ((said (with-output-to-string (*standard-output*)
                  (clonsol:web-start :port port :url url :owner "eier@example.org"))))
      (is (search "https://pc.example.ts.net:5080/" said))
      (is (not (search "?k=" said))))
    (unwind-protect
         (progn
           (is (string= "https://pc.example.ts.net:5080/" (clonsol::web-url clonsol::*web*)))
           (is (= 200 (http-status port "/" '("Tailscale-User-Login: eier@example.org"))))
           (is (= 200 (http-status port "/" '("Tailscale-User-Login: EIER@example.org")))
               "logins compare without case")
           (is (= 403 (http-status port "/")) "no login")
           (is (= 403 (http-status port "/" '("Tailscale-User-Login: en-annen@example.org"))))
           (is (= 403 (http-status port (format nil "/?k=~A" (clonsol::web-token clonsol::*web*))))
               "the token does not stand in for the owner")
           ;; Served again for the same owner, nothing changes; for another, it starts again.
           (let ((web clonsol::*web*))
             (is (string= "https://pc.example.ts.net:5080/"
                          (clonsol::web-serve :port port :url url :owner "eier@example.org")))
             (is (eq web clonsol::*web*))
             (with-output-to-string (*standard-output*)
               (clonsol::web-serve :port port :url url :owner "ny@example.org"))
             (is (not (eq web clonsol::*web*)))
             (is (equal "ny@example.org" (clonsol::web-owner clonsol::*web*)))))
      (with-output-to-string (*standard-output*)
        (clonsol::web-unserve)))
    (is (null clonsol::*web*))))

(test an-owner-needs-a-proxy
  (let ((port (+ 40000 (random 20000))))
    (with-output-to-string (*standard-output*)
      (clonsol:web-start :port port :url nil :owner "eier@example.org"))
    (unwind-protect
         (progn (is (null (clonsol::web-owner clonsol::*web*)))
                (is (search "?k=" (clonsol::web-url clonsol::*web*))))
      (with-output-to-string (*standard-output*)
        (clonsol:web-stop)))))

;;; Sound on the phone (item 094).

(defun playing-state ()
  "An audio state playing test sound effect 2 on channel 0, looping."
  (clonsol::audio-command :sfx (clonsol::find-sfx 2) 0 :all)
  clonsol::*audio-state*)

(test the-phone-gets-what-the-mixer-rendered
  (with-test-audio
    (let* ((outbox (sb-concurrency:make-mailbox))
           (clonsol::*audio-tap* (clonsol::web-sound-tap outbox))
           (clonsol::*audio-local* t)
           (state (playing-state))
           (reference (let ((clonsol::*audio-state* (clonsol::make-audio-state)))
                        (copy-seq (clonsol::render-audio-block (playing-state)))))
           (played (copy-seq (clonsol::output-block state))))
      (is (some #'plusp played) "something sounds")
      (is (equalp reference played) "the computer plays the block")
      (let ((sent (first (first (sb-concurrency:receive-pending-messages outbox)))))
        (is (equalp (clonsol::audio-message played) sent) "and the phone gets the same")))))

(test only-the-phone-leaves-the-computer-silent
  (with-test-audio
    (let* ((outbox (sb-concurrency:make-mailbox))
           (clonsol::*audio-tap* (clonsol::web-sound-tap outbox))
           (clonsol::*audio-local* nil)
           (played (clonsol::output-block (playing-state))))
      (is (every #'zerop played) "silence for the computer")
      (is (= 1 (sb-concurrency:mailbox-count outbox)) "the block went to the phone"))))

(test a-phone-that-stops-reading-holds-nothing-up
  (with-test-audio
    (let* ((outbox (sb-concurrency:make-mailbox))
           (clonsol::*audio-tap* (clonsol::web-sound-tap outbox))
           (state (playing-state)))
      (dotimes (i 200) (clonsol::output-block state))
      (is (= clonsol::*web-sound-backlog* (sb-concurrency:mailbox-count outbox))
          "blocks past the backlog are dropped, not queued"))))

(test the-phones-choice-of-where-sound-plays
  (with-web-seat (web)
    (let ((clonsol::*audio-tap* clonsol::*audio-tap*)
          (clonsol::*audio-local* clonsol::*audio-local*))
      (clonsol::connect-web-sound web)
      (is (and clonsol::*audio-tap* clonsol::*audio-local*) "both, at first")
      (post web :sound :phone)
      (clonsol::web-frame)
      (is (and clonsol::*audio-tap* (not clonsol::*audio-local*)) "the phone only")
      (post web :sound :computer)
      (clonsol::web-frame)
      (is (and (null clonsol::*audio-tap*) clonsol::*audio-local*) "the computer only")
      (post web :sound :phone)
      (post web :disconnected :phone)
      (clonsol::web-frame)
      (is (and (null clonsol::*audio-tap*) clonsol::*audio-local*) "a lost phone gives the sound back"))))

(test silence-is-not-sent
  (with-test-audio
    (let* ((outbox (sb-concurrency:make-mailbox))
           (clonsol::*audio-tap* (clonsol::web-sound-tap outbox)))
      (clonsol::output-block clonsol::*audio-state*)
      (is (zerop (sb-concurrency:mailbox-count outbox)) "nothing playing, nothing sent"))))


(test the-first-messages-of-a-new-browser-are-kept
  ;; A page sends its size as soon as it is connected, before the main
  ;; thread has taken in the connection; only another browser's are dropped.
  (with-web-seat (web)
    (let ((clonsol::*audio-tap* nil) (clonsol::*audio-local* t))
      (post web :disconnected :phone)
      (clonsol::web-frame)
      (post web :connected :new-phone)
      (post web :from :new-phone '(:size 800 500 100))
      (post web :from :intruder '(:size 300 200 100))
      (clonsol::web-frame)
      (is (eq :new-phone (clonsol::web-client web)))
      (is (= 800 (clonsol::ui-width (clonsol::web-ui web))) "the new browser's size was taken")
      (sb-concurrency:send-message (clonsol::web-outbox web) :stop))))

;;; What a client may do, whatever it sends (item 154).

(defvar *phone-evaluated* 0 "Counts the forms a test's phone got evaluated.")

(test keys-sent-before-the-size-never-reach-the-console
  (with-shell
    (let* ((web (clonsol::make-web :token "t"))
           (clonsol::*web* web)
           (clonsol::*cart* nil)
           (clonsol::*audio-tap* nil) (clonsol::*audio-local* t)
           (*phone-evaluated* 0))
      (setf (clonsol::web-client web) :phone
            (clonsol::web-outbox web) (sb-concurrency:make-mailbox))
      (unwind-protect
           (progn
             (clonsol::show-tab :sprites)
             (loop for char across "(incf clonsol-tests::*phone-evaluated*)"
                   do (post web :char char))
             (post web :key :return '())
             (clonsol::web-frame)
             (clonsol::show-tab :console)
             (post web :size 1200 600 100)
             (clonsol::web-frame)
             (clonsol::web-frame)
             (is (zerop *phone-evaluated*) "nothing was evaluated")
             (is (string= "" (clonsol::console-input clonsol::*console*)) "the console's input line is empty"))
        (clonsol::free-web-ui web)))))

(test keys-queued-by-one-client-are-gone-for-the-next
  (with-web-seat (web)
    (let ((clonsol::*audio-tap* nil) (clonsol::*audio-local* t)
          (input (clonsol::web-input web)))
      (clonsol::show-tab :sprites)
      (post web :char #\a)
      (post web :key :return '())
      (post web :disconnected :phone)
      (clonsol::web-frame)
      (is (null (clonsol::web-ui web)) "nor its UI")
      (is (null (clonsol::take-key-events input)) "no keys outlive the client")
      (is (string= "" (clonsol::take-text input)) "nor what it typed")
      (clonsol::input-key-down input :return)
      (clonsol::input-text input "b")
      (post web :connected :new-phone)
      (clonsol::web-frame)
      (is (eq :new-phone (clonsol::web-client web)))
      (is (null (clonsol::take-key-events input)) "a new client starts with none")
      (is (string= "" (clonsol::take-text input)))
      (sb-concurrency:send-message (clonsol::web-outbox web) :stop))))

(test a-size-larger-than-a-tablets-changes-nothing
  (is (null (clonsol::parse-web-message "size 8000 8000 1")))
  (is (null (clonsol::parse-web-message "size 4097 100 100")))
  (is (equal '(:size 4096 4096 300 100) (clonsol::parse-web-message "size 4096 4096 300")))
  (is (null (clonsol::parse-web-message "size 100 100 100 100 100")))
  (with-web-seat (web :width 1200 :height 600)
    (let ((ui (clonsol::web-ui web)))
      (hunchensocket:text-message-received clonsol::*web-resource* :phone "size 8000 8000 1")
      (clonsol::web-frame)
      (is (eq ui (clonsol::web-ui web)) "the same UI")
      (is (= 1200 (clonsol::ui-width ui))))))

(defun websocket-status (port path origin &optional (host "localhost"))
  "The status code of a WebSocket upgrade of PATH from ORIGIN (none if nil)."
  (http-status port path
               (append '("Connection: Upgrade" "Upgrade: websocket" "Sec-WebSocket-Version: 13"
                         "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==")
                       (and origin (list (format nil "Origin: ~A" origin))))
               host))

(test only-the-pages-own-origin-opens-the-socket
  (let ((port (+ 40000 (random 20000))))
    (with-output-to-string (*standard-output*)
      (clonsol:web-start :port port))
    (unwind-protect
         (let* ((host (format nil "192.168.1.2:~D" port))
                (path (format nil "/ws?k=~A" (clonsol::web-token clonsol::*web*))))
           (is (= 403 (websocket-status port path "https://evil.example" host)) "another site's page")
           (is (= 403 (websocket-status port path "null" host)))
           (is (= 403 (websocket-status port path nil host)) "no Origin")
           (is (= 403 (websocket-status port path (format nil "http://localhost:~D" port) host))
               "another host than the request's")
           (is (= 101 (websocket-status port path (format nil "http://~A" host) host)) "the page's own"))
      (with-output-to-string (*standard-output*)
        (clonsol:web-stop))))
  (let ((port (+ 40000 (random 20000)))
        (url "https://pc.example.ts.net:5080"))
    (with-output-to-string (*standard-output*)
      (clonsol:web-start :port port :url url :owner "eier@example.org"))
    (unwind-protect
         (let ((login "Tailscale-User-Login: eier@example.org")
               (host (format nil "127.0.0.1:~D" port)))
           (flet ((status (origin)
                    (http-status port "/ws"
                                 (list "Connection: Upgrade" "Upgrade: websocket" "Sec-WebSocket-Version: 13"
                                       "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" login
                                       (format nil "Origin: ~A" origin))
                                 host)))
             (is (= 403 (status "https://evil.example")) "another site's page, with the owner's login")
             (is (= 403 (status (format nil "http://~A" host))) "behind the proxy, the proxy's address counts")
             (is (= 101 (status url)) "the page's own")))
      (with-output-to-string (*standard-output*)
        (clonsol:web-stop)))))

;;; The phone's frames without holding up the frame loop (item 150).

(defmacro counting-calls ((counts &rest names) &body body)
  "Run BODY with each function in NAMES counting, in the alist COUNTS, the
threads it is called on: (name . threads)."
  `(let ((,counts (list ,@(loop for name in names collect `(list ',name)))))
     (dolist (name ',names)
       (let ((name name))
         (sb-int:encapsulate name 'counting
                             (lambda (function &rest arguments)
                               (sb-ext:atomic-push sb-thread:*current-thread*
                                                   (cdr (assoc name ,counts)))
                               (apply function arguments)))))
     (unwind-protect (progn ,@body)
       (dolist (name ',names)
         (sb-int:unencapsulate name 'counting)))))

(defun wait-for (predicate &optional (seconds 10))
  (loop repeat (* seconds 100)
        until (funcall predicate)
        do (sleep 0.01))
  (funcall predicate))

(test the-sender-packs-and-a-size-loads-the-fonts-once
  (with-web-seat (web)
    (let* ((sent (sb-concurrency:make-mailbox))
           (outbox (clonsol::web-outbox web))
           (sender (sb-thread:make-thread #'clonsol::run-web-sender :name "test web sender"
                                          ;; The pictures sent; the text size the phone
                                          ;; is told with each size is not one.
                                          :arguments (list outbox (lambda (octets)
                                                                    (unless (text-size-message-p octets)
                                                                      (sb-concurrency:send-message sent octets)))))))
      (unwind-protect
           (counting-calls (counts clonsol::band-png clonsol::changed-bands clonsol::load-fonts)
             (post web :size 1000 500 300)
             (clonsol::web-frame)
             (is (= 1 (length (cdr (assoc 'clonsol::load-fonts counts)))) "one font load for a size")
             (is (wait-for (lambda () (plusp (sb-concurrency:mailbox-count sent)))) "the frame was sent")
             (setf (clonsol::web-last-frame web) 0)
             (clonsol::show-tab :sprites)
             (post web :ack)
             (clonsol::web-frame)
             (is (wait-for (lambda () (< 1 (sb-concurrency:mailbox-count sent)))) "and the change")
             (is (zerop (sb-concurrency:mailbox-count outbox)))
             (is (plusp (length (cdr (assoc 'clonsol::band-png counts)))))
             (is (null (member sb-thread:*current-thread*
                               (append (cdr (assoc 'clonsol::band-png counts))
                                       (cdr (assoc 'clonsol::changed-bands counts)))))
                 "no comparing or packing on the main thread"))
        (sb-concurrency:send-message outbox :stop)
        (sb-thread:join-thread sender :default nil :timeout 10)))))

(test the-sender-gives-the-buffers-back
  (with-web-seat (web)
    (phone-frames web)
    (let ((buffers '()))
      (dotimes (i 6)
        (clonsol::show-tab (if (evenp i) :sprites :map))
        (setf (clonsol::web-last-frame web) 0)
        (clonsol::web-frame)
        (let ((job (first (sb-concurrency:list-mailbox-messages (clonsol::web-outbox web)))))
          (when job (pushnew (clonsol::web-job-pixels job) buffers)))
        (is (= 1 (length (phone-frames web))) "frame ~D was sent" i))
      (is (= 2 (length buffers)) "two buffers, taken in turn"))))

(test a-frame-only-when-the-picture-can-have-changed
  (with-web-seat (web)
    (clonsol::show-tab :sprites)
    (dotimes (i 3)
      (setf (clonsol::web-last-frame web) 0)
      (clonsol::web-frame)
      (phone-frames web))
    (setf (clonsol::web-last-frame web) 0)
    (clonsol::web-frame)
    (is (zerop (sb-concurrency:mailbox-count (clonsol::web-outbox web))) "nothing asked for a redraw, nothing drawn")
    ;; A change the phone makes is drawn once, not again for the window's redraw.
    (post web :move 400 300 :mouse)
    (is (= 1 (loop repeat 4
                   do (setf (clonsol::web-last-frame web) 0)
                      (clonsol::web-frame)
                   sum (phone-jobs web)))
        "the phone's own change is drawn once")
    ;; Moving the window's mouse over an unchanged picture sends the phone
    ;; nothing. Until item 143 the move still asks for a redraw, so the phone's
    ;; shell is drawn and read back; the sender finds nothing changed.
    (clonsol::input-mouse-motion clonsol::*input* 300 300)
    (clonsol::handle-shell-input '())
    (setf (clonsol::web-last-frame web) 0)
    (clonsol::web-frame)
    (is (null (phone-frames web)) "no frame for the window's mouse")))

(test the-phones-font-size-is-found-without-loading-each-size
  ;; The size a search finds, opening the fonts at each size from the
  ;; largest down, measured here on a few opened fonts instead.
  (flet ((searched (width height dpr zoom)
           (loop for size from (clonsol::clamp-font-size (max 8 (round (* clonsol::*web-points* dpr zoom) 10000)))
                   downto 8
                 until (multiple-value-bind (cell line) (clonsol::font-cell-size size)
                         (and (>= (floor width cell) clonsol::*web-columns*)
                              (>= (floor height line) clonsol::*web-rows*)))
                 finally (return size))))
    (dolist (size '((500 900) (800 1700) (1080 2310) (1500 700) (2232 2270) (2520 870) (4096 4096)))
      (dolist (dpr '(100 200 263 300 400))
        (dolist (zoom '(60 100 150))
          (destructuring-bind (width height) size
            (is (= (searched width height dpr zoom) (clonsol::web-font-size width height dpr zoom))
                "~D by ~D pixels at ~D, text size ~D" width height dpr zoom)))))))

;;; Text large enough to read and targets large enough to hit (item 190).

(test the-phone-opens-a-game-from-the-list-over-the-console
  ;; The window is at the console when the phone connects: the name in the
  ;; phone's bar opens the list there too, and a tap in it opens a game.
  (with-cart-home
    (with-web-seat (web :width 2232 :height 2270 :dpr 263)
      (clonsol:new-cart "eple")
      (clonsol:save-cart)
      (clonsol:new-cart "banan")
      (clonsol:save-cart)
      (clonsol::show-tab :console)
      (clonsol::with-seat ((clonsol::web-seat web)) (clonsol::draw-shell))
      (destructuring-bind (x y) (phone-bar-point web :games)
        (phone-tap web x y :touch))
      (let ((games (clonsol::seat-games (clonsol::web-seat web))))
        (is-true games "the list is open over the console")
        (clonsol::with-seat ((clonsol::web-seat web)) (clonsol::draw-shell))
        (let ((rect (find "eple" (clonsol::game-list-row-rects games)
                          :key (lambda (rect) (second (nth (third rect) (clonsol::game-list-rows games))))
                          :test #'equal)))
          (phone-tap web 300 (floor (+ (first rect) (second rect)) 2) :touch)))
      (is (equal "eple" (clonsol::cart-name clonsol::*cart*)) "a tap on a game opens it")
      (is (null (clonsol::seat-games (clonsol::web-seat web))))
      (is (eq :console clonsol::*tab*))
      ;; With the list closed, the console is out of reach as before.
      (post web :down 300 600 :touch)
      (clonsol::web-frame)
      (is-true (clonsol::web-dropped web) "a press on the console is dropped")
      (post web :up 300 600 :touch)
      (clonsol::web-frame))))

(test the-phones-font-follows-its-pixel-ratio-and-its-text-size
  ;; A folding phone's inner screen on its end, 850 by 865 CSS pixels at 2.625.
  (let ((normal (clonsol::web-font-size 2232 2270 263))
        (larger (clonsol::web-font-size 2232 2270 263 130))
        (smaller (clonsol::web-font-size 2232 2270 263 80)))
    (is (= (round (* clonsol::*web-points* 2.63)) normal) "18 CSS pixels where there is room")
    (is (< smaller normal larger) "the text size chosen on the phone scales it")
    (is (< 95 (clonsol::web-zoom-given normal 263) 105) "the phone is told it got what it asked for")
    (is (< 125 (clonsol::web-zoom-given larger 263) 135)))
  ;; Its outer screen, narrow: no larger than leaves the editors their columns.
  (let ((size (clonsol::web-font-size 1080 2310 263 200)))
    (is (>= (floor 1080 (clonsol::font-cell-size size)) clonsol::*web-columns*))
    (is (< (floor 1080 (clonsol::font-cell-size (1+ size))) clonsol::*web-columns*) "and no smaller than that")
    (is (< (clonsol::web-zoom-given size 263) 200) "the phone is told it got less"))
  ;; On its side, low: no larger than leaves them their lines.
  (let ((size (clonsol::web-font-size 2520 870 263)))
    (is (>= (floor 870 (nth-value 1 (clonsol::font-cell-size size))) clonsol::*web-rows*))
    (is (< (floor 870 (nth-value 1 (clonsol::font-cell-size (1+ size)))) clonsol::*web-rows*))))

(test a-new-text-size-gives-the-phone-a-new-font-and-says-what-it-got
  (with-web-seat (web :width 2232 :height 2270 :dpr 263)
    (phone-frames web)
    (is (< 95 (first *phone-text-sizes*) 105) "told its text size with its first frame")
    (let ((ui (clonsol::web-ui web))
          (size (clonsol::ui-size (clonsol::web-ui web))))
      (post web :size 2232 2270 263 100)
      (clonsol::web-frame)
      (is (eq ui (clonsol::web-ui web)) "the same size again keeps the UI")
      (phone-frames web)
      (post web :size 2232 2270 263 130)
      (clonsol::web-frame)
      (is (> (clonsol::ui-size (clonsol::web-ui web)) size) "a larger text size is a larger font")
      (is (= 2232 (clonsol::ui-width (clonsol::web-ui web))) "on the same screen")
      (let ((frame (first (phone-frames web))))
        (is (= 1 (length frame)) "sent whole")
        (is (equalp #(0 0 0 0) (subseq (first frame) 1 5))))
      (is (< 125 (first *phone-text-sizes*) 135))
      ;; More than the screen has room for: the largest that leaves the
      ;; editors their columns, and the phone is told, so its next step
      ;; goes from there.
      (post web :size 2232 2270 263 300)
      (clonsol::web-frame)
      (phone-frames web)
      (is (< 130 (first *phone-text-sizes*) 300))
      (is (>= (floor 2232 (clonsol::ui-cell-width (clonsol::web-ui web))) clonsol::*web-columns*)))))

(test the-phone-is-laid-out-for-a-finger-before-it-is-touched
  (with-web-seat (web :width 2232 :height 2270 :dpr 263)
    (is (eq :touch (clonsol::pointer-kind (clonsol::web-input web))))
    (clonsol::show-tab :sprites)
    (clonsol::web-frame)
    (let ((ui (clonsol::web-ui web)))
      (phone-layout web :touch)
      (let* ((editor (clonsol::tab-editor :sprites))
             (button (first (clonsol::editor-tool-buttons editor)))
             (y (clonsol::widget-y button)))
        (is (= (clonsol::widget-height button) (* 2 (clonsol::ui-line-height ui))) "rows two lines high")
        (destructuring-bind (x0 x1 y0 y1) (rest (find :sprites (clonsol::web-tab-rects web) :key #'first))
          (declare (ignore x0 x1))
          (is (>= (- y1 y0) (* 2 (clonsol::ui-line-height ui))) "and a tab two lines high"))
        ;; The first tap changes nothing in the layout: it lands on what the
        ;; first frame showed.
        (phone-tap web (+ 5 (clonsol::widget-x button)) (+ 5 y) :touch)
        (phone-layout web :touch)
        (is (= y (clonsol::widget-y button)))))))

(test every-widget-is-inside-a-folding-phones-screens
  ;; The inner screen on its end and on its side, the outer screen on its
  ;; end and on its side, in pixels at 2.625, at the text sizes the page
  ;; steps through; the font is the one the phone gets.
  (dolist (screen '((2232 2270) (2484 2020) (1080 2310) (2520 870)))
    (dolist (zoom '(70 100 130 175))
      (destructuring-bind (width height) screen
        (with-web-seat (web :width width :height height :dpr 263)
          (post web :size width height 263 zoom)
          (clonsol::web-frame)
          (dolist (tab '(:sprites :map :sfx :music :score))
            (clonsol::show-tab tab)
            (clonsol::web-frame)
            (phone-layout web :pen)
            ;; A row is two lines high, or the 48 CSS pixels a finger needs
            ;; where larger text makes that less.
            (let ((row (min (* 2 (clonsol::ui-line-height (clonsol::web-ui web)))
                            (clonsol::seat-touch-row (clonsol::web-seat web)))))
              (is (= (round (* 48 2.63)) (clonsol::seat-touch-row (clonsol::web-seat web))))
              (dolist (widget (editor-targets tab))
                (when (typep widget '(and (or clonsol::button clonsol::toggle clonsol::number-field)
                                      (not clonsol::pick) (not clonsol::picture-button)))
                  (is (<= row (clonsol::widget-height widget))
                      "~A at ~D, ~A: ~A is ~D high" screen zoom tab (type-of widget)
                      (clonsol::widget-height widget)))
                (is (<= (+ (clonsol::widget-y widget) (clonsol::widget-height widget)) height)
                    "~A at ~D, ~A: ~A above the bottom" screen zoom tab (type-of widget))
                (is (<= (+ (clonsol::widget-x widget) (clonsol::widget-width widget)) width)
                    "~A at ~D, ~A: ~A left of the edge" screen zoom tab (type-of widget))))))))))

(test the-phones-note-is-whole-on-a-narrow-screen
  ;; The note over a tab the phone may not use is longer than a narrow
  ;; screen is wide: it is drawn on more lines.
  (with-web-seat (web :width 1080 :height 2310 :dpr 263)
    (let* ((clonsol::*ui* (clonsol::web-ui web))
           (columns (floor 1080 (clonsol::ui-cell-width clonsol::*ui*))))
      (is (> (length (clonsol::msg :web-pick-editor)) columns) "longer than the screen is wide")
      (clonsol::ui-clear :background)
      (clonsol::draw-tooltip (clonsol::msg :web-pick-editor) 0 100)
      (let ((pixels (clonsol::read-ui-pixels))
            (line (clonsol::ui-line-height clonsol::*ui*)))
        ;; The box's frame, in the accent colour, at its left edge on two lines.
        (is (= (clonsol::ui-color-rgb :accent) (ui-pixel pixels 0 (+ 100 line (floor line 2)))))
        (is (= (clonsol::ui-color-rgb :accent) (ui-pixel pixels 0 (+ 100 (* 2 line) (floor line 2)))))
        (is (/= (clonsol::ui-color-rgb :accent) (ui-pixel pixels 0 (+ 100 (* 6 line)))))))))

;;; The phone while the window waits for the user (item 159).

(defmacro with-panel-over-phone ((panel) &body body)
  "Run BODY with PANEL, a restart panel, ready to open in the window, as in
a running frame loop; the panel closes as :timed-out after 5 seconds."
  `(with-test-panel (,panel)
     (close-panel-later ,panel 5)
     (let ((clonsol::*loop-state* :running)
           (clonsol::*frame-stats* (clonsol::make-frame-stats))
           (clonsol::*panel* ,panel))
       ,@body)))

(defun wait-until (test)
  "Wait, at most 5 seconds, until TEST returns true."
  (loop repeat 250 until (funcall test) do (sleep 1/50)))

(test the-phones-connection-is-kept-up-while-the-panel-is-open
  (with-web-seat (web)
    (let ((clonsol::*audio-tap* nil) (clonsol::*audio-local* t)
          (inbox (clonsol::web-inbox web)))
      (with-panel-over-phone (panel)
        (post web :disconnected :phone)
        (sb-thread:make-thread
         (lambda ()
           (wait-until (lambda () (null (clonsol::web-client web))))
           (post web :connected :new-phone)
           (dotimes (i 50) (post web :from :new-phone (list :move i i :pen)))
           (wait-until (lambda () (and (eq :new-phone (clonsol::web-client web))
                                       (zerop (sb-concurrency:mailbox-count inbox)))))
           (setf (clonsol::panel-choice panel) :served)))
        (is (eq :served (clonsol::panel-loop panel)) "the phone's messages were taken while the panel was open")
        (is (eq :new-phone (clonsol::web-client web)) "the lost phone let go, and a new one connected")
        (is (zerop (sb-concurrency:mailbox-count inbox)) "nothing waits in the inbox"))
      (sb-concurrency:send-message (clonsol::web-outbox web) :stop))))

(test the-phone-is-held-while-the-panel-is-open
  (with-web-seat (web)
    (clonsol::show-tab :sprites)
    (clonsol::web-frame)
    (phone-frames web)
    (let ((outbox (clonsol::web-outbox web))
          (held (clonsol::msg :web-held)))
      (with-panel-over-phone (panel)
        (setf (clonsol::web-last-frame web) 0)
        (post web :down 300 300 :pen)
        (post web :up 300 300 :pen)
        (sb-thread:make-thread
         (lambda ()
           (wait-until (lambda () (and (equal held (clonsol::seat-notice (clonsol::web-seat web)))
                                       (plusp (sb-concurrency:mailbox-count outbox)))))
           (setf (clonsol::panel-choice panel) :held)))
        (is (eq :held (clonsol::panel-loop panel)))
        (is (equal held (clonsol::seat-notice (clonsol::web-seat web))) "the phone says why")
        (is (phone-frames web) "and was sent a picture that shows it")
        (is (null (undo-steps (clonsol::tab-editor :sprites)))
            "the press drew nothing")
        (is (null (clonsol::seat-notice clonsol::*seat*)) "the window says nothing")))))

;;; Item 160: a frame with nothing changing lays nothing out.

(test with-a-phone-and-nothing-changing-nothing-is-laid-out
  (with-web-seat (web)
    (clonsol::show-tab :sprites)
    ;; Let the phone draw the sprite editor and show it.
    (dotimes (i 4)
      (setf (clonsol::web-last-frame web) 0)
      (clonsol::web-frame)
      (phone-frames web))
    (clonsol::web-frame)
    (let ((layouts 0))
      (sb-int:encapsulate 'clonsol::layout-editor 'count
                          (lambda (function &rest args) (incf layouts) (apply function args)))
      (unwind-protect
           (progn (setf (clonsol::web-last-frame web) 0)
                  (dotimes (i 3) (clonsol::web-frame)))
        (sb-int:unencapsulate 'clonsol::layout-editor 'count))
      (is (= 0 layouts) "no layout in frames where nothing changed"))
    (post web :down 300 300 :pen)
    (let ((layouts 0))
      (sb-int:encapsulate 'clonsol::layout-editor 'count
                          (lambda (function &rest args) (incf layouts) (apply function args)))
      (unwind-protect (clonsol::web-frame)
        (sb-int:unencapsulate 'clonsol::layout-editor 'count))
      (is (plusp layouts) "a press on the phone is laid out for"))))
