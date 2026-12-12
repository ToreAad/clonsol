#!/usr/bin/env bash
# replay-check.sh — the wasm player plays every example cart as SBCL does
# (backlog item 099). SBCL writes the bundles and the screens' checksums
# after 300 frames (replay-sbcl.lisp); the player under Node plays the same
# keys and must reach the same screen, give 22050 samples a second and stop
# for no error.
#
# replay-check.sh PLAYER.mjs WORKDIR
set -euo pipefail
player=$1 work=$2
here=$(cd "$(dirname "$0")" && pwd)
# Carts that call CL:RANDOM: SBCL and ECL give different sequences, so their
# screens differ until clonsol has a generator of its own (item 099).
random_carts=" fang-3 fang-4 fang-5 romskyting "

CLONSOL_REPLAY_OUT="$work" sbcl --noinform --non-interactive --no-userinit --load "$here/replay-sbcl.lisp"
failed=0
for cart in "$work"/*.cart; do
  name=$(basename "$cart" .cart)
  result=$(node "$here/player-node.mjs" "$player" "$cart" 300 | grep '^{')
  expected=$(node -e "console.log(JSON.parse(require('fs').readFileSync('$work/expected.json'))['$name'])")
  ok=$(node -e "const r = $result; console.log(r.started && !r.error && r.samples === 220500 ? 'yes' : 'no')")
  sum=$(node -e "console.log(($result).sum)")
  if [ "$ok" != yes ]; then
    echo "FAIL $name: $result"; failed=1
  elif [ "$sum" != "$expected" ]; then
    if [[ "$random_carts" == *" $name "* ]]; then
      echo "ok   $name (uses random: screen $sum, SBCL $expected)"
    else
      echo "FAIL $name: screen $sum, SBCL $expected: $result"; failed=1
    fi
  else
    echo "ok   $name: $result"
  fi
done
exit $failed
