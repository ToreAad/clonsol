#!/usr/bin/env bash
# Build, test and package clonsol for Linux without Nix: the Linux release
# build, the counterpart of windows/clonsol.ps1 (design.md, "Release builds").
# With Nix, `nix build` is the way to build clonsol for your own machine; its
# executable needs the Nix store, so it cannot be handed to others.
#
#   linux/clonsol.sh setup    Build SDL2 and SDL2_ttf into .linux/, fetch JetBrains
#                             Mono and a pinned Quicklisp, compile the Lisp dependencies.
#   linux/clonsol.sh test     Run the FiveAM unit tests.
#   linux/clonsol.sh build    Save the executable ./clonsol.
#   linux/clonsol.sh package  Build, then put clonsol with its libraries, font,
#                             example carts and guides in dist/clonsol-linux-x64/
#                             and pack it as dist/clonsol-<version>-linux-x64.tar.gz,
#                             with LISENSER.txt: the licences of all it holds.
#
# Needs curl, make, a C compiler, cmake, libffi's headers (cffi-libffi
# compiles a small C program when it is built) and the headers SDL's video
# and audio back ends are built with; .github/workflows/release.yml lists
# the Ubuntu packages. SDL opens X11, Wayland, PipeWire, PulseAudio and ALSA
# when it starts, so the package runs on whichever of them a system has. Build
# on an old distribution (the workflow uses Ubuntu 22.04): the package then
# runs on any distribution with that glibc or a newer one.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
local_dir=$root/.linux
lib=$local_dir/lib
fonts=$local_dir/fonts
downloads=$local_dir/downloads

# Pinned versions of what setup fetches; the same as windows/clonsol.ps1.
# SBCL is built from source by the last official binary that needs no newer
# glibc than 2.34 (later ones need 2.38), so the executable, which holds the
# SBCL runtime, runs where the libraries built beside it run.
sbcl_version=2.6.3
sbcl_bootstrap_version=2.5.5
sdl_version=2.32.10
sdl_ttf_version=2.24.0
font_version=2.304
quicklisp_dist=http://beta.quicklisp.org/dist/quicklisp/2026-01-01/distinfo.txt

# The shared libraries clonsol opens by soname, and the guides it ships.
libs=(libSDL2-2.0.so.0 libSDL2_ttf-2.0.so.0 libffi.so.8)
guides=(brukerveiledning.md funksjoner.md musikk.md)

export PATH=$local_dir/sbcl/bin:$PATH
export LD_LIBRARY_PATH=$lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export CLONSOL_FONT_DIR=$fonts

run_sbcl() {
  (cd "$root" && sbcl --noinform --no-userinit --load linux/init.lisp "$@")
}

# Download URL to downloads/NAME once; print the path.
fetch() {
  local path=$downloads/$2
  if [ ! -e "$path" ]; then
    echo "Fetching $1" >&2
    curl -fsSL -A curl -o "$path.part" "$1"
    mv "$path.part" "$path"
  fi
  echo "$path"
}

# Unpack the release tarball of NAME (SDL2-2.32.10, ...) and install it
# into .linux/sdl with cmake, with the extra cmake arguments given.
cmake_install() {
  local name=$1 url=$2
  shift 2
  local archive src=$downloads/$name
  archive=$(fetch "$url" "$name.tar.gz")
  [ -d "$src" ] || tar -xzf "$archive" -C "$downloads"
  cmake -S "$src" -B "$src/build" -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$local_dir/sdl" -DCMAKE_PREFIX_PATH="$local_dir/sdl" "$@"
  cmake --build "$src/build" --parallel "$(nproc)"
  cmake --install "$src/build"
}

build_sbcl() {
  local sf=https://downloads.sourceforge.net/project/sbcl/sbcl
  local boot=sbcl-$sbcl_bootstrap_version-x86-64-linux src=sbcl-$sbcl_version archive
  archive=$(fetch "$sf/$sbcl_bootstrap_version/$boot-binary.tar.bz2" "$boot-binary.tar.bz2")
  [ -d "$downloads/$boot" ] || tar -xjf "$archive" -C "$downloads"
  archive=$(fetch "$sf/$sbcl_version/$src-source.tar.bz2" "$src-source.tar.bz2")
  rm -rf "${downloads:?}/$src"
  tar -xjf "$archive" -C "$downloads"
  (cd "$downloads/$src" \
     && sh make.sh --prefix="$local_dir/sbcl" \
          --xc-host="$downloads/$boot/run-sbcl.sh --disable-debugger --no-userinit --no-sysinit" \
     && sh install.sh)
  rm -rf "${downloads:?}/$src"
}

