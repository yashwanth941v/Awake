#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-build}"
mkdir -p "$out"
swiftc -DTESTING -swift-version 6 -module-cache-path "$out/check-cache" Sources/{Policy,Shared}.swift Helper/Daemon.swift Tests/Checks.swift -o "$out/checks"
"$out/checks"
swiftc -DTESTING -swift-version 6 -module-cache-path "$out/check-cache" Sources/{Policy,Shared}.swift Helper/Daemon.swift Tests/Transport.swift -o "$out/transport"
"$out/transport"

scratch=$(mktemp -d "$out/cli.XXXXXX")
echo 'let cliVersion = "test"' > "$scratch/Version.swift"
cli=(swiftc -swift-version 6 -module-cache-path "$out/check-cache" Sources/Policy.swift CLI/AwakeCLI.swift "$scratch/Version.swift")
"${cli[@]}" -o "$scratch/awake"
"$scratch/awake" schema > "$scratch/schema.json"
"$scratch/awake" --help --json | cmp - "$scratch/schema.json"
"$scratch/awake" --version | grep -q '"version":"test"'
for bad in "" "ensure" "preflight extra" "install-skill codex"; do
  result=0
  "$scratch/awake" $bad > "$scratch/error.json" || result=$?
  test "$result" = 64
  grep -q INVALID_ARGUMENTS "$scratch/error.json"
done
if grep -q install-skill "$scratch/schema.json"; then exit 1; fi
echo "CLI discovery and usage checks passed."
swiftc -swift-version 6 -module-cache-path "$out/check-cache" Sources/Updates.swift Tests/UpdateChecks.swift -o "$out/update-checks"
"$out/update-checks"
/usr/bin/python3 Tests/appcast.py
bash Tests/installer.sh
swiftc -swift-version 6 -module-cache-path "$out/check-cache" Sources/Policy.swift Tests/AgentChecks.swift -o "$out/agent-checks"
"$out/agent-checks" "$scratch/schema.json"
