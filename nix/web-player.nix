# The page that plays a game in a browser, built once and installed with
# clonsol, so that (export-web) only copies it and fills in a cart (design.md,
# "Games in a browser"; backlog items 100, 101 and 203). raclette's webPage
# compiles the clonsol/page system with ECL and Emscripten and links it with
# ECL and raclette itself: once into a page with its files beside it, and once
# into one HTML file with everything inside.
{ lib, runCommand, ecl, emscripten, webPage, version, revision, raclette-revision }:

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
  # ECL's source, which the release workflow attaches to each release for
  # those who want to change it, as the LGPL asks: "<sha256>  <file>".
  eclSource = lib.splitString "  " (lib.trim (builtins.readFile ../web/ecl-source.sha256));
  eclSha256 = builtins.convertHash { hash = ecl.src.outputHash; hashAlgo = "sha256"; toHashFormat = "base16"; };
  eclFile = baseNameOf ecl.src.url;
  # What LISENSER.txt says the player was built from (backlog item 102).
  notices = {
    VERSION = version;
    REVISION = revision;
    RACLETTE_REVISION = raclette-revision;
    ECL_VERSION = ecl.version;
    ECL_FILE = eclFile;
    ECL_URL = ecl.src.url;
    ECL_SHA256 = eclSha256;
    GMP_VERSION = "4.2.1";
    EMSCRIPTEN_VERSION = emscripten.version;
  };
in

assert lib.assertMsg (eclSource == [ eclSha256 eclFile ])
  "web/ecl-source.sha256 must name the ECL the player is built with: ${eclSha256}  ${eclFile}";

runCommand "clonsol-web-player-${version}" {
  meta = {
    description = "The clonsol game player compiled to WebAssembly";
    # clonsol's runtime and raclette are MIT; ECL and GMP are linked in statically (web/LISENSER.txt).
    license = with lib.licenses; [ mit ofl lgpl21Plus ];
    platforms = lib.platforms.linux;
  };
} ''
  out=$out/share/clonsol/web
  mkdir -p $out/single
  cp ${page false}/{index.html,raclette.js,raclette-web.js,raclette-web.wasm} $out/
  cp ${page true}/index.html $out/single/
  substitute ${../web/LISENSER.txt} $out/LISENSER.txt \
    ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--replace-fail '{{${k}}}' '${v}'") notices)}

  # The licences' full texts, from the sources the player is built from.
  tar -xzf ${ecl.src} --strip-components=1 --wildcards '*/COPYING' '*/LICENSE' '*/src/bdwgc/README.md' \
    '*/src/gmp/configure' '*/src/lsp/loop.lsp' '*/src/lsp/defpackage.lsp' '*/src/clos/walk.lsp'
  grep -qF "PACKAGE_VERSION='${notices.GMP_VERSION}'" src/gmp/configure
  system=${emscripten}/share/emscripten/system/lib
  # section TITLE: the text on standard input, which must not be empty.
  section() {
    local text; text=$(cat); test -n "$text"
    printf '\n%s\n%s\n\n%s\n' "$1" "''${1//?/-}" "$text" >> $out/LISENSER.txt
  }
  # The comment in a Lisp file from the line that matches $2 to the one that matches $3.
  comment() { sed -n "/$2/,/$3/p" "$1" | sed -E 's/^;+>? ?//'; }
  section "raclette's notices" < ${page false}/NOTICE.md
  section "The typefaces' licence (SIL Open Font License 1.1)" < ${page false}/OFL.txt
  section "ECL's notice" < LICENSE
  section "ECL's and GMP's licence (GNU Lesser General Public License 2.1)" < COPYING
  comment src/lsp/loop.lsp 'Portions of LOOP.*Massachusetts' '617-221-1000' | section "LOOP in ECL"
  comment src/lsp/defpackage.lsp 'Copyright.*Boeing' 'Partially rewritten' | section "DEFPACKAGE in ECL (modified, as it says)"
  comment src/clos/walk.lsp 'Copyright.*Xerox' 'Suggestions, comments' | section "The code walker in ECL"
  sed -n '/^## Copyright/,$p' src/bdwgc/README.md | tail -n +3 | section "The garbage collector bdwgc (modified, as said above)"
  section "Emscripten" < ${emscripten}/share/emscripten/LICENSE
  section "musl libc" < $system/libc/musl/COPYRIGHT
  section "compiler-rt" < $system/compiler-rt/LICENSE.TXT
  ! grep -n '{{' $out/LISENSER.txt
  # The same without the Norwegian preface, for games exported from an English clonsol.
  sed -n '/^Licences of the player in this game/,$p' $out/LISENSER.txt \
    | sed '1s/ (English)$//; 2s/.*/===================================/' > $out/LICENCES.txt
  grep -q '^clonsol.s licence (MIT)' $out/LICENCES.txt
''
