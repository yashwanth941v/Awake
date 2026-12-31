#!/bin/bash
# Signs local artifacts only. Run on the trusted release Mac after the final build/stapling.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-$PWD/build}"
if (( $# > 1 )); then
  [[ $# == 3 && "$2" == --notes-file && -f "$3" ]] || {
    echo "Usage: Tools/prepare-update.sh [output-dir [--notes-file release.md]]" >&2
    exit 1
  }
fi
if (( $# )); then shift; fi
tools=$(mktemp -d)
trap 'rm -rf "$tools"' EXIT
Tools/sparkle.sh "$tools"
account=com.yashwanth.awake.updates
echo "Release signing may prompt for Keychain access. Only the publisher signs updates." >&2
plist=Packaging/Info.plist
value() { /usr/bin/plutil -extract "$1" raw "$plist"; }
version=$(value CFBundleShortVersionString)
build=$(value CFBundleVersion)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[0-9]+$ ]]
name="Awake-$version-arm64.pkg"
pkg="$tools/$name"
if [[ -e "$out/$name" ]] && ! cmp -s "$out/Awake.pkg" "$out/$name"; then
  echo "A different $name already exists. Increment both version numbers." >&2
  exit 1
fi
cp "$out/Awake.pkg" "$pkg"
/usr/sbin/pkgutil --expand-full "$pkg" "$tools/expanded"
app="$tools/expanded/Payload/Applications/Awake.app"
# The build derives the shared control group from the app's signing team.
team=$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')
[[ "$team" =~ ^[A-Z0-9]{10}$ ]]
cp "$plist" "$tools/expected.plist"
plutil -insert AwakeControlGroup -string "$team.com.yashwanth.awake.control" "$tools/expected.plist"
cmp "$tools/expected.plist" "$app/Contents/Info.plist"
Tests/control-package.sh "$pkg"
for notice in LICENSE NOTICE Skills/awake/LICENSE; do
  cmp "$notice" "$app/Contents/Resources/$notice"
done
cmp "$tools/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE"
Tools/check-pair.sh "$tools/expanded/Payload"
[[ "$(lipo -archs "$app/Contents/MacOS/Awake")" == arm64 ]]
sed "s/@VERSION@/$version/g; s/@BUILD@/$build/g" Packaging/scripts/preinstall | cmp - "$tools/expanded/Scripts/preinstall"
cmp Packaging/scripts/postinstall "$tools/expanded/Scripts/postinstall"
for file in usr/local/bin/awake Library/PrivilegedHelperTools/com.yashwanth.awake.guard; do
  [[ "$(lipo -archs "$tools/expanded/Payload/$file")" == arm64 ]]
done
[[ "$("$tools/bin/generate_keys" --account "$account" -p)" == "$(value SUPublicEDKey)" ]] || {
  echo "Missing or mismatched Awake update key." >&2
  exit 1
}
sign() { "$tools/bin/sign_update" --account "$account" "$@"; }
signature=$(sign -p "$pkg")
sign --verify "$pkg" "$signature"
printf '%s\n' "$signature" > "$pkg.sig"
length=$(stat -f %z "$pkg")
feed="$tools/appcast.xml"
/usr/bin/python3 Tools/appcast.py "$version" "$build" "$signature" "$length" "$@" > "$feed"
sign "$feed"
sign --verify "$feed"
(cd "$tools" && shasum -a 256 "$name" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
cp "$pkg" "$pkg.sig" "$pkg.sha256" "$feed" "$out/"
echo "Verified $name and appcast.xml for v$version. Nothing published."
