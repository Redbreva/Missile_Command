#!/bin/zsh
# Builds Missile Command.app and packages it for a GitHub release:
#   ~/Developer/Builds/Missile_Command/dist/Missile-Command-v<version>-macOS-arm64.dmg, .zip and SHA256SUMS-v<version>.txt
# Usage: ./package_release.sh 1.1
# Outside iCloud Drive (MISSILE_COMMAND_BUILD_DIR to change it), as bundle_app.sh builds.
set -euo pipefail

cd "$(dirname "$0")"
VERSION="${1:-1.1}"
NAME="Missile-Command-v${VERSION}-macOS-arm64"
BUILD_DIR="${MISSILE_COMMAND_BUILD_DIR:-$HOME/Developer/Builds/Missile_Command}"
DIST="$BUILD_DIR/dist"
APP="$BUILD_DIR/Missile Command.app"

./bundle_app.sh

mkdir -p "$DIST"
rm -f "$DIST/${NAME}.zip" "$DIST/${NAME}.dmg" "$DIST/SHA256SUMS-v${VERSION}.txt"

(cd "$BUILD_DIR" && ditto -c -k --norsrc --keepParent "Missile Command.app" "$DIST/${NAME}.zip")

STAGE="$(mktemp -d)"
ditto --norsrc --noextattr "$APP" "$STAGE/Missile Command.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Missile Command ${VERSION}" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "$DIST/${NAME}.dmg" >/dev/null
rm -rf "$STAGE"

(cd "$DIST" && shasum -a 256 "${NAME}.dmg" "${NAME}.zip" > "SHA256SUMS-v${VERSION}.txt")
ls -l "$DIST"
cat "$DIST/SHA256SUMS-v${VERSION}.txt"
