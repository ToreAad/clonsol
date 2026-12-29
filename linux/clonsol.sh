#!/usr/bin/env bash
# Build, test and package clonsol for Linux without Nix: the Linux release
# build, the counterpart of windows/clonsol.ps1 (design.md, "Release builds").
# With Nix, `nix build` is the way to build clonsol for your own machine; its
# executable needs the Nix store, so it cannot be handed to others.
#
#   linux/clonsol.sh setup    Build SDL3 into .linux/, fetch raclette, JetBrains Mono
#                             and a pinned Quicklisp, compile the Lisp dependencies.
#   linux/clonsol.sh test     Run the FiveAM unit tests.
#   linux/clonsol.sh build [LANGUAGE]
#                             Save the executable ./clonsol, which starts in
#                             LANGUAGE: no (Norwegian, the default) or en (English).
#   linux/clonsol.sh package [LANGUAGE]
#                             Build, then put clonsol with its libraries, font,
#                             example carts and guides in dist/clonsol-linux-x64-LANGUAGE/
#                             and pack it as dist/clonsol-<version>-linux-x64-LANGUAGE.tar.gz,
#                             with LISENSER.txt (LICENCES.txt in English): the
#                             licences of all it holds. Both languages if none is given.
#
# Needs curl, make, a C compiler, cmake and the headers SDL's video and
# audio back ends are built with; .github/workflows/release.yml lists the
# Ubuntu packages. SDL opens X11, Wayland, PipeWire, PulseAudio and ALSA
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
sdl_version=3.4.18
font_version=2.304
quicklisp_dist=http://beta.quicklisp.org/dist/quicklisp/2026-01-01/distinfo.txt
# raclette is the one flake.lock names, so that Nix and this build agree.
raclette_rev=$(sed -n '/"raclette": {/,/"rev"/s/.*"rev": "\([0-9a-f]*\)".*/\1/p' "$root/flake.lock")
raclette=$local_dir/quicklisp/local-projects/raclette-$raclette_rev

# What the package has in each language: the guides, the example carts and the
# name of the file with the licences.
guides_no=(docs/brukerveiledning.md docs/funksjoner.md docs/musikk.md docs/kom-i-gang-med-clonsol.html)
guides_en=(docs/en/user-guide.md docs/en/functions.md docs/en/music.md
           docs/en/getting-started-with-clonsol.html)
declare -A carts=([no]=carts [en]=carts-en) licences=([no]=LISENSER.txt [en]=LICENCES.txt)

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

build_sdl() {
  local name=SDL3-$sdl_version archive
  local src=$downloads/$name
  archive=$(fetch "https://github.com/libsdl-org/SDL/releases/download/release-$sdl_version/$name.tar.gz" "$name.tar.gz")
  [ -d "$src" ] || tar -xzf "$archive" -C "$downloads"
  cmake -S "$src" -B "$src/build" -DCMAKE_BUILD_TYPE=Release -DSDL_SHARED=ON -DSDL_STATIC=OFF \
    -DSDL_TEST_LIBRARY=OFF -DCMAKE_INSTALL_PREFIX="$local_dir/sdl" -DCMAKE_INSTALL_LIBDIR=lib
  cmake --build "$src/build" --parallel "$(nproc)"
  cmake --install "$src/build"
  cp -L "$local_dir/sdl/lib/libSDL3.so.0" "$lib/"
}

# Where Quicklisp finds libraries that are not in its dist.
fetch_raclette() {
  local archive
  [ -n "$raclette_rev" ] || { echo "flake.lock names no raclette." >&2; exit 1; }
  [ ! -d "$raclette" ] || return 0
  archive=$(fetch "https://github.com/ToreAad/raclette/archive/$raclette_rev.tar.gz" "raclette-$raclette_rev.tar.gz")
  rm -rf "$local_dir"/quicklisp/local-projects/raclette-*
  tar -xzf "$archive" -C "$local_dir/quicklisp/local-projects"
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

  [ -e "$lib/libSDL3.so.0" ] || build_sdl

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

  fetch_raclette

  # Fetch and compile every dependency, and clonsol, once.
  run_sbcl --non-interactive --eval '(ql:quickload (list "clonsol" "clonsol/tests"))'
}

