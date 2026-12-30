#!/bin/bash
# Explicit, manual removal. Keep preferences and unrelated power settings.
set -euo pipefail
if [[ $EUID -ne 0 ]]; then echo "Run with administrator privileges after quitting Awake."; exit 1; fi
if /usr/bin/pgrep -x Awake >/dev/null; then echo "Quit Awake first."; exit 1; fi
label=com.yashwanth.awake.guard
app=/Applications/Awake.app
if [[ -e "$app" ]]; then
  [[ ! -L "$app" && "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == com.yashwanth.awake ]] || { echo "Unexpected app at $app. Stopping."; exit 1; }
fi
if [[ -e /private/var/db/$label.lease ]]; then echo "Wait for Awake to restore sleep before removing it."; exit 1; fi
if /bin/launchctl print system/$label >/dev/null 2>&1; then
  /bin/launchctl bootout system/$label
fi
/bin/rm -f /Library/LaunchDaemons/$label.plist /Library/PrivilegedHelperTools/$label /usr/local/bin/awake
/bin/rm -rf /Applications/Awake.app
/usr/sbin/pkgutil --forget com.yashwanth.awake.pkg
