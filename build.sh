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
mkdir -p "$app/Contents/"{MacOS,Resources} "$lib/"{LaunchDaemons,PrivilegedHelperTools} "$stage/Awake.iconset"
export CLANG_MODULE_CACHE_PATH="$out/release-cache"
export SWIFT_MODULECACHE_PATH="$out/release-cache"
swiftc -module-cache-path "$out/release-cache" Packaging/Icon.swift -o "$stage/icon"
"$stage/icon" "$stage/Awake.iconset"
iconutil -c icns "$stage/Awake.iconset" -o "$app/Contents/Resources/Awake.icns"
cp Packaging/Info.plist "$app/Contents/"
cp "Packaging/$helper.plist" "$lib/LaunchDaemons/"
flags=(-swift-version 6 -target "$(uname -m)-apple-macos14" -O -module-cache-path "$out/release-cache")
cp Vendor/Portal/LICENSE "$app/Contents/Resources/Portal-LICENSE.txt"
swiftc "${flags[@]}" -parse-as-library -module-name Portal -package-name Portal -emit-module \
  -emit-module-path "$out/Portal.swiftmodule" -emit-library -static \
  Vendor/Portal/Sources/Portal/*/*.swift -o "$out/libPortal.a"
swiftc "${flags[@]}" -I "$out" "$out/libPortal.a" Sources/*.swift -o "$app/Contents/MacOS/Awake"
sign=(--force --sign "${SIGN_IDENTITY:--}" --options runtime)
codesign "${sign[@]}" "$app"
mkdir -p "$root/usr/local/bin"
swiftc "${flags[@]}" Sources/Policy.swift CLI/AwakeCLI.swift -o "$root/usr/local/bin/awake"
codesign "${sign[@]}" --identifier com.yashwanth.awake.cli "$root/usr/local/bin/awake"
hash="$(codesign -dv --verbose=4 "$app" 2>&1 | awk -F= '/^CDHash=/{print $2}')"
[[ "$hash" =~ ^[a-f0-9]{40}$ ]]
req="identifier \"com.yashwanth.awake\" and cdhash H\"$hash\""
codesign -v -R="$req" "$app"
echo 'let clientRequirement = #"'"$req"'"#' > "$stage/Requirement.swift"
swiftc "${flags[@]}" Sources/{Policy,Shared}.swift Helper/*.swift "$stage/Requirement.swift" -o "$lib/PrivilegedHelperTools/$helper"
codesign "${sign[@]}" --identifier "$helper" "$lib/PrivilegedHelperTools/$helper"
codesign --verify --strict "$lib/PrivilegedHelperTools/$helper"
codesign --verify --strict "$app"
plutil -lint "$app/Contents/Info.plist" "$lib/LaunchDaemons/$helper.plist"
pkgbuild --analyze --root "$root" "$stage/components.plist"
/usr/bin/plutil -replace 0.BundleIsRelocatable -bool NO "$stage/components.plist"
args=()
if [[ -n "${INSTALLER_IDENTITY:-}" ]]; then args=(--sign "$INSTALLER_IDENTITY"); fi
pkgbuild --root "$root" --ownership recommended --identifier com.yashwanth.awake.pkg --version 0.1.8 --install-location / --component-plist "$stage/components.plist" --scripts Packaging/scripts ${args[@]+"${args[@]}"} "$out/Awake.pkg"
pkgutil --payload-files "$out/Awake.pkg"
echo "Built $out/Awake.pkg"