setup() {
  mkdir -p "$lib" "$fonts" "$downloads"
  [ -x "$local_dir/sbcl/bin/sbcl" ] || build_sbcl

  if [ ! -e "$lib/libSDL2-2.0.so.0" ]; then
    cmake_install "SDL2-$sdl_version" \
      "https://github.com/libsdl-org/SDL/releases/download/release-$sdl_version/SDL2-$sdl_version.tar.gz" \
      -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST=OFF
    cp -L "$local_dir/sdl/lib/libSDL2-2.0.so.0" "$lib/"
  fi
  # FreeType comes with SDL2_ttf's own sources, so the package does not
  # depend on the system's.
  if [ ! -e "$lib/libSDL2_ttf-2.0.so.0" ]; then
    cmake_install "SDL2_ttf-$sdl_ttf_version" \
      "https://github.com/libsdl-org/SDL_ttf/releases/download/release-$sdl_ttf_version/SDL2_ttf-$sdl_ttf_version.tar.gz" \
      -DBUILD_SHARED_LIBS=ON -DSDL2TTF_VENDORED=ON -DSDL2TTF_SAMPLES=OFF
    cp -L "$local_dir/sdl/lib/libSDL2_ttf-2.0.so.0" "$lib/"
  fi
  if [ ! -e "$lib/libffi.so.8" ]; then
    local ffi
    ffi=$(/sbin/ldconfig -p | awk '/libffi\.so\.8 .*x86-64/ { print $NF; exit }')
    [ -n "$ffi" ] || { echo "libffi.so.8 is not installed." >&2; exit 1; }
    cp -L "$ffi" "$lib/"
  fi

  if [ ! -e "$fonts/JetBrainsMono-Regular.ttf" ]; then
    local font font_dir=$downloads/JetBrainsMono-$font_version
    font=$(fetch "https://github.com/JetBrains/JetBrainsMono/releases/download/v$font_version/JetBrainsMono-$font_version.zip" \
                 "JetBrainsMono-$font_version.zip")
    [ -d "$font_dir" ] || (mkdir -p "$font_dir" && cd "$font_dir" && unzip -q "$font")
    cp "$font_dir/fonts/ttf/JetBrainsMono-Regular.ttf" "$font_dir/fonts/ttf/JetBrainsMono-Bold.ttf" \
       "$font_dir/OFL.txt" "$fonts/"
  fi

  if [ ! -e "$local_dir/quicklisp/setup.lisp" ]; then
    local installer
    installer=$(fetch http://beta.quicklisp.org/quicklisp.lisp quicklisp.lisp)
    sbcl --noinform --no-userinit --non-interactive --load "$installer" \
      --eval "(quicklisp-quickstart:install :path \"$local_dir/quicklisp/\" :dist-url \"$quicklisp_dist\")"
  fi

  # Fetch and compile every dependency, and clonsol, once.
  run_sbcl --non-interactive --eval '(ql:quickload (list "clonsol" "clonsol/tests"))'
}

build() {
  run_sbcl --non-interactive --load build.lisp
}

# The licences of what the package holds besides clonsol's own Lisp, one
# file each in .linux/licenses/, from the sources the libraries were built
# from; scripts/licenses.lisp adds them and the Lisp libraries' licences to
# LISENSER.txt.
native_licenses() {
  local dir=$local_dir/licenses ttf=$downloads/SDL2_ttf-$sdl_ttf_version ql_version
  local freetype=$downloads/SDL2_ttf-$sdl_ttf_version/external/freetype
  rm -rf "$dir"
  mkdir -p "$dir"
  tar -xjOf "$downloads/sbcl-$sbcl_version-source.tar.bz2" "sbcl-$sbcl_version/COPYING" \
    > "$dir/SBCL $sbcl_version.txt"
  cp "$downloads/SDL2-$sdl_version/LICENSE.txt" "$dir/SDL2 $sdl_version.txt"
  cp "$ttf/LICENSE.txt" "$dir/SDL2_ttf $sdl_ttf_version.txt"
  freetype_notice "$freetype" > "$dir/FreeType (in SDL2_ttf).txt"
  cp /usr/share/doc/libffi8/copyright "$dir/libffi.txt"
  cp "$fonts/OFL.txt" "$dir/JetBrains Mono $font_version.txt"
  # The Quicklisp client is in the image too: init.lisp loads it.
  ql_version=$(cat "$local_dir/quicklisp/quicklisp/version.txt")
  cp "$(fetch "https://raw.githubusercontent.com/quicklisp/quicklisp-client/version-$ql_version/LICENSE.txt" \
              "quicklisp-client-$ql_version-LICENSE.txt")" "$dir/Quicklisp client $ql_version.txt"
}

