#!/usr/bin/env bash
# Fabrique un paquet .deb (Ubuntu, Debian, Mint) à partir de « flutter build linux --release ».
# Usage : outils/paquet-deb.sh <version>
set -euo pipefail
VERSION="${1:?version}"
RACINE="$(cd "$(dirname "$0")/.." && pwd)"
BUNDLE="$RACINE/build/linux/x64/release/bundle"
TMP="$(mktemp -d)"
PAQ="$TMP/atelier-roman_${VERSION}_amd64"

mkdir -p "$PAQ/DEBIAN" "$PAQ/opt/atelier-roman" "$PAQ/usr/bin" \
  "$PAQ/usr/share/applications" "$PAQ/usr/share/icons/hicolor/192x192/apps"
cp -r "$BUNDLE"/. "$PAQ/opt/atelier-roman/"
ln -s /opt/atelier-roman/atelier_roman "$PAQ/usr/bin/atelier-roman"
cp "$RACINE/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" \
  "$PAQ/usr/share/icons/hicolor/192x192/apps/atelier-roman.png"

cat > "$PAQ/usr/share/applications/atelier-roman.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Atelier Roman
Comment=Logiciel d'écriture de romans
Exec=/opt/atelier-roman/atelier_roman
Icon=atelier-roman
Categories=Office;WordProcessor;
StartupWMClass=com.atelierroman.atelier_roman
DESKTOP

cat > "$PAQ/DEBIAN/control" <<CONTROL
Package: atelier-roman
Version: ${VERSION}
Section: editors
Priority: optional
Architecture: amd64
Depends: libgtk-3-0 | libgtk-3-0t64
Maintainer: Atelier Roman
Description: Logiciel d'écriture de romans
 Manuscrit en chapitres et scènes, fiches configurables, images liées aux fiches.
CONTROL

dpkg-deb --build --root-owner-group "$PAQ" >/dev/null
mv "$PAQ.deb" "$RACINE/build/"
echo "$RACINE/build/atelier-roman_${VERSION}_amd64.deb"
