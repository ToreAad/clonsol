/* hello.c — the smallest program that runs ECL in a browser (backlog item 096).
 *
 * Boots ECL and exports eval_string to JavaScript: it reads a form from a
 * UTF-8 string, evaluates it and returns what it printed, or the error's
 * message prefixed by "ERROR: ". */

#include <ecl/ecl.h>
#include <emscripten.h>
#include <string.h>

static cl_object web_eval;

/* Lisp does the decoding, evaluating and encoding, so the C side only moves
 * bytes: a base string holds one UTF-8 byte per character both ways. */
static const char *definition =
  "(lambda (bytes)"
  "  (let ((result"
  "          (handler-case"
  "              (let ((*package* (find-package \"CL-USER\")))"
  "                (prin1-to-string"
  "                 (eval (read-from-string"
  "                        (ext:octets-to-string (map '(vector (unsigned-byte 8)) #'char-code bytes)"
  "                                              :external-format :utf-8)))))"
  "            (error (e) (format nil \"ERROR: ~a\" e)))))"
  "    (coerce (map 'string #'code-char (ext:string-to-octets result :external-format :utf-8))"
  "            'base-string)))";

int main(int argc, char **argv) {
  cl_boot(argc, argv);
  web_eval = cl_eval(c_string_to_object(definition));
  ecl_register_root(&web_eval);
  /* Keep the runtime alive after main returns, so JavaScript can call in. */
  emscripten_exit_with_live_runtime();
  return 0;
}

EMSCRIPTEN_KEEPALIVE
const char *eval_string(const char *utf8) {
  static char *last = NULL;
  cl_object bytes = ecl_make_simple_base_string(utf8, strlen(utf8));
  cl_object result = cl_funcall(2, web_eval, bytes);
  cl_index length = result->base_string.fillp;
  free(last);
  last = malloc(length + 1);
  memcpy(last, result->base_string.self, length);
  last[length] = 0;
  return last;
}
