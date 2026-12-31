#!/bin/bash
# Invoked by build.sh after the nested Sparkle framework is signed.
set -euo pipefail
app=$1
stage=$2
identity=$3
team=$(codesign -dv "$app/Contents/Frameworks/Sparkle.framework" 2>&1 | sed -n 's/^TeamIdentifier=//p')
[[ "$team" =~ ^[A-Z0-9]{10}$ ]]
group="$team.com.yashwanth.awake.control"
ext="$app/Contents/PlugIns/AwakeControl.appex"
mkdir -p "$ext/Contents/"{MacOS,Resources}
cp ControlCenter/Info.plist "$ext/Contents/"
for key in CFBundleVersion CFBundleShortVersionString; do
  plutil -insert "$key" -string "$(plutil -extract "$key" raw "$app/Contents/Info.plist")" "$ext/Contents/Info.plist"
done
for bundle in "$app" "$ext"; do
  plutil -insert AwakeControlGroup -string "$group" "$bundle/Contents/Info.plist"
done
cat > "$stage/app.entitlements" <<PLIST
<plist version="1.0"><dict>
<key>com.apple.security.application-groups</key><array><string>$group</string></array>
</dict></plist>
PLIST
cp "$stage/app.entitlements" "$stage/control.entitlements"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.app-sandbox bool true' "$stage/control.entitlements"
xcrun actool --platform macosx --minimum-deployment-target 27.0 --target-device mac \
  --compile "$ext/Contents/Resources" Packaging/Symbols.xcassets
sdk=$(xcrun --show-sdk-path)
toolchain=$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")
xc=$(xcodebuild -version | awk '/Build version/{print $3}')
echo '["AppIntent","AppEnum","AppEntity","AppIntentsPackage"]' > "$stage/protocols.json"
compile_target() {
  local bundle=$1 module=$2 minimum=$3
  shift 3
  local triple="arm64-apple-macos$minimum"
  local binary="$bundle/Contents/MacOS/$module"
  local resources="$bundle/Contents/Resources"
  local sources=("$PWD/ControlCenter/SessionIntent.swift")
  if [[ "$module" == Awake ]]; then
    sources+=("$PWD"/Sources/*.swift)
  else
    sources+=("$PWD/ControlCenter/Widget.swift")
  fi
  printf '%s\n' "${sources[@]}" > "$stage/sources.txt"
  echo "$stage/$module.swiftconstvalues" > "$stage/values.txt"
  swiftc -target "$triple" -swift-version 6 -module-name "$module" -Osize -whole-module-optimization \
    -Xlinker -dead_strip -module-cache-path "$SWIFT_MODULECACHE_PATH" \
    -emit-const-values-path "$stage/$module.swiftconstvalues" -const-gather-protocols-list "$stage/protocols.json" \
    "$@" "${sources[@]}" -o "$binary"
  xcrun appintentsmetadataprocessor --toolchain-dir "$toolchain" --module-name "$module" \
    --sdk-root "$sdk" --xcode-version "$xc" --platform-family macOS --deployment-target "$minimum" \
    --bundle-identifier "$(plutil -extract CFBundleIdentifier raw "$bundle/Contents/Info.plist")" \
    --output "$resources" --target-triple "$triple" --binary-file "$binary" \
    --source-file-list "$stage/sources.txt" --swift-const-vals-list "$stage/values.txt" \
    --compile-time-extraction --deployment-aware-processing --no-app-shortcuts-localization
  plutil -extract actions.SetAwakeSession.identifier raw "$resources/Metadata.appintents/extract.actionsdata" | grep -x SetAwakeSession
}
compile_target "$ext" AwakeControl 27.0 -D AWAKE_EXTENSION -application-extension -parse-as-library \
  -Xlinker -e -Xlinker _NSExtensionMain
codesign --force --sign "$identity" --options runtime --entitlements "$stage/control.entitlements" "$ext"
codesign --verify --strict "$ext"
compile_target "$app" Awake 14.0 -F "$stage/tools" -Xlinker -rpath -Xlinker @executable_path/../Frameworks
