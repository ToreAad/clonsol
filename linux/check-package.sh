#!/bin/sh
# Check an unpacked Linux package, alone: it starts, draws and plays on SDL's
# dummy drivers and finds its own font. Run by the release workflow on the
# build machine and in other distributions' containers.
#
#   linux/check-package.sh DIR    DIR is the unpacked clonsol-linux-x64/
set -eu

dir=$1
export SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy CLONSOL_SELFTEST_SECONDS=1
unset LD_LIBRARY_PATH CLONSOL_FONT_DIR CLONSOL_EXAMPLES_DIR || true
HOME=$(mktemp -d)
export HOME

"$dir/clonsol" --version
report=$("$dir/clonsol" --selftest)
echo "$report"
echo "$report" | grep -qx 'video driver: dummy' || { echo 'no video' >&2; exit 1; }
echo "$report" | grep -q '^audio driver: dummy at 22050 Hz' || { echo 'no audio' >&2; exit 1; }
echo "$report" | grep -q "^UI font: .*/fonts/JetBrainsMono-Regular\.ttf" || { echo 'no font' >&2; exit 1; }

# The licences: clonsol's, the native libraries' and the Lisp libraries'.
for part in 'MIT License' 'SBCL ' 'SDL2_ttf ' 'The FreeType Project' 'libffi' 'JetBrains Mono' \
            'hunchentoot' 'cl-sdl2'; do
  grep -q "$part" "$dir/LISENSER.txt" || { echo "LISENSER.txt says nothing of $part" >&2; exit 1; }
done
