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
# Without SIGN_ID the signature is ad hoc: it runs, but macOS warns on first launch.
if [ -n "${SIGN_ID:-}" ]; then codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$A"
else codesign --force --sign - "$A"; fi
codesign --verify --strict "$A"

V=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
ditto -c -k --keepParent "$A" "dist/Sill-$V.zip"
mkdir dist/dmg
cp -R "$A" dist/dmg/
ln -s /Applications dist/dmg/Applications
hdiutil create -quiet -volname Sill -srcfolder dist/dmg -format UDZO "dist/Sill-$V.dmg"
rm -rf dist/dmg
(cd dist && shasum -a 256 "Sill-$V.dmg" "Sill-$V.zip" | tee SHA256SUMS)
