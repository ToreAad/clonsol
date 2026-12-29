#!/usr/bin/env bash
# Build the HTML guides from the Markdown sources: the Norwegian ones in docs/
# and the English ones in docs/en/. Needs pandoc (nix shell nixpkgs#pandoc).
set -euo pipefail
cd "$(dirname "$0")"

# build LANGUAGE DIRECTORY CONTENTS-HEADING NAME=TITLE...: each guide in
# DIRECTORY, with links to the others at the top.
build() {
  local language=$1 directory=$2 contents=$3 page name nav=
  shift 3
  for page in "$@"; do nav+="<a href=\"${page%%=*}.html\">${page#*=}</a>"$'\n'; done
  for page in "$@"; do
    name=${page%%=*}
    # The getting-started manual has no Markdown source.
    [ -e "$directory/$name.md" ] || continue
    pandoc "$directory/$name.md" \
      --from gfm --to html5 --standalone --embed-resources \
      --template template.html --css stil.css \
      --lua-filter filter.lua \
      --toc --toc-depth=3 \
      --highlight-style=tango \
      --variable lang="$language" --variable contents="$contents" --variable nav="${nav%$'\n'}" \
      --output "$directory/$name.html"
    sed -i "s|<a href=\"$name.html\">|<a href=\"$name.html\" aria-current=\"page\">|" "$directory/$name.html"
  done
}

build nb .. Innhold brukerveiledning=Brukerveiledning funksjoner=Funksjoner musikk=Musikk \
  "kom-i-gang-med-clonsol=Kom i gang"
build en ../en Contents "user-guide=User guide" functions=Functions music=Music \
  "getting-started-with-clonsol=Getting started"
