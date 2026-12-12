#!/usr/bin/env bash
# Build docs/brukerveiledning.html, docs/funksjoner.html and docs/musikk.html from the
# Markdown sources. Needs pandoc (nix shell nixpkgs#pandoc).
set -euo pipefail
cd "$(dirname "$0")/.."
for name in brukerveiledning funksjoner musikk; do
  pandoc "$name.md" \
    --from gfm --to html5 --standalone --embed-resources \
    --template html/template.html --css html/stil.css \
    --lua-filter html/filter.lua \
    --toc --toc-depth=3 \
    --highlight-style=tango \
    --variable lang=nb \
    --output "$name.html"
  sed -i "s|<a href=\"$name.html\">|<a href=\"$name.html\" aria-current=\"page\">|" "$name.html"
done
