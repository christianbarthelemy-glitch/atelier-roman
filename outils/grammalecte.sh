#!/usr/bin/env bash
# Prépare le moteur de grammaire Grammalecte embarqué dans rust/grammalecte/.
#
# Grammalecte (https://grammalecte.net, Olivier R., licence GPL v3) est écrit en
# Python et en JavaScript. On compile sa version JavaScript (celle de l'extension
# Firefox), on réunit ses scripts en un seul fichier, exécuté dans le moteur
# JavaScript QuickJS intégré au cœur Rust. Les fichiers produits sont versionnés :
# ce script ne sert qu'à mettre Grammalecte à jour.
#
# Usage : outils/grammalecte.sh [dossier des sources de Grammalecte]
# Sans argument, les sources sont téléchargées depuis le miroir GitHub.
set -euo pipefail
cible="$(cd "$(dirname "$0")/.." && pwd)/rust/grammalecte"
travail="$(mktemp -d)"
if [ $# -ge 1 ]; then
  cp -r "$1" "$travail/src"
else
  git clone --depth 1 https://github.com/Pofilo/grammalecte "$travail/src"
fi
cd "$travail/src"
python3 make.py fr -js
w="_build/webext/fr/grammalecte"
fichiers=(graphspell/helpers.js graphspell/str_transform.js graphspell/char_player.js graphspell/lexgraph_fr.js
  graphspell/ibdawg.js graphspell/spellchecker.js text.js graphspell/tokenizer.js fr/conj.js fr/mfsp.js fr/phonet.js
  fr/cregex.js fr/gc_options.js fr/gc_functions.js fr/gc_rules.js fr/gc_rules_graph.js fr/gc_engine.js)
mkdir -p "$cible"
: > "$travail/grammalecte.js"
for f in "${fichiers[@]}"; do
  cat "$w/$f" >> "$travail/grammalecte.js"
  printf '\n;\n' >> "$travail/grammalecte.js"
done
# QuickJS ne connaît pas RegExp.leftContext (propriété héritée des navigateurs) :
# on la remplace par son équivalent, le texte avant la correspondance.
sed -i 's/RegExp\.leftContext/sText.slice(0, m.index)/g' "$travail/grammalecte.js"
gzip -9 -n -c "$travail/grammalecte.js" > "$cible/grammalecte.js.gz"
for d in fr/conj_data.json fr/phonet_data.json fr/mfsp_data.json graphspell/_dictionaries/fr-allvars.json; do
  gzip -9 -n -c "$w/$d" > "$cible/$(basename "$d").gz"
done
cp LICENSE.txt "$cible/LICENCE-GPL3.txt"
version="$(grep -m1 'version: "' "$w/fr/gc_engine.js" | sed 's/.*"\(.*\)".*/\1/')"
echo "$version" > "$cible/VERSION"
rm -rf "$travail"
echo "Grammalecte $version prêt dans $cible"
