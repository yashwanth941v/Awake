#!/bin/bash
# Deliberately does not request any power assertions. Run in a foreground terminal.
set -eu
file="$(mktemp "${TMPDIR:-/tmp}/awake-heartbeat.XXXXXX")"
echo "Writing one timestamp per second to $file"
echo 'Press Control-C after reopening to report gaps.'
trap 'awk "NR>1 && \$1-prev>gap {gap=\$1-prev} {prev=\$1} END {print NR, \"samples. Longest interval in seconds\", gap+0}" "$file"; exit 0' INT
while true; do
  date +%s >> "$file"
  sleep 1
done
