# clonsol — Design Document

## Overview

clonsol is a fantasy console written in Common Lisp and programmed in Common
Lisp. It is in the spirit of PICO-8 and TIC-80: a small fixed screen, a
small palette, chiptune sound, and built-in editors for code, sprites, maps,
sound effects and music, all in one window with one look.

It is not a recreation of either of them. The palette, font, cart format,
editors and API names are its own; only the general idea (a self-contained
retro game environment with deliberate limits) is shared.

## Purpose and audience

clonsol is made for a young beginner learning to program by working
through a Norwegian translation of /Common Lisp: A Gentle Introduction to
Symbolic Computation/, with someone more experienced to help, and then
making arcade games. That shapes the design:

- **Lisp first.** The console must serve the book from chapter 3 onwards,
  before any game is written: a REPL, readable printing, `read` and
  `read-line`, `trace`, `step`, `describe`, `inspect`, and every "Lisp
  Toolkit" section of the book.
- **The good parts of SLY, without Emacs.** Live redefinition, introspection
  and the condition system with restarts are the point. Errors pause the
  game and offer restarts; the user fixes the code and continues where the
  game stopped.
- **Nothing to learn but Lisp.** Ordinary keybindings, one window, no
  configuration. Mistakes a beginner makes (infinite loops, runaway
  recursion, unbalanced parentheses) are recoverable and explained in
  Norwegian.
- **A path onwards.** A Slynk server runs inside the image, so a helper can
  attach from Emacs, an agent can attach with spectacl, and the learner can
  later move to Emacs/SLY on the same running image.
- **Work is never lost.** Saves are atomic, with backups and autosave.

## Goals and non-goals

Goals for the first release: everything in `backlog/README.org`.

Non-goals: networking, a cart sharing site, 3D, Windows support,
sample-based audio, and compatibility with PICO-8 or TIC-80 carts. Web
export of finished games was a non-goal until 2026-11-28 and is now planned
(see "Games in a browser").

## Decisions

