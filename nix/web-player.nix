# The game player for the browser, built once and installed with clonsol, so
# that (export-web) only copies it and embeds a cart (design.md, "Games in a
# browser"; backlog items 100, 101 and 103). The host ECL compiles the
# `clonsol/player' system's Lisp for wasm32 with ecl-wasm's target
# information (web/cross-compile.lisp); Emscripten links it with ECL into
# clonsol.js and clonsol.wasm, and again into one clonsol.js with the wasm
# inlined, for the single-file export.
{ lib, stdenv, ecl, emscripten, python3, ecl-wasm, version }:

let
  # What LISENSER.txt says the player was built from (backlog item 102).
  notices = {
    VERSION = version;
    ECL_VERSION = ecl.version;
    ECL_SHA256 = ecl.src.outputHash;
    EMSCRIPTEN_VERSION = emscripten.version;
  };
in

stdenv.mkDerivation {
  pname = "clonsol-web-player";
  inherit version;

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [ ../clonsol.asd ../src ../web ];
  };

  nativeBuildInputs = [ ecl emscripten python3 ];

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR
    export EM_CACHE=$TMPDIR/emcache
    cp -r ${emscripten}/share/emscripten/cache $EM_CACHE
    chmod -R u+w $EM_CACHE

    ecl --norc --load web/cross-compile.lisp -- ${ecl-wasm}/target-info.lsp lisp \
      $(python3 web/player-files.py clonsol.asd | tr -d '()"')

    mkdir -p boot
    cp web/player-boot.lisp boot/
    flags=(
      -DCLONSOL_COMPILED '-DCLONSOL_VERSION="${version}"' -I${ecl-wasm}
      # The garbage collector finds Lisp objects on the stack only with
      # spilled pointers, and that pass needs the functions' names.
      -O0 --profiling-funcs -sBINARYEN_EXTRA_PASSES=--spill-pointers
      -sSTACK_SIZE=4194304 -sALLOW_MEMORY_GROWTH=1
      -sMODULARIZE=1 -sEXPORT_ES6=1 -sENVIRONMENT=web,node
      -sEXPORTED_RUNTIME_METHODS=cwrap,HEAPU8,HEAP16
      -sEXPORTED_FUNCTIONS=_main,_player_load,_player_frame,_player_pixels,_player_samples,_player_key,_player_pad,_player_error,_player_eval
      --embed-file boot@/clonsol
      lisp/libclonsol-player.a ${ecl-wasm}/libecl.a ${ecl-wasm}/libeclgc.a ${ecl-wasm}/libeclgmp.a -lm
    )
    mkdir -p folder single
    emcc web/player.c "''${flags[@]}" -o folder/clonsol.js
    emcc web/player.c "''${flags[@]}" -sSINGLE_FILE=1 -o single/clonsol.js
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/clonsol/web/single
    cp folder/clonsol.js folder/clonsol.wasm web/index.html $out/share/clonsol/web/
    cp single/clonsol.js $out/share/clonsol/web/single/
    cp web/player-node.mjs $out/share/clonsol/web/
    substitute web/LISENSER.txt $out/share/clonsol/web/LISENSER.txt \
      ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--replace-fail '{{${k}}}' '${v}'") notices)}
    runHook postInstall
  '';

  dontStrip = true;
  dontFixup = true;

  meta = {
    description = "The clonsol game player compiled to WebAssembly";
    # clonsol's runtime is MIT; ECL and GMP are linked in statically (web/LISENSER.txt).
    license = with lib.licenses; [ mit lgpl21Plus lgpl3Plus ];
    platforms = lib.platforms.linux;
  };
}
