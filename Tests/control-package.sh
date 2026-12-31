#!/bin/bash
# Inspect a built package without installing it or changing power settings.
set -euo pipefail
pkg=${1:-build/Awake.pkg}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pkgutil --expand-full "$pkg" "$tmp/pkg"
root="$tmp/pkg/Payload"
app="$root/Applications/Awake.app"
ext="$app/Contents/PlugIns/AwakeControl.appex"
helper="$root/Library/PrivilegedHelperTools/com.yashwanth.awake.guard"
codesign --verify --strict --deep "$app"
codesign --verify --strict "$helper"
hash=$(codesign -dvvv "$app" 2>&1 | sed -n 's/^CDHash=//p')
[[ "$hash" =~ ^[0-9a-f]{40}$ ]]
strings "$helper" > "$tmp/helper"
grep -Fqx "identifier \"com.yashwanth.awake\" and cdhash H\"$hash\"" "$tmp/helper"
for key in CFBundleVersion CFBundleShortVersionString AwakeControlGroup; do
  test "$(plutil -extract "$key" raw "$app/Contents/Info.plist")" = "$(plutil -extract "$key" raw "$ext/Contents/Info.plist")"
done
group=$(plutil -extract AwakeControlGroup raw "$app/Contents/Info.plist")
for bundle in "$app" "$ext"; do
  codesign -d --entitlements :- "$bundle" > "$tmp/entitlements" 2>/dev/null
  test "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:0' "$tmp/entitlements")" = "$group"
  file="$bundle/Contents/Resources/Metadata.appintents/extract.actionsdata"
  test "$(plutil -extract actions.SetAwakeSession.identifier raw "$file")" = SetAwakeSession
done
test "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$tmp/entitlements")" = true
xcrun assetutil --info "$ext/Contents/Resources/Assets.car" > "$tmp/assets"
grep -q AwakeLaptopIdle "$tmp/assets"
grep -q AwakeLaptopActive "$tmp/assets"
echo "Control signatures, helper binding, metadata, entitlements and laptop symbols passed."
