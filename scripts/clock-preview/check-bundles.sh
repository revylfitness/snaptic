#!/bin/bash
# Rehearse local release packaging without launching the production identity or using signing credentials.
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build/clock-dev
out="$(mktemp -d "$PWD/build/clock-dev/package-check.XXXXXX")"
app="$out/Snaptic.app"
id=app.snaptic.Snaptic
verify() { python3 scripts/verify-clock-bundle.py "$1" "$id" --sparkle "${@:2}"; }
ditto build/release/Snaptic.app "$app"
verify "$app"
ext="$app/Contents/PlugIns/ClockWidget.appex"
fw="$app/Contents/Frameworks/Sparkle.framework"
for item in "$fw/Versions/B/Autoupdate" "$fw/Versions/B/Updater.app" "$fw" "$ext" "$app"; do
  if [[ "$item" == "$ext" ]]; then
    codesign --force --sign - --entitlements Extensions/ClockWidget/ClockWidget.entitlements "$ext"
  else
    codesign --force --sign - "$item"
  fi
done
verify "$app" --signed
ditto -c -k --sequesterRsrc --keepParent "$app" "$out/Snaptic.zip"
scripts/make-dmg.sh "$app" "$out/Snaptic.dmg"
ditto -x -k "$out/Snaptic.zip" "$out/unpacked"
verify "$out/unpacked/Snaptic.app" --signed
mkdir "$out/mount"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$out/mount" "$out/Snaptic.dmg" >/dev/null
trap 'hdiutil detach "$out/mount" >/dev/null' EXIT
verify "$out/mount/Snaptic.app" --signed
cmp "$out/unpacked/Snaptic.app/Contents/MacOS/Snaptic" "$out/mount/Snaptic.app/Contents/MacOS/Snaptic"
[[ -L "$out/mount/Applications" ]]
hdiutil detach "$out/mount" >/dev/null
trap - EXIT
shasum -a 256 "$out/Snaptic.zip" "$out/Snaptic.dmg"

reject() {
  local reason="$1"; shift
  if verify "$app" "$@" > "$out/negative.log" 2>&1; then echo "Accepted invalid package: $reason" >&2; exit 1; fi
  grep -F "$reason" "$out/negative.log" || { cat "$out/negative.log" >&2; exit 1; }
}
# Same executable count but an unrecognized path.
mv "$ext/Contents/MacOS/ClockWidget" "$ext/Contents/MacOS/Other"
reject 'executable inventory differs'
mv "$ext/Contents/MacOS/Other" "$ext/Contents/MacOS/ClockWidget"
ln -s ../Info.plist "$ext/Contents/Resources/unexpected-link"
reject 'widget must be embedded without links'
rm "$ext/Contents/Resources/unexpected-link"
cp "$ext/Contents/Info.plist" "$out/widget.plist"
plutil -replace CFBundleVersion -string 999 "$ext/Contents/Info.plist"
reject 'host/widget mismatch: CFBundleVersion'
mv "$out/widget.plist" "$ext/Contents/Info.plist"
# A correctly signed extension must still be rejected if its actual rights differ.
sed 's/app.snaptic.Snaptic.ClockWidgetState/org.snapticqa.ClockPreview.ClockWidgetState/' \
  Extensions/ClockWidget/ClockWidget.entitlements > "$out/incorrect-entitlements.plist"
codesign --force --sign - --entitlements "$out/incorrect-entitlements.plist" "$ext"
codesign --force --sign - "$app"
reject 'unexpected widget rights' --signed
rm -rf "$app"   # only the intentionally damaged temporary copy
echo "Verified ZIP, mounted DMG and four rejected negative controls: $out"
