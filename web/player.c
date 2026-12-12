/* player.c — the game player in a browser (backlog items 096-100).
 *
 * Boots ECL, loads the player's Lisp (player-boot.lisp) and gives
 * JavaScript one call per frame. Everything that can fail is caught on the
 * Lisp side (SAFELY in player-boot.lisp). Strings cross as UTF-8 bytes. */

#include <ecl/ecl.h>
#include <emscripten.h>
#include <string.h>

static cl_object fn(const char *name) {
  return cl_symbol_function(ecl_make_symbol(name, "CLONSOL-WEB"));
}

static cl_object bytes(const char *utf8) {
  return ecl_make_simple_base_string(utf8, strlen(utf8));
}

#ifdef CLONSOL_COMPILED
/* The player's Lisp compiled ahead of time (web/cross-compile.lisp). */
extern void init_clonsol_player(cl_object);
#endif

#ifndef CLONSOL_VERSION
#define CLONSOL_VERSION "0.0.0"
#endif

int main(int argc, char **argv) {
  cl_boot(argc, argv);
  /* There is no ASDF to ask for the version (src/state.lisp). */
  cl_eval(c_string_to_object("(defvar cl-user::*clonsol-version* \"" CLONSOL_VERSION "\")"));
#ifdef CLONSOL_COMPILED
  /* The host ECL that compiled the player has threads, and its DEFSTRUCT
   * expansions call MP:REMCAS to drop compare-and-swap expanders; ECL in
   * the browser has no threads and so no such expanders to drop. */
  cl_eval(c_string_to_object(
    "(unless (fboundp 'mp::remcas)"
    "  (setf (fdefinition 'mp::remcas) (lambda (symbol) (declare (ignore symbol)) nil)))"));
  ecl_init_module(NULL, init_clonsol_player);
#endif
  cl_load(1, ecl_make_simple_base_string("/clonsol/player-boot.lisp", -1));
  emscripten_exit_with_live_runtime();
  return 0;
}

EMSCRIPTEN_KEEPALIVE int player_load(const char *utf8) {
  return cl_funcall(2, fn("WEB-LOAD"), bytes(utf8)) != ECL_NIL;
}

/* One frame of the game; the number of samples it gave. With SKIP_DRAW the
   game moves on and sounds but the screen is left as it was, which is how
   a page that has fallen behind catches up. */
EMSCRIPTEN_KEEPALIVE int player_frame(int skip_draw) {
  return ecl_fixnum(cl_funcall(2, fn("WEB-FRAME"), skip_draw ? ECL_NIL : ECL_T));
}

/* The screen as 128x128 RGBA bytes, valid until the next frame. */
EMSCRIPTEN_KEEPALIVE unsigned char *player_pixels(void) {
  return cl_funcall(1, fn("WEB-PIXELS"))->vector.self.b8;
}

/* The last frame's samples, signed 16-bit at 22050 Hz, valid until the next frame. */
EMSCRIPTEN_KEEPALIVE short *player_samples(void) {
  return (short *) cl_funcall(1, fn("WEB-SAMPLES"))->vector.self.i16;
}

EMSCRIPTEN_KEEPALIVE void player_key(const char *name, int down) {
  cl_funcall(3, fn("WEB-KEY"), bytes(name), down ? ECL_T : ECL_NIL);
}

/* Game controller PLAYER's button NAME ("dpad-left", "a", ...) went down or up. */
EMSCRIPTEN_KEEPALIVE void player_pad(int player, const char *name, int down) {
  cl_funcall(4, fn("WEB-PAD"), ecl_make_fixnum(player), bytes(name), down ? ECL_T : ECL_NIL);
}

/* The error that stopped the game, as UTF-8, or NULL; valid until the next call. */
EMSCRIPTEN_KEEPALIVE const char *player_error(void) {
  static char *last = NULL;
  cl_object text = cl_funcall(1, fn("WEB-ERROR"));
  if (text == ECL_NIL) return NULL;
  free(last);
  last = malloc(text->base_string.fillp + 1);
  memcpy(last, text->base_string.self, text->base_string.fillp);
  last[text->base_string.fillp] = 0;
  return last;
}

/* Evaluate a form, for checks and debugging; the result is valid until the next call. */
EMSCRIPTEN_KEEPALIVE const char *player_eval(const char *utf8) {
  static char *last = NULL;
  cl_object text = cl_funcall(2, fn("WEB-EVAL"), bytes(utf8));
  free(last);
  last = malloc(text->base_string.fillp + 1);
  memcpy(last, text->base_string.self, text->base_string.fillp);
  last[text->base_string.fillp] = 0;
  return last;
}
