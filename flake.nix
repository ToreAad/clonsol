{
  description = "clonsol: a fantasy console written in and programmed in Common Lisp";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Tools for working on a live image and on Lisp source.
    spectacl = {
      url = "github:ToreAad/spectacl";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    clint = {
      url = "github:ToreAad/clint";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # The window, drawing, input and sound, on the desktop and in a browser.
    raclette = {
      url = "github:ToreAad/raclette";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.spectacl.follows = "spectacl";
      inputs.clint.follows = "clint";
    };
  };

  outputs = { self, nixpkgs, spectacl, clint, raclette }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      extraLisp = pkgs: pkgs.callPackage ./nix/lisp-packages.nix { };

      # raclette for that SBCL, and SDL3, the library it opens.
      racletteLisp = pkgs: raclette.packages.${pkgs.stdenv.hostPlatform.system}.raclette;
      sdl = pkgs: "${nixpkgs.lib.getLib pkgs.sdl3}/lib/${if pkgs.stdenv.hostPlatform.isDarwin then "libSDL3.0.dylib" else "libSDL3.so.0"}";

      # SBCL with everything dev.lisp, test.lisp and build.lisp need.
      devSbcl = pkgs: pkgs.sbcl.withPackages (ps: [
        (racletteLisp pkgs)
        ps.slynk
        ps.dissect
        ps.fiveam
        ps.hunchentoot
        ps.hunchensocket
        ps.zpng
        ps.flexi-streams
      ] ++ pkgs.lib.filter pkgs.lib.isDerivation (pkgs.lib.attrValues (extraLisp pkgs)));

      fontDir = pkgs: "${pkgs.jetbrains-mono}/share/fonts/truetype";

      # The version in clonsol.asd.
      asdVersion = builtins.head (builtins.match ''.*:version "([^"]+)".*'' (builtins.readFile ./clonsol.asd));

      # Run SCRIPT in a writable copy of the source with the dev SBCL (and
      # clint, which the code hints run).
      lispCheck = pkgs: name: script:
        pkgs.runCommand "clonsol-${name}" {
          nativeBuildInputs = [ (devSbcl pkgs) clint.packages.${pkgs.stdenv.hostPlatform.system}.default ];
        } ''
          export HOME=$TMPDIR
          export CLONSOL_FONT_DIR=${fontDir pkgs}
          export RACLETTE_SDL3=${sdl pkgs}
          export SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy
          cp -r ${self} src
          chmod -R u+w src
          cd src
          export CL_SOURCE_REGISTRY="$PWD//"
          ${script}
          touch $out
        '';
    in
    {
      packages = forAllSystems (pkgs: rec {
        clonsol = pkgs.callPackage ./nix/package.nix {
          clint = clint.packages.${pkgs.stdenv.hostPlatform.system}.default;
          raclette = racletteLisp pkgs;
          sdl = sdl pkgs;
          inherit web-player;
        };
        # The same in English.
        clonsol-en = clonsol.override { language = "en"; };
        default = clonsol;
        # The game player in a browser, which (export-web) copies (backlog
        # items 096-101 and 203).
        web-player = pkgs.callPackage ./nix/web-player.nix {
          webPage = raclette.lib.webPage pkgs;
          raclette-revision = raclette.rev or "unknown";
          revision = self.rev or self.dirtyRev or "unknown";
          version = asdVersion;
        };
      });

      overlays.default = final: _prev: {
        clonsol = final.callPackage ./nix/package.nix {
          clint = clint.packages.${final.stdenv.hostPlatform.system}.default;
          raclette = racletteLisp final;
          sdl = sdl final;
        };
      };

      apps = forAllSystems (pkgs: {
        default = {
          type = "app";
          program = "${self.packages.${pkgs.stdenv.hostPlatform.system}.default}/bin/clonsol";
        };
      });

      devShells = forAllSystems (pkgs:
        let system = pkgs.stdenv.hostPlatform.system; in {
          # `sbcl --load dev.lisp`, `--load test.lisp` and `--load build.lisp`
          # work directly here: dependencies come from nixpkgs.
          default = pkgs.mkShell {
            packages = [
              (devSbcl pkgs)
              pkgs.go-task
              spectacl.packages.${system}.default
              clint.packages.${system}.default
            ];
            shellHook = ''
              export CL_SOURCE_REGISTRY="$PWD//"
              export CLONSOL_FONT_DIR=${fontDir pkgs}
              export RACLETTE_SDL3=${sdl pkgs}
              ${pkgs.callPackage ./nix/gl-fallback.nix { }}
            '';
          };
        });

      checks = forAllSystems (pkgs:
        let
          system = pkgs.stdenv.hostPlatform.system;
          clonsol = self.packages.${system}.default;
          clonsol-en = self.packages.${system}.clonsol-en;
        in {
          build = clonsol;

          tests = lispCheck pkgs "tests"
            "sbcl --noinform --non-interactive --no-userinit --load test.lisp";

          # The installed executable starts: its wrapper has what the image opens.
          executable = pkgs.runCommand "clonsol-executable" { nativeBuildInputs = [ pkgs.desktop-file-utils ]; } ''
            export HOME=$TMPDIR
            ${clonsol}/bin/clonsol --version | grep -qx 'clonsol ${clonsol.version}'
            # It can be started from the application menu (backlog item 033).
            desktop-file-validate ${clonsol}/share/applications/clonsol.desktop
            test -f ${clonsol}/share/icons/hicolor/scalable/apps/clonsol.svg
            # The guides and example carts are installed, each package's in its language.
            test -f ${clonsol}/share/doc/clonsol/brukerveiledning.md
            test -f ${clonsol}/share/doc/clonsol/funksjoner.md
            test -f ${clonsol}/share/doc/clonsol/musikk.md
            test -f ${clonsol}/share/doc/clonsol/kom-i-gang-med-clonsol.html
            test -f ${clonsol}/share/clonsol/carts/plattform/main.lisp
            ${clonsol-en}/bin/clonsol --version | grep -qx 'clonsol ${clonsol.version}'
            test -f ${clonsol-en}/share/doc/clonsol/user-guide.md
            test -f ${clonsol-en}/share/doc/clonsol/functions.md
            test -f ${clonsol-en}/share/doc/clonsol/music.md
            test -f ${clonsol-en}/share/doc/clonsol/getting-started-with-clonsol.html
            test -f ${clonsol-en}/share/clonsol/carts/platformer/main.lisp
            touch $out
          '';

          # The installed executable opens a window, draws, and plays a tone
          # on SDL's dummy drivers (backlog item 003).
          selftest = pkgs.runCommand "clonsol-selftest" { } ''
            export HOME=$TMPDIR SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy
            CLONSOL_SELFTEST_SECONDS=1 ${clonsol}/bin/clonsol --selftest | tee report
            grep -qx 'video driver: dummy' report
            grep -q '^audio driver: dummy at 22050 Hz' report
            grep -q '^UI font: /nix/store/.*JetBrainsMono-Regular.ttf' report
            grep -qx 'language: no' report
            # Each package starts in its own language, and can be told to use the other.
            export CLONSOL_SELFTEST_SECONDS=0
            ${clonsol-en}/bin/clonsol --selftest | grep -x 'language: en'
            ${clonsol-en}/bin/clonsol --selftest --language no | grep -x 'language: no'
            CLONSOL_LANGUAGE=en ${clonsol}/bin/clonsol --selftest | grep -x 'language: en'
            touch $out
          '';

          # Without a usable video driver it says why and exits non-zero
          # instead of waiting in SBCL's debugger (backlog item 056).
          startup-failure = pkgs.runCommand "clonsol-startup-failure" { } ''
            export HOME=$TMPDIR SDL_VIDEODRIVER=bogus SDL_AUDIODRIVER=dummy
            if ${clonsol}/bin/clonsol --selftest < /dev/null 2> errors; then
              echo "clonsol started without a video driver" >&2; exit 1
            fi
            grep -q 'clonsol kunne ikke starte' errors
            ! ${clonsol-en}/bin/clonsol --selftest < /dev/null 2> errors
            grep -q 'clonsol could not start' errors
            touch $out
          '';

          # The frame loop and Slynk, driven by spectacl (backlog item 004).
          live = pkgs.runCommand "clonsol-live"
            { nativeBuildInputs = [ pkgs.bash spectacl.packages.${system}.default ]; } ''
            export HOME=$TMPDIR
            bash ${self}/tests/live-slynk.sh ${clonsol}/bin/clonsol 4123
            touch $out
          '';

          # A helper or an agent working through spectacl (backlog item 032).
          help = pkgs.runCommand "clonsol-help"
            { nativeBuildInputs = [ pkgs.bash spectacl.packages.${system}.default ]; } ''
            export HOME=$TMPDIR
            bash ${self}/tests/live-help.sh ${clonsol}/bin/clonsol 4124
            touch $out
          '';

          # The pages (export-web) writes play every example cart in Chromium as
          # SBCL does (backlog items 098-101 and 203). Mesa draws, on the processor.
          web-player = lispCheck pkgs "web-player" ''
            export CLONSOL_WEB_PLAYER_DIR=${self.packages.${system}.web-player}/share/clonsol/web
            CLONSOL_REPLAY_OUT=$TMPDIR/replay sbcl --noinform --non-interactive --no-userinit --load web/replay-sbcl.lisp
            export PLAYWRIGHT_MODULE=${pkgs.playwright-driver}
            export PLAYWRIGHT_BROWSERS_PATH=${pkgs.playwright-driver.browsers}
            export LD_LIBRARY_PATH=${pkgs.lib.makeLibraryPath [ pkgs.libglvnd pkgs.mesa ]}
            export LIBGL_ALWAYS_SOFTWARE=1
            export __EGL_VENDOR_LIBRARY_FILENAMES=${pkgs.mesa}/share/glvnd/egl_vendor.d/50_mesa.json
            ${pkgs.nodejs}/bin/node web/browser-check.mjs $TMPDIR/replay
          '';

          lint = pkgs.runCommand "clonsol-lint" { nativeBuildInputs = [ clint.packages.${system}.default ]; } ''
            clint --fail-on error ${self}/src
            touch $out
          '';
        });
    };
}