build() {
  CLONSOL_LANGUAGE=$1 run_sbcl --non-interactive --load build.lisp
}

# The licences of what the package holds besides clonsol's own Lisp, one
# file each in .linux/licenses/, from the sources the libraries were built
# from; scripts/licenses.lisp adds them and the Lisp libraries' licences to
# the package's licence file.
native_licenses() {
  local dir=$local_dir/licenses ql_version
  rm -rf "$dir"
  mkdir -p "$dir"
  tar -xjOf "$downloads/sbcl-$sbcl_version-source.tar.bz2" "sbcl-$sbcl_version/COPYING" \
    > "$dir/SBCL $sbcl_version.txt"
  cp "$downloads/SDL3-$sdl_version/LICENSE.txt" "$dir/SDL3 $sdl_version.txt"
  cp "$fonts/OFL.txt" "$dir/JetBrains Mono $font_version.txt"
  cp "$raclette/assets/OFL.txt" "$dir/Inter and JetBrains Mono (in raclette).txt"
  # The Quicklisp client is in the image too: init.lisp loads it.
  ql_version=$(cat "$local_dir/quicklisp/quicklisp/version.txt")
  cp "$(fetch "https://raw.githubusercontent.com/quicklisp/quicklisp-client/version-$ql_version/LICENSE.txt" \
              "quicklisp-client-$ql_version-LICENSE.txt")" "$dir/Quicklisp client $ql_version.txt"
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
  local language=$1 version out=$root/dist/clonsol-linux-x64-$1
  local -n guides=guides_$language
  build "$language"
  version=$(sed -n 's/.*:version "\([^"]*\)".*/\1/p' "$root/clonsol.asd" | head -n 1)
  rm -rf "$out"
  mkdir -p "$out/lib" "$out/docs"

  # Not stripped: that would cut off the SBCL core saved in the executable.
  install -m 755 "$root/clonsol" "$out/lib/clonsol"
  install -m 644 "$lib/libSDL3.so.0" "$out/lib/"
  cp -r "$fonts" "$out/fonts"
  cp -r "$root/${carts[$language]}" "$out/carts"
  for doc in "${guides[@]}"; do cp "$root/$doc" "$out/docs/"; done
  launcher > "$out/clonsol"
  chmod 755 "$out/clonsol"
  native_licenses
  run_sbcl --non-interactive --eval '(asdf:load-system "clonsol")' --load scripts/licenses.lisp \
    --eval "(write-licenses \"$out/${licences[$language]}\" \"$local_dir/licenses/\" :$language)"

  echo "What the executable and its libraries need from the system:"
  for f in "$out/lib/clonsol" "$out"/lib/*.so*; do
    echo "  $(basename "$f"): $(LD_LIBRARY_PATH=$out/lib ldd "$f" | awk '{ print $1 }' | tr '\n' ' ')"
  done

  local tarball=$root/dist/clonsol-$version-linux-x64-$language.tar.gz
  tar -C "$root/dist" -czf "$tarball" "clonsol-linux-x64-$language"
  echo "Wrote $tarball"
}

case "${2:-}" in ''|no|en) ;; *) echo "clonsol has the languages no and en, not $2" >&2; exit 2 ;; esac

case "${1:-}" in
  setup) setup ;;
  test) (cd "$root" && run_sbcl --non-interactive --load test.lisp) ;;
  build) build "${2:-no}" ;;
  package) for language in ${2:-no en}; do package "$language"; done ;;
  *) echo "usage: linux/clonsol.sh setup|test|build [no|en]|package [no|en]" >&2; exit 2 ;;
esac
