#!/bin/bash
# Signs local artifacts only. Run on the trusted release Mac after the final build/stapling.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-$PWD/build}"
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
[[ "$("$tools/bin/generate_keys" --account "$account" -p)" == "$(value SUPublicEDKey)" ]] || {
  echo "Missing or mismatched Awake update key." >&2
  exit 1
}
name="Awake-$version-arm64.pkg"
pkg="$out/$name"
cp "$out/Awake.pkg" "$pkg"
/usr/sbin/pkgutil --expand-full "$pkg" "$tools/expanded"
app="$tools/expanded/Payload/Applications/Awake.app"
cmp "$plist" "$app/Contents/Info.plist"
codesign --verify --deep --strict "$app"
sign() { "$tools/bin/sign_update" --account "$account" "$@"; }
signature=$(sign -p "$pkg")
sign --verify "$pkg" "$signature"
length=$(stat -f %z "$pkg")
feed="$out/appcast.xml"
cat > "$feed" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Awake</title>
    <sparkle:bundleIdentifier>com.yashwanth.awake</sparkle:bundleIdentifier>
    <item>
      <title>Awake $version</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/yashwanth941v/awake/releases/download/v$version/$name"
        sparkle:installationType="package" sparkle:edSignature="$signature"
        length="$length" type="application/octet-stream" />
    </item>
  </channel>
</rss>
XML
sign "$feed"
sign --verify "$feed"
echo "Verified $name and appcast.xml for v$version. Nothing published."
