#!/bin/bash
# Verify a complete expanded pkg payload before signing the release.
set -euo pipefail
root=${1:?Pass the expanded Payload directory}
app="$root/Applications/Awake.app"
label=com.yashwanth.awake.guard
daemon="$root/Library/PrivilegedHelperTools/$label"
cmp "$(dirname "$0")/../Packaging/$label.plist" "$root/Library/LaunchDaemons/$label.plist"
codesign --verify --deep --strict "$app"
hash=$(codesign -dvvv "$app" 2>&1 | awk -F= '/^CDHash=/{print $2}')
[[ "$hash" =~ ^[0-9a-f]{40}$ ]]
req="identifier \"com.yashwanth.awake\" and cdhash H\"$hash\""
codesign --verify -R="$req" "$app"
pin=$(LC_ALL=C strings "$daemon" | grep -F 'identifier "com.yashwanth.awake" and cdhash ' || true)
[[ "$pin" == "$req" ]] || { echo "Helper does not pin this Awake build" >&2; exit 1; }
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
codesign -d --extract-certificates="$temp/app" "$app"
sparkle="$app/Contents/Frameworks/Sparkle.framework"
for file in "$app/Contents/PlugIns/AwakeControl.appex" "$daemon" "$root/usr/local/bin/awake" "$sparkle" "$sparkle"/Versions/B/{Autoupdate,Updater.app,XPCServices/*.xpc}; do
  codesign --verify --strict "$file"
  codesign -d --extract-certificates="$temp/part" "$file"
  cmp "$temp/app0" "$temp/part0"
  unlink "$temp/part0"
done
