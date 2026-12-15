(in-package #:clonsol.app)

;;; The editors in a phone's browser, the server (design.md, "Editors in a
;;; browser" and "Security"; item 165 moved it out of web.lisp): the server's
;;; settings and state, the token, the page's messages, and the Hunchentoot
;;; acceptor that serves the page and the WebSocket on its own threads.
;;; Starting it, the phone's seat and the sender are in web.lisp.

(defparameter *web-default-port* 4080 "The port the editors are served on, unless told otherwise.")
(defparameter *web-frame-interval* 1/15 "Seconds at least between two frames sent to the phone.")
(defparameter *web-points* 18
  "The size of the phone's UI font at the text size 100, in CSS pixels: what
a phone held in the hand needs, a little more than the 15 a page's small
print has (item 190).")
(defparameter *web-touch-points* 48
  "The height a row of widgets needs under a pen or a finger, in CSS pixels:
two lines of the font at the text size 100.")
(defparameter *web-columns* 48
  "The phone's UI font is no larger than leaves this many columns: the tab
bar's two rows and the editors' columns of controls are whole at this width.")
(defparameter *web-rows* 24
  "The phone's UI font is no larger than leaves this many lines: with rows
two lines high for a pen, every editor's controls are inside the screen.")
(defparameter *web-zoom-range* '(50 300)
  "The smallest and the largest text size, in percent, the phone may ask for.")
(defparameter *web-largest-size* 4096
  "The widest and tallest a phone's UI may be, in pixels: more than a phone
or tablet has, and a bound on the surface and pixels each frame takes.")
(defparameter *web-forbidden-tabs* '(:console :code)
  "Tabs the phone cannot use: they evaluate code, and the link is all a
visitor needs (design.md, \"Security\").")

(defstruct (web (:conc-name web-))
  acceptor token port url
  (proxied nil)                         ; served through a proxy at URL, listening on this machine only
  (owner nil)                           ; behind tailscale serve: the one Tailscale login let in, instead of the token
  (inbox (sb-concurrency:make-mailbox :name "clonsol web events"))
  client                                ; the connected browser, or nil
  outbox sender                         ; frames waiting to be sent, and the thread sending them
  ;; The phone's seat (item 108); its UI once its size is known. Its tab bar
  ;; leaves out what the phone may not press, and it is laid out for a
  ;; finger until a pointer says what it is, so the first tap meets the
  ;; widgets where the first frame showed them (item 190).
  (seat (make-seat :input (make-input :pointer :touch) :hidden (cons :run *web-forbidden-tabs*)))
  target                                ; the surface the phone's UI draws on
  (dropped nil)                         ; a press the phone may not make, until it is lifted
  (button 1)                            ; the button of the press under way (item 138)
  free                                  ; mailbox of pixel buffers the sender is done with
  (full t)                              ; the next frame is sent whole
  (drawn -1)                            ; *REDRAW-COUNT* when the phone's frame was drawn
  (sound :both)                         ; where sound plays: :both, :phone or :computer (item 094)
  (waiting nil)                         ; a frame was sent and not yet shown
  (last-frame 0))                       ; when it was drawn (internal time)

;;; The phone's UI and input are its seat's.

(defun web-ui (web) (seat-ui (web-seat web)))
(defun (setf web-ui) (ui web) (setf (seat-ui (web-seat web)) ui))
(defun web-input (web) (seat-input (web-seat web)))
(defun web-tab-rects (web) (seat-tab-rects (web-seat web)))

;;; The token: a secret in the link, so only who has it can connect.

#-win32
(defun random-octets (count)
  (with-open-file (in "/dev/urandom" :element-type '(unsigned-byte 8))
    (loop repeat count collect (read-byte in))))

;;; Windows has no /dev/urandom; its random source is BCryptGenRandom.
#+win32
(sb-alien:load-shared-object "bcrypt.dll")

#+win32
(defun random-octets (count)
  (let ((octets (make-array count :element-type '(unsigned-byte 8))))
    (sb-sys:with-pinned-objects (octets)
      (unless (zerop (sb-alien:alien-funcall
                      (sb-alien:extern-alien "BCryptGenRandom"
                                             (function sb-alien:long sb-alien:system-area-pointer
                                                       sb-alien:system-area-pointer
                                                       sb-alien:unsigned-long sb-alien:unsigned-long))
                      (sb-sys:int-sap 0) (sb-sys:vector-sap octets) count
                      2))                ; BCRYPT_USE_SYSTEM_PREFERRED_RNG
        (error "BCryptGenRandom failed")))
    (loop for octet across octets collect octet)))

(defun random-token ()
  "32 hexadecimal digits from the system's random source."
  (format nil "~(~{~2,'0x~}~)" (random-octets 16)))

(defun token-ok-p (web given)
  "True if GIVEN is WEB's token, compared in time independent of where they differ."
  (let ((token (web-token web)))
    (and (stringp given) (= (length given) (length token))
         (zerop (loop for a across token for b across given
                      sum (logxor (char-code a) (char-code b)))))))

;;; Messages from the page, read on the server's threads into lists the
;;; main thread applies: "size W H DPR*100 [ZOOM]", "down X Y KIND [BUTTON]", "move X Y KIND",
;;; "up X Y KIND", "cancel", "wheel N [SIDEWAYS]", "char C", "key NAME MODS", "ack".

(defun web-words (message)
  (remove "" (uiop:split-string message :separator " ") :test #'string=))

(defun web-integer (string)
  (and string (ignore-errors (parse-integer string))))

(defun web-kind (string)
  (cond ((equal string "pen") :pen)
        ((equal string "touch") :touch)
        (t :mouse)))

(defparameter *web-key-names*
  '(("Enter" . :return) ("Backspace" . :backspace) ("Delete" . :delete) ("Tab" . :tab)
    ("ArrowLeft" . :left) ("ArrowRight" . :right) ("ArrowUp" . :up) ("ArrowDown" . :down)
    ("Home" . :home) ("End" . :end) ("PageUp" . :pageup) ("PageDown" . :pagedown)
    ("Insert" . :insert) (" " . :space))
  "The browser's names of the keys the phone may send, and the input model's.")

(defun web-key (name)
  "The input model's key for the browser's key NAME: a named key, or a letter
or sign as the platform names it (\"c\" is :c)."
  (or (cdr (assoc name *web-key-names* :test #'string=))
      (and (= (length name) 1) (key-name-keyword name))))

(defun web-modifiers (flags)
  (loop for (flag . modifier) in '((#\c . :ctrl) (#\s . :shift) (#\a . :alt))
        when (find flag (or flags "")) collect modifier))

(defun parse-web-message (message)
  "MESSAGE from the page as a list for the main thread, or nil if it is not one."
  (let* ((words (web-words message))
         (verb (first words)))
    (flet ((point (kind) (let ((x (web-integer (second words))) (y (web-integer (third words)))
                               (button (web-integer (fifth words))))
                           ;; A press with the middle or right button, or a
                           ;; pen's barrel button, says which (item 138).
                           (and x y (append (list kind x y (web-kind (fourth words)))
                                            (and (member button '(2 3)) (list button)))))))
      (cond ((null verb) nil)
            ((string= verb "size")
             ;; The text size chosen on the phone, in percent, is the fourth
             ;; number; a page without it gets 100 (item 190).
             (destructuring-bind (&optional width height dpr (zoom 100) &rest more)
                 (mapcar #'web-integer (rest words))
               (and width height dpr zoom (null more)
                    (<= 1 width *web-largest-size*) (<= 1 height *web-largest-size*) (< 0 dpr 8192)
                    (<= (first *web-zoom-range*) zoom (second *web-zoom-range*))
                    (list :size width height dpr zoom))))
            ((string= verb "down") (point :down))
            ((string= verb "move") (point :move))
            ((string= verb "up") (point :up))
            ((string= verb "cancel") (list :cancel))
            ((string= verb "ack") (list :ack))
            ((string= verb "sound")
             (let ((where (cdr (assoc (second words) '(("both" . :both) ("phone" . :phone) ("computer" . :computer))
                                      :test #'equal))))
               (and where (list :sound where))))
            ((string= verb "wheel")
             (let ((steps (web-integer (second words)))
                   (sideways (or (web-integer (third words)) 0)))
               (and steps (list :wheel (max -10 (min 10 steps)) (max -10 (min 10 sideways))))))
            ((and (string= verb "char") (= (length message) 6)) (list :char (char message 5)))
            ((string= verb "key")
             (let ((key (web-key (second words))))
               (and key (list :key key (web-modifiers (third words))))))))))

;;; The server, on Hunchentoot's threads.

(defclass web-acceptor (hunchensocket:websocket-acceptor) ()
  (:documentation "Serves the page and the WebSocket, both only with the token."))

(defclass web-resource (hunchensocket:websocket-resource) ())

(defvar *web-resource* (make-instance 'web-resource))

(defun web-allowed-p (web request)
  "True if REQUEST may use WEB: from its owner, as `tailscale serve' says in
Tailscale-User-Login, when it has one (item 124), else with its token."
  (let ((owner (web-owner web)))
    (if owner
        (string-equal owner (or (hunchentoot:header-in "Tailscale-User-Login" request) ""))
        (token-ok-p web (hunchentoot:get-parameter "k" request)))))

(defun websocket-request-p (request)
  (string-equal (or (hunchentoot:header-in :upgrade request) "") "websocket"))

(defun web-origin (text)
  "TEXT, an address or an Origin header, as scheme://host[:port] in lower
case and without the scheme's default port; nil if it has no scheme and host."
  (let* ((text (string-downcase (string-trim " " (or text ""))))
         (mark (search "://" text)))
    (when (and mark (plusp mark))
      (let* ((scheme (subseq text 0 mark))
             (start (+ mark 3))
             (authority (subseq text start (position-if (lambda (c) (find c "/?#")) text :start start)))
             (default (cdr (assoc scheme '(("http" . ":80") ("https" . ":443")) :test #'string=))))
        (when (plusp (length authority))
          (format nil "~A://~A" scheme
                  (if (and default (uiop:string-suffix-p authority default))
                      (subseq authority 0 (- (length authority) (length default)))
                      authority)))))))

(defun web-origin-ok-p (web request)
  "True if REQUEST comes from the page WEB serves, as its Origin header says:
the address given with :URL when a proxy serves the page, else this
request's Host. A browser sends Origin with every WebSocket, so another
site's page open in the same browser is told apart (design.md, \"Security\")."
  (let ((origin (web-origin (hunchentoot:header-in :origin request)))
        (host (hunchentoot:header-in :host request)))
    (and origin
         (if (web-proxied web)
             (equal origin (web-origin (web-url web)))
             (and host (plusp (length host))
                  (member origin (list (web-origin (format nil "http://~A" host))
                                       (web-origin (format nil "https://~A" host)))
                          :test #'equal))))))

(defmethod hunchentoot:acceptor-dispatch-request ((acceptor web-acceptor) request)
  (let ((web *web*))
    (cond ((not (and web (web-allowed-p web request)))
           (setf (hunchentoot:return-code*) hunchentoot:+http-forbidden+
                 (hunchentoot:content-type*) "text/plain; charset=utf-8")
           (msg (if (and web (web-owner web)) :web-not-owner :web-no-token)))
          ((websocket-request-p request)
           (if (web-origin-ok-p web request)
               (call-next-method)
               (progn (setf (hunchentoot:return-code*) hunchentoot:+http-forbidden+)
                      "")))
          ((string= (hunchentoot:script-name request) "/")
           (setf (hunchentoot:content-type*) "text/html; charset=utf-8"
                 (hunchentoot:header-out :cache-control) "no-store")
           (web-page))
          (t (setf (hunchentoot:return-code*) hunchentoot:+http-not-found+)
             ""))))

(defun web-dispatch (request)
  "The resource for a WebSocket to /ws, while no other browser is connected."
  (let ((web *web*))
    (and web (null (web-client web))
         (string= (hunchentoot:script-name request) "/ws")
         *web-resource*)))

(defun post-web-event (event)
  (let ((web *web*))
    (when (and web event)
      (sb-concurrency:send-message (web-inbox web) event))))

(defmethod hunchensocket:client-connected ((resource web-resource) client)
  (post-web-event (list :connected client)))

(defmethod hunchensocket:client-disconnected ((resource web-resource) client)
  (post-web-event (list :disconnected client)))

(defmethod hunchensocket:text-message-received ((resource web-resource) client message)
  ;; Tagged with the browser and checked on the main thread, which handles
  ;; the browser's :connected first: a page's first messages come before that.
  (let ((event (parse-web-message message)))
    (when event
      (post-web-event (list :from client event)))))

;;; The page.

(defmacro text-of-file-beside (name)
  "The text of the file NAME beside the file being compiled (or loaded), as a
string in the compiled code."
  (uiop:read-file-string (merge-pathnames name (or *compile-file-truename* *load-truename*))))

(defparameter *web-page*
  (text-of-file-beside "web-page.html")
  "The page (src/web-page.html, read when this file is compiled; item 165), a
FORMAT control: the text shown while connecting, when the connection is
lost, the sound choices and the buttons' names.")

(defun web-page ()
  "The page the phone opens: a canvas, the connection, its pen, finger and keys."
  (format nil *web-page* (msg :web-connecting) (msg :web-lost) (msg :web-sound-choices)
          (msg :web-button-names)))