| Decision | Choice | Decided |
|---|---|---|
| Platform library | [raclette](https://github.com/ToreAad/raclette), the author's Common Lisp library of windows and drawing, over SDL3 and OpenGL; the browser's player uses it too. Until 2026-12-27 SDL2 through `cl-sdl2` | 2026-12-27, by the user |
| API names | English, short, PICO-8-style (`spr`, `btn`, `sfx`) | 2026-11-22, by the user |
| User interface text | Norwegian (bokmål), and English, with a release package for each | 2026-11-22; English 2026-12-28, by the user |
| Game resolution | 128×128, 16 colours; PICO-8-like limits on sprites, map and sound | 2026-11-22, by the user |
| Editors, console and panels | drawn at full window resolution with a readable antialiased monospace font, not on a pixel screen | 2026-11-22, by the user |
| UI font | JetBrains Mono from nixpkgs (OFL), drawn by raclette; size adjustable | 2026-11-22; raclette 2026-12-27 |
| Frame rate | 30 fps default, 60 fps per cart; the console and the editors at 60 | 2026-11-22; the UI's rate 2026-12-16 |
| Cart format | a directory of readable Lisp files, with a single-file bundle for sharing | 2026-11-22 |
| Audio | 22050 Hz mono synth, 4 channels, queued from a data-only audio thread (raclette's `queue-samples`) | 2026-11-22; raclette 2026-12-27 |
| Build and dependencies | Nix flake, dependencies from nixpkgs | 2026-11-22, by the user |

## Architecture

One SBCL image holds everything:

```
+------------------------------- SBCL image ---------------------------------+
|                                                                            |
|  main thread                                       audio thread            |
|  +--------------------------------------------+    +--------------------+  |
|  | frame loop                                 |    | sequencer + synth  |  |
|  |  - window events -> input state            |    | reads sfx/music    |  |
|  |  - work queue (REPL, editors, Slynk)       |    | data only          |  |
|  |  - cart update/draw  (user code)           |--->| queue-samples      |  |
|  |  - editors and console (drawn in Lisp)     | commands (mailbox)      |  |
|  |  - present framebuffer (raclette)          |    +--------------------+  |
|  +--------------------------------------------+                            |
|        ^                                           watchdog thread         |
|        | queued requests                           +--------------------+  |
|  Slynk server (127.0.0.1:4005)                     | interrupts a busy  |  |
|   <- Emacs/SLY, spectacl                           | main thread        |  |
|                                                    +--------------------+  |
+----------------------------------------------------------------------------+
```

### Subsystems and source layout

Flat `src/` directory in serial load order, as in spectacl and clint:

| File | Contents |
|---|---|
| `package.lisp` | `clonsol` (exported API), `clonsol-toolkit` (the book's tools), the layer packages and what each exports (item 111) |
| `compat.lisp` | the game runtime's implementation-specific calls, for SBCL and ECL (item 097) |
| `state.lisp` | the version and the session state several subsystems read (`*console*`, `*tab*`, `*inspector*`, `*loop-state*`, `*last-error*`) |
| `messages.lisp`, `messages-en.lisp` | all user-visible text, keyed by keyword, in Norwegian and `msg`, which looks it up; the same in English, and choosing the language |
| `safe-points.lisp` | safe points and critical sections |
| `text.lisp` | small text helpers several subsystems share: splitting, breaking at spaces, cutting to a width, tabs as spaces (item 109) |
| `queue.lisp` | the main-thread work queue, `call-in-main-thread` |
| `files.lisp`, `settings.lisp` | atomic file writes; user settings |
| `palette.lisp`, `gfx.lisp` | game framebuffer, palette, drawing primitives (pure Lisp) |
| `font.lisp` | the game's bitmap font and `text` (pure Lisp) |
| `input.lisp` | button state, keyboard and mouse model (pure Lisp, fed by events) |
| `sprites.lisp` | sprite sheet, flags, tile map, `spr`, `tilemap` and friends |
| `synth.lisp`, `sfx.lisp`, `music.lisp` | oscillators, sound effects, sequencer |
| `score.lisp` | sheet music as the game needs it: pieces and bars as data, and turning them into sound effects and patterns (pure Lisp; notation and editing are in `score-notation.lisp`, item 165) |
| `audio-mix.lisp` | the audio state with its commands and the game's sound API |
| `game.lisp`, `cart-data.lisp`, `player.lisp` | the game's clock and callbacks; what a cart holds, read from text; the player that runs a cart a frame at a time (items 097, 098) |
| `places.lisp` | where clonsol keeps files: the data directory, carts, backups, examples, the user's own files (item 110) |
| `platform.lisp` | window, events, presentation, audio device (with `ui-render.lisp`, the only code of the console that calls raclette) |
| `ui-render.lisp` | the UI layer: window-resolution drawing, text in cells, labels, rounded shapes, themes, scaling of pixel canvases |
| `audio.lisp` | the audio thread |
| `seat.lisp` | the shell's state per screen and pointer: the window's and the phone's seats (item 108) |
| `scrollback.lisp` | the console's model and writing lines into its scrollback (`console-say`), for everything that tells the user something (item 110) |
| `lisp-text.lisp` | scanning Lisp text for parentheses, strings and comments, colouring it, completing names (item 109) |
| `streams.lisp` | console input and output Gray streams |
| `toolkit/sdraw.lisp` | the book's SDRAW |
| `explain.lisp`, `debugger.lisp`, `watchdog.lisp` | Norwegian explanations of errors, and the backtrace's calls they read; restarts, the debugger hook, backtraces, stack exhaustion, the panel's model; the watchdog and interrupts |
| `session.lisp` | running the open cart's game: starting and stopping it, calling its callbacks with the restart panel and their output in the console (item 110) |
| `loop.lisp` | the frame loop: pacing, guarding each part, Slynk; the console's parts come from `screens.lisp` (item 110) |
| `cart-text.lisp`, `cart-store.lisp`, `cart-code.lisp`, `cart.lisp`, `backups.lisp`, `export-web.lisp` | a cart's name and its files as text; writing, backups and their pruning, the unsaved mark, autosave; compiling and loading its code and taking in code changed on disk; the example carts, the console's cart commands and bundles (item 165); restoring the autosave and backups, deleting and renaming carts; exporting a game as a web page (item 101) |
| `console.lisp`, `console-draw.lisp`, `help.lisp` | the REPL: editing, history, evaluation, keys; wrapping, drawing and the argument hint; `help` (item 165) |
| `toolkit/dtrace.lisp`, `toolkit/ppmx.lisp`, `toolkit/step.lisp`, `toolkit/dribble.lisp` | the book's DTRACE, PPMX, STEP, DRIBBLE |
| `inspector.lisp`, `watch.lisp` | the inspector; values watched while the game runs |
| `icons.lisp`, `ui.lisp`, `games.lisp`, `editors.lisp` | the pictures on buttons; shared widgets and undo model; the list of games (item 126); the editor shell with its tabs |
| `sfx-overview.lisp`, `sound-list.lisp`, `piano.lisp` | pictures of waveforms and of sound effects in their waveforms' colours; the list of the sound effects there are, at the left of the two editors; and the overview of the 64 the sound effect and music editors open (item 141; loads after `ui.lisp`); the piano on the keyboard and on screen that the sound effect and sheet music editors share (item 164) |
| `grid.lisp` | editing a grid of cells, which the sprite and map editors share (item 163): selections, the grid with the arrays an edit writes to, put, fill, lines, copy and paste, undo that keeps only the rectangle changed, the tool buttons and keys, strokes, and placing the strip of tools and the sheet of sprites |
| `editor-sprite.lisp`, `editor-map.lisp` | editors |
| `buffer.lisp`, `hints.lisp`, `editor-lisp.lisp`, `beside.lisp`, `editor-code.lisp` | the code editor's buffer (pure Lisp); code hints from clint; its Lisp: closing parentheses, indentation, evaluating in place, unbalanced parentheses, jumping to a definition, help from the live image (item 112); the running game and the console beside the code; the code editor |
| `sound-editors.lisp`, `editor-sfx.lisp`, `editor-sfx-draw.lisp`, `editor-music.lisp`, `editor-music-draw.lisp` | what the sound editors share: a cart's lists, names from a message, the mixin of an editor that plays music (item 164); the sound effect editor, and its layout and drawing; the music editor |
| `score-notation.lisp`, `editor-score-shapes.lisp`, `editor-score-widgets.lisp`, `editor-score.lisp`, `editor-score-draw.lisp`, `editor-score-mouse.lisp` | the sheet music editor: notation and editing a piece (item 165), what notes look like, its own widgets, the editor with its pieces and keys, layout and drawing, and the pointer (items 112, 125) |
| `panel.lisp` | the restart panel's input, loop and drawing (after the editors it shows and goes to) |
| `toolkit/ed.lisp` | the book's ED |
| `qr.lisp` | QR codes for the `--web` link: byte mode, level L, versions 1-40, ISO/IEC 18004's masks and penalty rules (pure; replaces the GPL `cl-qrencode`, so the executable stays MIT) |
| `web-frames.lisp`, `web-page.html`, `web-server.lisp`, `web.lisp` | the editors in a phone's browser (item 093): frames as PNG bands and sound blocks (pure); the page, read when the server's file is compiled; the server, its messages and who may connect; starting it, the phone's seat and the sender (item 165) |
| `screens.lisp` | the console's screens and keys: what the frame loop does each frame beyond pacing, the game's stop button, starting the console (item 110) |
| `main.lisp` | startup, command line, `--selftest` |
| `internal-names.lisp` | every layer's names imported into `clonsol` as internal symbols, for `clonsol::name` (item 111) |

**Load order** (item 110). A function never calls one defined in a file
that loads after its own; `tests/load-order.lisp` checks this from the
compiled code and lists the few exceptions with their reasons (today only
the watchdog's `stop-at-safe-point`, which the runtime's safe points call
and the browser's player does without). Where a lower file must reach a
higher one it goes through a variable the higher file sets:
`*panel-loop-function*` (the debugger shows the panel), `*frame-parts*`,
and `*finish-parts*` (the frame loop and the nested loops run the
console's parts), `*enter-seat-hook*` (entering a seat lays out the
editors).

Pure-Lisp subsystems (graphics, font, input model, synth, sequencer, cart
I/O, editor models) never call raclette, so they are tested without a display or
a sound card. Only `platform.lisp` and `ui-render.lisp` call
raclette, by its nickname `rl`, and the page that plays a game in a browser
(`web/page.lisp`).

### Packages

- `clonsol` exports the runtime API listed under "Runtime API" and the
  console commands, and nothing else.
- `clonsol-toolkit` exports `sdraw`, `dtrace`, `duntrace`, `ppmx` and the
  other book tools.
- Each cart gets its own package, `cart.<name>` (for example
  `cart.pong`), that uses `common-lisp`, `clonsol` and `clonsol-toolkit`.
  The console's current package is the package of the open cart.
- **Clonsol's own code is in layer packages** (item 111), each using
  `common-lisp`, `clonsol` and the layers before it, and exporting what
  later layers use: `clonsol.runtime` (what `clonsol/player` loads, from
  `package.lisp` to `player.lisp`), `clonsol.console` (`places.lisp` to
  `watch.lisp`: window, UI layer, seats, streams, errors, the frame loop,
  carts, the REPL, the inspector, the book's tools), `clonsol.shell`
  (`ui.lisp`, `editors.lisp`), `clonsol.editors` (every editor) and
  `clonsol.app` (`panel.lisp` to `main.lisp`). A helper a layer does not
  export cannot be redefined by a later layer by mistake: a later file
  writing the same name gets a symbol of its own. The editors share one
  layer, since they build on each other (the map editor on the sprite
  editor's tools, the music and sheet music editors on the sound effect
  editor's); within a layer, a test fails if a name is defined in two files.
  The export lists are in `package.lisp`; a test fails when a later layer
  uses a lower layer's function or variable that is not exported.
- **`clonsol::name` reaches every internal name.** `internal-names.lisp`,
  loaded last, imports each layer's symbols into `clonsol` as internal
  symbols, so Slynk, spectacl, the tests and the browser's boot file go on
  writing `clonsol::restart-loop`; carts, which see only `clonsol`'s
  exports, see none of them. Code in `src/` is written in its file's layer
  package, never through `clonsol::`.

No API name may clash with a `common-lisp` symbol, because carts use both
packages. This is why text drawing is `text` (not `print`) and map drawing is
`tilemap` (not `map`).

### Helping from outside (item 032)

Slynk listens on localhost only; a helper on another machine uses an SSH
tunnel (`docs/helping.md`). Cart code is compiled from the cart's own files
when they hold what clonsol has, so SLY's `M-.` and spectacl's
`find-definition` go to them; unsaved code is compiled from a copy in the
cache. Once a second the frame loop checks the open cart's code files and
takes in any changed on disk and not changed in clonsol (as `reload-cart`
does, without compiling), and the code editor notices that the cart's text
is not the one its buffers came from and shows the new text (starting a new
undo history), so an edit from Emacs or spectacl is never overwritten by the
editor's old text. spectacl's edit commands fail on a definition with a
non-ASCII character before it in its file (spectacl seeks by bytes where
SBCL counts characters); `docs/helping.md` gives the ways around it. The
Nix check `help` drives a headless clonsol with spectacl.

## Threading model

**The main thread runs all user code.** It opens the window, polls events,
runs the frame loop, and runs every evaluation: cart callbacks, REPL input,
Ctrl-Enter in the code editor, and Slynk requests. User code therefore
never races with the game, and only the thread that opened the window
draws in it.

**Work queue.** Other threads hand work to the main thread through a queue
(mutex and condition variable). `(call-in-main-thread fn)` enqueues `fn`,
waits, and returns its values; if `fn` signals, the condition is handled on
the main thread like any other (see "Error model") and the caller gets the
outcome. The frame loop drains the queue once per frame, within a time
budget (10 ms), before running the cart. On the main thread itself, or
when no frame loop runs, `call-in-main-thread` simply calls `fn`;
`send-to-main-thread` queues `fn` without waiting. An error that escapes
`fn` is signalled again in the calling thread, and a job the main thread
leaves by a non-local exit (a restart, a throw) signals `job-abandoned`
there. The queue is an `sb-concurrency` queue; the mutex and condition
variable only tell callers that their job is done.

**Slynk.** A Slynk server starts at launch, bound to `127.0.0.1`, port 4005
by default (`--slynk-port`, `CLONSOL_SLYNK_PORT`; `--no-slynk` disables
it). Slynk requests must run on the main thread. Decided in item 004: the
server uses Slynk's `:fd-handler` communication style, and the frame loop
calls `sb-sys:serve-all-events` with a zero timeout once per frame, so
requests from SLY and spectacl are read and evaluated on the main thread
between frames. The Nix check `live` shows with spectacl that evaluation
runs on the main thread and that a redefined `draw` shows on the next
frame. A request that takes long holds up the frames, and SLY's debugger
holds the main thread while it is open; both are expected. If the port is
taken, clonsol warns and runs without Slynk. SBCL on Windows cannot wait on
a socket with `serve-event`, so there the server uses the `:spawn` style,
and an `slynk:*eval-for-emacs-wrappers*` function hands each evaluation,
with the bindings Slynk made for it, to the main thread with
`call-in-main-thread`; requests still run between frames.

**Frame loop** (`loop.lisp`). Each frame: the window's events into the input model,
the input frame step, the work queue, Slynk, then the console's parts in
`*frame-parts*` (keys, the phone, the cart's `update` and `draw`) and
`*finish-parts*` (the screen and its presentation, autosave, the check for
unsaved changes, the disk check, the settings), which `screens.lisp` sets.
While a game has the window, the autosave, the check for unsaved changes and the disk
check wait until it stops, so a game's frames touch no files and never
write the cart out as text (item 153); the game changes only the runtime's
copies of the cart's data. Frames are paced by
sleeping until the next one is due; a frame that runs over makes the loop
skip the frames it missed rather than catch up, and counts them as dropped
(`frame-report`). A game's frames come at its own rate, 30 a second or 60.
While no game runs, and in the nested loops below, frames come at
`*ui-frame-rate*`, 60 a second (`loop-frame-rate`): the UI layer has no
limit to keep, a key or a press waits 8 ms on average for its frame
instead of 17, and the pointer the UI draws moves evenly. An idle frame is
cheap: the seat keeps the tab bar's width (`bar-one-row-columns`) and the
message table is read through a hash table, so the main thread at rest
takes about 1 % of a core at 60 frames a second, where it took 0.8 % at 30
(measured headless 2026-12-16).
The loop reads its own clock (`now`, microseconds from the monotonic
clock): SBCL's `get-internal-real-time` reads Linux's coarse clock, which
moves a scheduler tick at a time (4 ms on most kernels), and paced by it
frames came 29.5 to 36.4 ms apart at 30 fps; with `now` they come within
about 0.1 ms of 33.3.
`request-quit` ends the loop after the current frame and
closes the window; `restart-loop` starts the loop again with the current
definitions of its functions, without closing the window. Errors in user
code open the restart panel (see "Error model"). Each part of the frame
(events, queue, Slynk, keys, game, screen, autosave, disk check) also runs
inside `call-guarded`, so an error in clonsol's own code is reported in the
console (with a backtrace on standard error) and the loop goes on instead
of closing the window (item 035). An error a part makes every frame is
reported once; once that part runs without an error, the same error is
reported again if it comes back (`*internal-errors*`, item 114). Ctrl-R reports a problem with the
cart's data in the console.

**Nested loops** (item 159). The restart panel, the inspector and a line
typed for `read` wait for the user inside a frame, so they run frames of
their own, all through `nested-frames` in `loop.lisp`: the same frame as
the frame loop's, with that loop's input (guarded as `:input`) in place of
the frame parts not marked `:nested` (the console's keys and the game), at
the UI's pace, also over a game that runs at 30. Queued work, Slynk, the
screen, autosave and the disk check therefore go on while they are open,
and `call-in-main-thread` from another thread returns.
The phone (`:nested`) keeps its connection, its sound and
its picture, which follows what changes; what it presses and types is
dropped while the window waits, and its status row says why. A closed
window ends a nested loop as it ends the frame loop.

**Audio thread.** A Lisp thread keeps the audio queue topped up. It reads
sound effect and music data and never calls user code (see "Audio model").

**Watchdog thread.** Watches for a main thread that has not finished a
frame for a while and interrupts it so the user can stop runaway code (see
"Interrupts and runaway code").

## Display

There are two layers, with different rules:

**The game layer** has the deliberate limits. It is what carts draw on and
what the API in "Runtime API" works with.

- **Game screen:** 128×128 pixels, 16 colours, one byte per pixel
  (`(simple-array (unsigned-byte 8) (16384))`), drawn in pure Lisp.
- **Game font:** a bitmap font in 4×6 pixel cells (32×21 characters on the
  game screen) for `text`, with Æ, Ø and Å. Glyphs are normally 3×5; letters
  with rings or diacritics may use the full cell. See item 006.

**The UI layer** has no such limits. The console, every editor, the restart
panel, the inspector, menus and tooltips draw here.

- **Resolution:** the window's own resolution, at any size, following the
  window as it is resized.
- **Text:** JetBrains Mono (regular and bold) drawn by raclette,
  antialiased, from an atlas each glyph is put in the first time it is used, so
  drawing a screen of code is one batch of small rectangles. It has clearly distinct
  parentheses, brackets and quotes, and covers æ, ø and å. The default size
  is chosen from the window height (about 45 lines of code on a 1080-pixel
  window); Ctrl-+ and Ctrl-- change it, and the choice is saved in
  `$XDG_CONFIG_HOME/clonsol/settings.lisp`. Other fonts can be configured.
- **Pixel canvases:** the game screen, the sprite sheet, the map and sprite
  previews are shown inside the UI as textures scaled with nearest-neighbour
  filtering, at integer zoom where they need to stay crisp. Each UI has one
  canvas of the sprite sheet (`sheet-canvas`; one with colour 0
  see-through, one without), which the sprite and map editors and every
  sprite picker draw from; it is converted and uploaded again only when
  the sheet is not what it was at the last upload, found by comparing it
  with a copy kept with the canvas (`canvas-kept`), so every way of
  writing the sheet (the tools, undo, a cart loaded, `sset` from a game, the
  console) is seen (item 148). The map editor draws its view as one copy
  from a canvas of the whole map, 1024 by 512 pixels for each UI
  (`map-canvas`): a tile is drawn into it again only when it or its sprite
  changed since the last draw, and only the rectangle around those is
  uploaded (`update-canvas-region`); the flag dots are drawn on top, for
  the tiles in view.
- **Theme:** text, syntax and highlights are in colours of the 16-colour
  palette, so the UI and the games look like one system. The surfaces are
  shades around the palette's night blue, which the palette has too few of
  to tell a panel, a button and the background from each other.
- **Redraw:** the UI redraws only when something changed (input, a new
  frame from the game running beside its code, cursor blink), not on every frame. An
  editor that plays asks for a redraw once a frame only when what it shows
  of the sound changed: the note playing in F5, the pattern or a channel's
  note in F6, the sixteenth in F7 (`editor-update`, item 144).

Details settled in item 034 (`src/ui-render.lisp`):
- A `ui` context holds the window it draws in (raclette's, on the desktop or
  in memory), its size in pixels, its clip, and the regular and bold fonts with
  the size of a cell: the width is six tenths of the font size, rounded, and the
  line 1.32 times it, rounded up, as they were with SDL2_ttf. Text is drawn a
  cell at a time, so a line of code keeps its columns at every size, and
  characters the font lacks are drawn as `?`. `ui-clear` begins a new picture;
  what is drawn after it is added on top until the picture is presented.
- Layout is in text cells: `ui-cell-width`, `ui-line-height`,
  `text-cell-position` and `pixel-text-cell` map between cells and pixels.
- The default font size is the window height / 45 / (4/3) pixels (18 on a
  1080-pixel window, 13 on 800), between 8 and 72. Ctrl-+ and Ctrl-- change
  it anywhere in the console; the choice is saved as `:font-size` in
  `$XDG_CONFIG_HOME/clonsol/settings.lisp` (`src/settings.lisp`) and then
  kept when the window is resized. The file is written once the key is let
  go (the `:settings` finish part) or on the way out, not at every repeat
  of a key held down (item 153).
- Theme roles (`*default-theme*`) map to palette colours, or to a shade written
  `(:rgb value)`. The palette's: `:panel` 1, `:text` 7, `:cursor` 10, `:accent`
  12, `:error` 8, `:warning` 9, `:ok` 11, `:string` 11, `:number` 14, `:keyword`
  13, `:definition` 12, and `:parens` (10 9 12 11 14 13) for rainbow
  parentheses. The shades: `:background` behind everything, `:well` where
  something is drawn or played, `:border`, `:control` and `:control-hot` for
  buttons, `:selection`, `:dim` and `:comment` for quieter text, and `:off` for
  what cannot be chosen now.
- **Two fonts.** Code, the console and lists of numbers are text in cells.
  Words on widgets, tabs, headings, the status row and tooltips are *labels*
  (`ui-label`, `label-pixels`, `fit-label`) in raclette's proportional font,
  with the cells' font for signs it lacks. A label's size is a whole number of
  pixels: there letters are sharpest, and in memory they are drawn several
  times faster. Layouts still count in cells: a label is narrower than the
  same words in cells, so what fits in cells fits.
- **Rounded corners are for small things** (`ui-round-rect`): buttons, tabs and
  swatches. Panels are square, and nothing has a shadow: in memory, as for the
  phone, a large rounded panel cost 40 ms and a shadow 250.
- Canvases are raclette images with nearest-neighbour scaling, drawn at
  an integer zoom (`fit-zoom`) or stretched.
- When no game runs, the frame loop draws the UI only when it is marked
  dirty (`request-redraw`, a resize, stopping a game); a running game is
  presented every frame. Esc stops a running game.
- Tests draw on a window in memory with `make-memory-ui`, and the phone's
  picture is such a window too; raclette draws both on the processor.
- Measured 2026-12-27 on the development machine (Intel UHD 620, Wayland, a
  1280×800 window), drawing a tab and presenting it: the console 0.2 ms, the map
  0.6 ms, a screen of code 0.7 ms, about as with SDL2. In memory, with the picture read
  back: from 3.5 to 8.5 ms, and the phone's from 9 to 16 ms. With the new look
  (2026-12-28), in memory: the sprite editor 11 ms at 1920×1080 and 6 at
  1280×800, the other tabs at most 14 and 7, and the phone's from 8 to 15 ms.

**Presentation.** The game framebuffer is converted from palette indices to
RGBA in Lisp and uploaded as an image. raclette draws with OpenGL 3.3, and
where there is none it draws on the processor and SDL shows the picture. On
non-NixOS hosts such as Fedora the dev shell and the executable's wrapper point
EGL at Mesa from nixpkgs (see "Platform findings"). A
running game is shown full-window at the
largest integer scale that fits, letterboxed.

**Default window:** 1280×800, resizable, fullscreen toggle with F11. The
window has no minimum size: every tab and the restart panel draw at any
size down to 1×1, showing what fits (sizes that would go negative are
clamped to zero), so shrinking the window never stops the UI drawing.

### Platform findings (item 003)

- The window, the events and the sound are raclette's (`src/own-loop.lisp` in
  its source): clonsol keeps its own frame loop, asks for events with
  `window-events`, draws with `with-drawing` and shows with `show-window`. Every
  such call is in a `critical-section`, so the interrupt handler never lands
  inside raclette, SDL or the graphics driver. raclette masks float traps
  around C itself.
- raclette opens SDL3 when the first window opens, not when the image starts:
  from `RACLETTE_SDL3`, else beside the executable, else by its soname.
- The window counts in pixels (`:in-pixels`), as clonsol's layout does.
- Renderer: OpenGL 3.3, then raclette's own; `CLONSOL_RENDERER=software`
  forces the latter.
- Audio: the default device opened at 22050 Hz, S16, mono, no callback, fed with
  `queue-samples`. SDL3 moves it to another device by itself when the user
  does. If it cannot be opened, clonsol runs without sound.
- `clonsol --selftest` opens the window, shows a test pattern with a line of
  UI text, plays a 440 Hz square wave for two seconds and prints the video
  driver, renderer, audio driver and font in use.
- Startup failures (item 056): an error while opening the window, renderer
  or UI font, for `--selftest` or the console, becomes a `startup-error`;
  `main` prints "clonsol kunne ikke starte: ..." on standard error and
  returns 1 (usage errors return 2). The executable's entry disables SBCL's
  debugger, so anything else unhandled ends the process instead of waiting
  for input. Nix check `startup-failure` runs `--selftest` with
  `SDL_VIDEODRIVER=bogus`.
- Verified 2026-11-22 headless with SDL's dummy drivers (video `dummy`,
  renderer `software`, audio `dummy` at 22050 Hz), in `nix flake check`
  (check `selftest`) and in the unit tests, which read the presented window
  back.
- Under Wayland a window needs EGL, and libglvnd from the store looks for EGL
  vendors only under `/run/opengl-driver`, which exists only on NixOS.
  `nix/gl-fallback.nix` sets
  `__EGL_VENDOR_LIBRARY_FILENAMES` to Mesa's vendor file from nixpkgs when
  `/run/opengl-driver` is missing and no vendor is set, and
  `SDL_VIDEO_FORCE_EGL`, since SDL uses GLX under X11 if it may; the dev shell and
  the wrapper of `bin/clonsol` both run it. It covers Intel and AMD GPUs;
  the proprietary NVIDIA driver still needs nixGL.
- Verified 2026-12-27 on the development machine (Fedora, Wayland, Intel
  UHD 620), from code: a window opens under Wayland and X11, is drawn with
  OpenGL, and follows a new size and fullscreen; the audio queue is played through
  PipeWire at its pace. Not yet tried since the change to raclette: use by hand,
  a controller, and a real desktop on Windows. X11 needs `XAUTHORITY` (GNOME sets it in the session).
- Resizing (item 047). The UI takes the window's size in pixels whenever it
  gets a resized or exposed event, and also on any
  frame where the window's size differs from the UI's, so a missed event
  cannot leave the drawing in the old size. Checked 2026-11-25 headless with
  the `dummy` and `offscreen` drivers: a new size from code and F11
  fullscreen deliver a resize event on the next poll, and the UI
  follows (test
  `the-ui-follows-the-window-size`). The UI pass of 2026-11-24 saw the
  drawing stay at 960 pixels after resizing from code, which these drivers
  do not reproduce. Not yet checked on the development machine: dragging,
  maximising and F11 under Wayland, in the console and each of F2-F6.
- AltGr (item 061). To see which modifiers a keyboard gives, press the keys
  in the console and evaluate `(clonsol::recent-keys)`: the last 16 keys
  that went down, each with its key and its modifiers (`:altgr` is SDL's MODE
  bit; Right Alt is shown as `:alt`). Not yet checked on the development machine:
  AltGr+2, AltGr+7 and AltGr+E under Wayland.
- Audio devices (item 067). SDL3 moves the sound when its device goes away;
  adding one when none is open opens it, checked headless with events
  posted to the window. Not yet checked on the development machine:
  unplugging and replugging headphones while music plays, a Bluetooth
  headset connecting, starting with no output device, and sleep and resume.
- Clipboard (item 081). `platform-clipboard-text` and
  `set-platform-clipboard-text` use raclette's `clipboard`; the editors and the
  console use `clipboard-text` and `set-clipboard-text`, which go through
  `*system-clipboard*` (a fake in tests) and fall back to clonsol's own
  `*clipboard*` without a window. Checked 2026-11-28 headless: SDL's dummy
  driver keeps a clipboard of its own, and UTF-8 text with æøå and newlines
  goes in and comes back unchanged. Not yet checked on the development
  machine: pasting into the console and the code editor text copied in
  Firefox (code from a web page and from the book's PDF) and in Emacs under
  Wayland, and pasting in those programs code copied with Ctrl-C in the code
  editor, also after clonsol's window has lost focus or closed.

### Palette

An original 16-colour palette, chosen to cover dark and light tones, skin,
foliage, sky and warm accents. Fixed since item 005 (`src/palette.lisp`);
colour 0 is the default transparent colour for sprites.

| # | Name | Hex | # | Name | Hex |
|---|---|---|---|---|---|
| 0 | black | `#000000` | 8 | red | `#e23c3c` |
| 1 | night | `#1d2240` | 9 | orange | `#f28a2e` |
| 2 | plum | `#6b2d5c` | 10 | yellow | `#f5d63d` |
| 3 | forest | `#1f6b3a` | 11 | green | `#5fcf4f` |
| 4 | bark | `#8a4b2a` | 12 | sky | `#3fa7e8` |
| 5 | slate | `#5a5f6e` | 13 | lavender | `#8f7ee0` |
| 6 | silver | `#b8bcc8` | 14 | pink | `#f08cb8` |
| 7 | white | `#f4f1e8` | 15 | peach | `#f5c9a0` |

## Runtime API

All in package `clonsol`. Coordinates are integers in screen pixels (other
reals are floored). Colours are palette indices 0–15. Drawing off-screen is
clipped silently and never signals.

### Cart callbacks

A cart may define, in its own package, any of:

| Function | Called |
|---|---|
| `(init)` | once when the cart starts or is reset |
| `(update)` | every frame, before `draw` |
| `(draw)` | every frame |

The runtime looks the symbols up by name in the cart package on every
call, so redefining a callback takes effect on the next frame. A missing
callback is skipped.

### Graphics

| Lambda list | Effect |
|---|---|
| `(cls &optional (color 0))` | clear the screen |
| `(pset x y &optional color)` | set a pixel |
| `(pget x y)` | colour of a pixel, 0 off-screen |
| `(line x0 y0 x1 y1 &optional color)` | line |
| `(rect x0 y0 x1 y1 &optional color)`, `(rectfill ...)` | rectangle outline, filled rectangle |
| `(circ x y r &optional color)`, `(circfill ...)` | circle outline, filled circle |
| `(color c)` | set the default draw colour |
| `(camera &optional (x 0) (y 0))` | offset all drawing |
| `(clip &optional x y w h)` | clip rectangle; no arguments resets |
| `(pal &optional from to)` | draw `from` as `to`; no arguments resets |
| `(palt &optional color (transparent t))` | set sprite transparency; no arguments resets to colour 0 |

Details settled in item 005: the default draw colour is 7 (white); colour
arguments wrap to 0–15; `pset`, `pget` and every shape are offset by the
camera, while `clip` is in screen pixels and ignores it; `cls` clears the
whole screen regardless of camera, clip and palette swaps; `camera` returns
the previous offset and `color` the previous colour. Shapes include both end
points or corners, in either order. Lines far off the screen are clipped
before they are drawn, so huge coordinates cost nothing; the clipping is
exact, before any clamping, so a line keeps its slope however large its
numbers (item 068). Other coordinates are clamped to ±2^24. A circle whose
bounding square misses the clip rectangle, or whose outline lies wholly
outside it, is skipped (a filled one around the whole clip rectangle fills
it); otherwise its radius is not limited, and a circle of radius 2^24 that
crosses the screen takes about 0.15 s. `(clip x)` without `y` is explained
like a call with the wrong number of arguments.

### Text

| Lambda list | Effect |
|---|---|
| `(text object x y &optional color width)` | draw `object` (printed with `princ`, without pretty printing, if not a string); newlines start a new line, and with `width` lines are wrapped at spaces to fit; returns the x after the text |
| `(text-width object)` | width in pixels of the widest line, including the gap after the last character |

The font is data in `src/font.lisp`: each glyph's rows as strings of `#` and
`.`, so it can be read and edited by eye. Characters advance 4 pixels and
lines 6. Uppercase letters, digits and punctuation are 3×5; lowercase
letters have a four-row x-height under a one-row ascender, and g, j, p, q, y
and the comma use the sixth row. Æ and æ are 4 wide; Ø and ø have a stroke
that reaches into the sixth row, and Å and å a ring above. Characters the font lacks are drawn as `?`.

### Sprites and map

The sprite sheet is 128×128 pixels: 256 sprites of 8×8. The map is 128×64
tiles, each a sprite number. Each sprite has 8 flags.

| Lambda list | Effect |
|---|---|
| `(spr n x y &key (w 1) (h 1) flip-x flip-y)` | draw sprite `n` (a block of `w`×`h` sprites) |
| `(sspr sx sy sw sh dx dy &key dw dh flip-x flip-y)` | draw a region of the sheet, stretched |
| `(sget x y)`, `(sset x y color)` | read, write a sheet pixel |
| `(fget n &optional flag)`, `(fset n flag-or-bits &optional value)` | read, write sprite flags |
| `(mget x y)`, `(mset x y n)` | read, write a map tile |
| `(tilemap &key (cx 0) (cy 0) (x 0) (y 0) (w 16) (h 16) layer)` | draw part of the map; `layer` draws only tiles whose flags match |

Details settled in item 009: sprites are numbered row by row (sprite `n`
starts at sheet pixel `(* 8 (mod n 16))`, `(* 8 (floor n 16))`); `spr` and
`sspr` skip transparent colours (`palt`) and draw through `pal`, the camera
and the clip; `sspr` stretches with nearest-neighbour sampling to any size,
visiting only the destination pixels inside the clip rectangle, and
`tilemap` visits only the tiles that can touch it (item 151: a blit clips
once, then copies each visible row from the sheet to the screen with
declared types; a stretch steps its source offset without dividing). `fget`
without a flag returns all eight flags as a byte, and `(fset n bits)` sets
them all. Tile 0 is the empty tile and is never drawn. With `layer`, a tile
is drawn only if its flags include every bit of `layer`. Reading outside
the sheet or the map gives 0, and writing there does nothing. Carts store
the sheet as 128 rows of 128 hex digits and the map as 64 rows of 256 hex
digits (two per tile).

### Input

Buttons are `:left :right :up :down :a :b`.

| Lambda list | Effect |
|---|---|
| `(btn button &optional (player 0))` | true while held |
| `(btnp button &optional (player 0))` | true on press, then repeating after a delay |
| `(mouse-x)`, `(mouse-y)`, `(mouse-button &optional (n 1))` | mouse in game-screen coordinates |
| `(mouse-buttonp &optional (n 1))` | true in the frame mouse button `n` is pressed |

Default keys: player 0 uses the arrow keys with Z and X; player 1 uses
E/S/D/F with Q and W (letters chosen to exist on a Norwegian layout).
Gamepads map through SDL's gamepad API: the d-pad gives the
directions, A and Y give `:a`, B and X give `:b`; the first two controllers
are players 0 and 1. A controller unplugged (or out of battery) is closed,
its buttons are released and its player slot is freed; the next controller
plugged in takes the first free slot, so a replugged pad is the same player
(item 060).

`btnp` is true on the frame a button goes down, then, while it is held,
after half a second and every 2/15 s (at 30 fps: frames 1, 16, 20, 24, ...).
A press and release between two frames still counts as one frame held.
Key repeat from the system never presses a button, and holding Esc, F11 or
Ctrl-R acts once (item 058); Ctrl-+ and Ctrl-- repeat.
A mouse button pressed and released between two frames, as a touchpad tap
sends it, still counts (item 059): the input model latches each press until
the next frame step, `mouse-button` is true for that frame and
`mouse-buttonp` is true in the frame of every press. The editors' shell
takes a click from that latch too.

The input model also keeps what last moved or pressed the pointer
(`pointer-kind`: `:mouse`, `:pen` or `:touch`; item 092). The platform
layer gives `:touch` for mouse events made from a touch screen, and the browser view (item 093) gives the pen or
finger it gets. With a pen or a finger the shell holds a press back until
it knows what it is: lifted at once it is a click, moved more than a third
of a line it presses where it began and drags, and held still for the
tooltip delay (half a second) it shows the tooltip of the widget under it
and does nothing else (where there is no tooltip, it presses then). A
finger does not hover, so a widget shows no tooltip just because a finger
was lifted over it; a pen hovering shows one as a mouse does. A running
game has no Esc for a pen or finger, so while one is in use the UI layer
draws a stop button ("■ Stopp") in the window's top left corner, over the
letterbox, and a press on it stops the game as Esc does.

The editors' shell gives an editor the middle and the right button only
if it asks for them (`editor-buttons`; the sprite editor takes the right
one, the map editor both, on their content areas): the press, drags and
release go through the same `editor-press`, `editor-drag` and
`editor-release` to the content area under the pointer, with
`*pointer-button*` saying which button (1, 2 or 3; items 138 and 139),
and are never held back as a pen's tap is. The phone's page sends the
button with a press ("down X Y KIND 3" for the right button or a pen's
barrel button, which browsers report as the right one). The wheel has a
sideways part as well (`mouse-wheel-x`, positive to the right): SDL's
sideways wheel and a touchpad give it, and on the phone a two-finger drag
sends both directions ("wheel N SIDEWAYS"), moving what is under the
fingers with them; editors get it through `editor-sideways-wheel`, which
gives it to the widget under the pointer (`widget-sideways-wheel`).

The input model (`input.lisp`) is pure Lisp. The platform layer turns the
window's events into calls on it, naming keys by keywords from their names in
the current layout (`:left`, `:z`, `:return`, `:f1`, `:ø`), so tests drive
it with synthetic events. Typed text comes from text input events,
already composed by the system, so dead keys and æ, ø, å work on a
Norwegian layout (verified 2026-11-24 in the console on the development
machine). The console and editors read key events with their
modifiers (`(:ctrl :s)` chords), typed text, and the mouse wheel.
Modifiers are `:shift :ctrl :alt :gui`, and `:altgr` for SDL's MODE bit,
which some layouts and drivers give for AltGr; Right Alt stays `:alt`, as it
is a real Alt on an English layout. The editors take a plain key as a
shortcut only with no modifier at all, so AltGr+7 (`{`) or AltGr+E (`€`)
types its character and triggers nothing, whichever of the two AltGr gives
(item 061).

### Sound and music

| Lambda list | Effect |
|---|---|
| `(sfx id &key channel loop)` | play sound effect `id` (an integer 0–63 or a name from `defsfx`) |
| `(sfx-stop &optional channel)` | stop one or all sound effect channels |
| `(music id &key (fade 0) (channels '(0 1 2 3)))` | play from pattern `id`, reserving `channels` |
| `(music-stop &key (fade 0))` | stop music, optionally fading out over `fade` milliseconds |
| `(defsfx name options &rest notes)`, `(defsong name options &rest patterns)` | music as Lisp data, see item 019 |
| `(sound name notes &key id speed loop wave volume effect)` | make the list NOTES the sound effect NAME; returns its id |
| `(song name patterns &key (loop t))` | make PATTERNS, lists of sound effect names per channel, the song NAME |
| `(transpose notes semitones)`, `(repeat-notes notes times)` | list helpers for melodies |
| `(sfx-code id)` | the `defsfx` form that makes a sound effect, as data |

Melodies are lists of note symbols (`c4`, `eb4`, `-` for a rest) or lists
`(c4 :wave :sine :volume 7 :effect :slide)`; `defsfx` and `defsong` take
their notes, patterns and options as written (not evaluated), `sound` and
`song` take computed lists, so `mapcar`, `reverse`, `append` and recursive
functions build music. Sound effects and songs defined by name keep their
ids when defined again and take the highest free ones the first time, so
the low numbers stay for the editors. `music` also takes a song's name,
or the name of a piece of sheet music (item 048).
API names are English, following the language policy. Sound effects and
patterns made by code are remembered: running a cart fills the banks from
its data files and then puts them back, and opening or resetting a cart
forgets them (item 030), so a cart can make its sounds at top level or in
`init`.

### Time

| Lambda list | Effect |
|---|---|
| `(frame-count)` | frames since the cart started |
| `(seconds)` | seconds since the cart started, as a float |

Mathematics comes from Common Lisp itself (`random`, `floor`, `sin`, ...).
clonsol adds nothing there; the book teaches those functions.

### Console commands

Ordinary functions in `clonsol`, callable from the REPL and from code:
`new-cart`, `load-cart`, `save-cart`, `run-cart`, `stop-cart`,
`reload-cart`, `reset-cart`, `list-carts`, `export-cart`, `import-cart`, and
for getting work back (item 070) `restore-autosave`, `list-backups`,
`restore-cart`, `delete-cart`, `rename-cart`. The first ones have a key or
menu entry as well: `load-cart` and `new-cart` through the list of games
(item 126), `save-cart` Ctrl-S, `run-cart` Ctrl-R, `stop-cart` Esc.
`run-cart` (Ctrl-R, ▶ Kjør) runs the code as it stands: when the cart's code,
as typed, is not what was last compiled and loaded (`cart-loaded-code`), it
is compiled and loaded first (`load-changed-code`), so an edit in the code
editor or a file changed on disk runs without Ctrl-Enter; code that did not
change is not compiled again. From Ctrl-R, code that cannot be read is told
in the console; another error while loading opens the restart panel, and
giving it up leaves the game stopped.
However a cart is opened (the console, the list of games, Slynk),
`open-cart` moves the console into its package (`console-follows-cart`,
item 168), so what is typed next is read in the game that is open. `(help)` prints a summary of the keys and
commands; `(help 'text)` (or `(help :text)`, `(help "text")`, looked up in
the current package, then `clonsol` and `clonsol-toolkit`) prints the
symbol's argument list and its description from item 040, or its
docstring for other symbols (item 069). A function object counts as its
name; a name without documentation gets "Mente du ...?" for documented names
one or two letters away, and anything that is not a name (a number, a list,
an empty string) a Norwegian explanation of how to call `help` (item 080).

`(watch form)` and `(unwatch [form])` (item 089, `src/watch.lisp`) keep a
list of forms whose values show below the game screen while the game
runs. The list belongs to the session: each form is kept as text and read
again in the cart's package whenever that package changes, so watches
survive `reset-cart` and opening another cart (a name that does not
exist there shows its error). After each frame of the game the first
eight forms are evaluated in the cart's package, each within 0.1 s
(`sb-ext:with-timeout`); each form is compiled once, when it is first
evaluated and again when it is read in a new package, and its line is
printed again only when the value is not a number, character or symbol
`eql` to the last (item 153); a form that signals, takes too long or cannot be
read shows a Norwegian note in its line and is not evaluated again until
it is watched again, and it never opens the restart panel. The strip is
drawn on the UI layer at the bottom of the window, and the game screen
is scaled to fit above it, so the game's pixels are unchanged. A click on
a watched value opens the inspector on it, which pauses the game.

## Cart format

A cart is a **directory** of readable Lisp files, so Emacs, git, spectacl
and clint work on it directly:

```
pong/
  cart.lisp     ; metadata
  main.lisp     ; code (one or more code files)
  sprites.lisp  ; sprite sheet and flags
  map.lisp      ; tile map
  sfx.lisp      ; sound effects
  music.lisp    ; patterns
  score.lisp    ; sheet music, only in carts that have some (item 048)
```

**Metadata** (`cart.lisp`) is one plist:

```lisp
(:format 1 :name "Pong" :author "..." :fps 30
 :code ("main.lisp"))
```

**Code files** are ordinary Lisp source, loaded in the order listed. Each
starts with `(in-package #:cart.pong)`, written by clonsol so Emacs/SLY
knows the package; the built-in editor hides that line and shows the
package in its status line instead.

**Data files** each hold one plist. Pixel and tile data are hex strings,
one string per row, so diffs stay readable:

```lisp
(:sprites (:rows ("00000000..." ...)   ; 128 rows of 128 hex digits
           :flags #(0 0 3 ...)))       ; 256 bytes
(:map (:rows ("0000..." ...)))         ; 64 rows of 256 hex digits (2 per tile)
(:sfx ((:id 0 :name jump :speed 8 :loop (0 0)
        :notes ((24 :square 5 :none) ...)) ...))
(:music ((:id 0 :channels (0 1 nil nil) :flags (:loop-start)) ...))
(:scores ((:name "stykke-1" :key 1 :time (3 4) :tempo 100 :loop nil
           :parts ((:instrument :flute :clef :treble :volume 5
                    :bars (((g4 4) (fs4 4) (- 4)) ...)) ...)
           :sfx (63 62) :patterns (62 2)) ...))
```

Data files are read with `*read-eval*` bound to nil, in a scratch package,
and validated: only lists, vectors, numbers, strings, keywords and plain
symbols are accepted. Code files are compiled and loaded as code.

**Compilation policy** for cart code: `(optimize (debug 3) (safety 3)
(speed 0))`, so errors are caught early, locals are visible in the restart
panel, and `step` works. The runtime is compiled with SBCL's default
policy, with type declarations in the drawing primitives and `speed 3` in
the synth's inner loops. A cart can lower its policy in its metadata.

**Storage.** Carts live under `$XDG_DATA_HOME/clonsol/carts/`
(`~/.local/share/clonsol/carts/`). Example carts are installed read-only in
the Nix store under `share/clonsol/carts/` and are opened as copies.

**Saving never loses work:**
- each file is written to a temporary file in the same directory, flushed
  and renamed over the old one; the directory is flushed once after the
  last file of a save, backup or autosave (item 153);
- a save or autosave writes the cart out as text once and writes only the
  files whose text changed: a save those that differ from what was last
  read or written, an autosave those that differ from the last autosave
  (the first autosave of an opened cart, or one into an empty autosave
  directory, writes them all, so the directory always holds the whole
  cart);
- before each save the previous version is copied to
  `$XDG_DATA_HOME/clonsol/backups/<cart>/<timestamp>/`, keeping the last 20,
  and of the older ones the newest of each of the last 24 hours and the
  last 30 days that have backups (item 070);
- a code file taken out of the cart or given a new name in the code editor
  (item 169) is deleted from the cart's directory by the next save, after
  that backup, which still has it: the files the cart last read or wrote
  that it no longer has (`removed-files`). An autosave deletes nothing;
- unsaved changes are autosaved every 60 seconds to the backups directory,
  and offered for recovery when the cart is next opened if they are newer
  than the saved cart;
- unsaved changes are also autosaved when another cart is opened
  (`load-cart`, `new-cart`) and when clonsol quits (the window is closed),
  without asking (item 053). A failing autosave is reported on standard
  error and never stops the switch or the quit;
- Ctrl-S saves in every tab (the console and all editors), handled once in
  `handle-global-key`; a notice at the bottom of the window says "Lagret
  <cart>." or, in Norwegian, why the save failed, until the next key.

**Sharing.** `export-cart` writes the directory as one `.cart` file (the
files concatenated with separator lines); `import-cart` reads it back into a
new directory.

**Details settled in item 054** (`src/files.lisp`, `src/cart.lisp`):
- `write-file-atomically` merges a relative path with
  `*default-pathname-defaults*` before anything else (it used to write the
  temporary file there but flush and rename it relative to the process's
  working directory), and deletes its temporary file when the write fails.
- Every write of a cart's files (save, backup, autosave, import, export)
  goes through `write-cart-file`, which turns a stream, file or system call
  error into a `cart-error` naming the file and saying why in Norwegian
  ("disken er full"). A save that fails part way leaves the changes pending,
  so the next save writes them.
- `export-cart` takes a name without a directory from the home directory,
  as its default `<cart>.cart` is, and refuses a path that does not end in
  `.cart` or that lies among the carts' own files (the carts or backups
  directory, or a directory with a `cart.lisp`).
- `sb-posix:syscall-error` and stream errors are explained from their error
  number (`*errno-reasons*` in `src/explain.lisp`): a full disk, no
  permission, a read-only disk, a directory, a missing file.

**Details settled in item 070** (`src/backups.lisp`, `src/cart.lisp`):
- `restore-autosave` opens the open cart as its autosave has it, as unsaved
  changes: the files on disk are unchanged until Ctrl-S, which backs them
  up as any save does. The changes in memory it replaces are not autosaved
  over the autosave first.
- Backups sort by time and then by their number within a second
  (`...T10-00-00-1` after `...T10-00-00`). `prune-backups` keeps the newest
  20, and the newest of each of the 24 latest hours and 30 latest days that
  have backups (`*hourly-backups-kept*`, `*daily-backups-kept*`), so at most
  74.
- `list-backups` names a cart's backups, newest first; `restore-cart`
  copies the newest (or a named) backup back, with the user's `files/`;
  a cart that exists is first copied, file by file as it is, into a new
  backup, so a restore can be undone, and an open cart is opened again.
- `delete-cart` closes the cart if it is open (autosaving it) and moves its
  whole directory into a new backup, so `restore-cart` brings it back.
  `rename-cart` saves an open cart first, writes the cart under the new name
  with each code file's `(in-package #:cart.<old>)` line changed, copies
  `files/`, and moves the old directory into the old name's backups.
- The example carts installed are noted in `examples.lisp` in the data
  directory. Every start installs the examples not noted yet, so examples
  missing on the first start, or new in an update, come later, and a
  deleted example does not come back. (An installation from before item
  070 has no such note, so its first start after the update installs the
  examples it lacks once.)

**Details settled in item 055** (`src/cart.lisp`):
- `load-code-file` takes `compile-file`'s values. `compile-file` handles a
  read error itself (an unclosed form, an unclosed string, a name in a
  package that does not exist) and returns no fasl; the `sb-c:compiler-error`
  it signals on the way is caught with `handler-bind`, and the line is taken
  from the input error, or from the reader's stream while it is still open.
  Without a fasl, a `cart-error` names the file and line and gives the
  reader error's Norwegian explanation ("Klarte ikke å lese main.lisp på
  linje 3. ..."), instead of passing nil to `load`. A fasl compiled with
  warnings is loaded as before.
- `import-cart` takes a name without a directory from the home directory,
  as `export-cart` does, and says in Norwegian what is wrong with the file:
  missing, a directory, not text (a decoding error), no separator lines,
  no `cart.lisp`, a file name a bundle may not write. A file whose name
  cannot be a cart name (`"My Game.cart"`) gets a hint that the second
  argument names the cart, with a suggested name (`my-game`).

**Details settled in item 008** (`src/cart.lisp`):
- Cart names are the letters a-z, æ, ø and å, digits and hyphens,
  starting with a letter (no other Unicode letters, item 080), and
  `list-carts` sorts them in Norwegian order (æ, ø, å after z); the package is `cart.<name>`, which uses
  `common-lisp`, `clonsol` and `clonsol-toolkit`.
- The cart in memory holds the code texts and its own copy of the sprite
  sheet, flags and map. Loading and running a cart copy that data into the
  arrays the game draws from, so what a running game changes with `mset`,
  `sset` or `fset` is neither kept for the next run nor saved. The editors
  show, edit and undo the cart's copy, and write each change to the game's
  arrays too, changed element by element, so the game keeps its own changes
  elsewhere; while a game is stopped mid-run they show the cart's data, not
  the game's changed copy (item 071).
- `save-cart` writes only the files whose text changed since they were last
  read or written, so a code file edited in Emacs is not overwritten unless
  it was also changed in clonsol (and then the backup keeps Emacs' version).
  `reload-cart` takes in code files that changed on disk but not in
  clonsol.
- Code is compiled with `compile-file` into `$XDG_CACHE_HOME/clonsol/fasl/`
  and loaded; unsaved code is compiled from a copy in
  `$XDG_CACHE_HOME/clonsol/unsaved/`. Compilation uses the policy above or
  the cart's `:optimize` metadata. All the code files are one compilation
  unit, so a call of a function defined in a later file is no warning, and
  what the compiler notes is said in Norwegian with each file's name
  (item 133; see "Console and streams").
- Data files are pretty-printed: hex rows one per line, flags sixteen to a
  line. Symbols in data files are read into the package
  `clonsol.cart-data`, so they never clash with code.
- Backups are named by the time of the save. The autosave goes to
  `backups/<cart>/autosave/`; when a cart is loaded and its autosave is
  newer and different, the console says so, and `(restore-autosave)`
  brings it back (item 070).
- A `.cart` bundle starts with `;;; clonsol cart <name>, format 1` and puts
  `;;; ---- <file> ----` before each file. Bundled file names may not
  contain directories.
- Example carts are found in `$CLONSOL_EXAMPLES_DIR` (set by the Nix
  wrapper to `share/clonsol/carts`), or in `carts/` in the source tree
  (`carts-en/` in English; see "Language policy" for the English carts).
  The examples are `hei`, `figur`, `pong`, `plattform`, `romskyting`,
  `musikkboks`, `arkade` (music made in the sound effect and music editors)
  and `notestykker` (music written as sheet music; item 049), and the tutorial `fang-1` to `fang-5`, which builds a catch
  game step by step, each step using only the book's chapters before it
  (item 030); `carts/LESMEG.org` lists the chapters each one uses, and every
  one is run headless for 400 frames with buttons pressed in
  `tests/examples.lisp`, where `fang-5` is also played through.
- `reveild` (item 123) is the one large example: a story platformer in four
  areas of one map, with its code in nine files. It shows the conventions a
  bigger cart can follow. Entities are marker tiles: sprites without flag 7
  are not drawn by `tilemap :layer 128` and name what stands there, so the
  map editor places everything. Sprite flags 0-5 are solid, one-way,
  dangerous, slippery, breakable and crumbling. The files talk through a
  list of messages that `update` handles, so each is compiled without
  forward references. Music is lists of notes in `musikk.lisp`, cut into
  32-step sound effects that are shared when equal (61 of the 64). The
  game uses integers only, with its own generator and sine table, so it
  plays the same in SBCL and ECL. `tests/examples.lisp` plays it from the
  title to the last page with recorded keys
  (`tests/golden/reveild-keys.lisp`). It is drawn to be cheap in the
  browser (see "Games in a browser"): rock with nothing open above it has
  no flag 7 and is filled with one rectangle per run of tiles, found once
  per area; gradients and the cave's darkness are lines on every other
  row; the northern lights are computed one curtain a frame into tables.
- Console commands also include `reload-cart`. User-facing errors from the
  commands are `cart-error` conditions with Norwegian messages.

**Lifecycle.** *Load* reads the cart, creates its package and loads its code.
*Run* calls `init`, then `update` and `draw` every frame. *Stop* returns to
the editors with all state intact. *Reload* re-evaluates the code without
resetting state (`defvar` keeps values). *Reset* deletes the cart package,
loads the cart afresh and runs it.

## Console and streams

The console is a REPL drawn on the UI layer: scrollback, a prompt with
the current package, history, multi-line input (Enter evaluates only once
the parentheses balance), paren matching and rainbow parentheses. It is
drawn in any rectangle (`draw-console`): in a panel that fills its tab, and
under the game beside the code. The input has a lighter ground than what is
above it, so it is seen where to type, and the cursor shows only while the
console has the keys.

While evaluating in the console, and while a cart runs:

- `*standard-output*` and `*trace-output*` are Gray streams that write to the
  console, so `print`, `format t` and `trace` output appear there;
- `*standard-input*` is a Gray stream that reads lines typed into the
  console, so `read`, `read-line` and `y-or-n-p` work as chapter 9 of the
  book expects. A read waits in a nested input loop on the main thread that
  keeps drawing the console and handling events.

Values print with `*print-length*` 50, `*print-level*` 10 and
`*print-circle*` t, so circular and huge structures never hang the console.

Relative file names (`with-open-file`, `open`, `load`, `compile-file`,
`directory`) lead to the user's directory (`user-directory`, item 041):
`files/` in the open cart's directory, or `files/` in the data directory
when no cart is open. The directory is made when a cart is opened (or the
first time it is needed) and remembered with the cart, so binding it costs
a game's frames no file system calls (item 153). Since item 054 it is never the cart's directory
itself, so the book's `with-open-file` on a name such as `"map.lisp"` cannot
replace one of the cart's own files and break the next `load-cart`. (Of the
options, this is the one a beginner following the book never notices: refusing
or warning on the cart's file names would stop the book's exercise, and
rewriting the cart's files on save would not help the load that comes
first.) `*default-pathname-defaults*` is bound to it with the console's
streams, so this holds in the console, for Ctrl-Enter in the code editor
and while a cart runs. Only the cart's own files are saved, backed up and
exported; a data file next to them is not.

Details settled in item 010 (`src/scrollback.lisp`, `src/console.lisp`, `src/streams.lisp`):
- The console is the screen shown whenever no game runs. Its package is
  `clonsol-user` (using `common-lisp`, `clonsol` and `clonsol-toolkit`)
  until a cart is opened from it, then the cart's package; `in-package`
  works too. The prompt is the package name in lowercase, `cart.pong> `.
- Enter evaluates when the input holds whole forms (parentheses balanced,
  no open string; comments and character literals are understood),
  otherwise it starts a new line indented two spaces per open parenthesis.
  Several forms on one line are evaluated in turn. Up and Down move between
  the input's lines; Up on its first line and Down on its last step through
  the history, forms of several lines included (going back, the cursor ends
  the entry's first line, so Up steps on), and Down past the newest entry
  gives back what was being typed;
  Left, Right, Home, End, Backspace and Delete edit; Page Up, Page Down and
  the mouse wheel scroll.
- Typed text and keys arrive in one event queue in the order they happened.
- Input shows rainbow parentheses, strings and comments in their colours,
  and the parenthesis matching the one at the cursor is highlighted.
  Each value is printed on its own line in the accent colour; `*`, `**`,
  `***`, `+`, `/` and friends are set as in any REPL; `(values)` prints
  "; ingen verdier".
- Output goes to the scrollback (5000 lines; when it is full the oldest
  tenth is dropped at once, so adding a line never moves them all).
  `*print-right-margin*` is the console's width, so the pretty printer
  breaks long values to fit. A line holds at most 4000 characters
  (`*longest-line*`); output without a newline goes on a new line after
  that. The unfinished line grows an adjustable string per coloured run,
  so writing a character at a time costs no more as the line grows
  (item 147).
- Output lines and the hint line wrap at spaces (`word-wrap-runs`, item
  045): a wrapped line never begins with a space, the first keeps its
  indentation, and only a word longer than a line is broken inside it.
  Coloured runs keep their colours across a break. Cons-cell diagrams are
  never wrapped. The input wraps at exactly the console's width, like a
  terminal (`wrap-runs`), because the cursor maps a text position to a
  screen row and column that way. Drawing wraps the scrollback from its
  newest line back only until the screen's rows and the scroll are filled
  (`console-view`), so a long scrollback costs nothing until one scrolls
  back through it (item 147).
- `read`, `read-line` and `y-or-n-p` wait in a nested input loop that keeps
  drawing the console; the typed line continues the line it was asked on.
  A running game that reads shows the console tab in place of the game
  screen until Enter, then goes on; the wait is not reported as a slow
  callback. Esc opens the restart panel with a `user-interrupt` (where
  `:read`) explained as waiting for a line: «Fortsett å kjøre» goes on
  waiting, «Stopp spillet» stops (item 079).
  A cart's callbacks also run with the console's streams, INIT included
  however the cart was started (Ctrl-R, the Run button or the console;
  item 057).
- Esc stops a running game, and its sound effects and music, and shows the
  console; Esc in the console goes back to the stopped game where it was
  (without `init`; its sounds do not come back). Ctrl-R runs the open cart
  from the start, from silence, its changed code loaded first (see "Console
  commands"). Opening another cart (`load-cart`,
  `new-cart`), `reset-cart` and closing a cart forget the stopped game, so
  Esc never runs one cart's code on another's data, nor a deleted package
  (item 072).
- Errors open the restart panel (see "Error model"). What the compiler
  says about new code is gathered and said after the values, one Norwegian
  line in the warning colour per note (`call-noting-compiler`,
  `say-compiler-notes` in `src/explain.lisp`; item 133): "draw kaller foo,
  som ikke er definert ennå." for a call of a function not defined yet
  (with "Mente du …?" from `similar-names` when a name is close), the same
  with "bruker variabelen" for a variable, and for any other warning a
  Norwegian line naming the definition and SBCL's own text dim under it.
  Defining a function, macro or variable of the open cart's package or of
  `clonsol-user` again says nothing (SBCL's `redefinition-warning` is
  muffled); redefining a name of any other package still warns. Warnings
  signalled by running code (`warn`) are not the compiler's and print as
  before. The code editor's Ctrl-Enter and Ctrl-Shift-Enter do the same,
  and loading a cart (`load-cart-code`) says the notes with the file's
  name ("I main.lisp: ...").
- Under the input, a dim hint line shows the lambda list and the first line
  of the documentation of the function or macro whose form the cursor is in
  (item 014); for clonsol's own functions, their Norwegian description
  (item 040).
- Tab (or Ctrl-Space, as in the code editor) completes the symbol before
  the cursor from the functions, macros and variables the console's package
  can see (`completions`, `common-prefix`): it fills in the part every match
  shares, and when several match, lists up to twelve on the hint line until
  the input changes. With no match the input is left alone and the hint
  line says so; inside a string nothing is completed (item 069). Under the
  restart panel Tab still goes back to the panel, so Ctrl-Space completes
  there.
- Ctrl-V pastes the system clipboard's text into the input at the cursor,
  with tabs as spaces and Windows line ends as newlines, and nothing closing
  itself; Ctrl-L empties the scrollback and keeps the input (item 081).
- `describe`, `apropos`, `trace` and `untrace` write to the console like any
  output; SBCL indents traced calls by depth. `inspect` opens the inspector
  (`src/inspector.lisp`, through SBCL's `sb-impl::*inspect-fun*`), which
  shows the value, a line about it and its parts, numbered: a cons has its
  `car` and `cdr` (so a list is walked cons by cons), a symbol its name,
  package, value, function and property list, a hash table its entries,
  a vector its elements, and (item 085) every other value a Norwegian
  view: a structure's or a CLOS object's slots by name (an unbound slot is
  "(ingen verdi)", shown but not entered), an array of more than one
  dimension its cells as `[i,j]`, a function its name and argument list
  and, for a closure, the values it closed over (unwrapped from SBCL's
  value cells), and numbers and characters a line saying what they are.
  Anything else gets "En verdi av typen …" with the parts SBCL's own
  inspector finds. Parts that are only a text (`inspector-note`) cannot be
  entered. A list opens cons by cons, as the book walks it; e switches
  a proper list to its elements, numbered from 0 like `nth`, and back
  (item 086), and the choice holds while the inspector is open. Dotted and
  circular lists always show their conses. A string's parts are its characters. Parts
  come 500 at a time (item 088): a line under them says how many more
  there are, and PageDown and PageUp show the next and previous 500; the
  value at the top wraps over up to three lines, ending with "…". The
  other lines that are text, not parts (the heading, the line about the
  value, the notes on what is before and after, a message, the typing
  line and the help), wrap at the panel's width, at spaces; a part keeps
  its one row, cut at the edge, so a click finds it by its row. The
  inspector can change what it shows (item 087): s on a part that has a
  place (a slot, a `car` or `cdr`, a vector, array or list element, a hash
  table entry, a symbol's value or property list) reads a form in a line
  at the bottom and stores its value there; other parts say they cannot
  be changed. x reads a form and evaluates it with `*inspected*` (toolkit)
  bound to the value shown, and i opens its value. Forms are read in the
  console's package and evaluated in the restart panel's selected call
  when the inspector was opened from the panel; an error opens a nested
  panel, and aborting it returns to the inspector. Esc while typing stops
  typing. `*inspected*` is also set as the inspector moves, and keeps the
  last value after it closes. The arrows and Enter (or a digit or
  a click) go into a part, Backspace or Left goes back, Esc closes. Without
  a window it prints the same as text.

### The book's toolkit

The book's appendix with the toolkit's code is not part of the Norwegian
text, so SDRAW, SDRAW-LOOP, SCRAWL and DTRACE are written anew to give the
output the book shows; PPMX is the book's own definition from chapter 14,
with its headings from the message table. All are exported from
`clonsol-toolkit`, which the console and every cart package use, so they
work without loading anything (item 028, `src/toolkit/`).

- **SDRAW** lays a structure out on a grid of characters exactly as the
  book prints it: each cons cell is `[*|*]`, its cdr goes right with an
  arrow, its car three rows down, and a cell moves right until its car's
  rows keep three columns from everything already drawn there. Outside the
  console it prints the grid as text. In the console the grid's lines go
  into the scrollback as runs that say which part each character is (cell,
  arrow, bar, arrow head, atom); they are not wrapped, and they are drawn as
  boxes with a dot in each half, arrows from the dots, and the atoms as
  text, so the console shows the book's figure, and the text of the lines is
  still the book's characters. A structure wider than the window, or with
  more than 200 cells (a circular list), ends in `etc.`; a tall one
  scrolls with the console. SDRAW-LOOP is a REPL with the prompt `S>` that
  draws every result until `(avbryt)`; SCRAWL walks a structure with A
  (car), D (cdr), B (back), S (start) and Q (quit).
- **DTRACE** and **DUNTRACE** are macros like TRACE. A traced function shows
  `----Enter NAME`, a line `| PARAMETER = value` for each parameter given a
  value (from the function's lambda list, so `&optional`, `&rest` and `&key`
  work), and `\--NAME returnerte value`, with `| ` for every traced call
  under way. A return line longer than 52 characters puts the value on the
  next line, under the bars, or seven spaces in at the outermost call, as in
  the book. Functions are wrapped with SBCL's encapsulation, which survives
  redefinition; macros get a wrapping macro function that shows
  `----Enter NAME-makro`, `| Form = ...` and `\--NAME utvidet til ...`.
  SBCL calls most built-in functions directly from compiled code, so the
  predicates the book traces (`oddp`, `evenp`, `zerop`, `plusp`, `minusp`,
  `numberp`, `integerp`, `symbolp`, `stringp`, `listp`, `consp`) are
  proclaimed not inline when clonsol loads, which changes only code compiled
  later, the user's. `oddp` and `evenp` show their parameter as `NUMBER`, as
  in the book (SBCL calls it `INTEGER`). While DTRACE prints, traced
  functions it calls itself are not traced.
- **PPMX** prints `Makroekspansjon:`, or `Første trinn av ekspansjon:` and
  `Sluttekspansjon:` when the first expansion expands further. Expansions of
  built-in macros such as `incf` and `dotimes` are SBCL's, as the book says
  they depend on the implementation.

Item 029 made every chapter's "Lisp Toolkit" section work in the console;
`backlog/book-toolkit-checklist.org` maps each section to what serves it,
its tests, and how clonsol's output differs from the book's.

- **ED** (`src/toolkit/ed.lisp`) is an entry in `sb-ext:*ed-functions*`:
  `(ed)` shows the code editor, `(ed "main.lisp")` one of the cart's code
  files, and `(ed 'name)` the name's `defun` (or other definition) in the
  cart's code. The console remembers the text of every `defun`, `defmacro`,
  `defvar` and `defparameter` typed in it, so `(ed 'name)` for a function
  defined there adds that text to the end of the buffer being edited.
- **STEP** (`src/toolkit/step.lisp`) sets `sb-ext:*stepper-hook*`. SBCL
  signals a condition before each function call in code compiled with
  `debug 3` (cart and console code is) and when it returns; the hook prints
  the call with ` : ` one space further in per call and reads a command
  from `*query-io*` (the console): n or Enter steps into the call, s takes it
  in one step, u steps out, f finishes without stopping, q aborts, ? lists
  them. Returned values print at the call's depth.
- **The debugger.** Each backtrace frame keeps SBCL's frame (dissect's stack
  lines up with SBCL's from the bottom). While a panel is open the console
  evaluates in the selected call, or, with none selected, in the innermost
  call of the user's own code (not Common Lisp, SBCL or clonsol), with
  `sb-di:eval-in-frame`, so the book's `n` and `price` work, and
  `(return-from-frame value)` (toolkit) returns a value from that call with
  `sb-debug:unwind-to-frame-and-call`, as the book's `return 10`.
  `(restart-frame)` (toolkit), or r in the panel, runs that call again
  (item 082): it unwinds to the call and calls the function's current
  definition (so a fix made while the panel is open is used) with the
  arguments SBCL reports for the frame (`sb-debug::frame-call`, as Slynk's
  restart frame does; a parameter the function changed with `setf` is
  passed as changed), and what it returns goes to the caller. Only calls of
  the user's own functions can be run again (not clonsol's, SBCL's or
  Common Lisp's), and only when SBCL can unwind to them and still knows
  their arguments, which on SBCL 2.6 is any code compiled with `debug` 1 or
  more; otherwise the panel shows why in a line under the error and stays
  open.
- **DRIBBLE** (`src/toolkit/dribble.lisp`) is wrapped: in the console it
  records every scrollback line from the next evaluation on to a file in
  the user's directory (`files/` in the open cart's directory, or in the data directory), with
  a Norwegian header, until `(dribble)`; elsewhere it is SBCL's.
- **GC** (toolkit) collects garbage and says how many bytes were freed, for
  chapter 13; DOCUMENTATION, APROPOS, DESCRIBE, TIME and ROOM are Common
  Lisp's own and write to the console.

## Error model

**One debugger hook.** On the main thread, clonsol binds
`sb-ext:*invoke-debugger-hook*` to its own function. It is consulted for
every call to `invoke-debugger`, including unhandled errors and `break`
(which binds `*debugger-hook*` to nil but leaves the SBCL hook in place).
User code can still handle its own conditions with `handler-case`.

**Restarts.** Around each cart callback and each evaluation, clonsol
establishes:

| Restart | Norwegian label | Effect |
|---|---|---|
| `retry` | Prøv igjen | run the callback or form again |
| `skip-frame` | Hopp over bildet | skip the rest of this frame (callbacks only) |
| `stop-cart` | Stopp spillet | stop the cart, return to the editors |
| `abort` | Avbryt | abandon the evaluation, back to the console |
| `restart-game` | Start spillet helt på nytt | `reset-cart`, offered only with a cart open and only for a changed `defstruct` (item 083) |

plus whatever restarts the condition already offers (`continue`,
`use-value`, `store-value`, ...).

**The restart panel.** The hook does not unwind. It runs a nested frame loop
*inside* the dynamic extent of the error, like SLY's debugger, so all
restarts are live and frame locals can be inspected. The panel shows:

1. a Norwegian explanation, when one exists (item 013);
2. the original condition text;
3. the restarts, numbered, selectable by key or mouse;
4. the top frames of the backtrace (via `dissect`), each expandable to its
   locals and inspectable, and each with a link to its source in the code
   editor.

While the panel is open the editors and the console still work, so the
user can fix the function and then choose *Prøv igjen*. Evaluations from
the panel run at a nested level (shown as `[1]` in the prompt); an error
there opens a level-2 panel. Beyond level 8, or if the panel's own code
fails, a minimal text panel is shown instead. Opening the panel pauses all
sound; choosing a restart resumes it.

**Details settled in item 011** (`src/debugger.lisp`, `src/panel.lisp`):
- Cart callbacks and console evaluations run inside `with-debugger`, which
  binds the hook and a `handler-bind` that calls `invoke-debugger` on any
  error the user's own code does not handle, so no handler further out
  (Slynk, a test framework) sees it first. Slynk binds its own hook while
  it serves a request, so errors in forms sent from Emacs or spectacl still
  go to SLY.
- The panel lists the restarts up to clonsol's own `stop-cart` (callbacks)
  or `abort` (console); restarts beyond those belong to whatever started
  clonsol and are not shown. For console forms `retry` evaluates the form
  again and `abort` gives up the rest of the input.
- Item 132: clonsol's own restarts come first, in a fixed order (`retry`,
  the watchdog's or a typed line's `continue`, `skip-frame`,
  `restart-game`, `stop-cart`, `abort`; `*own-restart-order*`), so
  "Prøv igjen" is choice 1 and selected wherever it is offered. The
  condition's own restarts follow, innermost first, under "Flere valg:",
  with Norwegian labels for the ones SBCL offers often (`*restart-labels*`:
  calling an undefined function again, calling another, using or storing a
  value, returning values). SBCL names some of its retries `continue`, so
  clonsol's `continue` is told apart by its report. A restart that needs a
  value (`use-value`, `store-value`, `return-value`) asks for it in
  Norwegian in the panel's note and the console; the line typed there is
  read in the cart's package and evaluated, and Esc goes back to the
  choices (`*escape-ends-read*`).
- Item 132: the call stack shows the calls of the user's own functions and
  the call that failed (the one the user's innermost call made, or the
  innermost of all); the other calls, clonsol's and SBCL's, are folded into
  a last line, "… og N kall til i clonsol og Lisp selv", which Enter or a
  click opens and closes. Up to 40 calls are kept. Names of the user's
  package are printed as the user wrote them, in lowercase without the package,
  in the calls, their arguments, the explanation and the condition's text
  (SBCL's reports name some symbols with their package whatever the
  current package is, so that prefix is taken out of the text); other
  packages keep theirs. SBCL's stand-in for a call of an undefined
  function is shown as the call the user wrote, `(foo 3)`. g and r act on the
  innermost of the user's calls when no call is selected.
- Item 131: the explanation, the condition's text, the panel's note and the
  key help are wrapped at word boundaries (`word-breaks`) to the window's
  width; restarts and calls stay one row each, cut at the edge. The key
  help is the panel's last rows, and the panel's share of the window
  counts the wrapped rows.
- The panel takes the top of the window and the console stays below it.
  Digits choose a restart, the arrows move, Enter chooses a restart or
  opens a frame's locals (and, on a local, opens the inspector on its
  value: item 084), r runs the selected call again (item 082), Esc
  stops the cart (or aborts), Tab moves the
  keyboard to the tab below (the console or an editor; item 189) and, in
  the console, back; clicking a restart chooses it. The
  panel's loop runs the same frame start and finish as the frame loop
  (item 037): Slynk, queued work, autosave and the check for code changed
  on disk all go on while the panel is open. Each frame shows up to twelve
  locals.
- Item 084: an open frame's locals are items of their own after the frame
  (`panel-item-list`: `(:restart i)`, `(:frame i)`, `(:local i j)`), so the
  arrows reach them; Enter or a click opens the inspector on the value
  (`inspect-value`, as `inspect` does), and closing it returns to the panel
  with the local still selected; selecting a local selects its frame for
  the console. The locals are read from SBCL's frame (`sbcl-frame-locals`),
  so a variable whose value is gone at that point shows "(ikke
  tilgjengelig)" and says so on Enter, and the compiler's own (uninterned)
  variables are left out; without SBCL's frame dissect's locals are used.
  More locals than shown end with "… og n til". The panel scrolls so the
  selected item shows, and its help line is always its last row.
- Item 189: below the panel is the current tab as the shell shows it,
  without the tab bar (`draw-tab`, which `draw-shell` and
  `draw-panel-screen` share): its content, its status row with the
  notices, and the key help and the list of games over it. The panel's
  loop keeps that tab up as the shell does (`handle-panel-input`): it is
  laid out where it is drawn (`layout-tab` from `panel-bottom`, also after
  the phone's seat laid it out for itself), its editor is updated every
  frame (`editor-update`), so the code follows its cursor and `g` shows
  the line it went to, and it gets the pointer (`panel-mouse`): a press
  below the panel moves the keyboard there and is the tab's, with the
  drags and the release that follow, a press on the panel is the panel's
  (anywhere on it gives it the keyboard), and with no button down the
  wheel and the hover go to the tab (`shell-mouse` without the bar). A
  press the panel took is noted in the seat (`mouse-taken-elsewhere`), so
  a click that chooses a restart is not a press in the shell once the
  panel has gone. The drawn pointer and tooltips show as in the shell.
  F1 to F7 show their tab below from the panel too, and move the keyboard
  there: F1 is the console at the break point, which evaluates in the
  selected call (`eval-in-selected-frame`), so a local's name gives its
  value. With the keyboard below, Esc first closes what is open there
  (`shell-escape`: a search, the key help, what an evaluation wrote) and
  only then goes back to the panel; Esc held down counts once, so its
  repeats do not go on to stop the game; Ctrl-S saves. The help rows say
  what the keyboard is in: the panel, the console, the code or another
  editor (`panel-help-key`). `g` on a call whose code has no file (it was
  evaluated from the editor or the console since the cart was loaded)
  shows where its function is defined in the cart's code
  (`show-definition`), and says so when the cart's code has neither.
- Beyond level 8, or if the panel itself fails, the error is printed in the
  console and the cart is stopped (or the evaluation aborted). The same text
  is used without a window. It never fails itself (item 056): a condition
  whose report, or an argument whose `print-object`, signals an error is
  shown by its type, and the explanation is given the backtrace like the
  panel's.
- Pausing sound waits for the audio thread (item 017) and jumping to source
  for the code editor (item 024).

**Explanations** (item 013, `src/explain.lisp`). `*explainers*` maps
condition types, most specific first, to functions that fill in a text
from the message table: undefined functions and unbound variables (with
"Mente du ...?" for names one or two letters away), wrong argument counts
(with the function's lambda list), type errors (the expected type in words;
a separate text for lists and for symbols used as numbers), division by
zero, reader errors, stack and heap exhaustion, and interrupted code.
Item 042 adds two the book leads to: file errors (the file named, and that
a name without a directory uses the user's directory, since the book's
`/usr/dst/` paths do not exist) and package lock violations (the book's own
`nth` in chapter 6: the name belongs to Common Lisp, use another such as
`min-nth`, and do not choose SBCL's restarts that ignore or unlock the
lock, which would change Common Lisp for all of clonsol). Items 054 and
055 add errors from the operating system (a full disk, no permission and
the like, from the error number), a file that is not text, and a name read
in a package that does not exist (`nope:ting`). Item 080 adds index errors
(the index must be 0 to n-1 and there are n elements, for `aref`, `elt`,
`char` and the like, and for `subseq` bounds), `parse-integer` errors,
integer types in words (`unsigned-byte` is "et heltall som ikke er
negativt", `(integer 0 9)` "et heltall fra 0 til 9"), and end of file:
inside a form (the reader was in a list or string) it is the parenthesis
text, between forms or lines that there was nothing more to read and
`(read-line s nil)` gives NIL at the end. Wrong arguments to the runtime
API (`btn` with an unknown button or player, a note, waveform or note
effect that does not exist) are errors with Norwegian text from the
message table that list the valid names; `h4` gets a hint that H is
written `b`. Item 083 adds a changed `defstruct` (book chapter 12): SBCL's error
for a structure given other slots (a `simple-error` recognised by its
format arguments, the type `struct-redefinition`), whose restarts
`continue` and `recklessly-continue` get Norwegian labels in the panel
(`*restart-labels*`, the second marked "ikke velg denne"), and
`sb-kernel:layout-invalid`, a value made with the old definition, naming
the variable that holds it (a local of the user's own code, or a global
of the cart's package, holding it or a list with it). Without a cart the
advice is to use the new definition and make new values; with a cart
open both errors offer `restart-game` and recommend it, because SBCL does
not mark old values when a cart's file is compiled again: checked on
SBCL 2.6.9, an accessor of the new slot then reads whatever lies after
the old value. `defclass` needs nothing: existing instances are updated.
The
explanation is shown above the original condition text; other conditions
show only the original text. The wording is not yet checked against the
book translation.

**Sending errors to SLY.** A toggle (menu entry, and the variable
`clonsol:*errors-to-sly*`) makes the hook decline when a Slynk connection
exists, so the error reaches SLY's debugger in Emacs. While SLY's debugger
holds the main thread, the console window is frozen; that is expected in
this mode.

### Interrupts and runaway code

The window's events are only read on the main thread, so a main thread stuck in an
infinite loop cannot see the Esc key by itself. Instead:

- the **watchdog thread** notices when the main thread has spent more than
  one second without finishing a frame or an evaluation, and from then on
  calls `sb-thread:interrupt-thread` on the main thread every 250 ms;
- the interrupt function, now running on the main thread, reads the window's events,
  draws a small "Arbeider … trykk Esc for å stoppe" overlay, and if Esc was
  pressed signals a `user-interrupt` condition, which opens the restart
  panel at the point where the code was running;
- a flag set around every call to raclette makes the interrupt function return
  immediately if the main thread was interrupted inside it.

**Safe points and critical sections** (item 038). When the main thread is
stuck, the watchdog first sets `*stop-requested*`; the runtime API that
games call all the time (drawing through the camera, `cls`, `btn`, `btnp`,
`sget`/`sset`, `mget`/`mset`, `sfx`, `music`) checks it at `safe-point` and
looks for Esc there, so a busy game loop is stopped in a known place. Only
when no safe point was reached by the next watchdog tick does it use
`interrupt-thread`. That interrupt does nothing inside a `critical-section`:
calls to raclette, the input model and the frame's event step, the work queue's
lock, the audio mailbox, console output and drawing the screen. Looking for
Esc takes the Esc events out and leaves the other keys queued. The
interrupt function enables interrupts again before opening the panel, so
runaway code typed at that panel can be stopped too. `user-interrupt`
records `:safe-point` or `:interrupt` as where it stopped. User code called
from inside a critical section (a `print-object` method while the inspector
draws) cannot be interrupted.

**Stack exhaustion** (recursion without a base case, book chapter 8) is
handled differently: the handler records the condition and the top frames,
then unwinds to the nearest `retry` restart established by clonsol before
showing the panel, because SBCL needs the stack unwound to reset its guard
page. Only clonsol's restarts are offered for this condition. **Heap
exhaustion** is handled the same way as far as SBCL allows.

Esc is the single escape key: in a running game it returns to the editors,
and in stuck code it interrupts. In the console and the editors it first
closes what is open in the current tab (item 128): the key help, then the
editor's own (`editor-cancel`: the code editor's search, a piece's name
being typed in the sheet music editor, a selection in the sprite, map and
sheet music editors). Only an Esc nothing used goes back to the stopped
game. The restart panel and the inspector use Esc to close or stop, as
before; its key repeat is still ignored (item 058).

Details settled in item 012:
- The main thread "beats" each frame and in each nested loop (the restart
  panel, a read from the console); the watchdog interrupts it after one
  second without a beat. The interrupt does nothing inside raclette or outside
  clonsol's debugger (so a long request from Emacs is left alone, where
  SLY has its own interrupt). The `user-interrupt` panel adds "Fortsett å
  kjøre", which carries on where the code was.
- Stack and heap exhaustion are `storage-condition`s: `call-with-debugger`
  unwinds to itself, inside clonsol's restarts, and opens the panel there,
  so the backtrace shows where the callback or form was called rather than
  the thousands of recursive frames. Console forms are compiled with the
  cart policy (`debug 3`), which keeps SBCL from turning a recursive call
  in tail position into an endless loop, so the book's
  `(defun f (n) (f n))` exhausts the stack as chapter 8 describes.
- A callback that takes more than a second is reported in the console,
  unless it opened the restart panel: the time the user spent there is not
  the callback's (item 057).

## Audio model

- **Format:** 22050 Hz, mono, single-floats internally, signed 16-bit output.
- **Channels:** 4, mixed with fixed headroom.
- **Pitch:** 64 pitches, 0 = C2 (65.4 Hz) to 63 = D♯7, equal temperament.
  In Lisp notation notes are symbols like `c4`, `cs4` or `c#4`, `eb4`; `-`
  is a rest.
- **Waveforms:** 0 triangle, 1 sawtooth, 2 square, 3 pulse (25 %), 4 narrow
  pulse (12.5 %), 5 sine, 6 noise; 8–15 reserved for custom wavetables
  (item 019).
- **Volume:** 0–7 per note, plus a short envelope at note boundaries against
  clicks.
- **Effects per note:** 0 none, 1 slide, 2 vibrato, 3 drop, 4 fade in,
  5 fade out, 6 fast arpeggio, 7 slow arpeggio.
- **Sound effects:** 64, each up to 32 notes, with a speed (ticks per note,
  1 tick = 1/120 s) and optional loop start and end.
- **Music:** 64 patterns, each with 4 channel slots (a sound effect or empty)
  and flags `:loop-start`, `:loop-end`, `:stop`. A pattern ends when the
  first non-looping sound effect in it ends.
- **Channel allocation:** music reserves the channels it was started with.
  `sfx` without a channel takes the first free unreserved channel, or else
  the unreserved channel whose sound started longest ago. When music holds
  all four, the sound effect borrows one of the music's while it lasts, so
  it is always heard (item 193).

**Synth details** (item 015, `src/synth.lisp`). A voice keeps a phase,
a step (frequency / 22050), a waveform and an amplitude that moves towards
its target volume by 1/64 per sample (about 3 ms from silence to full), so
volume changes, note starts and note ends never click. A new waveform waits
until the voice has faded to silence. Frequency changes keep the phase, so
slides are smooth. Noise is a 16-bit shift register sampled once per
period of the note's frequency. Each voice is scaled by 0.35 before mixing,
so four voices at full volume stay near full scale, and the mix is clipped
to signed 16-bit. Note names are read case-insensitively: a letter, then
`s`, `#` or `b`, then the octave (`c4` is pitch 24, `a4` is 440 Hz).
Rendering one second of four voices takes about 4 ms.

**Sound effect details** (item 016, `src/sfx.lisp`). A sound effect is an
immutable structure: id, name, speed, loop start and end (no loop unless
the end is after the start) and up to 32 notes, each pitch (or nil for a
rest), waveform, volume and effect. In cart data a note is
`(pitch waveform volume effect)`, where pitch is a number, a note name or
`-`, and waveform and effect are keywords or numbers. A player steps one
channel through a sound effect; the voices are updated from the players
every 32 samples (about 1.5 ms), so effects move smoothly:
- slide goes from the previous note's pitch to this one over the note;
- vibrato swings 0.4 semitones either way, seven times a second;
- drop lowers the frequency to nothing over the note;
- fade in and fade out ramp the volume over the note;
- fast and slow arpeggio step through the group of four notes the note is
  in, every four or every eight ticks.
A sound effect ends after its last note unless it loops; a looping one
jumps from its loop end back to its loop start. The bank `*sfx-bank*` holds
64; loading or running a cart fills it from the cart's data, and a
malformed sound effect is a `cart-error`.
Bad data is caught where it is made, never on the audio thread (item 073):
a waveform outside 0–6, a note name outside c2–d♯7 or without an octave, a
note list with options other than `:wave`, `:volume` and `:effect`, and a
setting that is not a number are Norwegian errors; volume, effect, speed and
loop points are rounded and clamped (loop points to 0–32), and a loop end
past the last note is filled with rests, as in the editor, so a sound
effect plays and is saved as written. A sound effect with no notes is
nothing to play: `sfx` leaves every channel as it was, and a pattern treats
it as an empty slot. `song` resolves every pattern's sound effects before it
installs any, and `sfx-stop` checks its channel as `sfx` does. Editor
previews (a piano key in F5, a note in F7) are marked, so an edit refreshing
the edited sound effect never swaps the whole one into a preview's channel.

**Output.** The audio device is opened at 22050 Hz S16 mono; the audio thread
wakes every 10 ms. It renders in blocks of 512 samples and keeps between
2048 and 4096 samples queued (93–186 ms), enough to
cover garbage collection pauses. It queues at most eight blocks per wake, so a
lost device that reports nothing queued cannot keep it rendering. SBCL
stops every thread while it collects, this one too. Most collections take
a few milliseconds, but the first after a cart's code was compiled and
loaded took 80 to 110 ms (measured 2026-12-16 with `reveild`, the largest
example): in a game that is three frames lost, and the queue was down to
23 ms of sound. So garbage is collected where a pause does not show
(`collect-garbage-early`, only with a window open): when a cart's code has
been loaded, and when a game starts, after its sounds were stopped and
before `init`. The game then starts with all the room there is before the
next collection, and the collections in its frames are short (5 ms for
the slowest frame of a game that makes 400 KB of garbage a frame, where it
was 109 ms). The measurement also says the queue cannot be shorter: with
1024 to 2048 samples a full collection ran it dry.
When the
output device the sound plays on goes away, SDL3 moves the sound to the one the
system chooses next, without clonsol noticing. When a device is added and
none is open (none at start), the frame loop opens the default device and
starts the thread; the audio state is kept, so music plays on (item 067).

**A second output** (item 094). While a browser shows the editors (see
"Editors in a browser"), the audio thread gives a copy of each block it
renders to a tap (`*audio-tap*`, `output-block`): the browser's server sends
it on unless it is all zeros or 32 messages already wait for the sender
(about 0.7 s of sound), so a phone that stops reading never holds the audio
thread up. The browser chooses where sound plays: both (the default), the
phone (the computer is given silence, so the audio thread keeps its pace by
the computer's device), or the computer; with no browser connected only the
computer plays. The computer's audio device sets the pace, so without one
the phone hears nothing.

**Audio thread details** (item 017, `src/audio.lisp`). The audio thread
starts with the console when there is an audio device. It takes commands
from an `sb-concurrency` mailbox, renders 512-sample blocks from its own
mixer (four players and voices), and queues them until 4096 samples wait
whenever fewer than 2048 do. If rendering fails on broken data, it silences
every channel and goes on. Without an audio thread (tests, no device)
commands change `*audio-state*` directly. `sfx` checks its arguments on the
main thread, so a wrong id or channel is an ordinary error in the caller's
code with a Norwegian message; `:loop t` repeats a sound effect with no loop
points from its start. A looping sound effect takes up the newest version
in the bank each time it goes round, so redefining it changes the sound at
the next loop. The restart panel pauses all channels and resumes them when
it closes. Verified with SDL's dummy device: the queue never runs dry while
young-generation collections run, and a full collection of the test image
took about 76 ms in the build sandbox.

**Music details** (item 018, `src/music.lisp`). A pattern is immutable:
an id, four slots (a sound effect id or nil) and flags. `music` starts the
song at a pattern on the given channels; those channels are held until the
song ends and game sound effects take the others. A sound effect that finds
no other channel, because the song holds all four, borrows one of the
song's (`channel-to-borrow`, item 193): one the pattern playing leaves
silent or that is lent already (the first that plays nothing, else the one
whose sound began longest ago), else the song's highest channel. So does a
sound effect played on a channel the song holds (`:channel`). The song goes
on counting; a lent channel plays at full gain, whatever the song's fade or
an editor's mute, a new pattern leaves it alone, and when the borrower has
ended or is stopped the channel takes up the pattern's sound effect where
the pattern then is (`take-back-channels`). Stopping the song lets a
borrower play on. Each pattern's sound
effects play with their loop points; a pattern lasts until its first
non-looping sound effect ends, or, if all loop, until the longest has played
through once. Then the song goes on: after a `:loop-end` pattern back to the
nearest `:loop-start` at or before it (or to itself), after a `:stop`
pattern it ends, and it also ends at an empty pattern. Fades change a gain
on the music's channels; a fade-out ends the song when it reaches silence.
The audio thread moves the song on every 32 samples, so pattern changes are
exact to about 1.5 ms.

**Data, not code.** Sound effects and patterns are immutable structures
held in two simple-vectors. Editors and `defsfx` build a new structure and
replace the vector slot (an atomic store); the audio thread sees the new
data at its next read. Commands (`sfx`, `music`, stop, pause, resume) go to
the audio thread through an `sb-concurrency` mailbox. Custom waveforms
defined as functions are sampled into wavetables on the main thread before
they reach the audio thread, so an error in one is an ordinary error in
user code.

## Editors

All editors draw on the UI layer at window resolution, with the UI font and
theme above, share widgets (buttons, toggles, number fields, palette and
sprite pickers, lists) and one undo/redo model. The *content* they edit
keeps the game's limits (8×8 sprites on a 128×128 sheet, 16 colours, a
128×64 map, 32-note sound effects, 4 channels); the *view* is as large and
readable as the window allows. The code editor shows the game, running, and
the console beside the code when the window is wide enough.

**Why the widgets are clonsol's own.** raclette has widgets and a layout too
(`raclette.ui`, `raclette.layout`), and the editors were considered moved to
them in December 2026. They stay with `ui.lisp`: its widgets take a mouse, a pen
and a finger, show a tooltip on a long press, belong to one of two seats, group
a drag or a held arrow into one undo step, and are tested with made-up events.
raclette's have none of this, and are drawn anew by each frame's code, which the
editors are not written for. What makes the look is in how the widgets are drawn
and placed, so that is what changed. raclette's font and smooth shapes reach
them through `ui-render.lisp`, so the rule for who may call raclette is as it was.

| Key | Screen |
|---|---|
| F1 | console |
| F2 | code |
| F3 | sprites |
| F4 | map |
| F5 | sound effects |
| F6 | music |
| F7 | sheet music |
| F8, F9, F10 | in the code: the keys to the console, the game or the code; play or pause the game beside the code; run one frame of it |
| Ctrl-R | run the cart |
| Esc | from the game: back to the editors; in an editor: close what is open, else back to the game; in stuck code: interrupt |
| F11 | fullscreen |

**Shell details** (item 020, `src/ui.lisp`, `src/editors.lisp`). When no
game runs, the window shows a tab bar (F1 Konsoll, F2 Kode, F3 Figurer,
F4 Kart, F5 Lyder, F6 Musikk, F7 Noter, and a run button "▶ Kjør Ctrl-R" on the
right) above the current tab. Tabs are chosen with their function key or a
click; Ctrl-R and the button run the cart from any tab. The tab shown stands
on the panels' colour with a line under its name, its function key is small
beside it, undo, redo and save have an icon, and the run button is filled
with the accent colour (`draw-tab-label`, `draw-bar-button`). Each has the
room its words take in cells, which is what the counts below are of. Between the tabs
and the buttons the bar shows the open game's name, with • while it has
unsaved changes, or "ingen spill" (item 127), and a ▾, since a press on it
opens the list of games. The name says which game is open and whether it
is saved, and is the pointer's only way to the list, so it gets its room
before the buttons' words and the tabs' function keys (item 171,
`bar-plan`): up to 16 columns (`*name-columns*`) are kept for it while the
run button drops "Ctrl-R" and the buttons their words, and where it still
does not fit whole the tabs are written without F1 to F7, which the key
help lists and which work as before. At 96 columns (a window 960 pixels
wide at the 17-point font) the bar is "Konsoll Kode Figurer Kart Lyder
Musikk Noter  pong ▾  ↩ ↪ ↓ Lagre ? ▶ Kjør". A longer name is shortened
with …, and left out only where not even a few letters fit. The
window's title follows it: "clonsol – pong •". ▶ Kjør and Ctrl-R with no
game open show the notice Ctrl-S shows.

**A bar of two rows, and a higher one** (item 190). A window too narrow
for the tabs without their keys, an editor's buttons in their shortest
form and the name's 16 columns (`bar-one-row-columns`; 89 columns in the
window) gets the bar in two rows (`bar-rows`, `two-row-bar-plan`): the tabs
in the first, with their keys where they fit, and in the second the name
at the left and the buttons, with their words where they fit, at the
right. The count is the same in every tab and for every name, so the bar
does not change its height as they do. A row of the bar is a row of
widgets (`bar-row-height`): nearly two lines for the mouse, two
lines for a pen or a finger. A seat's bar leaves out the tabs and buttons
the seat may not use (`seat-hidden`; the phone's: the console, the code
and run), and then writes no function keys, which such a seat does not
send. What the bar draws is kept with its row (`seat-tab-rects`: name, x0,
x1, y0, y1) and a press finds it by both (`bar-hit`).

**Updating once a frame** (item 160). The shell calls `editor-update`
once a frame for the tab shown, in its share of the frame and before the
tab is laid out and drawn. What follows the music, takes in the cart's
changes and keeps the cursor in view happens there: the code editor takes
in the cart's code and scrolls to the cursor; the sprite and map editors
show the chosen colour and tool in their widgets; the music editor keeps
the selected pattern in its list's view; the sound editors follow what
plays (item 144). Each asks for a redraw only when it changed something.
`layout-editor` and `draw-editor` read the editor: drawing an editor twice
changes none of its slots and asks for no redraw (a test checks every
editor). The sheet music editor's layout still decides which system is at
the top (`lay-out-systems`), since that needs the systems' sizes; it is the
same on every layout while nothing changes. The phone's seat is entered
only in a frame where the phone has something to do (events, a press under
way, a notice to take away, a frame due), so with a phone connected and
nothing changing nothing is laid out (`web-seat-idle-p`).

**The status row and notices** (items 129, 130 and 164). The shell keeps
the bottom rows of every tab for the tab's status line: each editor gives
its text through `editor-status` (and `editor-status-sizing`, the longest
form it takes, so the editor does not move as the pointer does), the
console says its package; the shell sizes the row, wraps it once and draws
it, and lays the editor out above it. Status lines say what is selected and
what is under the pointer, and end with "? viser tastene" ("F12 viser
tastene" where ? is typed); the key hints in brackets moved to the key
helps. A notice ("Lagret pong.", "Angret «Blyant».") is drawn in the status
row in place of the status line, so it never covers a widget. It goes after
four seconds (`*notice-seconds*`; the frame's shell input takes it away and
so asks for a redraw), at the next key and at the next press anywhere but
on it; one that says something failed (saving) stays until a key or a
press, in the warning colour.

**Key help in every tab** (item 130). The ? button is in the tab bar in
every tab, and F12 shows the same help everywhere; ? shows it where it is
not typed (not in the console or the code editor). The console's
(`:console-help`) and the code editor's (`:code-help`, which a test checks
against the chords `command-key` answers to) are written like the editors'.
F12, the button, Esc or a click close it.

**The list of games** (item 126, `src/games.lisp`). The open game's name in
the tab bar and Ctrl-O, in every tab, open a list in a box over the tab:
"+ Nytt spill" first, then the user's own games, then under "Eksempler:" the
examples not yet among them, each with its name and title, the
open one marked ▸ and selected. The arrows (skipping the heading), PageUp,
PageDown and Enter, a click or a finger's tap open one with `load-cart`, so
unsaved work of the game left is autosaved and an example is copied among
the user's own; the list closes and a notice says what was opened, and that a
newer autosave waits when one does; what opening prints (the compiler's
notes, the autosave) goes to the console as when the game is opened there
(item 168). "Nytt spill"
takes a name on its own line, says while it is typed why a name cannot be
used (`valid-cart-name-p`, or a game of that name exists) and makes and
opens the game with `new-cart` on Enter. A problem stays in the list's last
lines without closing it. Esc ends the name, then closes the list; so does
Ctrl-O, or a press outside the box. With a pen or finger the rows are two
lines high. The list is per seat, so it opens on the phone as well, and the
console commands stay as they are: deleting and renaming are only there.
Decided with the review's recommendation: the list does not open by itself
at start; the console stays the first screen, since the book's first
chapters need only the console, and the greeting names Ctrl-O and the
name in the bar. The system mouse
cursor is hidden and a light arrow with a dark edge is drawn instead.
Editors are CLOS objects of class `editor` with generic functions for
layout, drawing, keys, typed text, and mouse presses, releases, drags and
wheel turns; these go to the editor's widgets. An editor's own content (the
sprite canvas, the map, the sound effect's bars or rows, the song's cards and
the channels' pictures, the staves, and the code editor's text, line
numbers, scroll bar and file tabs) is a widget too, a *content area*
(item 161): a `content-area` that knows its editor, which the editor lists
with `editor-areas` and draws itself, and which takes the pointer through
`widget-press`, `widget-drag`, `widget-release`, `widget-wheel`,
`widget-sideways-wheel` and `widget-hover` as every widget does. The shell
finds the widget under the pointer (`editor-widget-at`: the editor's
widgets first, then its content areas) with the one test of being inside a
rectangle (`inside-p`: from the left and top edges up to, not on, left plus
width and top plus height); the widget pressed gets the drags and the
release wherever the pointer then is, so a stroke dragged out of its area
still ends; a widget is told where the pointer is over it and, with no
position, when it has left. A widget takes presses of the left button only,
a content area those of every button its editor takes (`widget-buttons`).
While something is open over an editor (`editor-overlay`: the overview of
the sound effects in the sound effect and music editors) it alone takes the
pointer, and a press outside it closes it as Esc does. No editor overrides
`editor-press`, `editor-drag` or `editor-release`. An editor is made
for a tab by the function `register-editor` gave it, and tabs whose editor
is not built yet say which backlog item will build it. Widgets are
structures with a rectangle: button, key button (a button that sends a
key event, dim while it would do nothing; item 090), toggle, number field (item 134: small
◂ and ▸ buttons at its ends, drawn at every width; a press on one steps
once, and held, by mouse, pen or finger, it steps again after 0.4 s, faster
the longer it is held, and the whole hold is one undoable change (a
*gesture* in `perform`); Shift steps ten, with a click or the wheel; a
press in the middle, or Enter while the field has the keyboard, lets a
number be typed, which Enter takes, clamped to the range, and Esc leaves;
the arrow keys step and Home and End go to the ends; a long press with a
pen or finger shows the tooltip only in the middle, so the arrows can be
held, and a pen or finger steps it from the whole first and last third of
the field, the arrows being two cells wide (`arrow-reach`, item 190); a
field that names its values, such as an instrument, steps on at a
press in the middle instead), palette picker (four or eight columns, each swatch framed by a
one-pixel line in the border colour so colour 1, the panels' own, still
shows its square; item 046; colour 0 a checker, and each swatch its number
where it is large enough), sprite picker (the sheet as it is, 16 sprites a
row, as many rows as fit, scrolled by the wheel, a drag and a scroll bar;
item 137), scroller (a scroll bar for a view of something longer; item
139), scrollable list, heading (a dim name over or beside a group: "Verktøy",
"Flagg", "Alle figurene", "Bølgeform", "Effekt"; item 135), and tooltips shown after
half a second over a widget, on more lines where the window is narrower
than the text (item 190). Each kind has one look (item 135): a button
is a rounded box, lighter under the mouse; the one chosen of a group (a
waveform, an effect, the score editor's palette) is filled with the
selection's colour and framed (`button-chosen`, `choose-button`,
`draw-button-ground`). A button can have an icon in place of its words
(`button-icon`; `icons.lisp` has them as shapes in a square of 20, drawn at any
size), and then stands on the panel without a box, is filled with the accent
colour while chosen, and has its words and its key in the tooltip
(`place-icons` puts them in columns). A toggle draws a
box that is filled and ticked while it is on; a number field is a box with its
arrow buttons; a key button that would do nothing now is dim. An editor can put
panels under its widgets (`add-panel`, `draw-panels`), `editor-gap` apart. Headings are
placed by the layouts and are the first thing left out when the window is
low. Only a number field takes the keyboard after a click (decided with the
review's recommendation): a button or toggle does not, so the editors' own
keys stay the editors'. A row of widgets goes on to a new line rather
than past the editor's right edge: every editor places its rows with
`place-groups`, groups of (widget cells) that wrap whole where they fit on
one line (item 164). Key buttons are made from a list of (message key)
with `make-key-buttons`, and `mark-active` makes one dim while it would do
nothing. What a widget shows can be bound to its editor (item 164): a
number field's or a toggle's value, a button's label or whether it is
chosen, a field's maximum, a piano's octave and marked key may each be a
function of no arguments, which the widget reads each time it is drawn or
used (`bound-value`; `bind-widget` gives a field or a toggle a getter and,
as its on-change, a setter). The sound effect, music and sheet music
editors bind all their widgets so, so nothing is brought in line after a
change, an undo or a key. A status line wraps at spaces onto as
many lines as it needs (item 044), in the shell's status row at the bottom
of every tab (item 130). The
narrowest window the editors are laid out for is 94 columns of the UI font
(`*narrowest-columns*`; 940 pixels at the 17-point font a 1011-pixel-high
window gets): there every widget label is whole, and the music editor's
hints take two lines. Narrower windows still work, with labels cut short.
Every editor has an undo stack of changes, each
a pair of functions; Ctrl-Z undoes and Ctrl-Y or Ctrl-Shift-Z redoes, the
same in every editor. In every editor tab the tab bar also has an undo
(↩ Angre) and a redo (↪ Gjør om) button, then a save button (↓ Lagre, in
every tab, dim while the open cart has nothing unsaved) and, in editors with a key
help, a ? button that shows and hides it (item 092), all left of the run
button; undo and redo are dim when there is nothing to undo or redo. As the
window narrows the run button drops "Ctrl-R" first, then the buttons their
words (`bar-buttons`), then the tabs their function keys (`bar-plan`). Unsaved changes (item 113): every editor change,
undo and redo marks the open cart dirty (`note-cart-change`, from
`perform`, `undo`, `redo` and the code editor's typing), so the save button
lights in the same frame without writing the cart out; saving or reading
the cart clears the mark. Changes the editors do not see (the console,
Slynk, a restored autosave) are found by comparing the cart with what was
saved (`check-unsaved`): after every console evaluation, and, while the cart
seems saved, every 10 seconds in the frame loop's `:unsaved` part, never
while drawing. Undoing back to the saved state still counts as unsaved
until such a look finds otherwise. An undo
or redo, by key or button, shows a notice naming the change ("Angret
«blyant».") or that there was nothing to undo (item 082). In every editor
but the code editor, where it is typed, ? shows the keys of that editor
over it (`editor-help`, a message per editor, followed by the keys every
editor shares: undo, redo, save, the tabs and run); ? again or a click
closes it, and the click does nothing else. The status lines say that ?
shows the keys. A stack belongs to the cart its changes were made
to: once another cart is open it is emptied before its next use, so undo
never brings one cart's code or data into another (item 072). What an
editor has chosen belongs to the cart too: `tab-editor` tells an editor
when the open cart is another than the one it last showed, by name
(`editor-cart-opened`, item 191), so a cart read again keeps the choice.
The sound effect editor then shows the lowest sound effect that has notes,
from its first note, and the music editor the first pattern that plays
something, on its first channel with nothing muted (item 173), so a cart
whose sounds were written as notes or in code, which take the highest
numbers, does not open on an empty first slot; the sheet music editor
shows the first piece from its first bar. The code editor takes the
cart's files as its buffers in the same way (`sync-with-cart`).
Changes are grouped into one undo step in one way, through `ui.lisp`
(item 162); no editor reaches into the stack. During a gesture (a number
field's arrow held, a press on the staves dragged) the editor binds
`*gesture*` to a token, and each `perform` after the first amends the
step made under it (`amend-last-change`: the newer change's do takes the
place of the step's, its undo stays), so the gesture is undone at once;
typing in a row amends the step its run began in the same way. A stroke
(the pencil, a line, a brush over the bars, tiles placed in a drag) changes
what it changes at once, so it is seen and heard, and holds the change
until it ends: `hold-changes` takes the state at the press, `finish-held`
performs the change from it to the state at the release, if there is one,
as one step, and `perform-changes` does the same around a single command.
`reset-undo` empties a stack.

**Sprite editor** (item 021, `src/editor-sprite.lisp`). A zoomed view of
one sprite or a block of up to 4×4 sprites (the "Blokk" field), the
palette, the tools as buttons with icons, the sprite's eight flags as round
buttons (in the colours from 8 while they are on), the sheet as a sprite
picker, and the picture three by three beside itself (`sprite-tiles`), which
shows whether ground and walls fit to themselves and how it looks when small.
They stand on panels, and the window's shape decides where (`layout-editor`):

- **Wide** (`lay-out-wide`): the tools and what acts at once in a strip at the
  left, in as many columns as its height needs; the canvas with its options
  over it; the sheet at the right. In a window high enough the colours and the
  flags go under the canvas (the user's 960×1011), else over the sheet, the
  canvas having at most three fifths of the room. The three by three is beside
  the colours, or under the sheet.
- **Tall** (`lay-out-tall`; narrower than four fifths of its height, a phone on
  its end): the tools in two rows, the canvas as wide as leaves the sheet three
  rows, the colours and flags, and the sheet.

The sheet is drawn a little narrower than its panel where all sixteen rows
then show (`place-sheet`).
The canvas shows where one pixel ends and the next begins (item 137): with
"Rutenett" on (the default) and pixels at least six screen pixels wide,
faint lines (`ui-faint-line`: half way from what is under them to grey, so
they show on every palette colour) lie between the pixels, and the lines
between the sprites of a block stay stronger. Colour 0, which `palt` makes
see-through in a game, is drawn as a checker of two greys that are no
palette colour (`*checker-rgb*`) in the canvas, the picker and its swatch:
the sheet is drawn with colour 0 transparent over the checker. The picker
is the sheet laid out as the game and the map number it, 16 sprites a row
(sprite n at column n mod 16, row n div 16), as many rows as fit; the wheel,
a drag on the sprites (a tap still chooses, on release) and a scroll bar at
its right edge, which shows where in the sheet the view is, scroll it. Its
frame covers the block being edited. The palette's swatches, eight a row
here (`palette-picker-columns`), are at least a row of widgets high, for a pen
or a finger (item 190). A sprite chosen from outside the picker (the arrows, the
map editor's pipette) is scrolled into view and marked (`show-sprite`, item
158), without the picker's `on-change`. The status line names the pixel
under the pointer in the canvas, from the block's corner, and its colour
("x 3, y 5, farge 8"), or the sprite under it in the picker ("pekeren på
figur 17"); the palette's swatches carry their numbers when they are large
enough. Tools: pencil (p), fill (f), line (l), rectangle
(r), circle (c, around the press through the release), colour picker (i)
and select (s; dragging inside a selection moves it). Line, rectangle and
circle show a live preview while dragging, and a dragged selection's
pixels move with the pointer, leaving colour 0 behind, before the release
puts them down (the whole drag one change, `move-held-selection`). Ctrl-C and Ctrl-V copy and
paste; h and v mirror, t turns a quarter clockwise and Shift with an arrow
shifts the pixels (wrapping), all on the selection or, without one, the
whole view; the plain arrows go to the neighbouring sprite. Every command
can be reached with a pointer (item 138): key buttons (`key-button`) after
the tools mirror sideways (h) and upside down (v), turn (t), copy (Ctrl-C),
cut (Ctrl-X), paste (Ctrl-V, dim with nothing copied) and empty (Delete),
each sending its key, with the key in its tooltip. Delete empties the
selection, or the whole view when nothing is selected, as one undoable
change; Ctrl-X copies and empties. Ctrl-V with a selection pastes at its
corner; without one the copied pixels follow the pointer (drawn over the
canvas, framed) until a press on the canvas puts them down with their
corner there, as one change; Esc or another tool drops them. The right
mouse button on the canvas takes the colour under it whatever the tool,
drawing nothing, and so does a pen's barrel button where the browser
reports it. Shift held with the rectangle or the circle fills it, as the
"Fylt" toggle over the canvas does. Drawing never
leaves the sprites in view, and a selection stays inside them: a move stops
at the edge, and t on a selection that is not square clears it and leaves
the turned pixels and selection, cut to the view (item 064). Undoing a move
or a turn puts the selection back too. Every edit writes the sheet the game draws from
and the open cart's own, so a running game shows it on its next frame. Each
stroke or command is one undoable change, which keeps the smallest
rectangle around the pixels it changed, before and after (items 162 and
163: 200 strokes over a whole 4×4 block keep about 430 KB, not 6 MB).
The sprite and map editors share their grid editing (`grid.lisp`, item
163): a grid, built once per stroke or command, is the array shown, the
arrays an edit writes to (the game's and the open cart's, each once) and
the rectangle edits stay inside (the sprite editor's view; the whole map);
put, fill, lines, copy, paste and clear work on it, `grid-change` and
`hold-grid-changes` make a command or a stroke one undo step, and both
editors are `grid-editor`s, whose views of the grid are `grid-view`
content areas (item 161): a press on one begins a stroke, and its drags
and release go to the stroke. Their tool buttons come from `make-tool-buttons`, the
one in use drawn chosen (`show-tool`), each with its plain key
(`tool-key`).

**Map editor** (item 022, `src/editor-map.lisp`). The map drawn from the
sprite sheet at a zoom of 1 to 6 screen pixels per map pixel (times
`pixel-scale`: 1 at a window's fonts, 2 or 3 at a phone's, where a pixel is
that much smaller, as for the smallest sprite a picker shows beside the
controls; item 190), with an
optional grid (g) and an overlay that shows each tile's flags as coloured
dots (flag n in colour 8 + n). The arrows pan by a tile (with Shift by
eight) and the wheel scrolls. Tools: place (p; drag to paint), eraser (e;
tile 0), fill (f), picker (i) and select (s), with their keys in their
tooltips; Ctrl-C copies a selection, Ctrl-X copies and empties it and
Delete empties it, each one undoable change. The place tool puts down a
stamp (item 140): the tile chosen, or a rectangle of tiles. A drag in the
picker (which therefore scrolls only by the wheel and its scroll bar)
chooses a rectangle of sprites within the sheet, the pipette dragged over
the map takes a rectangle of its tiles, and Ctrl-V makes the copied tiles
the stamp and chooses the place tool. A press puts the whole stamp with
its top left tile under the pointer, cut at the map's edges, and a drag
puts it down at steps of its own size from the press, on every step
between two positions, so it tiles without gaps or overlaps; a stroke is
one undoable change. What will be put down shows under the pointer, half
bright (`draw-faded-canvas-region`), for a mouse and a pen that hovers,
not for a finger; the status line says the stamp's size when it is more
than one tile ("stempel 2×3"). The tools, and copy, cut and paste, are
buttons with icons in a strip at the left, as the sprite editor's
(`place-strip`). Moving over the map takes no keys (item
139): a drag with the middle button, with the right one (but with the
place tool and the eraser, where the right button erases, as one stroke),
or with the left one while Space is held moves the map with the pointer;
so does a two-finger drag on the phone, both ways. The wheel moves it up
and down, with Shift or a sideways wheel sideways, and with Ctrl zooms.
Scroll bars (`scroller` widgets) along the view's bottom and right edges
show where the view is in the map and move it when pressed or dragged.
The view stops where the map's last column and row are wholly in view
(`last-view`). A toggle "Skjermer", on by default, draws a stronger line
every 16 tiles, the size of the game's screen, at the map's own multiples
of 16. At the right is a column as wide as the window can spare, a third of it
(at least 28 columns of the UI font, at most a sheet of sprites 32 pixels
wide; `map-side-width`): on top the whole map, small, with a frame around what is in
view (`map-overview`; a press or a drag on it takes the view there), and
under it the sheet, as in the sprite editor. In a window too low for eight
rows of the sheet under it the whole map is left out. In a window narrower
than four fifths of its height (`lay-out-map-tall`) the tools and options are
on top, then the map at the window's full width, and five rows of the sheet. A drag that leaves the map
or the view holds to its edge tile, and past the view's edge pans the view
a tile at each move; placing fills every tile between two mouse positions,
so a fast stroke has no gaps (item 065). The status line names the tile
under the mouse and its number ("musa: rute x,y, figur n"); editors get
the mouse position each frame through `editor-hover`, which tells the
widget under it (`widget-hover`, item 161). Tile 0 is shown empty. Edits
go to the map `mset` and `mget` use and to the open cart's, and each stroke
or paste is one undoable change.

**Code editor core** (item 023, `src/buffer.lisp`, `src/editor-code.lisp`). One buffer per
code file of the open cart (with no cart, a scratch buffer). Their names
are tabs above the code, in the order the files are loaded in, also when
there is only one: a click on one, or Ctrl-Page Up and Ctrl-Page Down, shows
that file; when the tabs do not fit, the row scrolls to keep the current one
in view, with ‹ and › at its ends that show the file before and after (item
142). After the tabs is the button "+ Ny fil" ("+" where the row is full),
and the tab of the file shown ends in ▾ (item 169). The button and Ctrl-N
begin a new file: its name is typed in the row of tabs, lowercase letters,
digits and hyphens as in a cart's name, `.lisp` added, and the status line
says while it is typed why a name cannot be used (`code-file-problem`: not
a name, one of the cart's own files such as `sprites.lisp`, a code file
the cart has, or a file the user wrote in the cart's directory); Enter
makes the file after the one shown, holding only its `in-package` line, and
shows it; Esc or a press on the text leaves. A press on the tab of the file
shown opens its menu under the tab (`menu`, `src/ui.lisp`; the editor's
overlay, so Esc or a press outside closes it): a new name, typed the same
way; a place to the left or the right, since the files are loaded from the
left; taking the file out of the cart; and a new file. A cart keeps at
least one code file. The cart's code and metadata (`:code`) and the
editor's buffers are changed together (`insert-code-file`,
`rename-code-file`, `move-code-file`, `remove-code-file` in
`src/cart-code.lisp`), after what is typed has been written into the cart,
so every buffer keeps its text, cursor and undo history, and nothing is
taken for a change from outside. Taking a file out is one undoable change
kept by the file shown afterwards: Ctrl-Z there brings the file back with
its text and its own history (under another name if a new file took its
name meanwhile), and the notice says so. What a file defined stays defined
until the cart is loaded again. Nothing is written or deleted on disk
before the cart is saved (see "Saving never loses work"). With no cart
open the row says that what is typed in the scratch buffer is not kept and
that Ctrl-O opens or makes a game. The `(in-package ...)` line, and the
blank line after it, are hidden and kept; the status line shows the
package, the line and the column. A buffer is a vector of lines that are
never changed in place, so an undo snapshot is a copy of the vector. Keys:
arrows, Home (first non-blank, then column 0), End, Page Up, Page Down,
Ctrl-Home and Ctrl-End, all with Shift to select; Backspace, Delete, Enter
(keeping the indentation), Tab (two spaces), Ctrl-A, Ctrl-C, Ctrl-X,
Ctrl-V, Ctrl-Z, Ctrl-Y, Ctrl-S to save, Ctrl-F to search (Enter finds the
next and Shift-Enter the one before, ignoring case and wrapping round; every
match on the screen has a frame; Ctrl-F again ends the search). Ctrl-Left
and Ctrl-Right move by words, a Lisp symbol with its hyphens being one word
(over what is not a word, then to the word's other end; at a line's end to
the next line), with Shift to select; Ctrl-Backspace and Ctrl-Delete delete
a word (item 142). The mouse places the cursor, drags a selection, a double
click selects the symbol under it and a triple click the line, and the
wheel scrolls; a thin scroll bar at the text's right edge shows where the
view is and how much of the file it shows, and its thumb can be dragged (a
press beside it jumps there). The view
follows the cursor only when the cursor, the text or the view's size has
changed since the last redraw, so the wheel can scroll away from it (item
077). Up, Down, Page Up and Page Down keep the column last chosen; any other
way of moving the cursor (a click, Ctrl-Home, search, undo, Ctrl-D) chooses
a new one. Enter, Backspace, Delete and Tab work with Shift held, since on
a Norwegian keyboard Shift is often still down after ( ) or ", and Keypad
Enter works wherever Enter does, in every editor and on buttons. Ctrl-C and
Ctrl-X copy to the system clipboard, so other programs can paste the code,
and Ctrl-V pastes what is there, from clonsol or another program, as it is:
tabs become spaces, Windows line ends newlines, and no parenthesis or quote
closes itself (item 081). Typing in a row is one undo step; moving, a
search, undo, redo or showing another file (by key, Ctrl-D, `ed` or the
restart panel) ends it. Each code file has its own undo history, so Ctrl-Z
and the undo button only ever change the file that is shown (item 155).
An edit marks the cart unsaved at once,
but the buffer's text is joined and written into the cart's code only when
that is read (item 145): the editor leaves a writer in the cart
(`cart-code-writer`) and `cart-code` calls it first, so saving, autosave,
running the cart, the bundle and reading files changed on disk all see the
text as typed, while a key costs about the same in a long file as in a short
one (measured 2026-11-30: a key and a redraw take 3.4 ms in a file of 2,000
lines, 2.2 ms in one of 20, against 7.2 ms in the 2,000 lines before).
Whether the cart's code was changed outside the editor is checked against
what the buffers last wrote, without writing them.

**The game and the console beside the code** (`src/beside.lisp`, December 2026).
In a window wide enough the code tab has two panels at the right: the game,
at a whole number of pixels for each of its own, with buttons to play and
pause it, run one frame, start it again and go on in the whole window; and
under it the console, the same one F1 shows. The game is as large as leaves
the code 88 columns (`*code-columns*`) and is no higher than 55 percent of
the tab: three times its size in a window of 1280 by 800, four times at 1920
by 1080. At less than twice its size there are no panels, and the code tab is
the code alone, as it is in a window 960 pixels wide. A seat that may not use
the console, the phone's, never has them. An earlier decision was to have no
console in the code tab, so that F1 was the one place with a prompt; it was
changed because seeing a change in the running game, and asking about a
variable while it runs, is what makes a live image worth having.

- **Who has the keys.** One of the code, the console and the game
  (`keys-of`). A press on one gives them to it, F8 goes to the next, F9 plays
  and pauses, F10 runs a frame. A game that starts gets them, since the next
  thing done is to play it, and a frame round it and the words beside the
  buttons say so. While it does not have them it runs on, but hears nothing:
  `*game-deaf*` makes `btn`, `btnp` and the mouse functions say that nothing
  is pressed, so the letters typed in the code do not steer the player. The
  input itself is not replaced, since the restart panel, which an error in the
  game opens inside its frame, reads it; `nested-frames` hears everything.
- **Which way the game runs.** `*game-beside*` says that the game which runs, or
  was stopped, is beside its code. `game-fills-window-p` is asked where it
  matters that the game has the window: drawing it instead of the shell, giving
  it every key, and keeping autosave and looks at the disk out of its frames
  (item 153). Beside the code these go on, since a game can run there for as
  long as one writes. Ctrl-R and "▶ Kjør" play in the whole window as in every
  tab, but a game that runs beside its code is started again there. Esc closes
  what is open, goes from the console to the code, and else pauses the game;
  Esc again lets it go on in the place it was. When the code tab, or the room for
  the panels, goes away, the game pauses (`game-part`).
- **Frames.** While the game runs beside the code the whole tab is drawn at the
  game's frame rate. Watches are drawn only when it has the whole window.

**Lisp-aware editing** (item 024, `src/editor-lisp.lisp`). Typing ( gives (), " gives "" (not
inside strings and comments); typing ) or " where one already is steps
over it; Backspace between an empty pair deletes both. Enter indents the
new line for its place in the code: two spaces inside the body of
`defun`, `let`, `when`, `dolist` and similar operators, under the first
argument when one follows the operator on its line, one column in for
quoted lists and lists that start with data. Tab reindents the line and
Ctrl-I the whole top-level form. Ctrl-I and Ctrl-Enter read the form a line
at a time from its first line, carrying the scan state and the open
parentheses, so each line is scanned once even when a parenthesis is
missing and the form runs to the end of the file (item 146). Atoms are coloured: operators (macros and
special operators) as `:keyword`, the name after a defining operator as
`:definition`, keywords as `:accent`, numbers as `:number`; the console uses
the same colours. Colouring reads the code from the start of the buffer
(item 076): a string, docstring or `#| ... |#` comment (which nests) spanning
lines is coloured as one, and rainbow parentheses keep their depth from line
to line and when scrolled sideways. The parentheses are written in bold
(`token-style`: a run is a string, a role and, for a parenthesis, the style),
in six colours by depth, yellow and orange first and then blue, green, pink
and purple (`:parens` in the theme): the palette has no six colours that
code does not use, so the weight tells a parenthesis from the name, string
or number beside it, and the two outermost levels have colours no other
code is written in (item 186). The console's input is coloured by the same
function. `scan-lisp` takes and returns a scan state
(depth, the open string or comment, its nesting); a run of ordinary
characters is one token. Each line's scan (with the lowest depth in the line,
and its coloured runs once drawn) is kept with the buffer, valid down to the
first line changed since (`line-scan`, item 145), and cached against its text
and the state before it, so after a key only the changed line, and lines
whose start it changed, are scanned again (a full rescan of 3000 lines takes
a few milliseconds); the console's multi-line input carries the state the same
way. The unbalanced parenthesis is found from these scans, scanning again
only the line it is in, and the operator for the argument hint is kept until
the text or the cursor changes; the status line is worked out once per frame,
in the layout, and the draw takes it from there. Ctrl-Enter evaluates the top-level form at the cursor in
the cart's package and shows "⇒ value" after the form's last line,
followed in the warning colour by what the compiler noted (item 133; it is
in the console too);
Ctrl-Shift-Enter evaluates the whole buffer; errors open the restart panel.
With something selected, Ctrl-Enter evaluates the selection instead (item
187, `evaluate-selection`): a call inside a function, a variable's name, or
several lines, with the result beside the selection's last line. A
selection that is not whole forms (a parenthesis or a quote missing,
`paren-problem`) is not evaluated, and the status line says why. What an
evaluation writes (PRINT, FORMAT, a trace, a warning) goes to the console
as before, and is shown under the code as well: `evaluate-text` marks
where the console's output ends (`console-mark`: the count of lines ever
written and the length of the unfinished one) and returns the lines
written since (`console-lines-since`, with their colours), and the editor
shows the newest six of them (`*output-rows*`), wrapped, under a heading,
in a strip between the code and the status row. The strip takes its lines
from the text's room, so it covers no code and the cursor stays in view;
it is left out in a window too low to spare them, and in one wide enough to
have the console beside the code, where the same is read.
The note, and the strip with it, goes away at the next edit, undo or redo,
when another file is shown (item 156), and with Esc. The first unbalanced parenthesis, open string or open `#|`
comment is underlined in red and described in the status line, worked out
again for the text shown after every edit, undo and redo; the console waits for
more input while a `#|` is open. In the restart panel, g on a backtrace frame
whose code is in one of the cart's files shows that code in the code editor
below the panel, which then has the keyboard, so the code can be fixed and
evaluated before choosing a restart (Esc goes back to the panel).

**Help from the live image** (item 025). Inside a form, the status line
shows the operator's argument list and the first line of its
documentation, as the console does, taken from the running image, so a
function defined a moment ago in the REPL shows too. Ctrl-Space completes
the name before the cursor from the functions, macros and variables the
cart's package can see: it fills in the part every match shares and lists
up to twelve matches in the status line. Ctrl-H shows the documentation of
the name at the cursor. For clonsol's own exported symbols (item 040) the
argument hint and Ctrl-H show the Norwegian description from
`*descriptions*` in `src/messages.lisp` instead of the English docstring;
for everything else, Common Lisp's included, they show the docstring.
`documentation` and `describe` in the console stay standard Common Lisp and
show the English docstrings: the book teaches them as such, and a method on
`documentation` for clonsol's symbols would be a method on a standard
generic function for standard classes, which the standard forbids.
Ctrl-D goes to the `defun`, `defmacro`, `defvar`,
`defparameter`, `defsfx`, `defsong` or `defstruct` of the name at the
cursor in the cart's code files.

**Code hints** (item 031, `src/hints.lisp`). Ctrl-T in the code editor
turns gentle hints from clint on and off (the setting `:code-hints`, off at
first). While they are on, every save of the cart (and turning them on)
runs the `clint` executable (`$CLONSOL_CLINT`, set by the Nix wrapper, or
`clint` on the path) on the cart's code files in a thread of its own, with
the advisory profile, functions up to 25 lines and four calls inside each
other, and JSON output read by a small reader. When it is done the main
thread takes the result through the work queue (only the newest run's
counts): each line clint points at gets its number in the warning colour
and a mark after it, and with the cursor on it the status line shows a
Norwegian suggestion for the rule (a long function, deep nesting, a dense
branch, a chain of calls, a name defined twice); unbalanced code is left to
the editor's own check. Turning hints off removes every mark. A missing
clint is said in the status line; nothing about the hints can stop saving
or running.

**Sound effect editor** (item 026, `src/editor-sfx.lisp`, laid out and
drawn in `src/editor-sfx-draw.lisp`). In a window 112 columns wide or
more, a panel at the left lists the sound effects there are
(`src/sound-list.lisp`): number, name, and a small picture of the notes; the
one edited is marked, and listed though it is still empty. A press opens one,
the wheel or a drag scrolls, and the list follows the one edited. Under it
«Ny lyd» opens the lowest free number and «Alle ▾» the overview. The panel
beside it has the sound effect's own settings (play, its number, its speed,
its loop points, the button that switches view, copy and paste) over its
notes; the panel under that has the brush: a button for each waveform with a
picture of it, one for each effect, the volume and the octave, what clears a
note, and the piano. A narrower window has no list, and «Alle ▾» stands by the
number; on a phone the waveforms and the effects take two rows each, four in a
row, and every row fills the width (`place-row`). The waveform, effect and
volume chosen are the brush. In the bar view each of the 32 notes is a
column: dragging in the pitch area draws pitches (with the brush), in the
volume area volumes, and in the waveform and effect strips below gives the
notes the brush's waveform or effect; the loop is shaded. In the tracker
view each note is a row (number, pitch, waveform, volume, effect); the
arrows move between rows and columns, and a digit sets the waveform, volume
or effect at the cursor. In both, two rows of the keyboard are a piano
(Z S X D C V G B H N J M from C, then Q 2 W 3 E R 5 T 6 Y 7 U I an octave
up) that enters a note at the cursor and moves on; Page Up and Page Down
change the octave, Delete clears the note at the cursor and Backspace the
one before it, Space plays and stops, Tab switches view, Ctrl-C and Ctrl-V
copy and paste a whole sound effect, and Ctrl-Left and Ctrl-Right go to the
neighbouring sound effect. Home puts the cursor on the first note and End
on the one after the last written, where the sound effect goes on; another
sound effect, however it is chosen, is shown with the cursor on its first
note (item 192). The bar view says what it shows (item 141): a
column at its left holds a word for each band (Tone, Styrke, Bølge, Effekt),
and on the pitch band the name of each C at a faint line across the band
that a bar of that C reaches (a name that would cover the word or the name
above it is left out, so the top C usually has its line only). The
waveform buttons' pictures are in their bars' colours, the key to the
colours; in a low window, where a button has no room for a picture, a stripe
along its foot has the colour. A pitch is drawn as a cap in full colour on a
faded bar, over rows shaded where a piano has its black keys and a line before
every fourth note. The effect strip shows the effect's name where the
column is wide enough, else a short form (gli, vib, fall, inn, ut, rask,
treg), else its number. The status line says the note under the pointer,
in either view: its number, note name, waveform, volume and effect, or that
it is a rest; the status row is sized for the longest. An empty sound
effect says in its pitch band how to begin: draw there, or play the piano
or the keys, then ▶ Spill, and that «Alle ▾» shows which sounds there are.
The button «Alle ▾» opens the overview of the 64 sound
effects (`src/sfx-overview.lisp`) over the notes and the brush: 8
by 8 cells, each with the number, the name from `defsfx` when it has one,
and the notes as small pitch bars in their waveforms' colours, empty ones
dim and the one edited marked. A press on a cell (or the arrows and Enter)
opens that sound effect and closes the overview; a press outside it, Esc or
the button again close it, and while it is open the editor's keys do
nothing else. Its cells are at least two lines high at a phone's size, so a
finger hits them (item 136). A cart whose sounds are all made in code, which
`free-sfx-id` numbers from 63 down, shows them there at once. A piano on screen (item 091), below the bars or
the rows, has the same 25 keys from C in the chosen octave, each C labelled:
a press enters the note at the cursor and moves on, as the key does (in the
tracker whatever its column, where the keys 2 3 5 6 7 would type a digit),
and a drag along it plays each key it reaches without entering it. It takes
up to three lines, and only room the bar view can spare, so a low window
has none. Key buttons do what Delete, Backspace, Ctrl-C and Ctrl-V do;
paste is dim until a sound effect is copied. The editor plays on channel 3, looping. While
music holds that channel (`music-holds-channel-p`), as when the song plays
in F6, the piano enters notes without playing them and Space neither
starts the loop nor stops the channel, so the song keeps its fourth
channel and its mute never silences a preview (item 066). Every
change makes a new sound effect, stores it in the bank and the open cart,
and sends the audio thread a refresh, which gives each channel playing that
sound effect the new version at the note it is on, so a change is heard at
once. The editor asks the audio state which note its channel plays
(`playing-position` in `src/audio-mix.lisp`, item 164) and is drawn again
when that note changes (item 144). Trailing rests are dropped, except up to the loop's end. Each stroke,
key or field change is one undoable change; undoing shows the sound effect
it changed. `(sfx-code n)` prints the result in the notation of item 019.

**Music tracker** (item 027, `src/editor-music.lisp`, laid out and drawn in
`src/editor-music-draw.lisp`). The song is a row of cards, one for each
pattern: its number, `|:`, `:|` and `■` for its flags, and its four
channels' notes under each other. Over it are play and "Følg"; the row
scrolls with the pattern selected, with the next one in view too. Under it is
the selected pattern: its number, toggles for its flags (`|: start`,
`:| slutt` and `stopp`), and its four channels under each other, each with
its sound effect (a field from "ingen" to 63), mute and solo, and the sound
effect's notes as in a piano roll, from its lowest to its highest, with the
note playing marked and the notes faded while the channel is silent. A
channel's widgets stand beside its notes, or over them on a phone. Keys: Left
and Right choose the pattern and Up and Down the channel, as they lie on the
screen; Page Up and Page Down change the channel's sound effect,
Delete empties it and Enter opens it in the sound effect editor; l, e and x
toggle the flags; m and o mute and solo the channel; f toggles following;
Space plays from the selected pattern and stops; Ctrl-C and Ctrl-V copy and
paste a pattern. A press on a card chooses the pattern and one on a
channel's notes the channel; key buttons after the flags open the
channel's sound effect (Enter), empty it (Delete), and copy and paste the
pattern, dim while there is nothing to open, empty or paste (item 091). In a
wide window the list of sound effects is at the left, as in the sound effect
editor, with the selected channel's marked: a press lets one be heard once,
and a drag out of the list carries it to the channel it is let go on, which
plays it from then on. Each
channel also has a button «Alle ▾» that opens the overview of the 64 sound
effects (item 141) over the song and the channels, with the channel's
sound marked: a press on a cell puts that sound effect on the channel, as one
undoable change, plays it once on that channel (unless the song holds
it) and closes the overview. Playing sends the audio thread the same command as
`(music n)`, so the song plays as it will in the game; while following, the
selection moves with the pattern playing. Playing, following and noticing
the end of the music are shared with the sheet music editor (the mixin
`plays-music`, `src/sound-editors.lisp`, item 164), which once a frame
(`editor-update`) asks for a redraw only when what the editor shows of the
music changed; the editors ask `src/audio-mix.lisp` where the sound is
(`playing-pattern`, `playing-position`) rather than read the mixer and the
song themselves. Mute and solo are a list of
silent channels in the audio state, applied to the music's channels only
and cleared by every new `music` command, so a game's music is never
muted. Every change makes a new pattern, stored in the bank and the open
cart (a pattern left empty is removed), as one undoable change.

**Sheet music** (item 048, `src/score.lisp`, `src/editor-score.lisp` and the `src/editor-score-*.lisp` files).
Music written as notes on staves, for a user who reads sheet music. A cart
holds any number of pieces in `score.lisp` (written only once it has
some). A piece is a plist: a name (`stykke-1`, `stykke-2`, ...; the first
free one), a key signature from 7 flats (-7) to 7 sharps, a time
signature (4/4, 3/4, 2/4, 6/8, 2/2, 3/8), a tempo in quarter notes a
minute (30–240), a repeat flag and one to four staves. A staff has an
instrument (flute sine, clarinet square, oboe pulse, trumpet narrow pulse,
violin sawtooth with vibrato from its third sixteenth, bass triangle, drum
a noise hit of one sixteenth), a clef (G or F) and a volume 1–7 shown as
ppp to ff, and its bars. Time is counted in sixteenths; a bar is a list of
events `(note length)` that fill it exactly, a note a symbol such as `fs4`
or `bb3` (spelled, so f sharp and g flat are told apart) and `-` a rest.
An event `(note length :tie)` is tied to the next (item 051): when that is
the same pitch they sound as one note (`part-cells` gives the tied notes
one start, so no fade-out comes between them and vibrato goes on), and a
tie to a different pitch is kept but neither drawn nor heard. An event
never crosses a bar line: `put-long-note` writes a longer note as notes
tied over it, adding bars at the end as needed. Each staff has one voice
(four channels, four voices). Every edit makes a new plist; `normal-score` repairs what a
cart file holds (unknown settings, bars too long or short, staves of
different lengths).

The editor (F7 Noter) draws the piece as on paper, black (colour 0) on
white (7): every system has the instruments' names, a bracket, a clef, the
key signature and, on the first, the time signature, and bar lines through
all staves, so the staves read as an orchestral score. Spacing is
proportional (a sixteenth is 1¼ staff spaces wide, a staff space is two
thirds of a line of the UI font, so the lines and spaces are six pixels
apart in the default window and easy to hit; item 125), so the same moment
is at the same x on every staff.
Clefs, notes, beams and ties are drawn with smooth edges, the clefs as curves
through a few points (`curve-through`).
Notes have open or filled heads, stems up below the middle line and down
from it, flags, dots, ledger lines, and accidentals where the bar needs
them: an accidental holds for that staff position to the end of the bar,
and a natural is written where the key or an earlier accidental would say
otherwise. A length that is not one note value (5 sixteenths) is written
as tied notes. Eighths and sixteenths are beamed in groups by the beat (a
quarter, or a dotted quarter in 6/8 and 3/8; a rest or a longer note
breaks a group): the group's stems go one way, by where its notes lie on
average, to a beam sloping at most one space and kept at least two and a
half spaces from every head; sixteenths next to each other share a second
beam, and a lone sixteenth gets a short one. Ties are drawn between the
pieces of a note, to a tied note in the same bar, over bar lines, and over
the break between systems (to the end of one, from the start of the
next); a note tied in over a bar line has no accidental written, though
its accidental holds. Rests are drawn for each value; a bar that only rests has a
whole rest in its middle. The last bar ends with a double bar, or a repeat
sign when the piece repeats. Systems wrap to the window and scroll with
the wheel or to follow the cursor; the last one shown may be cut off.
Where not even one bar fits the width, as on a phone on end, the room for
the names goes from twelve to nine columns and the sixteenths are set closer,
just enough that a bar is whole (`score-spacing`); each system keeps the
width of its sixteenths, which the pointer and the cursor go by.

Keys: c d e f g a h write that note with the key's accidental (Norwegian
names: h is B, and b writes B flat; in English c d e f g a b, and b is B;
`letter-of-key`), in the octave nearest the note before
it on that staff (the first note of a staff is found near f4 in the G
clef and f3 in the F clef, so c d e give c4 d4 e4 or c3 d3 e3); 1 2 4 8 6
choose whole, half, quarter, eighth and sixteenth (and clear the dot); .
dots; 0 (or p) writes a rest; t, right after a note, writes it again tied
to it, and on a note the cursor was moved to ties it to the next or unties
it. Writing replaces what the note covers from the cursor; the rest of a
longer note it starts in becomes rest; a note longer than what is left of
the bar goes on in the next, tied; the cursor moves on after it, and
writing to the end of the last bar takes it on to a *spare bar* after the
last (item 194). The spare bar is shown, after the double bar that ends
the piece, so the next note has somewhere to go, but the piece does not
have it (`shown-score` is `stored-score` with the bar added while
`notes-spare` is set): it is not played, compiled or saved. The piece gets
it when a note is written there on any staff, by key, piano, mouse or
paste, or a rest is written there, or Insert is pressed there; any other
change made while the cursor stands in it (the tempo, an instrument, a
note elsewhere) leaves it out (`without-spare-bar`). It is gone when the
cursor leaves it, Ctrl-Delete there only lets go of it, and Space there
plays from the piece's last bar. So a piece written to its end ends at its
last note, with no empty bar to repeat. Changing the pitch of a note
or deleting it does the same to the notes tied after it. Up and Down move the note at the cursor a step
on the staff in the key, Ctrl with them an octave, Shift with them or + and
- a semitone (spelled as a musician would: e up is f, f sharp up is g, b
flat up is b). Right after a note is written these keys, and Delete, act
on that note, not on what follows at the cursor (item 050): the editor
remembers the note just written until the cursor is moved, highlights it
and names it in the status line, and Delete takes it back and puts the
cursor where it was. When the cursor was moved onto a note, 1 2 4 8 6 and
. also give that note the new length (a longer note writes over what
follows, a shorter one leaves rest). Left and Right go note by note across bars, Ctrl with them
bar by bar, Home and End to the first and last bar; Page Up and Page Down
change staff. Delete makes the note at the cursor a rest, Backspace the one
before; Insert adds an empty bar before the cursor's on every staff and
Ctrl-Delete removes it; Ctrl-C and Ctrl-V copy one staff's bar and paste it
on any staff. Shift with Left and Right selects a passage (with Ctrl, by bars;
Shift with Page Up and Page Down takes in more staves): from where the
selection began to the cursor and the end of the event there, on every
staff between (item 052). While there is one, Up and Down, Ctrl with them,
+ and - move every note that starts in it (nothing moves if one would leave
the 64 pitches), Delete makes it rest, and Ctrl-C and Ctrl-X copy and cut
it; it is shaded light (colour 15) behind the notes, and any move without
Shift ends it. Ctrl-C with no selection copies the cursor's bar on its
staff. Ctrl-V writes what was copied from the cursor on, a staff for each
staff copied, over bar lines with ties (`span-events` reads a passage with
tied notes as one; `put-span` writes it). The "Navn" button types a new
name for the piece (the same letters as cart names; Enter gives it, the
button again stops), which the game plays it by. ? shows every key over
the editor until ? again or a click, as in the other editors. Each note written or
changed is heard on its instrument (on channel 3) unless music plays, here
or from another editor. Every change is one undoable change of the whole
list of pieces.

The pointer and the widgets (items 090 and 125; the editor is made so a
ten-year-old can write a tune without being shown how). What a press on
the staves does follows the tool chosen, with the buttons Skriv, Visk and
Velg:

- *Skriv*, the pencil, which is chosen at first. One press on a rest writes
  a note of the chosen value at the height pressed and lets it be heard. It
  starts on that value's grid in the bar (a quarter on a beat, an eighth on
  an eighth), though never before the rest begins, so a note lands where a
  musician would count it and not on a stray sixteenth. A press on the head
  of a note already there (within a staff position of it) takes hold of
  it: the cursor goes to it and nothing changes; a press above or below it
  moves it to that height, at its own length. While the button is down the
  note written, held or moved follows the pointer up and down the staff,
  heard at each step; sideways changes nothing. Before the press a pale
  note (colour 13) with its name shows what the press would write or where
  the note would go; there is none on a note's own head.
- *Visk*, the eraser: a press makes the note at that time a rest, whatever
  the height, with the notes tied after it, and a drag does the same to
  every note it passes. The note the pointer is over is drawn red.
  The editor keeps the place under the pointer (the staves' `widget-hover`) and asks
  for a redraw only when it changes, so the pale note and the red one
  follow the pointer without a redraw at every move (item 144).
- *Velg*, select: a press puts the cursor on the sixteenth pressed and
  writes nothing; a drag along the staves selects the passage, as Shift
  with the arrows does.

Everything one press and its drag change is one undoable change
(`change-scores` replaces the change the press made, back to the pieces as
they were when it began). A pen or a finger does the same as the mouse (the
shell holds its press back until it is a tap or a drag; item 092), so one
tap writes a note.

Instruments (item 170). Each staff is an instrument, and a piece has one
to four of them, one for each channel. The button *+ Instrument* in the
top row adds a staff below the others (`add-part`: an instrument the piece
does not have yet, from `*new-parts*`), puts the cursor on it and, once the
staves are laid out with it (`open-due-staff-menu`), opens that staff's
menu under its name with the title "Hvilket instrument?", so adding an
instrument and choosing which is one step; with four staves the button is
dim and a press says why. Every instrument's name, left of its staff, ends
in ▾: a press on it puts the cursor on the staff and opens the staff's
menu (`menu`, `src/ui.lisp`; the editor's overlay, so Esc or a press outside
closes it and the keys write no notes meanwhile). The menu lists the seven
instruments and the two clefs with the staff's own marked, and "Fjern
notelinjen", which takes away that staff, whichever it is, with its notes
(`remove-part`; dim on a piece's only staff). A choice is one undoable
change, and a new instrument is heard. A staff with no notes yet takes the
clef its instrument is written in, the F clef for the bass and the G clef
for the others (`set-part-instrument`); one with notes keeps its clef, so
the notes stay where they are written. The names' column is 12 cells wide
(`names-width`), so "Klarinett ▾" stands clear of the bracket.

The widgets are in a panel over the paper, in rows of groups (`score-rows`), a cell between groups; a
group that does not fit goes on the next line whole, but a row that is less than a quarter too long
is made narrower instead. In a window narrower than four fifths of its
height, a phone's, they are four rows that fill the width instead
(`place-tall-score-rows`), and the palette's buttons are little higher than the others, so that
most of the screen is for the staves. The top row has what
is used most: play (green), the piece and a button for a new one,
*+ Instrument*, the tempo, repeat, and the toggle *Mer*. Nearest the staves is the palette, its buttons twice as high as the
others (`palette-height`): the three tools, lit while chosen; the five note values and the
dot, each a picture of the note drawn with the staff's own shapes and lit
while chosen; and rest, ♯, ♭ (pictures too) and Slett, which do what the
keys 0, +, - and Delete do. A picture button shows its key small in its
corner, and the note values' and the dot's buttons do what their keys do,
so on a note the cursor was moved to or the pencil took hold of they
change that note. With Mer on, a row between the two shows the rest: Navn
and Slett stykke, follow; key and time; the dynamic of the staff at the
cursor; and a button for every remaining
key, so a piece can still be written with a pointer alone (item 090): tie,
a step and an octave up and down, the previous and next note, insert and
remove a bar, copy, cut and paste. Each is a key button (`src/ui.lisp`):
it sends its key event through `editor-event`, so key and button share one
path; cut is dim without a selection and paste until something is copied.
Mer is off at first and remembered in the setting `:score-more`.

Below the staves is a piano (the sound effect editor's widget, `src/piano.lisp`) of two
octaves and a C, from c4 for a staff in the G clef and c2 for one in the F
clef, each white key with its letter in the user's language (c d e f g a h, or b), which is
also the key that writes it. A press writes that very note at the cursor,
with the chosen value, and moves on; a black key is a sharp in C major and
the keys with sharps and a flat in those with flats (`pitch-in-key`), and a
white key is plain whatever the key. A drag along it plays the keys it
reaches without writing them. The key of the note the keys change is shown
in colour, so the staff and the piano explain each other. The piano is
four lines of text high, or three or two, and is left out where it would
cost the staves a whole system they would otherwise show, unless two whole
systems still fit above it.

A piece with no notes yet says how to begin, in three lines on the paper
under its staves, where there is room, each broken to fit the paper. The status line names the place and
the note at the cursor (ciss4, ess4, h4, or in English c♯4, e♭4, b4), what a press does
with the tool chosen, how the game plays the piece, how many sound effects
and patterns are free once fewer than eight of either are, and that ?
shows the keys.

Every change turns the cart's pieces into sound effects and patterns
(`compile-scores`); since item 149 only the piece that changed is compiled
and installed again (`:reuse`: a piece EQ to the one before keeps what it
owns, and a note name is read once, `*note-parts*`). Drawing lays out each
bar's glyphs once and keeps them until the bar (pieces are immutable, so
EQ), the key, the clef or the size changes (`laid-out-glyphs`); each draw
only colours them, with the edited place and the eraser's worked out once. A pattern holds as many whole bars as fit in 32
sixteenths (two of 4/4 or 3/4, four of 2/4), each staff one sound effect of
that many notes, the speed from the tempo (`(round 7200 (* 4 tempo))`
ticks a sixteenth, so tempos are rounded to what the speed can play). A
note of n sixteenths is n notes of its pitch; where the next note on the
staff is the same pitch (going round to the start when the piece repeats),
its last sixteenth fades out so the two are heard apart. A staff that only
rests in a pattern has no sound effect there; a pattern where all do gets
one of rests, so it lasts its time. The same notes share one sound effect,
named `stykke-1-1` and on. The pattern block gets `:loop-start` and
`:loop-end`, or `:stop` at the end. What the pieces made before is
removed first; the new sound effects take the highest free ids and the
patterns the highest free block, so they keep their numbers from one
change to the next, and ids that code made with `sound` and `song` are left
alone. If they do not fit, the editor says so in the status line, keeps the
notes and leaves the sound as it was. The pieces record their ids (`:sfx`,
`:patterns`), and `*score-songs*` (set when the cart's data is copied to
the runtime and after every change) lets `music` and `song-start` find a
piece by name: `(music 'stykke-1)`. Space plays from the start of the cursor's bar with
the same command `music` sends, starting that far into the bar's pattern
(the `:music` audio command takes how many samples into the pattern to
start; `play-song` moves the players on that far), and a red line marks the sixteenth
playing. The editors take the music for ended only when the song has no
pattern and no `:music` command is still waiting for the audio thread
(`music-ended-p`; the audio state counts the commands sent and applied),
so the line is not dropped in the frames before the thread wakes. With
follow on, the editor follows the music before laying out, so the line
is there in the frame the music reaches a new system. The sound effect and music editors show what the score made;
changes made there are overwritten at the next change of the notes.

The code editor uses ordinary keys (arrows, Home/End, Ctrl-C/X/V/Z/Y,
Ctrl-F, Ctrl-S), not Emacs keys. It is Lisp-aware: auto-closing parentheses
and strings (right after an odd run of backslashes a character goes in as
typed, so `\"` in a string and `#\(`, `#\)`, `#\"` come out balanced; there
is no switch to turn auto-closing off), automatic indentation, matching-paren and current-form
highlighting, rainbow parentheses, syntax colouring, and Ctrl-Enter to
evaluate the top-level form at the cursor with the result shown beside it.
Argument lists and completion come from the live image.

A code file indented with tabs (Emacs's default) or saved with Windows line
endings is read the same as any other: the buffer turns each tab into
spaces up to the next 8-column stop (inside strings too) and drops the
return before each newline, and indentation counts any leading whitespace.
Once such a file is edited, saving writes it back with spaces and plain
newlines; a file that is not edited is saved as it was.

## Editors in a browser

Item 093 (`src/web.lisp`). `(web-start)` in the console, or `--web`
(`--web-port N`, `CLONSOL_WEB_PORT`, default 4080) on the command line,
serves the editors to a browser on the home network, so a phone with a pen
can edit the open cart from the sofa; `(web-stop)` stops. Nothing is
compiled for the browser (compiling clonsol to WebAssembly with ECL was
considered and set aside, item 095): the page is a canvas showing the
shell drawn here, and it sends its pointer and keys back.

- **Link.** Hunchentoot listens on every interface; the page (`/`) and the
  WebSocket (`/ws`) both need a random 128-bit token in `?k=`, compared in
  constant time, else 403; the WebSocket also needs the page's own
  `Origin` (item 154, see "Security"). The console shows the link, with the address
  this machine would reach the internet from (or `localhost`), and the link
  as a QR code in half blocks (`src/qr.lisp`); started with `--web`, standard output gets
  it too. One browser at a time: a second WebSocket gets 404 while one is
  connected.
- **A second seat.** A seat (`src/seat.lisp`, item 108) is one screen and
  its pointer: its UI surface and input model, mouse state, hover, held pen
  press, tab bar, notice and the stop button's place. Everything the shell
  keeps per screen is a slot of the seat in `*seat*`, never a special of
  its own. The window's seat (`*window-seat*`) uses `*ui*` and `*input*`
  as the platform sets them; the phone's seat has its own UI surface at its
  size (from `make-memory-ui`) and input model, and `with-seat` makes it
  current around the phone's share of each frame. The tab, editors and
  undo are shared, so the window and the phone edit the same thing; a
  notice shows only on the seat that caused it. Its UI font is 18 CSS
  pixels at the phone's pixel ratio times the text size the phone chose,
  and no larger than leaves 48 columns and 24 lines (item 190, see "Text
  and targets on the phone"); the size is worked out from the cell of one
  opened font (checked on one or two more) and the fonts
  are loaded once (item 150). The seat is laid out for a finger
  from the start (its input's pointer begins as `:touch`), so the first tap
  meets the widgets where the first frame showed them.
  Entering a seat lays the current editor out for it and leaving lays it
  out for the seat before (`*enter-seat-hook*`, `layout-shell`), so each
  meets the widgets where it shows them. A canvas (the sprite sheet in the
  sprite and map editors and the sheet picker) is a texture of the
  renderer that made it, which another renderer cannot draw, so each UI
  keeps its own for each owner (`ui-canvas`), destroyed with the UI.
- **What the phone may do.** No console, code editor or run: its tab bar
  leaves them out (item 190), presses on them are dropped all the same,
  F-keys are not sent, and while the window shows the console or the code
  the phone can only choose another tab (its view says so) or open the
  list of games from the name in its bar and press in the list, which
  takes that press or closes (keys stay dropped there, so a new game is
  named from an editor's tab). Global keys (Ctrl-R, Ctrl-S, Esc) are not taken from it;
  saving is the ↓ Lagre button.
- **Threads.** Hunchentoot's threads only parse messages (`size`, `down`,
  `move`, `up`, `cancel`, `wheel`, `char`, `key`, `ack`, `sound`; anything
  else is dropped) into a mailbox, each tagged with its browser, since a
  page sends its first ones before the main thread has taken in the
  connection; the frame loop drains it on the main thread
  (`web-frame`, after the keys). Frames leave through a sender thread with
  its own mailbox, so a slow network never holds up a frame.
- **Frames.** Every `request-redraw` counts (`*redraw-count*`); when the
  count changed, at most 15 times a second and only once the phone has
  shown the last frame (`ack`), the phone's shell is drawn and its pixels
  read back into one of two buffers made with its UI. The sender thread
  compares them with what the phone shows, gives the older buffer back, and
  sends the bands of rows that changed (rows less than 16 apart join one
  band) as PNG (zpng, filled as a flat array of bytes): a 10-byte header (0
  for a band; x, y, width, height as 16-bit numbers; whether the band ends
  the frame) and the PNG; when nothing changed it tells the main thread, as
  an `ack` would. So the frame loop only draws and reads back (item 150). A
  whole 2200×1000 frame is about 110 ms and 110 KB; a changed button about
  2 KB. A change the phone makes marks the window for a redraw without
  counting one, so the phone does not draw it twice. Until item 143, a move
  of the window's mouse still counts, so the phone's shell is drawn and read
  back, though nothing is sent; a playing editor counts only when the note,
  pattern or sixteenth playing changes (item 144).
- **Sound.** A binary message starts with its kind: 0 a band of the screen
  (then the header above), 1 a block of sound (then 16-bit little-endian
  samples at 22050 Hz), 2 the text size the phone got (see "The page"). The page starts its AudioContext at the first touch
  (browsers allow sound only after one) and plays each block as a buffer
  scheduled right after the last, starting 0.1 s ahead; when it is more
  than 0.4 s behind, blocks are dropped until it catches up, so a stall
  never turns into growing delay. AudioWorklet would need HTTPS, which the
  home network does not have. A button on the page chooses where sound
  plays (both, the phone, the computer) and is remembered by the browser.
- **The page.** The canvas fills the visible window (`100dvh`, since `100vh`
  is taller than the window while a phone shows its address bar), and its
  pixels are its box on screen times the pixel ratio, which is the size
  it reports. Pointer events come with their kind (pen, touch, mouse) at
  their place in that box, scaled to the canvas's pixels, so the frame and
  the pen agree however the browser sizes the box; two fingers scroll both
  ways (a wheel step for every 40 CSS pixels up, down or sideways; item
  139); a press says which button made it (item 138); a
  second finger cancels the first's held press. One button at the right
  edge (⋯) shows the others, so they cover little of the editors (item
  190): A− and A+, where sound plays, and the keyboard. A− and A+ step
  the text size (60 to 250 percent, kept by the browser), which the page
  sends as the fourth number of `size`; clonsol answers with the size the
  screen had room for (a binary message of kind 2, then the percent as a
  16-bit number), and the next step goes from that, so each press changes
  what is seen while it can. The keyboard button brings up the keyboard:
  printable characters come as `char` (a key and its text, as SDL gives
  both), named keys and Ctrl chords as `key`. The page reconnects
  every two seconds while the connection is lost, and frames are drawn in
  the order they came.
- **Losing the phone.** A disconnect releases everything the phone held,
  forgets keys and text it sent that were not yet used (as a new connection
  does), and frees its surface; the cart is left as it was.
- **On the tailnet** (items 123 and 124). `--web-url URL` (`CLONSOL_WEB_URL`,
  or `(web-start :url ...)`) is for a proxy in front: the server listens on
  `127.0.0.1` only and the link, in the console and its QR code, is at
  URL. Behind `tailscale serve`, `--web-owner LOGIN` (`CLONSOL_WEB_OWNER`,
  `:owner`; only with a URL, else a usage error) replaces the token: a
  request is let in when its `Tailscale-User-Login` header, which
  `tailscale serve` sets from the visitor's login and does not take from
  the visitor, is LOGIN (compared without case); others get 403 with a
  line saying the editors are only for the machine's owner. The link is
  then the bare URL, the same every time. Behind another proxy, or without
  an owner, the token stays, and without it the page answers 403 with a
  line saying the link is incomplete. A process on this machine could send
  the header itself, as it could use Slynk.


**Targets for a pen and a finger** (item 136). The editors' rows of
widgets are a line and a little room high for the mouse, and two lines high
when the seat's pointer was last a pen or a finger (`row-height` follows
`pointer-kind`), as the sheet music editor's palette already was; a
picker's scroll bar is a line of text wide for them. The layouts already
leave out what does not fit (headings, the piano, «Mer»), so at a phone's
sizes, 1500 by 700 and 2000 by 900 with the font the phone gets, every
widget of every editor is inside the window, two lines high, with the
content areas still large; a test checks it, and that the mouse keeps
one-line rows. The sprite editor's flags have room for their number at every
font size from 8.

**Text and targets on the phone** (item 190, from the user's first hour
with a folding phone and its pen: things were too small and hard to get
about in). Item 136's sizes were checked at the font a pixel ratio of 1
gives; at a phone's 2.6 the font was 15 CSS pixels, the tab bar 19 high,
a palette swatch 15 wide and a map tile 6, and on the phone's narrow outer
screen the 94 columns left a font of 7. Now:

- The phone's font is 18 CSS pixels (`*web-points*`) times the text size
  chosen on the phone, 100 percent to begin with, and no larger than
  leaves 48 columns and 24 lines (`*web-columns*`, `*web-rows*`,
  `web-font-size`), which every editor fits in with a pen's rows; a test
  lays out every editor for a folding phone's four screens (inner and
  outer, on end and on its side) at four text sizes and finds every widget
  inside.
- A row of widgets under a pen or a finger is two lines high, or the 48
  CSS pixels a finger needs where larger text makes that less
  (`seat-touch-row`, set from the phone's pixel ratio; `row-height`), so
  larger text does not cost the content areas their room. The window's
  seat, whose pixel ratio is not known, keeps two lines.
- The tab bar's rows are rows of widgets, its two rows come where one
  does not fit, and the phone's leaves out what the phone may not press
  (see "Shell details").
- A pen steps a number field from a third of it; the palette's swatches
  are a row high; a map tile and a picker's smallest sprite count pixels
  by `pixel-scale`; the sprite editor's tools take two columns in a low
  window and two rows in a tall one; a tooltip longer than the screen is wide is broken into lines;
  the sound effect editor's waveform and effect buttons share the width of
  their panel, and the sheet music editor's widgets that of the window, in
  rows that are filled (`place-row`).
- Below 94 columns labels are still cut short in places (items 178, 044);
  the text size is the user's to trade against that.

## Games in a browser

Epic "Play finished games in a browser" (items 096–103 and 203). The SBCL image
stays the console; a finished game is exported as a web page that plays it
with ECL compiled to WebAssembly. The page's window, drawing, input and
sound are raclette's (item 203), the Common Lisp library of windows and
drawing that also builds the page.

- **What runs in the browser.** Only what a game needs: `clonsol/player`, a
  second ASDF system of the pure-Lisp files (package, compat, state,
  messages, safe-points, text, palette, gfx, font, input, sprites, synth, sfx,
  music, score, audio-mix, game, cart-data, player). No SDL, threads,
  Slynk, debugger, editors, uiop or book toolkit. `compat.lisp` holds every
  implementation-specific call those files make; parts the console and the
  player share were split out of the console's files (`safe-points.lisp`
  from `queue.lisp`, `audio-mix.lisp` from `audio.lisp`, `game.lisp` from
  `loop.lisp`, `cart-data.lisp` from `cart.lisp`), not stubbed.
- **The player** (`player.lisp`, item 098) is called from outside once a
  frame: `player-load` takes a `.cart` bundle's text, `player-frame` runs
  UPDATE and DRAW once and renders exactly that frame's samples (22050 a
  second at 30 and 60 fps, the remainder carried; the page asks for none,
  since raclette takes the sound as it is played), `player-pixels` gives
  RGBA, `player-key` and `player-pad` take input. An error stops the game
  and shows its text in Norwegian; there is no restart panel. A new cart
  starts with no key held. It runs in SBCL too, which is what the checks
  compare with.
- **Built by raclette.** raclette is a flake input; its `lib.webPage` takes
  the ASDF system `clonsol/page` (`clonsol/player` and `web/page.lisp`)
  and gives a page, with its files beside it or as one HTML file
  (`nix/web-player.nix`). It has what items 096 and 103 worked out here: ECL
  and GMP built for wasm32 with Emscripten, the garbage collector's
  `--spill-pointers`, and every Lisp file compiled ahead of time by the
  host's ECL. As bytecode a frame took 80 ms; compiled it takes 3–6 ms.
  Fixnums are 30 bits (`most-positive-fixnum` 536870911). Cart code is
  loaded from its text as bytecode when the page starts.
- **The page** (`web/page.lisp`, `web/index.html`, items 100 and 203). A
  raclette program: each frame of the screen it hands the keys, the mouse
  and the first two controllers (with their left sticks) to the player, runs
  the game's frames that are due, copies the screen to an image and draws
  it scaled by whole numbers of the screen's pixels. Drawing is what takes
  time, so a page that has fallen behind catches up with up to four frames
  that are not drawn (`player-frame` without DRAW: the buttons and UPDATE
  move on, the screen is left) and draws only the last, so the picture gets
  jerkier but the game keeps its speed; further behind than that it slows
  down (item 125). A cart should therefore change its state in `update`,
  not in `draw`. A frame of the screen with no new frame of the game, every other one
  at 30 a second, is not drawn at all (`keep-picture`): a second of `arkade` or
  `plattform` then takes about 35 ms of script where it took 55, and of
  `reveild` 107 where it took 140 (headless Chromium, 2026-12-27). The game waits for the first key or touch, since a browser
  plays no sound before it. Sound: a raclette sound stream takes blocks from
  `render-safely` as they are needed; 60 ms wait to be heard, and each frame
  that takes longer than what waits makes it 30 ms more, up to 300 ms, so a
  slow machine soon has a head start that covers its slowest frames
  (item 125). An error is written over the page by raclette. The HTML around
  the canvas has the title, the author, the cart as base64 and a phone's
  touch buttons, which press keys. The page exposes raclette's handle as
  `window.clonsol` for checks; `evaluate` runs Lisp in it.
- **Export** (`export-web.lisp`, item 101). The player is built once by
  Nix (`packages.web-player`) and the wrapper sets `CLONSOL_WEB_PLAYER_DIR`;
  `(export-web)` fills the page with the language, the cart's title, author and saved
  bundle (base64) and writes a folder (`index.html`, `raclette.js`,
  `raclette-web.js`, `raclette-web.wasm`, the cart, `LISENSER.txt`, or `LICENCES.txt` in English) for a web site; `:path` names
  that folder, with or without a slash at the end (item 157);
  `(export-web :single-file t)` writes one `.html` with the player inlined,
  which also opens from the disk; given a folder (a slash at the end, or
  one that exists) as `:path`, it writes `<cart>.html` inside it. A folder does not open from `file://`:
  browsers refuse to fetch the `.wasm` beside such a page. Sizes: 10.5 MB of
  wasm (3.3 MB gzipped); the single file 16.1 MB (4.8 MB gzipped). Before
  raclette, whose fonts and drawing are most of the difference, they were
  6.9 MB (2.4) and 10.8 MB (3.3).
- **Same game** (item 099). `checks.web-player` plays every example cart in
  SBCL for 300 frames with a key script, writes its page as `(export-web)`
  does (`web/replay-sbcl.lisp`), and plays the same in headless Chromium
  (`web/browser-check.mjs`): the screens must be the same, the canvas must
  show them, and then the page must run by itself at the cart's rate with
  its sound, with every request but its own files refused. A single file is
  opened from `file://`, and the touch buttons, two controllers and an error
  are tried. Carts that call `cl:random` differ, since SBCL and ECL give
  different sequences, until clonsol has a generator of its own.
- **What costs time** (measured with `reveild`, item 123, under Node and
  in headless Chromium). The player is built without optimisation, so
  drawing is slow next to SBCL: an 8x8 sprite or map tile that is drawn
  costs about 0.13 ms, a small `rectfill` or `line` about 0.05 ms with the
  bytecode that calls it, and a `tilemap` call over a screen of empty
  tiles about 1 ms. A screen of 90 tiles and 50 other sprites is then half
  of a 33 ms frame. `reveild` first took 46 to 122 ms a frame; with rock
  filled by rectangles, no sprites for dithering and no second pass over
  the map for the cave's light it takes 20 to 26 ms, and its recorded play
  of 3446 frames averages 22 ms in Chromium, 4 % of the frames over 33 ms.
- **Where a frame goes** (items 151 and 152). `(player-timing t)` through
  `window.clonsol.evaluate` makes each frame add the time of UPDATE, DRAW, the sound
  and `player-pixels`; `(player-timing)` gives the milliseconds a frame.
  Measured in headless Chromium with Chromium's profiler as well, the
  cart's bytecode was the smaller share: in `reveild` a fifth of the time,
  in `plattform` a hundredth. The runtime's share came down by keeping
  ECL from making numbers on the heap: a coordinate (`coord`) is a
  `(signed-byte 30)`, a fixnum on wasm32, where a `(signed-byte 32)` made
  every sum a boxed integer; `player-pixels` takes the palette apart once a
  frame, not each pixel's ARGB value (a bignum on wasm32); sprites and the
  map are copied row by row with declared types (item 151); `text` finds
  glyphs as bytes by character code. ECL does not inline structure
  accessors (each `ds-` read is a call through a JavaScript trampoline),
  stores every single float in a structure as a float object, does generic
  arithmetic on a constant (it reads it from its symbol) and on any
  intermediate result whose type it is not told, and calls a function for
  `sbit` and for `truncate` of a float. So (item 167) the primitives read
  the clip rectangle and the draw map into locals once a call (`with-clip`,
  with `clipped-plot` and `clipped-span`); sprites and tiles test
  transparency in a fixnum mask (`transparent-mask`); `literally` puts a
  constant into the code as a number; `render-voice` reads a voice into
  declared locals, renders the block and writes the voice back once; and
  `clip-sample` rounds a sample to even from its truncation, a C cast in
  ECL (`truncate-single-float` in `compat.lisp`). The arithmetic is the
  same, so SBCL and the player give the same samples and pixels as before.
  After it a frame of `reveild` took 6 ms and one of `plattform` 0.5 ms,
  and `reveild` spends most of it in the cart's own code.
- **What raclette costs** (item 203). The same carts in the same Chromium,
  with clonsol's own player and with raclette, in milliseconds of script a
  second: `arkade` 44 and 55, `plattform` 32 and 51, `reveild` 260 to 330
  and 140. A light cart pays for a frame of raclette's at each of the
  screen's 60 a second. A heavy one gains more, since raclette builds ECL
  with WebAssembly's own exceptions: before, each call that might meet a
  `longjmp` went through JavaScript, 40 % of the time of `reveild`. A
  browser has to know them (Chrome 95, Firefox 100, Safari 15.2). A
  colour is a bignum on wasm32 whenever it is not in a variable of its
  type, which `copy-screen` sees to.
- **Licences** (item 102). ECL (LGPL-2.1-or-later) and GMP
  (4.2.1, the one bundled with ECL, LGPL-2.1-or-later) are linked statically, so every
  export carries `LISENSER.txt`: their notices and where to get what is
  needed to rebuild the player with a changed ECL or GMP (ECL's release and
  its hash, clonsol's and raclette's addresses and revisions).
  `nix/web-player.nix` puts the full text of every licence after it, the
  LGPL's, the OFL's and those of the permissive parts, taken from the sources the player is
  built from. The page has it all too, behind the button `Lisenser`, since a
  single file is passed on without the text file beside it. ECL's source is
  attached to each release; `web/ecl-source.sha256` names it, and the player
  does not build if that is not the ECL it uses.
  The game's own code and data stay the author's. clonsol itself is under
  the MIT licence (`LICENSE`), whose text `LISENSER.txt` also carries. The player comes with
  `LICENCES.txt` too, the same without its Norwegian preface, which a game
  exported from an English clonsol gets.

The editors in a browser without the computer are a later epic (items 095,
104–107), expected to be partial: no restart panel frames, stepper,
watchdog interrupts or Slynk.

## Language policy

- **API and code:** English. clonsol's own source, its API, its console
  commands and the button names are English, like Common Lisp itself.
- **Everything the user reads:** Norwegian (bokmål), using the vocabulary of
  the book translation, or English, using the book's own: menus, tooltips,
  the restart panel, error explanations, the welcome screen, the tutorial
  and the guides. Where this document quotes a text it is the Norwegian one.
- **A message table for each language.** All user-visible text lives in
  `messages.lisp` (`*norwegian-messages*`) and `messages-en.lisp`
  (`*english-messages*`), keyed by keyword, so wording can be reviewed in
  one place. A text added to one is added to the other: the tests check that
  the tables have the same keys, that each pair takes the same FORMAT
  arguments, and that texts split into lists have as many parts. `msg` reads
  `*messages*`, the table in use, through a hash table made
  from it, made again when the variable holds another list; a
  text is changed by defining the variable again, not the list in place.
- **The API's descriptions** (item 040) live next to them:
  `*descriptions*`, the Norwegian or the English table, holds one line for
  each exported symbol of
  `clonsol` and `clonsol-toolkit`, in the wording of `docs/funksjoner.md`
  and `docs/en/functions.md`,
  and is what the code editor's Ctrl-H and the argument hints show. The
  docstrings stay English for developers. A test fails when an export has
  no description.
- **Choosing the language.** `main` calls `start-language` once, before
  anything is drawn: widgets keep the labels they are made with, so the
  language does not change while clonsol runs. It takes the first there is
  of `--language no|en`, `CLONSOL_LANGUAGE`, what `(use-language :en)` saved in
  the settings, and `*default-language*`, which `build.lisp` sets from
  `CLONSOL_LANGUAGE` when the executable is built. So there is an executable
  for each language (see "Nix" and "Release builds"), and either can be told to
  use the other. A game exported as a web page keeps the language of the
  clonsol that exported it: the page's `lang` attribute has it, and
  `web/page.lisp` reads it from the file `/language`.
- **What the language decides besides the texts:** the notes' names and the
  keys that write them (h or b), the names new pieces and games get, which
  example carts the source tree gives (`carts/` or `carts-en/`), and the name
  of the licence file beside an exported game. `sdraw-loop` ends with
  `(abort)`, as in the book, or `(avbryt)`, as in its translation, in both.
- **Guides and example carts** are written in each language: `docs/` and
  `carts/`, `docs/en/` and `carts-en/`. The English carts have English
  names (`plattform` is `platformer`) but the same sprites, maps, sounds and
  behaviour, so a change to one is made to the other. The getting-started
  manual (`docs/kom-i-gang-med-clonsol.html`,
  `docs/en/getting-started-with-clonsol.html`) is built outside this
  repository, with screenshots of clonsol in each language; its game is
  Krystallhula in one and Crystal Cave in the other.
- **The compiler's warnings** are said in the user's language too (item 133, see
  "Console and streams"): a line of clonsol's, and only where no sentence
  covers the warning, SBCL's English text after it, as the restart panel
  does for errors.
- **Carts** may use Norwegian names freely in either language; symbols with æ, ø and å work in
  SBCL.

## Nix

The flake mirrors spectacl and clint:

| Output | Contents |
|---|---|
| `packages.default` | the `clonsol` executable, built with `save-lisp-and-die` (`dontStrip`), wrapped with `makeWrapper` so OpenSSL (cl+ssl, through Hunchentoot) is on `LD_LIBRARY_PATH` when the saved core reloads its foreign libraries (by soname: without it a distribution's own `libssl.so.3` is opened and the image faults at start), so `RACLETTE_SDL3` names nixpkgs' SDL3, and so `CLONSOL_FONT_DIR` points at the JetBrains Mono package; example carts in `share/clonsol/carts`; a desktop entry and icon |
| `packages.clonsol-en` | the same in English: `nix/package.nix` with `language = "en"`, which sets the language it starts in and which guides and example carts it has |
| `apps.default` | runs the executable |
| `devShells.default` | SBCL from `sbcl.withPackages` with `raclette` (from its flake), `slynk`, `dissect`, `fiveam`; `jetbrains-mono`; `spectacl` and `clint` from their flakes; `go-task` |
| `packages.web-player` | the page that plays a game, built by raclette's `lib.webPage`, which `(export-web)` copies (see "Games in a browser") |
| `checks` | build, unit tests, headless smoke tests with `SDL_VIDEODRIVER=dummy` and `SDL_AUDIODRIVER=dummy`, clint on `src/`, and the example carts' pages played in headless Chromium (`web-player`) |

`sb-concurrency` and `sb-gray` are SBCL contribs and need no packaging.
Libraries missing from nixpkgs are packaged under `nix/` with
`sbcl.buildASDFSystem`. `flake.lock` pins nixpkgs.

Targets: x86_64 Linux first (the development machine runs Fedora with Nix);
aarch64 Linux and Darwin are kept in the system list.

**Installing for the user** (item 033). The package installs
`share/applications/clonsol.desktop` and a scalable icon, so with
`nix profile install` clonsol appears in the desktop's application menu
(Nix's profile script puts `~/.nix-profile/share` on `XDG_DATA_DIRS`); the
`executable` check validates the desktop file. The wrapper also sets
`CLONSOL_CLINT` to clint from the flake for the code hints. Carts, backups
and settings live under the user's XDG directories, never in the store, so
`nix profile upgrade` keeps them. On the first start (no carts directory
yet) every example cart is copied among the user's own and the console
says welcome; `(help)` prints a summary of keys and commands, and
`docs/brukerveiledning.md` is the Norwegian user guide and
`docs/funksjoner.md` the Norwegian reference of the runtime API, and
`docs/musikk.md` explains the two ways of making music with the examples
`arkade` and `notestykker` (item 049). `docs/en/` has the three in English
(`user-guide.md`, `functions.md`, `music.md`). Each package installs those of
its language in `share/doc/clonsol`, with the getting-started manual; the
release packages have the same four files in `docs/`.

## Windows

There is no Nix on Windows, so `windows/clonsol.ps1` stands in for the
flake: `setup` fetches SDL's official release DLL, the raclette that
`flake.lock` names (as a local project of Quicklisp),
JetBrains Mono and a Quicklisp pinned to one dist into `.windows/`
(ignored by git), and compiles the dependencies; the other commands run it
first when something of it is missing, or when `flake.lock` names another
raclette than the one fetched; `test`, `dev`, `run` and
`build` load `windows/init.lisp` (that Quicklisp, the source tree, and
`:hunchentoot-no-ssl`, since clonsol serves only plain HTTP) before the
usual `test.lisp`, `dev.lisp` or `build.lisp`; `package` puts
`clonsol.exe`, `SDL3.dll`, `fonts/`, the example carts and the guides in
`dist/clonsol-windows-x64-<language>/` and zips it, once for each language.
No C compiler is needed. raclette
finds `SDL3.dll` beside `clonsol.exe`, and with no wrapper to set
`CLONSOL_FONT_DIR` and `CLONSOL_EXAMPLES_DIR`, `fonts/` and `carts/` beside
the executable are used when they exist. `.gitattributes` checks every
text file out with LF line ends, also on Windows: a CR before a newline
breaks FORMAT's `~<newline>` directive. The release workflow builds the zip
(see "Release builds").

What differs on Windows, each a `#+win32` branch: `fsync-path` flushes a
file with `FlushFileBuffers` and needs nothing for a directory, and
`rename-path` uses `MoveFileExW` with replace and write-through (POSIX
`rename` replaces a file; the CRT's does not); `random-token` reads
`BCryptGenRandom`; `condition-errno` matches the Windows error texts SBCL's
stream and file errors carry; and Slynk uses the `:spawn` style with
evaluation handed to the main thread (see "Threading model").

## Release builds

`nix build` makes an executable for the machine it runs on, wrapped to find
its libraries in the Nix store, so it cannot be handed to someone without
Nix. What is handed out comes from `.github/workflows/release.yml`, which
runs when a GitHub release is published (or by hand, keeping the packages
as the run's artifacts only) and attaches to the release, each in Norwegian
(`<language>` is `no`) and in English (`en`), with the executable, guides,
example carts and licence file of that language:

- `clonsol-<version>-linux-x64-<language>.tar.gz`, built by `linux/clonsol.sh
  setup|test|package` on Ubuntu 22.04, so it runs on any distribution with
  glibc 2.35 or newer. As on Windows, SBCL and a pinned Quicklisp build it
  (`linux/init.lisp`, with `:hunchentoot-no-ssl`), not Nix. `setup`
  builds SDL3 from its release
  source into `.linux/` (ignored by git), and fetches raclette as on Windows, with the headers of every
  video and audio back end SDL has, which SDL opens only when it starts,
  so the package uses whatever X11 or Wayland, GPU driver and sound server
  the system has. The package holds `lib/` (the executable and SDL3), `fonts/`, the example carts, the guides, and a
  launcher script `clonsol` that puts `lib/` on `LD_LIBRARY_PATH` and
  sets `CLONSOL_FONT_DIR` and `CLONSOL_EXAMPLES_DIR`.
- `clonsol-<version>-windows-x64-<language>.zip`, from `windows/clonsol.ps1` on
  `windows-latest` (see "Windows").

Each package is unit-tested, with the tests' time limits checked
(`CLONSOL_TIMING_TESTS=1`), then started alone with `--selftest` on SDL's
dummy drivers (`linux/check-package.sh` for Linux, also in Debian and
Fedora containers); only when both pass are they attached.

Each package carries `LISENSER.txt` (`LICENCES.txt` in English), the licence of everything it holds,
since the executable holds SBCL and every Lisp library clonsol loads, and
the libraries beside it hold more. `scripts/licenses.lisp` writes it after
the build, in an image that loads clonsol as `build.lisp` does: a
preface in the package's language, clonsol's `LICENSE`, the native components' licences
the platform script gathered (SBCL's `COPYING`, SDL3's, JetBrains Mono's OFL, the OFL of the fonts in raclette, the Quicklisp client that `init.lisp` loads), ASDF's,
and then every loaded library's, raclette's with the notices of what it is ported from: its licence files, else its
README's licence section and the notice at the top of its sources, else the
licence its `.asd` names. A library with none of these stops the build.
The native texts come from the same source releases the libraries were
built from. Every licence is permissive, so the packages may be passed on
freely with that file; nothing GPL is linked in (`cl+ssl` is left out by
`:hunchentoot-no-ssl`, and QR codes are clonsol's own).

## Testing

- **Unit tests** (FiveAM) for every pure subsystem: drawing primitives and
  sprites against golden framebuffers stored as hex text in `tests/golden/`
  (rewritten with `CLONSOL_UPDATE_GOLDEN=1`, then reviewed; the same encoding
  as carts), font glyphs, input state from synthetic events, synth output
  (frequency by zero crossings, amplitude, no clicks), sequencer timing,
  cart round trips, editor commands driven by synthetic input.
- **Time limits** (a redraw within a frame, synth rendering much faster
  than real time, the frame loop's rate) are checked only with
  `CLONSOL_TIMING_TESTS=1`, and are skips otherwise: on a machine busy
  with other work, as when `nix flake check` builds several checks at
  once, they fail for no fault of the code. The rest of those tests runs
  either way, as do bounds that load can only help to meet (the frame
  loop takes at least as long as its frames, and drops at least the
  frames a slow one costs). `task test-timing` checks the limits, and
  the release workflow's unit tests do (see "Release builds").
- **UI rendering tests** draw editor and panel screens on a raclette window
  in memory, which needs neither SDL nor a display, and check layout properties (text positions, clipping, scaling)
  rather than exact antialiased pixels.
- **Headless smoke tests** run the real frame loop with SDL's dummy drivers:
  start, run example carts for some frames, trigger errors and restarts,
  interrupt a loop, exhaust the stack.
- **Live tests** against the Slynk server with spectacl (item 032).
- **A test file for every source file:** `tests/NAME.lisp` for
  `src/NAME.lisp`; `tests/test-files.lisp` fails on a source file without
  one, except the few small files listed there whose tests share a file
  (`tests/runtime-basics.lisp`, item 115).
- **Load order:** `tests/load-order.lisp` fails on a call into a file that
  loads later (see "Subsystems and source layout").
- **Lint:** clint on `src/` in `nix flake check`.
- **Looking at the UI without a display:** `scripts/ui-shots.lisp` starts
  clonsol's shell on an in-memory surface, without a window, sound or
  Slynk, and gives a scenario file the keyboard (`key`, `text`), the
  pointer (`click`, `drag`, `bar`, `click-widget`) and `shot`, which writes
  what the window would show as a PNG. Input goes through the input model
  and `handle-keys`, as the window's does. It is a tool for reviews, not a
  test: nothing in `nix flake check` runs it. The restart panel waits for
  the user inside the frame where the error happened, so a scenario says
  beforehand what the user does there (`in-panel`, run through
  `*panel-chooser*`; `frame` then gives the keys and the pointer to
  `handle-panel-input`; item 189). It does not step the inspector's nested
  loop or draw a running game's screen (item 185).

## Security

Slynk listens on `127.0.0.1` only. Helping from another machine goes
through an SSH tunnel. The browser view (item 093) is the one thing that
listens on the network, and only when started: anyone with its link (and
its token) on the same network can change the open cart through the
editors, but cannot evaluate code, since the console, the code editor and
running the cart are not offered there. The link is plain HTTP on the home
network; across other networks, use an SSH tunnel, or serve it on Tailscale over
HTTPS (`--web-url` and `--web-owner` behind `tailscale serve`), without a
token, to the machine owner's Tailscale login only (items 123 and 124). Where each rule is enforced
(`web.lisp`, item 154): the token, or the owner's login, in
`web-allowed-p`, for the page and the socket alike; the socket is opened
only for a request whose `Origin` is the page's own (the address given
with `:url`, else the request's `Host`), in the acceptor's
`acceptor-dispatch-request`, so another site's page open in the same
browser cannot use the owner's login; a `size` larger than 4096 by 4096,
or with a text size outside 50 to 300 percent, is not read
(`parse-web-message`); the console, the code tab and the run button cannot
be pressed (`web-press-allowed-p`; while the phone has the list of games
open over one of those tabs the list takes the press, or closes, and
nothing under it does: item 190), keys and text sent
while the window shows one of those tabs or before the phone has a UI are
dropped (`apply-web-event`, `web-keys`), and what the phone had sent and
was not yet used is forgotten when a browser connects and when it goes
(`clear-web-keys`). Cart data files are read with `*read-eval*` off and
validated; cart code is trusted, as it is the user's own program. A cart
someone else made is not: `import-cart` only checks its file names, and
opening it compiles and runs its code with the user's rights.

## Open questions

Recorded as assumptions until answered:

- **Notes in the translation.** Settled in item 029: the book stays as it
  is; `backlog/book-toolkit-checklist.org` records where clonsol differs.
- **Book toolkit licence.** Settled in item 028 by not copying: the toolkit
  is written anew from the behaviour the book shows, except PPMX, whose
  definition is printed in chapter 14 of the book.
- **Games.** Settled in item 030: the tutorial builds a catch game.
- **Slynk and the main thread.** Decided in item 004: polling with the
  `:fd-handler` style (see "Threading model").
- **Cart code and spectacl.** Whether spectacl's edit commands can work on
  cart code files directly; decided in item 032. With carts as ordinary
  `.lisp` files they are expected to.
