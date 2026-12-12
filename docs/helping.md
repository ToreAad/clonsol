# Helping from Emacs and spectacl

clonsol runs a Slynk server inside its image, so a helper in Emacs (SLY), or
an agent using spectacl, can look at the running console and the cart being
made, and change it while the game runs. Requests run on clonsol's main
thread between frames, so a redefined `draw` shows on the next frame.

## Connecting on the same machine

clonsol listens on `localhost:4005` (only on this machine). Another port:
`clonsol --slynk-port 4010` or `CLONSOL_SLYNK_PORT=4010`; no server:
`clonsol --no-slynk`. The console's first lines say which port it uses.

In Emacs with SLY: `M-x sly-connect`, host `localhost`, port `4005`.

From a shell: `spectacl ping` (or `spectacl --port 4010 ping`).

## Connecting from another machine at home

Slynk never listens on the network. Use an SSH tunnel instead:

1. On the machine clonsol runs on, start the SSH server once
   (on Fedora: `sudo systemctl enable --now sshd`).
2. On the helping machine:

   ```shell
   ssh -N -L 4005:localhost:4005 user@clonsol-machine
   ```

   Leave it running; it forwards your `localhost:4005` to clonsol's.
3. `M-x sly-connect` to `localhost` port `4005`, or `spectacl ping`, as on
   the same machine.

## Where the cart is

Each cart is a directory of Lisp files under
`~/.local/share/clonsol/carts/<name>/` (`main.lisp` holds the code), in the
package `cart.<name>`. In SLY, `(in-package :cart.pong)` or
`M-x sly-mrepl-set-package` makes the REPL work in it; spectacl takes
`--package cart.pong`.

- **Redefining**: open the cart's `main.lisp` in Emacs and press `C-c C-c` on
  a `defun`, or evaluate a new `defun` in the REPL. The running game uses it
  on its next frame, and `defvar` values are kept.
- **Editing the file**: when you save `main.lisp` in Emacs, clonsol takes the
  new text in within a second and its code editor shows it (unless the file
  was changed in clonsol too since it was last saved; then clonsol keeps its
  own text, and saving in clonsol makes a backup of yours). Taking the text
  in does not compile it: use `C-c C-c` or `C-c C-k`, or `(reload-cart)` in
  either REPL.
- **Finding definitions**: `M-.` and `spectacl find-definition` go to the
  cart's file for code that was saved in clonsol (Ctrl-S). Code changed in
  clonsol but not saved is compiled from a copy under
  `~/.cache/clonsol/unsaved/`, and that is where they go then: save first.

## Errors

An error in the game opens clonsol's restart panel in its own window, for
the user to deal with. To get the errors in SLY's debugger instead while
you are connected, evaluate `(setf clonsol:*errors-to-sly* t)`; `nil` turns
it back. Forms you evaluate from SLY always report their own errors to SLY.

The panel can also run a single call again (r, or `(restart-frame)` from
the console) once its function is fixed, like sldb's restart frame.

Changing a `defstruct` while a game runs leaves the game's old values with
the old layout; the panel offers "Start spillet helt på nytt"
(`reset-cart`). Classes are friendlier for live work: redefining a
`defclass` updates existing instances, and a method on
`update-instance-for-redefined-class` can fill in new slots, so a game
written with CLOS keeps its state through such changes.

## spectacl

All of spectacl's query commands work on cart code, for example:

```shell
spectacl --package cart.pong signature treffer-racket
spectacl --package cart.pong doc innenfor
spectacl --package cart.pong find-definition flytt-ball
spectacl --package cart.pong eval '*poeng-venstre*'
spectacl --package cart.pong eval '(defun draw () (cls 9))'
```

`replace-symbol`, `insert-before`, `insert-after` and `recompile` work too,
with one limit: **they fail with "Unable to scan top-level form" for a
definition that has a non-ASCII character (æ, ø, å) anywhere before it in
the file**. SBCL records where each form starts counted in characters,
and spectacl's edit commands use that position as a byte offset, so every
two-byte letter earlier in the file moves it by one. Until spectacl is fixed,
redefine such a function with `spectacl eval` and a whole `defun` (the
image changes, the file does not), or edit the file in Emacs.

The Nix check `help` (`tests/live-help.sh`) runs these commands against a
headless clonsol: queries on an example cart, redefining `draw` in the
running game, and `replace-symbol --recompile` on a cart file, whose new
text then shows in the code editor.

For agents: `SPECTACL_PORT` sets the port once, and `--read-only` (or
`SPECTACL_READ_ONLY=1`) allows looking without changing anything.
