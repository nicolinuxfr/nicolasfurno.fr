#!/bin/zsh

set -euo pipefail

test_dir=${0:A:h}
scripts_dir=${test_dir:h}
project=$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/nicolasfurno-generator-test.XXXXXX")
trap '/bin/rm -rf -- "$project"' EXIT INT TERM

/bin/mkdir -p "$project/content/serie" "$project/themes" "$project/fixtures"
/bin/cp -R "$scripts_dir/../data" "$project/data"
/bin/ln -s "$scripts_dir/../themes/nicolasfurno" "$project/themes/nicolasfurno"
/bin/cp "$test_dir"/fixtures/*.json "$project/fixtures/"
jq '.aggregate_credits.cast[0].total_episode_count = 1 | .aggregate_credits.cast += [{id: 101, name: "Invité ponctuel", order: 1, total_episode_count: 0}]' \
  "$project/fixtures/season-42-1.json" > "$project/fixtures/season-42-1.tmp"
/bin/mv "$project/fixtures/season-42-1.tmp" "$project/fixtures/season-42-1.json"
/usr/bin/sips -s format jpeg -z 1600 1600 "$scripts_dir/../themes/nicolasfurno/static/img/icon-512.png" \
  --out "$project/fixtures/image-poster.jpg" >/dev/null
/usr/bin/sips -s format jpeg -z 1500 1000 "$scripts_dir/../themes/nicolasfurno/static/img/icon-512.png" \
  --out "$project/fixtures/image-season-poster.jpg" >/dev/null
print -r -- $'baseURL = "https://example.test"\ntheme = "nicolasfurno"\ndefaultContentLanguage = "fr"' > "$project/hugo.toml"

export TMDB_FIXTURE_DIR="$project/fixtures"
export HUGO_TMDB=test

whole=$(
  "$scripts_dir/categories/serie.sh" generate --root "$project" --id 42 --network 'Test TV' \
    --name "L'été: le retour!" --slug 'serie-entiere-test' --seasons all
)
[[ -f "$whole" && -f "${whole:h}/meta.json" && -f "${whole:h}/cast.json" && -f "${whole:h}/seasons.json" ]]
[[ -f "${whole:h}/ete-retour.jpg" ]]
jq -e '.name == "L’été : le retour !" and .original_name == "Test Show"' "${whole:h}/meta.json" >/dev/null
[[ $(sed -n '2s/^title: //p' "$whole" | jq -r .) == '*L’été : le retour !*, Test TV' ]]
jq -e '[.[].season_number] == [1,2]' "${whole:h}/seasons.json" >/dev/null
jq -e '
  all(.[ ];
    (keys | sort) == ["aggregate_credits", "air_date", "episodes", "season_number"]
    and all(.episodes[]; (keys | sort) == ["runtime"])
    and all(.aggregate_credits.cast[]; (keys | sort) == ["id", "name", "order", "total_episode_count"])
  )
' "${whole:h}/seasons.json" >/dev/null
! /usr/bin/grep -q '^saison:' "$whole"

# Une série avec plusieurs saisons utilise une affiche générale alternative.
print -r -- '{"posters":[{"file_path":"/plain.jpg","width":1000,"iso_639_1":null,"vote_average":0},{"file_path":"/french.jpg","width":1000,"iso_639_1":"fr","vote_average":0},{"file_path":"/english.jpg","width":1000,"iso_639_1":"en","vote_average":0},{"file_path":"/season-poster.jpg","width":1000,"iso_639_1":"es","vote_average":0}]}' > "$project/fixtures/posters-42.json"
[[ $("$scripts_dir/services/tmdb-tv.sh" posters 42 es | tr '\n' ' ') == '/season-poster.jpg /english.jpg /french.jpg /plain.jpg ' ]]
jq '.original_language = "es"' "$project/fixtures/series-42.json" > "$project/fixtures/series-42.tmp"
/bin/mv "$project/fixtures/series-42.tmp" "$project/fixtures/series-42.json"
/usr/bin/sips -s format jpeg -z 900 900 "$scripts_dir/../themes/nicolasfurno/static/img/icon-512.png" \
  --out "$project/fixtures/image-poster.jpg" >/dev/null
alternative=$(
  "$scripts_dir/categories/serie.sh" generate --root "$project" --id 42 --network 'Test TV' \
    --slug 'serie-affiche-alternative' --seasons all
)
alternative_width=$(/usr/bin/sips -g pixelWidth "${alternative:h}/serie-test.jpg" | /usr/bin/awk '/pixelWidth/ {print $2}')
[[ "$alternative_width" == 1000 ]]

# Si aucune affiche ne satisfait le seuil, conserver l'affiche principale.
print -r -- '{"posters":[]}' > "$project/fixtures/posters-42.json"
low=$(ARTICLE_POSTER_LOG="$project/poster-log" "$scripts_dir/categories/serie.sh" generate --root "$project" --id 42 --network 'Test TV' --slug 'serie-faible-resolution' --seasons all)
[[ $(/usr/bin/sips -g pixelWidth "${low:h}/serie-test.jpg" | /usr/bin/awk '/pixelWidth/ {print $2}') == 900 ]]
[[ $(cat "$project/poster-log") == serie-test.jpg ]]
response=$(print '{"slug":"serie-faible-resolution"}' | ARTICLE_ROOT="$project" "$scripts_dir/article-cli.sh" series-posters)
[[ $(print -r -- "$response" | jq -r '.ok') == true ]]
response=$(print '{"slug":"serie-faible-resolution","filename":"serie-test.jpg","poster":"/season-poster.jpg"}' | ARTICLE_ROOT="$project" "$scripts_dir/article-cli.sh" series-set-poster)
[[ $(print -r -- "$response" | jq -r '.ok') == true ]]
[[ $(/usr/bin/sips -g pixelWidth "${low:h}/serie-test.jpg" | /usr/bin/awk '/pixelWidth/ {print $2}') == 1000 ]]

# Une série à saison unique peut utiliser l'affiche de sa saison si celle de
# la série est trop petite.
jq '.seasons |= map(select(.season_number == 1))' "$project/fixtures/series-42.json" > "$project/fixtures/series-42.tmp"
/bin/mv "$project/fixtures/series-42.tmp" "$project/fixtures/series-42.json"
/usr/bin/sips -s format jpeg -z 900 900 "$scripts_dir/../themes/nicolasfurno/static/img/icon-512.png" \
  --out "$project/fixtures/image-poster.jpg" >/dev/null
single=$(
  "$scripts_dir/categories/serie.sh" generate --root "$project" --id 42 --network 'Test TV' \
    --slug 'serie-saison-unique' --seasons all
)
single_poster_width=$(/usr/bin/sips -g pixelWidth "${single:h}/serie-test.jpg" | /usr/bin/awk '/pixelWidth/ {print $2}')
[[ "$single_poster_width" == 1000 ]]

first=$(
  "$scripts_dir/categories/serie.sh" generate --root "$project" --id 42 --network 'Test TV' \
    --slug 'serie-test' --seasons 1
)
[[ -f "${first:h}/seasons.json" && ! -f "${first:h}/cast.json" ]]
[[ -f "${first:h}/serie-test-1.jpg" ]]
first_poster_width=$(/usr/bin/sips -g pixelWidth "${first:h}/serie-test-1.jpg" | /usr/bin/awk '/pixelWidth/ {print $2}')
[[ "$first_poster_width" == 1000 ]]
/usr/bin/grep -q '^saison: \[1\]$' "$first"
jq -e 'length == 1 and .[0].season_number == 1' "${first:h}/seasons.json" >/dev/null

range=$(
  "$scripts_dir/categories/serie.sh" generate --root "$project" --id 42 --network 'Test TV' \
    --slug 'serie-test-saisons-1-2' --seasons 1-2 --no-image
)
/usr/bin/grep -q '^saison: \[1,2\]$' "$range"
jq -e '[.[].season_number] == [1,2]' "${range:h}/seasons.json" >/dev/null

if "$scripts_dir/categories/serie.sh" generate --root "$project" --id 42 --network 'Test TV' \
    --slug 'serie-test' --seasons 1 --no-image >/dev/null 2>&1; then
  print -u2 'La collision de dossier aurait dû être refusée.'
  exit 1
fi

if "$scripts_dir/categories/serie.sh" generate --root "$project" --id 42 --network 'Test TV' \
    --slug 'selection-invalide' --seasons 1,2 --no-image >/dev/null 2>&1; then
  print -u2 'Une sélection non contiguë aurait dû être refusée.'
  exit 1
fi

title=$("$scripts_dir/categories/serie.sh" title 'Série de test' 'Test TV' 1-2)
[[ "$title" == '*Série de test*, Test TV (saisons 1 et 2)' ]]

first_season_title=$("$scripts_dir/categories/serie.sh" title 'Série de test' 'Test TV' 1)
[[ "$first_season_title" == '*Série de test*, Test TV' ]]
[[ $("$scripts_dir/categories/serie.sh" title "À l'est d'Éden" Netflix all) == '*À l’est d’Éden*, Netflix' ]]

hugo_bin=${HUGO_BIN:-${commands[hugo]:-/opt/homebrew/bin/hugo}}
"$hugo_bin" --source "$project" --destination "$project/public" --logLevel warn >/dev/null
/usr/bin/grep -q '4 épisodes de 40 à 45' "$project/public/serie/serie-entiere-test/index.html"
/usr/bin/grep -q '<span hidden>Actrice Test </span>' "$project/public/serie/serie-test/index.html"

print 'Tests du générateur réussis.'
