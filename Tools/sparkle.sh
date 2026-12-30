#!/bin/bash
# Fetch the same upstream build for embedding, signing and testing.
set -euo pipefail
version=2.11.2
digest=5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528
cache="${HOME}/Library/Caches/com.yashwanth.awake.build"
mkdir -p "$cache" "$1"
archive="$cache/Sparkle-$version.tar.xz"
if [[ ! -f "$archive" ]]; then
  tmp=$(mktemp "$cache/download.XXXXXX")
  curl --fail --location --proto '=https' --retry 2 -o "$tmp" "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz"
  echo "$digest  $tmp" | shasum -a 256 -c -
  mv "$tmp" "$archive"
fi
echo "$digest  $archive" | shasum -a 256 -c -
tar -xf "$archive" -C "$1" Sparkle.framework bin LICENSE
