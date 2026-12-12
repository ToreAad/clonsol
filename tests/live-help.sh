#!/usr/bin/env bash
# Helping from Emacs and spectacl (backlog item 032), run by the Nix check
# `help`: start clonsol headless, then query and change a cart the way a
# helper or an agent would, with spectacl through Slynk.
# Usage: tests/live-help.sh <clonsol-executable> [port]
set -euo pipefail
clonsol=$1
port=${2:-4124}
export SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy
work=$(mktemp -d)
export XDG_DATA_HOME=$work/data XDG_CACHE_HOME=$work/cache XDG_CONFIG_HOME=$work/config

"$clonsol" --slynk-port "$port" > "$work/clonsol.log" 2>&1 &
pid=$!
trap 'kill $pid 2>/dev/null || true; rm -rf "$work"' EXIT

for _ in $(seq 150); do
  spectacl --port "$port" ping > /dev/null 2>&1 && break
  sleep 0.2
done

sp() { spectacl --port "$port" "$@"; }

check() {  # check <description> <expected substring> <command...>
  local what=$1 want=$2 got
  shift 2
  got=$("$@" 2>&1) || true
  if [[ "$got" != *"$want"* ]]; then
    echo "FAIL: $what: expected \"$want\" in:"
    echo "$got"
    exit 1
  fi
  echo "ok: $what"
}

# An example cart, opened as the user's own copy and running.
check "load pong" '"pong"' sp eval '(clonsol:load-cart "pong")'
check "run pong" '"pong"' sp eval '(clonsol:run-cart)'

# Questions about the cart's code.
check "signature" "(RACKET-X RACKET-Y)" sp --package cart.pong signature treffer-racket
check "documentation" "Hold en racket" sp --package cart.pong doc innenfor
check "find-definition is in the cart's own file" "carts/pong/main.lisp" \
      sp --package cart.pong find-definition flytt-ball
check "apropos" "FLYTT-BALL" sp apropos flytt-ball
check "describe" "FLYTT-BALL" sp --package cart.pong describe flytt-ball
check "a game variable" "56" sp --package cart.pong eval '*venstre-y*'

# Redefining a function in the running game: the next frames use it.
check "redefine draw" "DRAW" sp --package cart.pong eval '(defun draw () (cls 9))'
sleep 0.5
check "the game draws with it" "9" sp eval '(clonsol:pget 64 64)'

# spectacl's edit commands on a cart file: the file and the image change,
# and the code editor takes the new text from disk within a second.
check "new cart" '"hjelp"' sp eval '(clonsol:new-cart "hjelp")'
check "its code" "1" sp eval '(progn (setf (cdr (assoc "main.lisp" (clonsol::cart-code clonsol::*cart*) :test (function string=))) (format nil "(in-package #:cart.hjelp)~%~%(defun pluss (x)~%  (+ x 1))~%")) (clonsol:save-cart) (clonsol:reload-cart) 1)'
check "replace-symbol" "Recompiled" sh -c "echo '(defun pluss (x) (+ x 100))' | spectacl --port $port --package cart.hjelp replace-symbol --recompile --stdin pluss"
check "the image has it" "101" sp --package cart.hjelp eval '(pluss 1)'
check "the file has it" "(+ x 100)" cat "$XDG_DATA_HOME/clonsol/carts/hjelp/main.lisp"
sleep 2.5
check "the code editor shows it" "(+ x 100)" sp eval '(clonsol::buffer-text (clonsol::current-buffer (clonsol::tab-editor :code)))'

# The switch that sends errors to SLY instead of the restart panel.
check "errors to SLY" "NIL" sp eval 'clonsol:*errors-to-sly*'

sp eval '(clonsol::request-quit)' > /dev/null
wait $pid
trap - EXIT
rm -rf "$work"
echo "helping from spectacl works"
