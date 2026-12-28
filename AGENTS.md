# Repository Guidelines

## Project Structure & Module Organization

`clonsol` is a fantasy console written in and programmed in Common Lisp, targeting SBCL, with its window, drawing and sound from [raclette](https://github.com/ToreAad/raclette) (over SDL3). `design.md` is the implementation spec and the source of truth for behaviour; read the section an item references before coding. Source lives in `src/`: `src/package.lisp` defines the packages and exports, and `src/main.lisp` holds the entrypoint. `clonsol.asd` declares the `clonsol` system in serial load order and the `clonsol/tests` system. `dev.lisp` starts the development image with Slynk, `build.lisp` saves the executable, and `test.lisp` runs the tests. Nix packaging lives in `flake.nix` and `nix/`. Planned work lives in `backlog/`: one org file per item, indexed by epic in `backlog/README.org`. The backlog, `docs/installing.md` and the scripts for the author's own machines are kept out of the public copy (`scripts/public-tree.sh`); where they are missing, skip the steps that need them, and keep family and personal details out of every file that goes public.

## Build, Test, and Development Commands

Everything goes through Nix; there is no Quicklisp or Qlot. Dependencies come from nixpkgs (`sbcl.withPackages`), and libraries missing there are added in `nix/lisp-packages.nix`.

- `nix develop`: a shell with SBCL and every Lisp dependency, `spectacl`, `clint` and `go-task`; `CL_SOURCE_REGISTRY` and `CLONSOL_FONT_DIR` are set.
- `nix build`: builds `result/bin/clonsol`, a wrapper that puts OpenSSL on `LD_LIBRARY_PATH` (the saved core reopens it by soname) and sets `RACLETTE_SDL3` and `CLONSOL_FONT_DIR`.
- `nix run . -- --version`: run the executable.
- `nix flake check -L`: build, unit tests, a check that the installed executable starts, a headless `--selftest`, a live Slynk test driven by spectacl (`tests/live-slynk.sh`), and clint on `src/`.

Inside `nix develop`:

- `task dev` (`sbcl --load dev.lisp`): clonsol's window and frame loop from source, with Slynk on `CLONSOL_SLYNK_PORT` (default 4005). Attach from Emacs/SLY, or use `spectacl --port <port> ...` from the shell; requests run on the main thread between frames. Closing the window ends the image; `(clonsol::restart-loop)` restarts the loop with new definitions.
- `task test` (`sbcl --load test.lisp`): FiveAM unit tests.
- `task test-timing`: the same with the tests' time limits checked (`CLONSOL_TIMING_TESTS=1`); run it on an idle machine.
- `task lint` (`clint --fail-on error src`): readability lint.
- `task run -- <args>`: run `clonsol:main` from source.
- `sbcl --non-interactive --load scripts/ui-shots.lisp --load <scenario.lisp>`: drive an off-screen clonsol with keys, typed text and the pointer, and write PNG pictures of what it draws (to `shots/`, or `$CLONSOL_SHOTS_DIR`), for looking at the UI without a display. The script's header shows a scenario; it keeps carts and settings in a temporary directory.

On Windows there is no Nix: `windows/clonsol.ps1 setup|test|dev|run|build|package` uses a pinned Quicklisp and SDL3's DLL in `.windows/` (`design.md`, "Windows"), and `.github/workflows/release.yml` builds the Windows zip and the Linux tarball (`linux/clonsol.sh`, built without Nix so it runs off NixOS) for each published release (`design.md`, "Release builds"). Windows-only code goes in `#+win32` branches beside the Unix code.

## Coding Style & Naming Conventions

Idiomatic Common Lisp with simple top-level forms. Keep package definitions in `src/package.lisp`; add new files to `clonsol.asd` in load order, following the source layout in `design.md`, with `in-package` set to their layer's package (`clonsol.runtime`, `clonsol.console`, `clonsol.shell`, `clonsol.editors` or `clonsol.app`; `design.md`, "Packages"), and export from a layer what later layers use. Lowercase hyphenated file and symbol names. Code, identifiers, the API and commit messages are English; everything the user reads (menus, panels, error explanations) is in Norwegian and in English and lives in the two message tables described in `design.md`, section "Language policy": add each text to both (`src/messages.lisp` and `src/messages-en.lisp`), and make changes to the guides (`docs/`, `docs/en/`) and the example carts (`carts/`, `carts-en/`) in both languages. No exported API name may clash with a `common-lisp` symbol. Keep clint clean at its default profile.

Only `platform.lisp` and `ui-render.lisp` may call raclette (`rl:`), besides `web/page.lisp`. Everything else (graphics, font, input model, synth, sequencer, cart I/O, editor models) is pure Lisp, so it can be tested without a display or sound card.

## Testing Guidelines

Tests live in `tests/`, one file per source file, in suites under `clonsol-suite`, and run in `nix flake check`. Test pure subsystems directly (golden framebuffers stored as hex text, rendered audio samples). Time limits in tests are checked only with `CLONSOL_TIMING_TESTS=1` (`task test-timing`), as a busy machine fails them; the release workflow checks them, and you should too when a change could make something slower. Anything that needs SDL runs headless with `SDL_VIDEODRIVER=dummy` and `SDL_AUDIODRIVER=dummy` (the Nix checks set both), or draws onto an in-memory surface with SDL's software renderer.

## Commit & Pull Request Guidelines

Short, imperative commit subjects such as `Add the frame loop` or `Document cart format`. When finishing a backlog item (where `backlog/` exists), set its `STATUS` to `DONE`, fill in its Results (what was done, main path, commit), and update the item table in `backlog/README.org`. Keep `design.md` in step with the implementation.

## Architecture Notes

One SBCL image holds the runtime, editors, console and the user's cart. The main thread runs the frame loop and all user code; other threads hand work to it through a queue. The audio thread reads data only and never calls user code. A Slynk server inside the image (localhost only) lets Emacs/SLY and spectacl attach. See `design.md`, sections "Architecture" and "Threading model".
