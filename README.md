# clonsol

A fantasy console written in and programmed in Common Lisp: a 128×128
screen, 16 colours, chiptune sound, and built-in editors for code, sprites,
maps, sound effects and music, with a REPL and a restart debugger in the
same window. It is made for learning Lisp with the Norwegian translation of
*Common Lisp: A Gentle Introduction to Symbolic Computation*, and then
making arcade games.

The console, the editors, sound and music, the restart debugger, the
book's tools, example carts and a tutorial course are in place, in
Norwegian and in English; see `design.md` for the design.

## Using it

clonsol is built with Nix:

```shell
nix run                      # open clonsol, with Slynk on localhost:4005
nix run . -- --selftest      # check the window, renderer and sound
nix run . -- --help          # options
nix build                    # ./result/bin/clonsol
nix run .#clonsol-en         # clonsol in English
```

clonsol starts in Norwegian, and the package `clonsol-en` in English, with the
guides and example games of that language. `--language en` (or `no`),
`CLONSOL_LANGUAGE`, or `(use-language :en)` in the console choose the other.

With [just](https://just.systems), `just run` opens clonsol the same way
(`just run --selftest` passes arguments on), and `just` lists the other
recipes: `dev`, `test`, `lint`, `build` and `check`.

## Developing

```shell
nix develop                  # SBCL with all dependencies, spectacl, clint, go-task
task dev                     # clonsol from source, with Slynk on port 4005
task test                    # unit tests
task lint                    # clint on src/
nix flake check -L           # build, tests, executable check, lint
```

Attach to the running image from Emacs with `M-x sly-connect`
(localhost, 4005), or from the shell with `spectacl ping`.
`CLONSOL_SLYNK_PORT` selects another port. Requests run on clonsol's main
thread between frames, so a redefined `draw` shows on the next frame.
`docs/helping.md` tells how to help with a cart from Emacs or spectacl,
also from another machine through an SSH tunnel;
`docs/kom-i-gang-med-clonsol.html` is a Norwegian getting-started manual
that builds a whole game alongside the book, `docs/brukerveiledning.md` is
the Norwegian user guide and
`docs/funksjoner.md` the Norwegian reference of the functions carts use;
`docs/en/` has the guides in English, with the getting-started manual as
`docs/en/getting-started-with-clonsol.html`.
Each package has those of its language, in `share/doc/clonsol` (Nix) or `docs/`
(the release packages). `carts/LESMEG.org` lists the
example carts and the tutorial course, and `carts-en/README.org` the English
ones.

## Windows

Without Nix, in PowerShell, with SBCL on `PATH`:

```powershell
windows/clonsol.ps1 setup    # SDL3, raclette, the font and Quicklisp into .windows/
windows/clonsol.ps1 run      # open clonsol from source, with Slynk on 4005
windows/clonsol.ps1 dev      # the development image (dev.lisp)
windows/clonsol.ps1 test     # unit tests
windows/clonsol.ps1 package  # dist/clonsol-<version>-windows-x64-no.zip and -en.zip
```

`setup` need not be run by hand: the others run it when it has not been done,
or when `flake.lock` names a newer raclette than the one fetched.

Each zip holds `clonsol.exe` with `SDL3.dll`, font, example carts and guides,
and runs on its own once unpacked.

## Releases

Publishing a GitHub release (`gh release create v0.2.0 --generate-notes`,
or on the website) starts the `release` workflow, which builds, tests and
attaches `clonsol-<version>-windows-x64-<language>.zip` and
`clonsol-<version>-linux-x64-<language>.tar.gz`, where the language is `no`
(Norwegian) or `en` (English). Unpack a Linux one anywhere and
run `./clonsol-linux-x64-en/clonsol`; it brings its own SDL and needs glibc
2.35 or newer (Ubuntu 22.04, Debian 12, Fedora 36 and later).
`linux/clonsol.sh` builds the same packages without Nix. Each package has
`LISENSER.txt` (`LICENCES.txt` in English) with the licences of everything it holds.

The flake takes [spectacl](https://github.com/ToreAad/spectacl), a
command-line client for a running image, and
[clint](https://github.com/ToreAad/clint), the Lisp linter behind the code
editor's hints, from GitHub. The page that plays an exported game is built
with [raclette](https://github.com/ToreAad/raclette).

See `AGENTS.md` for the project layout and conventions.

## Licence

clonsol is under the MIT licence; see `LICENSE`. A game exported for the
browser also carries ECL and GMP (LGPL). Its `LISENSER.txt`, and the button
`Lisenser` in the page, give their notices and licences, and each release has
ECL's source attached.
