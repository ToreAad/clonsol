#!/usr/bin/env bash
# Live test of the frame loop and Slynk (backlog item 004), run by the Nix
# check `live`: start clonsol headless, drive it with spectacl, close it.
# Usage: tests/live-slynk.sh <clonsol-executable> [port]
set -euo pipefail
clonsol=$1
port=${2:-4123}
export SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy
# Never touch the user's own carts.
work=$(mktemp -d)
export XDG_DATA_HOME=$work/data XDG_CACHE_HOME=$work/cache

"$clonsol" --slynk-port "$port" > "$work/clonsol.log" 2>&1 &
pid=$!
trap 'kill $pid 2>/dev/null || true; rm -rf "$work"' EXIT

for _ in $(seq 150); do
  spectacl --port "$port" ping > /dev/null 2>&1 && break
  sleep 0.2
done

expect() {
  local want=$1 form=$2 got
  got=$(spectacl --port "$port" eval "$form" | tail -n 1)  # the value; output comes first
  if [ "$got" != "$want" ]; then
    echo "FAIL: $form => $got (expected $want)"
    exit 1
  fi
  echo "ok: $form => $got"
}

# Evaluation from spectacl runs on the main thread, between frames.
expect T '(eq sb-thread:*current-thread* clonsol::*main-thread*)'
# A cart's draw function runs every frame, and redefining it shows at once.
expect '#<PACKAGE "CART.LIVE">' '(defpackage :cart.live (:use :cl :clonsol))'
expect NIL '(progn (defun cart.live::draw () (clonsol:cls 8)) (clonsol::start-game :cart.live))'
sleep 0.3
expect 8 '(clonsol:pget 1 1)'
expect NIL '(progn (defun cart.live::draw () (clonsol:cls 11)) nil)'
sleep 0.3
expect 11 '(clonsol:pget 1 1)'
expect T '(> (clonsol:frame-count) 5)'
# An error in draw opens the restart panel; Slynk still works while it is
# open, so the missing function can be defined, and choosing retry goes on.
expect NIL '(progn (defun cart.live::draw () (cart.live::tegn)) nil)'
sleep 0.3
expect T '(not (null clonsol::*panel*))'
expect NIL '(progn (defun cart.live::tegn () (clonsol:cls 12)) nil)'
expect NIL '(let ((n (1+ (position (quote clonsol:retry) (clonsol::panel-restarts clonsol::*panel*) :key (function restart-name))))) (clonsol::input-key-down clonsol::*input* (intern (princ-to-string n) :keyword)) nil)'
sleep 0.3
expect NIL 'clonsol::*panel*'
expect 12 '(clonsol:pget 1 1)'
# Typing into the console: text and Enter go through the input model.
expect NIL '(clonsol::stop-game)'
expect NIL '(progn (clonsol::input-text clonsol::*input* "(* 6 7)") (clonsol::input-key-down clonsol::*input* :return))'
sleep 0.3
expect '"42"' '(let ((lines (clonsol::console-lines clonsol::*console*))) (first (first (aref lines (1- (length lines))))))'
# The inspector opens from the console and is walked with the keys.
expect NIL '(progn (clonsol::input-text clonsol::*input* "(inspect (quote (ost kjeks)))") (clonsol::input-key-down clonsol::*input* :return))'
sleep 0.3
expect '"ost kjeks"' '(format nil "~{~(~A~)~^ ~}" (clonsol::current-value clonsol::*inspector*))'
expect NIL '(progn (clonsol::input-key-down clonsol::*input* :down) (clonsol::input-key-down clonsol::*input* :return))'
sleep 0.3
expect '"kjeks"' '(format nil "~{~(~A~)~^ ~}" (clonsol::current-value clonsol::*inspector*))'
expect NIL '(clonsol::input-key-down clonsol::*input* :escape)'
sleep 0.3
expect NIL 'clonsol::*inspector*'
# An example cart is copied to the user's carts, loaded and run.
expect '"hei"' '(clonsol:load-cart "hei")'
expect '"hei"' '(clonsol:run-cart)'
sleep 0.3
expect T '(> (clonsol:frame-count) 3)'
expect T '(and (probe-file (merge-pathnames "hei/main.lisp" (uiop:xdg-data-home "clonsol/carts/"))) t)'
# Sound effects play through the audio thread on the dummy device.
expect NIL '(progn (clonsol::install-sfx (clonsol::make-sfx :id 5 :speed 8 :loop (list 0 2) :notes (list (list 24 :square 5) (list 31 :pulse 5)))) (clonsol:sfx 5))'
sleep 0.3
expect T '(> (clonsol::queued-audio-samples) 1000)'
expect T '(and (sb-thread:thread-alive-p clonsol::*audio-thread*) t)'
# Asking the loop to quit closes the window and ends the process cleanly.
expect NIL '(clonsol::request-quit)'
wait $pid
trap - EXIT
rm -rf "$work"
echo "clonsol exited cleanly"
