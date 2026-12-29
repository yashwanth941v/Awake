#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-build}"
mkdir -p "$out"
swiftc -DTESTING -swift-version 6 -module-cache-path "$out/check-cache" Sources/{Policy,Shared}.swift Helper/Daemon.swift Tests/Checks.swift -o "$out/checks"
"$out/checks"
swiftc -DTESTING -swift-version 6 -module-cache-path "$out/check-cache" Sources/{Policy,Shared}.swift Helper/Daemon.swift Tests/Transport.swift -o "$out/transport"
"$out/transport"
