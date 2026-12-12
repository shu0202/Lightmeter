#!/bin/zsh
# Builds an unsigned Release .ipa for sideloading. SideStore (or Sideloadly) signs it with your Apple ID.
# Usage: scripts/build-ipa.sh   ->   build/Lightmeter.ipa
set -euo pipefail

ROOT="${0:A:h:h}"
BUILD="$ROOT/build"
DERIVED="$BUILD/DerivedData"
APP="$DERIVED/Build/Products/Release-iphoneos/Lightmeter.app"

rm -rf "$BUILD/Payload" "$BUILD/Lightmeter.ipa"

xcodebuild build \
  -project "$ROOT/Lightmeter.xcodeproj" \
  -scheme Lightmeter \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  -quiet

mkdir -p "$BUILD/Payload"
cp -R "$APP" "$BUILD/Payload/"
(cd "$BUILD" && zip -qry Lightmeter.ipa Payload)
rm -rf "$BUILD/Payload"

echo "Built $BUILD/Lightmeter.ipa"
