#!/bin/bash
# Select the longest-lived valid Apple Development identity for a single team.
set -euo pipefail
export LC_ALL=C
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
security find-identity -v -p codesigning | awk '/"Apple Development:/{print $2}' > "$work/valid"
security find-certificate -a -c 'Apple Development:' -p |
  awk -v dir="$work" '/BEGIN CERTIFICATE/{file=dir "/" ++i ".pem"} file {print > file} /END CERTIFICATE/{close(file);file=""}'
best=0
team=""
for cert in "$work"/*.pem; do
  [[ -f "$cert" ]] || continue
  fingerprint=$(/usr/bin/openssl x509 -in "$cert" -noout -sha1 -fingerprint | cut -d= -f2 | tr -d :)
  grep -Fxq "$fingerprint" "$work/valid" || continue
  issuerTeam=$(/usr/bin/openssl x509 -in "$cert" -noout -subject -nameopt RFC2253 | sed -nE 's/.*OU=([A-Z0-9]{10}),.*/\1/p')
  if [[ -z "$issuerTeam" || ( -n "$team" && "$issuerTeam" != "$team" ) ]]; then
    echo "Cannot select one team. Set SIGN_IDENTITY to the intended fingerprint." >&2
    exit 1
  fi
  team=$issuerTeam
  end=$(/usr/bin/openssl x509 -in "$cert" -noout -enddate | cut -d= -f2)
  expiry=$(date -juf '%b %e %T %Y %Z' "$end" +%s)
  if (( expiry > best )); then
    best=$expiry
    selected=$fingerprint
  fi
done
echo "${selected:-}"