# FreeType's licence asks for this credit, with the year of its version.
freetype_notice() {
  local year
  year=$(grep -o -m 1 -E 'Copyright \(C\) 1996-[0-9]{4}' "$1/include/freetype/freetype.h" | tail -c 5)
  echo "Portions of this software are copyright © $year The FreeType Project (www.freetype.org)."
  echo "All rights reserved."
  for file in LICENSE.TXT docs/FTL.TXT src/bdf/README src/pcf/README; do
    printf '\n--- %s\n\n' "$file"
    cat "$1/$file"
  done
}

# The launcher in the package: the libraries in lib/ come before the
# system's, and the font and example carts are found beside it.
launcher() {
  cat <<'EOF'
#!/bin/sh
# Starts clonsol with the libraries, font and example carts in this directory.
here=$(dirname "$(readlink -f "$0")")
LD_LIBRARY_PATH="$here/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
CLONSOL_FONT_DIR="${CLONSOL_FONT_DIR:-$here/fonts}"
CLONSOL_EXAMPLES_DIR="${CLONSOL_EXAMPLES_DIR:-$here/carts}"
export LD_LIBRARY_PATH CLONSOL_FONT_DIR CLONSOL_EXAMPLES_DIR
exec "$here/lib/clonsol" "$@"
EOF
}

package() {
  build
  local version out=$root/dist/clonsol-linux-x64
  version=$(sed -n 's/.*:version "\([^"]*\)".*/\1/p' "$root/clonsol.asd" | head -n 1)
  rm -rf "$out"
  mkdir -p "$out/lib" "$out/docs"

  # Not stripped: that would cut off the SBCL core saved in the executable.
  install -m 755 "$root/clonsol" "$out/lib/clonsol"
  for so in "${libs[@]}"; do install -m 644 "$lib/$so" "$out/lib/"; done
  cp -r "$fonts" "$out/fonts"
  cp -r "$root/carts" "$out/carts"
  for doc in "${guides[@]}"; do cp "$root/docs/$doc" "$out/docs/"; done
  launcher > "$out/clonsol"
  chmod 755 "$out/clonsol"
  native_licenses
  run_sbcl --non-interactive --eval '(asdf:load-system "clonsol")' --load scripts/licenses.lisp \
    --eval "(write-licenses \"$out/LISENSER.txt\" \"$local_dir/licenses/\")"

  echo "What the executable and its libraries need from the system:"
  for f in "$out/lib/clonsol" "$out"/lib/*.so*; do
    echo "  $(basename "$f"): $(LD_LIBRARY_PATH=$out/lib ldd "$f" | awk '{ print $1 }' | tr '\n' ' ')"
  done

  local tarball=$root/dist/clonsol-$version-linux-x64.tar.gz
  tar -C "$root/dist" -czf "$tarball" clonsol-linux-x64
  echo "Wrote $tarball"
}

case "${1:-}" in
  setup) setup ;;
  test) (cd "$root" && run_sbcl --non-interactive --load test.lisp) ;;
  build) build ;;
  package) package ;;
  *) echo "usage: linux/clonsol.sh setup|test|build|package" >&2; exit 2 ;;
esac
