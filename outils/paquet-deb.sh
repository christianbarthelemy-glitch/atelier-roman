#!/usr/bin/env bash
# Fabrique un paquet .deb (Ubuntu, Debian, Mint) à partir de « flutter build linux --release ».
# Usage : outils/paquet-deb.sh <version>
# Le paquet « graphiarium » remplace l'ancien « atelier-roman » (même application, nouveau nom) :
# les réglages, les modèles d'IA et les romans sont gardés.
set -euo pipefail
VERSION="${1:?version}"
RACINE="$(cd "$(dirname "$0")/.." && pwd)"
BUNDLE="$RACINE/build/linux/x64/release/bundle"
TMP="$(mktemp -d)"
PAQ="$TMP/graphiarium_${VERSION}_amd64"

mkdir -p "$PAQ/DEBIAN" "$PAQ/opt/graphiarium" "$PAQ/usr/bin" \
  "$PAQ/usr/share/applications" "$PAQ/usr/share/icons/hicolor/512x512/apps"
cp -r "$BUNDLE"/. "$PAQ/opt/graphiarium/"
ln -s /opt/graphiarium/graphiarium "$PAQ/usr/bin/graphiarium"
cp "$RACINE/assets/icone.png" "$PAQ/usr/share/icons/hicolor/512x512/apps/graphiarium.png"

cat > "$PAQ/usr/share/applications/graphiarium.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Graphiarium
Comment=Logiciel d'écriture de romans
Exec=/opt/graphiarium/graphiarium
Icon=graphiarium
Categories=Office;WordProcessor;
StartupWMClass=com.atelierroman.atelier_roman
DESKTOP

cat > "$PAQ/DEBIAN/control" <<CONTROL
Package: graphiarium
Version: ${VERSION}
Section: editors
Priority: optional
Architecture: amd64
Depends: libgtk-3-0 | libgtk-3-0t64, pulseaudio-utils, espeak-ng
Replaces: atelier-roman
Conflicts: atelier-roman
Provides: atelier-roman
Maintainer: Graphiarium
Description: Logiciel d'écriture de romans
 Manuscrit en livres, chapitres et scènes, fiches configurables, images liées
 aux fiches, synchronisation Nextcloud, dictée et assistant IA.
CONTROL

# Après désinstallation : rappeler où sont les données de l'application (jamais effacées
# d'office : elles sont dans le dossier personnel de chaque utilisateur).
cat > "$PAQ/DEBIAN/postrm" <<'POSTRM'
#!/bin/sh
set -e
if [ "$1" = "remove" ] || [ "$1" = "purge" ]; then
  cat <<MSG

Graphiarium est désinstallé. Vos romans sont restés dans leur dossier (par défaut ~/Documents/Romans).
Les données de l'application (modèles d'IA, dictée, réglages, corbeille) sont dans :
  ~/.local/share/com.atelierroman.atelier_roman
Pour les supprimer aussi :  rm -rf ~/.local/share/com.atelierroman.atelier_roman
(ou, avant de désinstaller : Réglages → Sauvegarde → « Tout supprimer avant de désinstaller »)

MSG
fi
exit 0
POSTRM
chmod 755 "$PAQ/DEBIAN/postrm"

dpkg-deb --build --root-owner-group "$PAQ" >/dev/null
mv "$PAQ.deb" "$RACINE/build/"
echo "$RACINE/build/graphiarium_${VERSION}_amd64.deb"
