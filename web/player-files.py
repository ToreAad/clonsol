#!/usr/bin/env python3
"""Print the files of the clonsol/player system in clonsol.asd, in order, as a Lisp list."""
import re, sys
text = open(sys.argv[1]).read()
system = text[text.index('(asdf:defsystem "clonsol/player"'):]
system = system[:system.index('(asdf:defsystem', 1)]
print('(' + ' '.join('"%s"' % f for f in re.findall(r'\(:file "([^"]+)"\)', system)) + ')')
