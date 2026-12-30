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
for bad in "" "ensure" "preflight extra" "install-skill unknown"; do
  result=0
  "$scratch/awake" $bad > "$scratch/error.json" || result=$?
  test "$result" = 64
  grep -q INVALID_ARGUMENTS "$scratch/error.json"
done
"${cli[@]}" -DSKILL_TEST Tests/SkillLink.swift -o "$scratch/link"
for target in codex opencode claude; do
  "$scratch/link" "$target" "$scratch/home" | grep -q '"changed":true'
  "$scratch/link" "$target" "$scratch/home" | grep -q '"changed":false'
done
for dir in .agents .config/opencode .claude; do
  cmp Skills/awake/SKILL.md "$scratch/home/$dir/skills/awake/SKILL.md"
done
mkdir -p "$scratch/conflict/.agents/skills/awake"
echo existing > "$scratch/conflict/.agents/skills/awake/SKILL.md"
if "$scratch/link" codex "$scratch/conflict" > "$scratch/conflict.json"; then exit 1; fi
grep -qx existing "$scratch/conflict/.agents/skills/awake/SKILL.md"
echo "CLI discovery, usage and isolated skill installation checks passed."
