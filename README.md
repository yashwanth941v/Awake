# Awake

Keep local agents running on a MacBook while the screen is dark. Pick ∞, 30m, 1h, 2h, 4h, 8h or 12h. Left-click the laptop in the menu bar to start or stop.

![Awake settings preview](Panel.png)

**0.1.17 · local test build** for macOS 14+ on Apple silicon. The app and helper compile and pass simulated checks. See VERIFICATION.md for device tests and remaining limits. This is not a public binary release.

## Agent commands

Run as the logged-in user. The installer places `awake` in `/usr/local/bin`. Start and ensure can launch the app in the background. No UI automation or admin prompt is needed after installation.

```sh
awake status
awake ensure 12h   # create, extend or reuse
awake status       # check active and protected
```

- Use `awake start 30m` to require a fresh session, or `awake stop` to end the shared one. With permission, `awake display on|off` and `awake dim on|off` change saved preferences. For GUI jobs check `displayAssertion` as well as `protected`.
- All commands return JSON except help. Check the exit code, `ok` and `protected`. A true `protected` requires an active, recently verified closed-lid session and live SleepDisabled readback. Status is read-only. Exit 69 means the app is unreachable.
- Start refuses to replace an existing session. Ensure starts or extends to at least the duration requested from now, without shortening another session. Use `forever` for indefinite protection. An automatic session on power needs explicit handling before replacing it. The command respects the user's lid mode and battery preferences.
- One shared session serves every agent in that login. Only stop a session when authorized. An agent that finds an existing session should leave it running. Stop can immediately allow sleep with the lid down.
- For a coordinated test, run `python3 Tests/lid-check.py` with the app active. It reports status once a second for up to four minutes and exits after reopening. Also verify progress of an actual workload while closed.

## Using Awake

- Save work and quit other sleep utilities before testing. The app refuses a closed-lid start while Amphetamine is running.
- The installer adds Awake to Applications and a privileged background service to macOS. Installation needs an administrator. The test build is ad hoc signed and the package is unsigned. Keep macOS security protections enabled. Do not install if you cannot verify the source.
- Open Awake, choose a duration and click Start. Wait for **Lid protection on** before closing the lid. That message means macOS reported the override at the last check. It does not guarantee that a particular agent, network connection or display will work. If the helper is unavailable, you can explicitly turn off closed-lid mode for a lid-open session.
- **On lid close** defaults to **Do nothing**. This action alone requests neither sleep nor lock. Existing macOS policies still apply. The new selector replaces both legacy toggles and starts at the default on upgrade.
- **Sleep display** requests display sleep once on closure during a verified session with only the built-in screen active, online, awake and unmirrored. Depending on your password settings, macOS may lock immediately or after a delay.
- **Lock screen** explicitly requests an immediate lock using a private login framework symbol. That request can fail on some OS versions. Lock manually before leaving the Mac unattended.
- Launch at login and automatic start are off initially. Automatic sessions start on external power, including when enabled or launched while plugged in, and end on unplug. A manual stop stays stopped until the next power connection. Manual sessions keep their timer when unplugged. The battery stop defaults to 20%, adjustable from 5% to 90%.
- Open Awake again from Applications or Spotlight to recover a hidden icon. The clock button shows recent events. History is limited to 20 local entries. There is no telemetry.

- **Sleep Display Now** requests immediate sleep for **all displays** during an active session. It uses the local macOS command `pmset displaysleepnow` without changing persistent settings or releasing the session. Input can wake the display and macOS may require authentication. History records the request, not physical confirmation that the panel turned off.
- **Keep display awake** blocks idle display sleep during sessions. This can leave the desktop unlocked. Screen savers, explicit locks and security policies still apply. Locked sessions can block GUI agents while background work continues.
- **Dim to zero on lid close** is experimental. With Do nothing and Keep display awake enabled, a separate process uses private DisplayServices APIs on a single active built-in display during verified protection. It attempts to restore brightness on open or session end if still near zero. If restoration fails, use the brightness keys. Dimming offers no security.
- Both preferences default off. Awake never simulates input.

## Build and verify

Use Xcode 27 or newer with Swift 6 and macOS developer tools. Run from this directory.

```sh
./test.sh
./build.sh
pkgutil --payload-files build/Awake.pkg
```

Builds target the host architecture. The installer pairs each app with a helper that accepts that exact signed build. Rebuild and install them together. The app uses a normal IOKit idle assertion. [Apple documents that lid close can still cause sleep](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridlesystemsleep).

## Privilege boundary and limitations

The helper is a root LaunchDaemon at /Library/PrivilegedHelperTools/com.yashwanth.awake.guard with a matching plist under /Library/LaunchDaemons. It requires the console user's client and an [XPC signing requirement](https://developer.apple.com/documentation/foundation/nsxpclistener/setconnectioncodesigningrequirement(_:)) containing the app identifier and code directory hash. The client cannot supply commands or paths. No sudoers rules are added. Awake has no dependency on Amphetamine.

Closed-lid protection uses the system-wide, undocumented pmset disablesleep setting. It can affect manual sleep and other users. The helper checks pmset -g, refuses a preexisting override, writes 1 for an accepted lease and reads back the result. The client renews roughly every ten seconds. A lost override ends the session. The helper attempts to restore 0 on disconnect, expiry, low battery or service restart with an outstanding recovery marker. Lease duration is capped at 35 seconds and the watchdog polls every two seconds. Battery readings and polling can be delayed. A failed helper, hard shutdown or a competing writer can still leave unexpected state. Avoid overlapping utilities. macOS does not provide exclusive ownership of this setting.

After stopping, check that pmset -g reports SleepDisabled 0. If restoration fails, keep the Mac open, quit other sleep tools, and investigate before transporting it. Do not assume that closing the lid makes an active Mac safe to put in a bag.

## Removal

Turn off Launch at login, stop the session, verify normal sleep and quit Awake. Review uninstall.sh before running it with administrator privileges. It removes this app and service, leaving preferences intact. It refuses to proceed with an outstanding recovery marker.

## Release gate

See [Verification](VERIFICATION.md). For distribution, review the private lock API and system-wide override, choose a license, set SIGN_IDENTITY and INSTALLER_IDENTITY to the appropriate Developer ID identities, then notarize and staple the resulting package. The local package should remain private until physical tests and independent review are complete.

## Menu behavior

The native segmented picker stays visible during sessions. Click or drag to a different preset to count from that moment, or select ∞ to remove the timer. This updates the running session in place and saves the selection for the next manual session. Automatic sessions still end on unplug. On macOS 27 or newer the AppKit segmented control uses the native tabs role. Older systems use standard segments. The CLI launches in the background without hiding the app.

The menu bar laptop has closed eyes when idle and open eyes during an active session. Both custom symbols are in `Packaging/Symbols.xcassets` and compiled locally with Xcode. With Hide icon when inactive enabled, Awake waits 30 seconds after becoming idle or closing the popover. Opening the menu or starting a session cancels the pending hide. Settings expands in place. Reduce Motion skips the expansion animation. While the popover is open, a passive mouse-down monitor dismisses it for clicks elsewhere in the menu bar.
