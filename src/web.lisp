(in-package #:clonsol.app)

;;; The editors in a phone's browser (item 093, design.md "Editors in a
;;; browser"). With (web-start), or --web on the command line, clonsol
;;; serves a page and a WebSocket on the home network. The page is a canvas
;;; that shows the editors drawn here at the phone's size and sends its
;;; pen, finger and keyboard back. Nothing is compiled for the browser and
;;; the cart stays on this machine.
;;;
;;; The phone is a second seat on the same editors: its own input, UI
;;; surface, mouse state, tooltip and tab bar, the same tab, editors and
;;; undo. The server's threads only read and write the socket: events go to
;;; the main thread through a mailbox, and frames leave through a sender
;;; thread, so a slow network never holds up the frame loop. The main thread
;;; only draws the phone's shell and reads its pixels back; the sender
;;; compares them with what the phone shows and packs the changes (item 150).

(defun send-web-frames (client outbox)
  "Send what comes in OUTBOX to CLIENT until told to stop, packing frames
here; a broken connection is the reader's to notice."
  (run-web-sender outbox (lambda (octets) (hunchensocket:send-binary-message client octets))))

(defun run-web-sender (outbox send)
  "Call SEND with each message for the page that what comes in OUTBOX makes,
until told to stop."
  (let ((packer (make-web-packer)))
    (loop for message = (sb-concurrency:receive-message outbox)
          until (eq message :stop)
          do (ignore-errors
              (dolist (octets (web-messages packer message))
                (funcall send octets))))))

;;; Starting and stopping.

(defun web-address ()
  "This machine's address on the network it would reach the internet by, or
\"localhost\". Connecting a UDP socket sends nothing."
  (or (ignore-errors
       (let ((socket (make-instance 'sb-bsd-sockets:inet-socket :type :datagram :protocol :udp)))
         (unwind-protect
              (progn (sb-bsd-sockets:socket-connect socket #(192 0 2 1) 9)
                     (format nil "~{~D~^.~}" (coerce (sb-bsd-sockets:socket-name socket) 'list)))
           (sb-bsd-sockets:socket-close socket))))
      "localhost"))

(defun default-web-port ()
  "The port from CLONSOL_WEB_PORT, or *WEB-DEFAULT-PORT*."
  (let ((value (web-integer (uiop:getenv "CLONSOL_WEB_PORT"))))
    (if (and value (< 0 value 65536)) value *web-default-port*)))

(defun default-web-url ()
  "The address from CLONSOL_WEB_URL that a proxy serves the editors at, or nil."
  (let ((value (uiop:getenv "CLONSOL_WEB_URL")))
    (and value (plusp (length value)) value)))

(defun default-web-owner ()
  "The Tailscale login from CLONSOL_WEB_OWNER let in without a token, or nil."
  (let ((value (uiop:getenv "CLONSOL_WEB_OWNER")))
    (and value (plusp (length value)) value)))

(defun web-link (port url token &optional owner)
  "The link to the editors: at URL when a proxy serves them there (Tailscale,
item 123), else at this machine's address on PORT; with the token, unless
an OWNER is let in instead (item 124)."
  (cond (owner (format nil "~A/" (string-right-trim "/" url)))
        (url (format nil "~A/?k=~A" (string-right-trim "/" url) token))
        (t (format nil "http://~A:~D/?k=~A" (web-address) port token))))

(defun web-start (&key (port (default-web-port)) (url (default-web-url))
                       (owner (default-web-owner)))
  "Serve the editors to a browser on the home network, on PORT. With URL,
the address a proxy such as `tailscale serve' gives them, listen on this
machine only and give the link at URL. With URL and OWNER, a Tailscale
login, let in only requests `tailscale serve' says come from OWNER, with
no token in the link."
  (cond (*web* (format t "~A~%" (msg :web-already (web-url *web*))))
        (t (let* ((owner (and url owner))
                  (web (make-web :token (random-token) :port port :owner owner))
                  (acceptor (make-instance 'web-acceptor :port port
                                                         :address (and url "127.0.0.1")
                                                         :access-log-destination nil
                                                         :message-log-destination nil)))
             (handler-case (hunchentoot:start acceptor)
               (error (condition)
                 (format t "~A~%" (msg :web-port-taken port (condition-text condition)))
                 (return-from web-start nil)))
             (pushnew 'web-dispatch hunchensocket:*websocket-dispatch-table*)
             (setf (web-acceptor web) acceptor
                   (web-url web) (web-link port url (web-token web) owner)
                   (web-proxied web) (and url t)
                   *web* web)
             (say-web-url web))))
  (values))

(defun web-stop ()
  "Stop serving the editors to a browser."
  (let ((web *web*))
    (when web
      (setf *web* nil)
      (forget-web-client web)
      (ignore-errors (hunchentoot:stop (web-acceptor web) :soft nil))
      (free-web-ui web)
      (format t "~A~%" (msg :web-stopped))))
  (values))

;;; For scripts that reach the image through Slynk (such as one that serves
;;; the editors on a tailnet, item 123): what they start and stop is said in the console, where the QR
;;; code can be scanned, not to the script.

(defun call-in-console (function)
  "Call FUNCTION with its output in the console, when there is one."
  (if *console*
      (with-console-io ((console-io *console*))
        (funcall function))
      (funcall function)))

(defun web-serve (&key (port (default-web-port)) url owner)
  "Serve the editors as WEB-START does, saying so in the console, and return
the link. Already served there for OWNER, they go on as they are; served
otherwise, they are stopped first."
  (unless (and *web* url owner
               (equal (web-url *web*) (web-link port url nil owner))
               (equal (web-owner *web*) owner))
    (call-in-console (lambda ()
                       (web-stop)
                       (web-start :port port :url url :owner owner))))
  (and *web* (web-url *web*)))

(defun web-unserve ()
  "Stop serving the editors, saying so in the console."
  (when *web*
    (call-in-console #'web-stop))
  nil)

(defun say-web-url (web)
  "Tell the user the link, and show it as a QR code to scan."
  (format t "~A~%" (msg (cond ((web-owner web) :web-started-owner)
                              ((web-proxied web) :web-started-proxied)
                              (t :web-started))
                        (web-url web)))
  (dolist (line (qr-lines (web-url web)))
    (format t "~A~%" line)))

(defun qr-lines (text)
  "TEXT as a QR code in lines of half blocks: light modules drawn, dark ones
left as the background, two rows of modules a line, with a quiet zone."
  (let* ((symbol (cl-qrencode:encode-symbol text :level :level-l))
         (matrix (cl-qrencode:matrix symbol))
         (size (cl-qrencode:modules symbol))
         (border 2))
    (flet ((light-p (row column)
             (or (not (< -1 row size)) (not (< -1 column size))
                 (not (cl-qrencode:dark-module-p matrix row column)))))
      (loop for row from (- border) below (+ size border) by 2
            collect (coerce (loop for column from (- border) below (+ size border)
                                  collect (let ((top (light-p row column))
                                                (bottom (light-p (1+ row) column)))
                                            (cond ((and top bottom) #\FULL_BLOCK)
                                                  (top #\UPPER_HALF_BLOCK)
                                                  (bottom #\LOWER_HALF_BLOCK)
                                                  (t #\Space))))
                            'string)))))

;;; On the main thread: the phone's seat.

(defun free-web-ui (web)
  (when (web-ui web)
    (free-surface-ui (web-ui web) (web-target web))
    (setf (web-ui web) nil (web-target web) nil (web-free web) nil)))

(defun forget-web-client (web)
  "Let the browser go: stop its sender, release what it held, free its UI
(the next browser has none until it sends its size)."
  (when (web-sender web)
    (sb-concurrency:send-message (web-outbox web) :stop)
    (setf (web-sender web) nil))
  (when (web-client web)
    (ignore-errors (hunchensocket:close-connection (web-client web)))
    (setf (web-client web) nil))
  (disconnect-web-sound)
  (input-release-all (web-input web))
  (clear-web-keys web)
  (free-web-ui web)
  (setf (seat-pending (web-seat web)) nil (web-waiting web) nil (web-full web) t (web-dropped web) nil))

(defun clear-web-keys (web)
  "Forget the keys and text the phone sent that were not yet used."
  (take-key-events (web-input web))
  (take-text (web-input web)))

(defun web-font-size (width height dpr &optional (zoom 100))
  "The phone's UI font size on a screen WIDTH by HEIGHT pixels: *WEB-POINTS*
at the phone's pixel ratio DPR (in hundredths) times ZOOM percent, the text
size chosen on the phone; smaller where that would leave fewer than
*WEB-COLUMNS* columns or *WEB-ROWS* lines, which the editors need (item
190). A monospace font's cell grows in step with its size, so one
measurement gives the size, and a few more on opened fonts, without
atlases, check it."
  (let ((start (clamp-font-size (max 8 (round (* *web-points* dpr zoom) 10000))))
        (lowest (clamp-font-size 8)))
    (flet ((fits-p (size)
             (multiple-value-bind (cell line) (font-cell-size size)
               (and (>= (floor width cell) *web-columns*) (>= (floor height line) *web-rows*)))))
      (if (fits-p start)
          start
          (multiple-value-bind (cell line) (font-cell-size start)
            (let ((size (max lowest (min (1- start)
                                         (floor (* start width) (* *web-columns* cell))
                                         (floor (* start height) (* *web-rows* line))))))
              (loop while (and (> size lowest) (not (fits-p size))) do (decf size))
              (loop while (and (< (1+ size) start) (fits-p (1+ size))) do (incf size))
              size))))))

(defun web-zoom-given (size dpr)
  "The text size, in percent, that the font SIZE is at the pixel ratio DPR:
what the phone asked for, or less where the screen has no room for it."
  (round (* size 10000) (* *web-points* dpr)))

(defun set-web-size (web width height dpr &optional (zoom 100))
  "Give the phone a UI of WIDTH by HEIGHT pixels at the text size ZOOM, with
its fonts loaded once and two pixel buffers for its frames; send it all,
and tell the page the text size it got."
  (let ((size (web-font-size width height dpr zoom)))
    (unless (and (web-ui web) (= width (ui-width (web-ui web))) (= height (ui-height (web-ui web)))
                 (= size (ui-size (web-ui web))))
      (free-web-ui web)
      (multiple-value-bind (ui target) (make-surface-ui width height :size size)
        (let ((free (sb-concurrency:make-mailbox :name "clonsol web pixels")))
          (dotimes (i 2)
            (sb-concurrency:send-message
             free (make-array (* width height) :element-type '(unsigned-byte 32))))
          (setf (web-ui web) ui (web-target web) target (web-free web) free))))
    (setf (seat-touch-row (web-seat web)) (round (* *web-touch-points* dpr) 100))
    (when (web-outbox web)
      (sb-concurrency:send-message (web-outbox web) (list (zoom-message (web-zoom-given size dpr))))))
  (setf (web-full web) t (web-waiting web) nil (web-drawn web) -1))

(defun web-bar-hit (web x y)
  "The tab or button the phone's tab bar has at X, Y, or nil."
  (bar-hit (web-tab-rects web) x y))

(defun web-press-allowed-p (web x y)
  "True if the phone may press at X, Y: not a forbidden tab or the run
button, and outside the tab bar only in a tab it may use, or on the list
of games while the phone has it open: the list takes that press, or
closes, over any tab (item 190)."
  (let ((hit (web-bar-hit web x y)))
    (cond (hit (not (member hit (cons :run *web-forbidden-tabs*))))
          ((seat-games (web-seat web)) t)
          ;; The bar's height follows the phone's own pointer (item 190).
          ((< y (let ((*ui* (web-ui web)) (*input* (web-input web))) (tab-bar-height))) t)
          (t (not (member *tab* *web-forbidden-tabs*))))))

(defun apply-web-pointer (web kind x y pointer &optional (button 1))
  (let ((input (web-input web)))
    (ecase kind
      (:move (input-mouse-motion input x y :kind pointer))
      (:down (input-mouse-motion input x y :kind pointer)
       (if (web-press-allowed-p web x y)
           (progn (setf (web-button web) button)
                  (input-mouse-button input button t :kind pointer))
           (setf (web-dropped web) t)))
      (:up (input-mouse-motion input x y :kind pointer)
       (if (web-dropped web)
           (setf (web-dropped web) nil)
           (input-mouse-button input (web-button web) nil :kind pointer))))))

(defun apply-web-event (web event)
  "Act on EVENT, from the page or the server's threads."
  (let ((input (web-input web)))
    (destructuring-bind (verb &rest arguments) event
      (case verb
        (:from (when (eq (first arguments) (web-client web))
                 (apply-web-event web (second arguments))))
        (:connected (if (web-client web)
                        (ignore-errors (hunchensocket:close-connection (first arguments)))
                        (let ((outbox (sb-concurrency:make-mailbox :name "clonsol web frames")))
                          (clear-web-keys web)
                          (setf (web-client web) (first arguments)
                                (web-outbox web) outbox
                                (web-sender web)
                                (sb-thread:make-thread #'send-web-frames :name "clonsol web sender"
                                                                    :arguments (list (first arguments) outbox)))
                          (connect-web-sound web))))
        (:disconnected (when (eq (first arguments) (web-client web))
                         (forget-web-client web)))
        (:size (apply #'set-web-size web arguments))
        (:ack (setf (web-waiting web) nil))
        (:sound (setf (web-sound web) (first arguments))
         (connect-web-sound web))
        ((:down :move :up) (when (web-ui web) (apply #'apply-web-pointer web verb arguments)))
        (:cancel (setf (seat-pending (web-seat web)) nil)
         (input-mouse-button input (web-button web) nil))
        (:wheel (input-mouse-wheel input (first arguments) (second arguments)))
        ;; Keys wait in the input until the phone's seat takes them, which it
        ;; does only once the phone has a UI; until then they are dropped.
        (t (unless (or (null (web-ui web)) (member *tab* *web-forbidden-tabs*))
             (case verb
               (:char (let* ((char (first arguments))
                             (key (web-key (string char))))
                        (when key (input-key-down input key))
                        (input-text input (string char))))
               (:key (input-key-down input (first arguments) :modifiers (second arguments))))))))))

(defun drain-web-inbox (web)
  "Apply the phone's events that came since the last frame; return how many."
  (loop for event = (sb-concurrency:receive-message-no-hang (web-inbox web))
        while event
        do (apply-web-event web event)
        count t))

(defun web-seat-idle-p (web events)
  "True if the phone's seat has nothing to do this frame: no EVENTS came, no
press is held back or under way, no notice is due to go, and no frame is due.
Then the seat is not entered, so the editors are not laid out for it and for
the window again (item 160)."
  (let ((seat (web-seat web)))
    (and (zerop events)
         (null (seat-pending seat))
         (not (mouse-state-down (seat-mouse seat)))
         (null (seat-notice seat))
         (not (web-frame-due-p web)))))

(defun web-keys ()
  "The phone's keys this frame, without the function keys that change tabs;
none, and the text typed is dropped, while the tab is one the phone may not use."
  (let ((events (take-key-events)))
    (if (member *tab* *web-forbidden-tabs*)
        (progn (take-text) '())
        (remove-if (lambda (event) (tab-for-key event)) events))))

(defun draw-web-shell ()
  "The shell as the phone shows it; over a tab it may not use, a note saying
so, unless the list of games is open over it."
  (draw-shell)
  (when (and (member *tab* *web-forbidden-tabs*) (null (seat-games *seat*)))
    (draw-tooltip (msg :web-pick-editor) 0 (* 2 (tab-bar-height)))))

(defun web-frame-due-p (web)
  "True if the phone's picture can have changed since its last frame (it
needs one whole, or a redraw was asked for), the phone has shown the last
frame, and the frame interval has passed."
  (and (not (web-waiting web))
       (or (web-full web) (/= (web-drawn web) *redraw-count*))
       (>= (- (get-internal-real-time) (web-last-frame web))
           (* *web-frame-interval* internal-time-units-per-second))))

(defstruct (web-job (:constructor make-web-job (pixels width height full free inbox)))
  "A frame for the sender: the phone's PIXELS, WIDTH by HEIGHT; whether to
send it FULL; the mailbox FREE to give the pixels back to once the next
frame has been compared with them, and INBOX to tell when nothing changed."
  pixels width height full free inbox)

(defun send-web-frame (web pixels)
  "Draw the phone's shell into PIXELS, a buffer the sender is done with, and
hand it to the sender, which compares and packs it."
  (setf (web-drawn web) *redraw-count*
        (web-last-frame web) (get-internal-real-time))
  (draw-web-shell)
  (read-ui-pixels *ui* pixels)
  (sb-concurrency:send-message
   (web-outbox web)
   (make-web-job pixels (ui-width *ui*) (ui-height *ui*) (web-full web) (web-free web) (web-inbox web)))
  (setf (web-full web) nil (web-waiting web) t))

(defun hold-web-input (web)
  "Drop the phone's keys, text and presses this frame, saying why on the
phone when it pressed or typed: the window waits for the user (item 159)."
  (let ((events (take-key-events))
        (typed (take-text))
        (mouse (seat-mouse (web-seat web))))
    (setf (seat-pending (web-seat web)) nil
          ;; Where the pen is now, so the shell sees no press or drag after.
          (mouse-state-down mouse) (mouse-button 1)
          (mouse-state-x mouse) (round (in-window-x *input*))
          (mouse-state-y mouse) (round (in-window-y *input*)))
    (when (and (or events (string/= "" typed) (mouse-buttonp 1))
               (not (equal (seat-notice (web-seat web)) (msg :web-held))))
      (show-notice (msg :web-held)))))

(defun web-seat-step (web hold-input)
  "The phone's share of the frame: its input (dropped, with HOLD-INPUT),
then a frame if one is due and the sender has given a buffer back."
  (with-seat ((web-seat web))
    (step-input *input*)
    (if hold-input
        (hold-web-input web)
        (handle-shell-input (web-keys)))
    (take-text)
    (when (web-frame-due-p web)
      (let ((pixels (sb-concurrency:receive-message-no-hang (web-free web))))
        (when pixels
          (send-web-frame web pixels))))))

(defun web-frame (&key hold-input)
  "Serve the phone in this frame, if a browser is connected; keep the
window's layout and drawing up to date with what the phone changed. With
HOLD-INPUT, while a loop waits for the user in the window (the restart
panel, the inspector, a line for READ), the phone's connection, sound and
picture are kept up but what it presses and types is dropped (item 159)."
  (let ((web *web*))
    (when web
      (when (and (not (web-seat-idle-p web (drain-web-inbox web)))
                 (web-client web) (web-ui web) *console*)
        (let ((window-ui *ui*)
              (count *redraw-count*))
          ;; Leaving the phone's seat lays the editors out for the window again.
          (web-seat-step web hold-input)
          ;; The window draws again, without counting a redraw: the phone
          ;; drew this change already, or will, as the count moved.
          (when (and window-ui (/= count *redraw-count*))
            (setf (ui-dirty window-ui) t)))))))

;;; On the sender's thread: what the page is sent.

(defstruct web-packer
  "The sender's memory of the last frame: its pixels, and the mailbox to give
them back to once the next frame has been compared with them."
  shown shown-free)

(defun pack-web-frame (packer job)
  "The band messages for JOB: where its pixels differ from the last frame's,
or all of them. The last frame's buffer goes back to the main thread; when
nothing changed, the main thread is told, as the page's ack would."
  (let* ((pixels (web-job-pixels job))
         (width (web-job-width job))
         (bands (changed-bands (and (not (web-job-full job)) (web-packer-shown packer))
                               pixels width (web-job-height job))))
    (when (web-packer-shown packer)
      (sb-concurrency:send-message (web-packer-shown-free packer) (web-packer-shown packer)))
    (setf (web-packer-shown packer) pixels
          (web-packer-shown-free packer) (web-job-free job))
    (if bands
        (loop for (x y w h) in bands
              for rest on bands
              collect (band-message pixels width x y w h (null (rest rest))))
        (progn (sb-concurrency:send-message (web-job-inbox job) (list :ack))
               '()))))

(defun web-messages (packer message)
  "The messages for the page that MESSAGE from the outbox makes: a frame's
changed bands, packed here, or a list of messages ready to send (sound)."
  (if (web-job-p message)
      (pack-web-frame packer message)
      message))

;;; Sound (item 094): the audio thread's blocks, copied to the phone.

(defparameter *web-sound-backlog* 32
  "Messages waiting for the sender beyond which sound blocks are dropped (about
0.7 seconds of sound), so a phone that stops reading never holds anything up.")

(defun web-sound-tap (outbox)
  "A tap for the audio thread that sends each block to OUTBOX, or drops it
when the sender is behind."
  (lambda (samples)
    (when (and (< (sb-concurrency:mailbox-count outbox) *web-sound-backlog*)
               (find-if-not #'zerop samples))           ; silence is not sent
      (sb-concurrency:send-message outbox (list (audio-message samples))))))

(defun connect-web-sound (web)
  "Send the sound to the phone, the computer or both, as WEB's choice says."
  (let ((sound (web-sound web)))
    (setf *audio-tap* (and (web-outbox web) (member sound '(:both :phone))
                           (web-sound-tap (web-outbox web)))
          *audio-local* (not (eq sound :phone)))))

(defun disconnect-web-sound ()
  "Only the computer plays the sound again."
  (setf *audio-tap* nil *audio-local* t))

;;; The page.
