# ECL compiled to WebAssembly with Emscripten, for playing finished games in
# a browser (design.md, "Games in a browser"; backlog item 096). Built from
# the same source as nixpkgs' ECL, which is also the host ECL that compiles
# ECL's own Lisp, as ECL's INSTALL describes for wasm32-unknown-emscripten.
# The result is the static libraries and headers a program links against,
# and the target information for compiling Lisp to it with the host ECL;
# in the browser ECL has only its bytecode compiler (--with-cmp=no).
{ lib, stdenv, ecl, emscripten, gnum4, python3, which }:

stdenv.mkDerivation {
  pname = "ecl-wasm";
  inherit (ecl) version src;

  nativeBuildInputs = [ emscripten ecl gnum4 python3 which ];

  # Emscripten writes its system libraries to a cache; start from the one
  # nixpkgs ships, in a writable copy.
  configurePhase = ''
    runHook preConfigure
    export HOME=$TMPDIR
    export EM_CACHE=$TMPDIR/emcache
    cp -r ${emscripten}/share/emscripten/cache $EM_CACHE
    chmod -R u+w $EM_CACHE
    export ECL_TO_RUN=${ecl}/bin/ecl
    # GMP's configure needs a compiler for the build machine.
    export CC_FOR_BUILD=${stdenv.cc}/bin/cc HOST_CC=${stdenv.cc}/bin/cc
    # The garbage collector finds Lisp objects on the stack only if the
    # linker spills pointers there; that pass needs the functions' names.
    export LDFLAGS="--profiling-funcs"
    emconfigure ./configure \
      --host=wasm32-unknown-emscripten --build=${stdenv.buildPlatform.config} \
      --with-cross-config=$PWD/src/util/wasm32-unknown-emscripten.cross_config \
      --prefix=$out --disable-shared --with-tcp=no --with-cmp=no
    runHook postConfigure
  '';

  buildPhase = ''
    runHook preBuild
    emmake make -j$NIX_BUILD_CORES
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    # For Emscripten ECL installs flat: the libraries (libecl.a and the
    # garbage collector's and GMP's), the headers in ecl/, and
    # target-info.lsp, which the host ECL compiles for this target with.
    emmake make install
    runHook postInstall
  '';

  dontStrip = true;
  dontPatchELF = true;
  dontFixup = true;

  meta = {
    description = "Embeddable Common Lisp compiled to WebAssembly";
    license = lib.licenses.lgpl21Plus;
    platforms = lib.platforms.linux;
  };
}
