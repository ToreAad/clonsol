# The page that plays a game in a browser, built once and installed with
# clonsol, so that (export-web) only copies it and fills in a cart (design.md,
# "Games in a browser"; backlog items 100, 101 and 203). raclette's webPage
# compiles the clonsol/page system with ECL and Emscripten and links it with
# ECL and raclette itself: once into a page with its files beside it, and once
# into one HTML file with everything inside.
{ lib, runCommand, ecl, emscripten, webPage, version, raclette-revision }:

let
  page = single: webPage {
    name = "clonsol";
    system = "clonsol/page";
    src = lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.unions [ ../clonsol.asd ../src ../web/page.lisp ];
    };
    page = ../web/index.html;
    inherit single;
  };
  # What LISENSER.txt says the player was built from (backlog item 102).
  notices = {
    VERSION = version;
    RACLETTE_REVISION = raclette-revision;
    ECL_VERSION = ecl.version;
    ECL_SHA256 = ecl.src.outputHash;
    EMSCRIPTEN_VERSION = emscripten.version;
  };
in

runCommand "clonsol-web-player-${version}" {
  meta = {
    description = "The clonsol game player compiled to WebAssembly";
    # clonsol's runtime and raclette are MIT; ECL and GMP are linked in statically (web/LISENSER.txt).
    license = with lib.licenses; [ mit ofl lgpl21Plus lgpl3Plus ];
    platforms = lib.platforms.linux;
  };
} ''
  out=$out/share/clonsol/web
  mkdir -p $out/single
  cp ${page false}/{index.html,raclette.js,raclette-web.js,raclette-web.wasm} $out/
  cp ${page true}/index.html $out/single/
  substitute ${../web/LISENSER.txt} $out/LISENSER.txt \
    ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--replace-fail '{{${k}}}' '${v}'") notices)}
  cat ${page false}/{NOTICE.md,OFL.txt} >> $out/LISENSER.txt
''
