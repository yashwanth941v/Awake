#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
stage="$(mktemp -d "$out/stage.XXXXXX")"
root="$stage/root"
app="$root/Applications/Awake.app"
helper=com.yashwanth.awake.guard
lib="$root/Library"
mkdir -p "$app/Contents/"{MacOS,Resources} "$lib/"{LaunchDaemons,PrivilegedHelperTools}
export CLANG_MODULE_CACHE_PATH="$out/release-cache"
export SWIFT_MODULECACHE_PATH="$out/release-cache"
xcrun actool --output-format human-readable-text --platform macosx --minimum-deployment-target 14.0 \
  --target-device mac --app-icon Awake --output-partial-info-plist "$stage/icon.plist" \
  --compile "$app/Contents/Resources" Packaging/Symbols.xcassets Packaging/Awake.icon
test -s "$app/Contents/Resources/Awake.icns"
test -s "$app/Contents/Resources/Assets.car"
# Preserve existing skill links created by Awake 0.1.35.
cp -R Skills "$app/Contents/Resources/"
cp LICENSE NOTICE "$app/Contents/Resources/"
cp Packaging/Info.plist "$app/Contents/"
cp "Packaging/$helper.plist" "$lib/LaunchDaemons/"
flags=(-swift-version 6 -target "$(uname -m)-apple-macos14" -Osize -whole-module-optimization
  -Xlinker -dead_strip -module-cache-path "$out/release-cache")
identity="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Apple Development:/{print $2;exit}')}"
if [[ -z "$identity" || "$identity" == "-" ]]; then
  echo "Sparkle needs a team signing identity. Select Apple Development for local builds or Developer ID Application for distribution." >&2
  exit 1
fi
sign=(--force --sign "$identity" --options runtime)
Tools/sparkle.sh "$stage/tools"
framework="$app/Contents/Frameworks/Sparkle.framework"
mkdir -p "$app/Contents/Frameworks"
ditto "$stage/tools/Sparkle.framework" "$framework"
cp "$stage/tools/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE"
for part in "$framework"/Versions/B/{XPCServices/*.xpc,Updater.app,Autoupdate} "$framework"; do
  codesign "${sign[@]}" "$part"
done
swiftc "${flags[@]}" -F "$stage/tools" -Xlinker -rpath -Xlinker @executable_path/../Frameworks Sources/*.swift -o "$app/Contents/MacOS/Awake"
codesign "${sign[@]}" "$app"
mkdir -p "$root/usr/local/bin"
version="$(plutil -extract CFBundleShortVersionString raw Packaging/Info.plist)"
buildNumber="$(plutil -extract CFBundleVersion raw Packaging/Info.plist)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$buildNumber" =~ ^[0-9]+$ ]]
mkdir "$stage/scripts"
sed "s/@VERSION@/$version/g; s/@BUILD@/$buildNumber/g" Packaging/scripts/preinstall > "$stage/scripts/preinstall"
cp Packaging/scripts/postinstall "$stage/scripts/"
chmod 755 "$stage/scripts/"*
echo "let cliVersion = \"$version\"" > "$stage/Version.swift"
swiftc "${flags[@]}" Sources/Policy.swift CLI/AwakeCLI.swift "$stage/Version.swift" -o "$root/usr/local/bin/awake"
codesign "${sign[@]}" --identifier com.yashwanth.awake.cli "$root/usr/local/bin/awake"
hash="$(codesign -dv --verbose=4 "$app" 2>&1 | awk -F= '/^CDHash=/{print $2}')"
[[ "$hash" =~ ^[a-f0-9]{40}$ ]]
req="identifier \"com.yashwanth.awake\" and cdhash H\"$hash\""
codesign -v -R="$req" "$app"
echo 'let clientRequirement = #"'"$req"'"#' > "$stage/Requirement.swift"
swiftc "${flags[@]}" Sources/{Policy,Shared}.swift Helper/*.swift "$stage/Requirement.swift" -o "$lib/PrivilegedHelperTools/$helper"
codesign "${sign[@]}" --identifier "$helper" "$lib/PrivilegedHelperTools/$helper"
codesign --verify --strict "$lib/PrivilegedHelperTools/$helper"
codesign --verify --deep --strict "$app"
plutil -lint "$app/Contents/Info.plist" "$lib/LaunchDaemons/$helper.plist"
pkgbuild --analyze --root "$root" "$stage/components.plist"
/usr/bin/plutil -replace 0.BundleIsRelocatable -bool NO "$stage/components.plist"
args=()
if [[ -n "${INSTALLER_IDENTITY:-}" ]]; then args=(--sign "$INSTALLER_IDENTITY"); fi
pkgbuild --root "$root" --ownership recommended --identifier com.yashwanth.awake.pkg --version "$version" --install-location / --component-plist "$stage/components.plist" --scripts "$stage/scripts" ${args[@]+"${args[@]}"} "$out/Awake.pkg"
pkgutil --payload-files "$out/Awake.pkg"
echo "Built $out/Awake.pkg"
