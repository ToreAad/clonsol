# The clonsol executable, built with SBCL from nixpkgs (no Quicklisp or Qlot).
{ lib, stdenv, callPackage, makeWrapper, sbcl, SDL2, SDL2_ttf, openssl, libffi, jetbrains-mono,
  clint ? null,
  web-player ? null }:
let
  extraLisp = callPackage ./lisp-packages.nix { inherit sbcl; };
  glFallback = callPackage ./gl-fallback.nix { };
  lisp = sbcl.withPackages (ps:
    [ ps.sdl2 ps.sdl2-ttf ps.slynk ps.dissect ps.hunchentoot ps.hunchensocket ps.zpng
      ps.flexi-streams ps.cl-qrencode ] ++ lib.filter lib.isDerivation (lib.attrValues extraLisp));
in
stdenv.mkDerivation {
  pname = "clonsol";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../clonsol.asd ../build.lisp ../src ../carts
      ../docs/brukerveiledning.md ../docs/funksjoner.md ../docs/musikk.md
    ];
  };

  nativeBuildInputs = [ lisp makeWrapper ];
  dontStrip = true; # stripping breaks the embedded SBCL core

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR
    export CL_SOURCE_REGISTRY="$PWD//"
    sbcl --non-interactive --no-userinit --load build.lisp
    runHook postBuild
  '';

  # The saved core reopens libSDL2, libSDL2_ttf, and cl+ssl's libssl and
  # libcrypto (Hunchentoot's) and CFFI's libffi by soname when it starts, so
  # they must be on LD_LIBRARY_PATH at run time, not only at build time.
  # Without nixpkgs' OpenSSL there, a distribution's own libssl.so.3 is
  # opened, and the image faults before its toplevel runs.
  # The example carts are installed read-only and copied when first opened.
  # Outside NixOS the wrapper points EGL at Mesa (see gl-fallback.nix).
  installPhase = ''
    runHook preInstall
    install -Dm755 clonsol $out/libexec/clonsol
    mkdir -p $out/share/clonsol
    cp -r carts $out/share/clonsol/carts
    # Start from the desktop's application menu.
    install -Dm644 ${./clonsol.desktop} $out/share/applications/clonsol.desktop
    install -Dm644 ${./clonsol.svg} $out/share/icons/hicolor/scalable/apps/clonsol.svg
    # The Norwegian user guide, function reference and music guide, for reading offline.
    install -Dm644 -t $out/share/doc/clonsol docs/brukerveiledning.md docs/funksjoner.md docs/musikk.md
    makeWrapper $out/libexec/clonsol $out/bin/clonsol \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ SDL2 SDL2_ttf openssl libffi ]} \
      --set-default CLONSOL_FONT_DIR ${jetbrains-mono}/share/fonts/truetype \
      --set-default CLONSOL_EXAMPLES_DIR $out/share/clonsol/carts \
      ${lib.optionalString (glFallback != "") "--run ${lib.escapeShellArg glFallback}"} \
      ${lib.optionalString (clint != null) "--set-default CLONSOL_CLINT ${clint}/bin/clint"} \
      ${lib.optionalString (web-player != null) "--set-default CLONSOL_WEB_PLAYER_DIR ${web-player}/share/clonsol/web"}
    runHook postInstall
  '';

  meta = {
    description = "A fantasy console written in and programmed in Common Lisp";
    mainProgram = "clonsol";
    license = lib.licenses.mit;
    platforms = sbcl.meta.platforms;
  };
}
