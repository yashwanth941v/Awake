#!/bin/bash
# Run the real preflight logic on fixtures. Never contact a live daemon.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
# Exercise the historical 0.1.44 installer with the new guard, including
# a successful equal-version repair. Stop the script before all system calls.
sed -e '/^if \/usr\/bin\/pgrep/,$d' -e 's|^app=/Applications/Awake.app$|app=./Awake.app|' \
    -e 's/@VERSION@/0.1.44/g' -e 's/@BUILD@/45/g' "$OLDPWD/Packaging/scripts/preinstall" >check
grep -q '^app=./Awake.app$' check
if grep -Eq 'launchctl|pgrep' check; then exit 1; fi
echo 'echo passed' >>check
expect() {
    local result=reject
    if [[ "$(/bin/sh check pkg / / 2>error || true)" == passed ]]; then result=accept; fi
    if [[ "$result" != "$1" ]]; then cat error; echo "Expected $1, got $result"; exit 1; fi
}
expect accept
mkdir -p Awake.app/Contents
plist=Awake.app/Contents/Info.plist
fixture() {
    plutil -create xml1 "$plist"
    plutil -insert CFBundleIdentifier -string "${3:-com.yashwanth.awake}" "$plist"
    plutil -insert CFBundleShortVersionString -string "$1" "$plist"
    plutil -insert CFBundleVersion -string "$2" "$plist"
}
expect reject
fixture 0.1.45 46; expect reject
fixture 0.1.45 44; expect reject
fixture 0.1.44 46; expect reject
fixture 0.1.44 45; expect accept
fixture 0.1.9 9; expect accept
fixture 0.1.100 44; expect reject
fixture 0.2.0 44; expect reject
fixture invalid 44; expect reject
fixture 0.1.44 invalid; expect reject
fixture 0.1.44 45 org.example.other; expect reject
echo "Installer downgrade, repair and clean-install checks passed."
