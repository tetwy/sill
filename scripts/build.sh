#!/bin/bash
# Builds dist/Sill.app for Apple silicon and Intel, plus a .dmg and a .zip.
set -euo pipefail
cd "$(dirname "$0")/.."
A=dist/Sill.app
pids=()
for arch in arm64 x86_64; do
    swift build -c release --product Sill --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch" & pids+=($!)
done
for p in "${pids[@]}"; do wait "$p"; done

rm -rf dist
mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
lipo -create .build/{arm64,x86_64}/release/Sill -output "$A/Contents/MacOS/Sill"
cp Resources/Info.plist "$A/Contents/"
cp Resources/Sill.icns "$A/Contents/Resources/"
# restic does the backups. The checksums are from its release page.
RV=0.20.0 R=.build/restic
mkdir -p "$R"
while read -r sum arch; do
    f="$R/restic_${RV}_darwin_$arch.bz2"
    [ -e "$f" ] || curl -fsSL -o "$f" "https://github.com/restic/restic/releases/download/v$RV/$(basename "$f")"
    echo "$sum  $f" | shasum -a 256 -c - >/dev/null
    bunzip2 -kc "$f" > "$R/$arch"
done <<EOF
0962c515acd9fb6937a658e9d8505200f72a6a0c6a2d334c0290b8002377dfb7 arm64
21f0070ef2bc6f3da2e33c070628e3e026e5237ba5fcddb1f9e0e8cabdd809d5 amd64
EOF
lipo -create "$R/arm64" "$R/amd64" -output "$A/Contents/Resources/restic"
chmod 755 "$A/Contents/Resources/restic"
cp Resources/restic-LICENSE.txt "$A/Contents/Resources/"
# Without SIGN_ID the signature is ad hoc: it runs, but macOS warns on first launch.
if [ -n "${SIGN_ID:-}" ]; then for t in "$A/Contents/Resources/restic" "$A"; do codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$t"; done
else for t in "$A/Contents/Resources/restic" "$A"; do codesign --force --sign - "$t"; done; fi
codesign --verify --strict "$A"

V=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
ditto -c -k --keepParent "$A" "dist/Sill-$V.zip"
mkdir dist/dmg
cp -R "$A" dist/dmg/
ln -s /Applications dist/dmg/Applications
hdiutil create -quiet -volname Sill -srcfolder dist/dmg -format UDZO "dist/Sill-$V.dmg"
rm -rf dist/dmg
(cd dist && shasum -a 256 "Sill-$V.dmg" "Sill-$V.zip" | tee SHA256SUMS)
