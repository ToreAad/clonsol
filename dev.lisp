(require :asdf)
(asdf:load-system "clonsol")

;; The development image: clonsol's window and frame loop on this thread,
;; with Slynk on CLONSOL_SLYNK_PORT (default 4005; 0 picks a free port and
;; the line printed at startup reports it). Requests from SLY and spectacl
;; run on this thread between frames. Closing the window ends the image.
;; CLONSOL_LANGUAGE=en has it in English.
(clonsol::start-language)
(uiop:quit (clonsol::run-console :slynk-port (clonsol::default-slynk-port)))
