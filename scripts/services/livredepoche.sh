#!/bin/zsh
set -euo pipefail
script_dir=${0:A:h}
source "$script_dir/../lib/network.sh"

publisher_request() {
  local fixture_name=$1 url=$2 fixture=${LIVREDEPOCHE_FIXTURE_DIR:-}
  if [[ -n $fixture && -f "$fixture/$fixture_name" ]]; then
    /bin/cat "$fixture/$fixture_name"
    return
  fi
  network_curl --fail --silent --show-error --location --compressed \
    --connect-timeout 4 --max-time 12 "$url"
}

isbn=${1:-}
[[ $isbn =~ '^[0-9]{13}$' ]] || exit 2

# Les fiches ont des slugs éditoriaux. Le sitemap permet de les retrouver
# sans deviner le titre ou la série à partir des métadonnées du catalogue.
page=$(publisher_request products.xml 'https://www.livredepoche.com/products.xml' \
  | /usr/bin/perl -MXML::LibXML -e '
    my $isbn = shift;
    my $doc = XML::LibXML->load_xml(IO => *STDIN);
    for my $loc ($doc->findnodes(q{//*[local-name()="loc"]})) {
      my $url = $loc->textContent;
      if ($url =~ m{^https://www\.livredepoche\.com/livre/[^/]+-\Q$isbn\E/$}) {
        print "$url\n"; last;
      }
    }
  ' "$isbn")
[[ -n $page ]] || exit 1

# Le JSON-LD contient l’image d’origine. Vérifier l’ISBN de la fiche et
# celui du fichier pour exclure les couvertures d’autres éditions.
cover=$(publisher_request book.html "$page" \
  | /usr/bin/perl -0777 -ne 'while (m{<script\b[^>]*type="application/ld\+json"[^>]*>(.*?)</script>}sg) { print "$1\n" }' \
  | jq -r --arg isbn "$isbn" '
    .. | objects | select(.isbn == $isbn) | .image
    | select(type == "string" and startswith("https://media.hachette.fr/imgArticle/") and contains("/" + $isbn + "-"))' \
  | /usr/bin/sed -n '1p')
[[ -n $cover ]] || exit 1
print -r -- "$cover"
