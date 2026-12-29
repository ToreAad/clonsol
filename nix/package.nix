# The clonsol executable, in one language, built with SBCL from nixpkgs (no Quicklisp or Qlot).
# RACLETTE is the Lisp library, and SDL the path of SDL3, which it opens.
{ lib, stdenv, callPackage, makeWrapper, sbcl, raclette, sdl, openssl, jetbrains-mono,
  clint ? null,
  web-player ? null,
  # The language it starts in, and of its guides and example carts: "no" or "en".
  language ? "no" }:
let
  carts = { no = ../carts; en = ../carts-en; }.${language};
  guides = {
    no = [ ../docs/brukerveiledning.md ../docs/funksjoner.md ../docs/musikk.md ../docs/kom-i-gang-med-clonsol.html ];
    en = [ ../docs/en/user-guide.md ../docs/en/functions.md ../docs/en/music.md
           ../docs/en/getting-started-with-clonsol.html ];
  }.${language};
  extraLisp = callPackage ./lisp-packages.nix { inherit sbcl; };
  glFallback = callPackage ./gl-fallback.nix { };
  lisp = sbcl.withPackages (ps:
    [ raclette ps.slynk ps.dissect ps.hunchentoot ps.hunchensocket ps.zpng
      ps.flexi-streams ] ++ lib.filter lib.isDerivation (lib.attrValues extraLisp));
in
stdenv.mkDerivation {
  pname = if language == "no" then "clonsol" else "clonsol-${language}";
  version = "0.1.5";

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../clonsol.asd ../build.lisp ../src
    ];
  };

  nativeBuildInputs = [ lisp makeWrapper ];
  dontStrip = true; # stripping breaks the embedded SBCL core

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR
    export CL_SOURCE_REGISTRY="$PWD//"
    CLONSOL_LANGUAGE=${language} sbcl --non-interactive --no-userinit --load build.lisp
    runHook postBuild
  '';

  # raclette opens SDL3 with the first window, from RACLETTE_SDL3. The saved
  # core reopens cl+ssl's libssl and libcrypto (Hunchentoot's) by soname when it
  # starts, so they must be on LD_LIBRARY_PATH at run time, not only at build time.
  # Without nixpkgs' OpenSSL there, a distribution's own libssl.so.3 is
  # opened, and the image faults before its toplevel runs.
  # The example carts are installed read-only and copied when first opened.
  # Outside NixOS the wrapper points EGL at Mesa (see gl-fallback.nix).
  installPhase = ''
    runHook preInstall
    install -Dm755 clonsol $out/libexec/clonsol
    mkdir -p $out/share/clonsol
    cp -r ${carts} $out/share/clonsol/carts
    # Start from the desktop's application menu.
    install -Dm644 ${./clonsol.desktop} $out/share/applications/clonsol.desktop
    install -Dm644 ${./clonsol.svg} $out/share/icons/hicolor/scalable/apps/clonsol.svg
    # The user guide, function reference, music guide and getting-started manual, for reading offline.
    mkdir -p $out/share/doc/clonsol
    ${lib.concatMapStringsSep "\n    " (guide: "install -m644 ${guide} $out/share/doc/clonsol/${baseNameOf guide}") guides}
    makeWrapper $out/libexec/clonsol $out/bin/clonsol \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ openssl ]} \
      --set-default RACLETTE_SDL3 ${sdl} \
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
