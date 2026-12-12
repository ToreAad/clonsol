(in-package #:clonsol-tests)

;;; The server: messages, the token and origins (src/web-server.lisp, item 165).

(def-suite web-server-suite :in clonsol-suite)
(in-suite web-server-suite)

(test the-pages-messages-are-read
  (is (equal '(:size 2200 1000 263 100) (clonsol::parse-web-message "size 2200 1000 263"))
      "a page that says no text size gets 100")
  (is (equal '(:size 2200 1000 263 130) (clonsol::parse-web-message "size 2200 1000 263 130"))
      "the text size chosen on the phone, in percent (item 190)")
  (is (null (clonsol::parse-web-message "size 2200 1000 263 5")) "a text size out of range is not read")
  (is (null (clonsol::parse-web-message "size 2200 1000 263 1000")))
  (is (equal '(:down 10 20 :pen) (clonsol::parse-web-message "down 10 20 pen")))
  (is (equal '(:move 10 20 :touch) (clonsol::parse-web-message "move 10 20 touch")))
  (is (equal '(:up 1 2 :mouse) (clonsol::parse-web-message "up 1 2 mouse")))
  (is (equal '(:down 10 20 :pen 3) (clonsol::parse-web-message "down 10 20 pen 3")) "a pen's barrel button")
  (is (equal '(:down 10 20 :mouse) (clonsol::parse-web-message "down 10 20 mouse 1")))
  (is (equal '(:wheel -2 0) (clonsol::parse-web-message "wheel -2")))
  (is (equal '(:wheel 0 -1) (clonsol::parse-web-message "wheel 0 -1")) "sideways, from two fingers")
  (is (equal '(:wheel 10 -10) (clonsol::parse-web-message "wheel 999 -999")) "wheel turns are bounded")
  (is (equal '(:char #\c) (clonsol::parse-web-message "char c")))
  (is (equal '(:char #\Space) (clonsol::parse-web-message "char  ")))
  (is (equal '(:key :left (:ctrl :shift)) (clonsol::parse-web-message "key ArrowLeft cs")))
  (is (equal '(:key :c (:ctrl)) (clonsol::parse-web-message "key c c")))
  (is (equal '(:ack) (clonsol::parse-web-message "ack")))
  (is (equal '(:sound :phone) (clonsol::parse-web-message "sound phone")))
  (is (null (clonsol::parse-web-message "sound loud")))
  (dolist (bad '("" "size 1 2" "size 0 10 100" "down x 1 pen" "key F1" "key F2 c" "eval (quit)" "char ab"))
    (is (null (clonsol::parse-web-message bad)) "~S is no message" bad)))

(test the-token-is-checked
  (let ((web (clonsol::make-web :token (clonsol::random-token))))
    (is (= 32 (length (clonsol::web-token web))))
    (is (clonsol::token-ok-p web (copy-seq (clonsol::web-token web))))
    (is (not (clonsol::token-ok-p web nil)))
    (is (not (clonsol::token-ok-p web "")))
    (is (not (clonsol::token-ok-p web (reverse (clonsol::web-token web)))))
    (is (string/= (clonsol::random-token) (clonsol::random-token)))))

(test an-origin-is-read-as-scheme-host-and-port
  (is (equal "https://pc.example.ts.net:5080" (clonsol::web-origin "https://PC.example.ts.net:5080/?k=0f")))
  (is (equal "https://pc.example.ts.net" (clonsol::web-origin "https://pc.example.ts.net:443/")))
  (is (equal "http://192.168.1.2:4080" (clonsol::web-origin "http://192.168.1.2:4080")))
  (is (null (clonsol::web-origin "null")))
  (is (null (clonsol::web-origin nil))))
