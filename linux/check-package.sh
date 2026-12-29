#!/bin/sh
# Check an unpacked Linux package, alone: it starts, draws and plays on SDL's
# dummy drivers and finds its own font. Run by the release workflow on the
# build machine and in other distributions' containers.
#
#   linux/check-package.sh DIR LANGUAGE
#
# DIR is the unpacked clonsol-linux-x64-LANGUAGE/, and LANGUAGE no or en.
set -eu

dir=$1
case $2 in
  no) licences=LISENSER.txt guides='brukerveiledning.md funksjoner.md musikk.md kom-i-gang-med-clonsol.html' cart=plattform ;;
  en) licences=LICENCES.txt guides='user-guide.md functions.md music.md getting-started-with-clonsol.html' cart=platformer ;;
  *) echo "no language $2" >&2; exit 2 ;;
esac
export SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy CLONSOL_SELFTEST_SECONDS=1
unset CLONSOL_LANGUAGE LD_LIBRARY_PATH CLONSOL_FONT_DIR CLONSOL_EXAMPLES_DIR || true
HOME=$(mktemp -d)
export HOME

"$dir/clonsol" --version
report=$("$dir/clonsol" --selftest)
echo "$report"
echo "$report" | grep -qx 'video driver: dummy' || { echo 'no video' >&2; exit 1; }
echo "$report" | grep -q '^audio driver: dummy at 22050 Hz' || { echo 'no audio' >&2; exit 1; }
echo "$report" | grep -q "^UI font: .*/fonts/JetBrainsMono-Regular\.ttf" || { echo 'no font' >&2; exit 1; }

# It is in its own language, and so are its guides and example carts.
echo "$report" | grep -qx "language: $2" || { echo "not in $2" >&2; exit 1; }
for guide in $guides; do
  [ -s "$dir/docs/$guide" ] || { echo "no $guide" >&2; exit 1; }
done
[ -s "$dir/carts/$cart/main.lisp" ] || { echo "no example cart $cart" >&2; exit 1; }

# The licences: clonsol's, the native libraries' and the Lisp libraries'.
for part in 'MIT License' 'SBCL ' 'SDL3 ' 'JetBrains Mono' 'raclette' 'Dear ImGui' 'hunchentoot'; do
  grep -q "$part" "$dir/$licences" || { echo "$licences says nothing of $part" >&2; exit 1; }
done
