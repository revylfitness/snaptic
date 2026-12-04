#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
parent="${CLOCK_HOST_ID:-app.snaptic.Snaptic}"
case "$parent" in app.snaptic.Snaptic|org.snapticqa.ClockPreview) ;; *) echo "Unexpected Clock host identity" >&2; exit 64;; esac
out="$PWD/build/clock-widget/$parent"
mkdir -p "$out"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)
build=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' Resources/Info.plist)
xcodebuild -quiet -project Extensions/ClockWidget/ClockWidget.xcodeproj -scheme ClockWidget \
  -configuration Release -derivedDataPath "$out/derived" -destination 'generic/platform=macOS' \
  ARCHS=arm64 CODE_SIGNING_ALLOWED=NO REGISTER_APP_WITH_LAUNCH_SERVICES=NO \
  PRODUCT_BUNDLE_IDENTIFIER="$parent.ClockWidget" MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" build
test -s "$out/derived/Build/Products/Release/ClockWidget.appex/Contents/Resources/Metadata.appintents/extract.actionsdata"
