#!/bin/zsh
# Usage: ./package_release.sh [version]   -> .dmg, .zip and checksums in ~/Developer/Builds/JCB_Digger/dist
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${1:-1.2}"
NAME="JCB_Digger-v${VERSION}-macOS-arm64"
BUILD_DIR="${JCB_BUILD_DIR:-$HOME/Developer/Builds/JCB_Digger}"
DIST="$BUILD_DIR/dist"
APP="$BUILD_DIR/JCB Digger.app"

./bundle_app.sh
python3 docs/guide/build_guide.py
GUIDE="JCB_Digger_UserGuide.pdf"

mkdir -p "$DIST"
rm -f "$DIST/${NAME}.zip" "$DIST/${NAME}.dmg" "$DIST/SHA256SUMS-v${VERSION}.txt"

STAGE="$(mktemp -d)"
mkdir -p "$STAGE/$NAME"
ditto --norsrc --noextattr "$APP" "$STAGE/$NAME/JCB Digger.app"
cp "$GUIDE" "$STAGE/$NAME/"
(cd "$STAGE" && ditto -c -k --norsrc --noextattr --keepParent "$NAME" "$DIST/${NAME}.zip")
ln -s /Applications "$STAGE/$NAME/Applications"
hdiutil create -volname "JCB Digger ${VERSION}" -srcfolder "$STAGE/$NAME" -ov -format UDZO -fs HFS+ "$DIST/${NAME}.dmg" >/dev/null
rm -rf "$STAGE"

(cd "$DIST" && shasum -a 256 "${NAME}.dmg" "${NAME}.zip" > "SHA256SUMS-v${VERSION}.txt")
ls -l "$DIST"
cat "$DIST/SHA256SUMS-v${VERSION}.txt"
