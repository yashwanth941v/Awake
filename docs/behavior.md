# How Awake works

## Sessions and displays

- Save work and quit other sleep utilities before testing. The app refuses a closed-lid start while Amphetamine is running.
- Open Awake, choose a duration and click Start. Wait for **Closed-lid mode on** before closing the lid. That message means macOS reported the override at the last check. It does not guarantee that a particular agent, network connection or display will work. If the helper is unavailable, you can explicitly turn off closed-lid mode for a lid-open session.
- Launch at login and automatic start are off initially. Automatic sessions start on external power, including when enabled or launched while plugged in, and end on unplug. A manual stop stays stopped until the next power connection. Manual sessions keep their timer when unplugged. The battery stop defaults to 20%, adjustable from 5% to 30% in 5% steps.
- Open Awake again from Applications or Spotlight to recover a hidden icon. There is no telemetry.

### Display sleep and brightness

- **Run Mac with lid closed** keeps the Mac running so background tasks can continue when the lid shuts.
- **Prevent display sleep** prevents idle display sleep only with the lid closed during a closed-lid session. With the lid open, macOS controls display sleep. Changing the switch or running `awake display off` never requests immediate sleep. When enabled, Awake tries to fade the single active built-in screen to zero once after it detects lid closure and verifies protection. Raise brightness manually when you reopen the lid. The isolated worker uses private DisplayServices functions. Check `lastDimStatus` for the most recent attempt in this session. Only `confirmed` indicates a near-zero readback. A dark screen can still be unlocked.
- At or below the battery cutoff, Start stays disabled until you connect power or the battery rises above the cutoff.
- With **Prevent display sleep** off, closing the lid in a verified closed-lid session requests display sleep if the built-in display is the only online display and is active, awake and unmirrored. With an external monitor connected, Awake skips both dimming and the display sleep request. External displays follow macOS display sleep settings unless the session prevents idle display sleep. Input can wake the screen again. Awake leaves locking to macOS. A locked desktop can block GUI agents while background work continues.
- Upgrading from the old sleep or lock action sets **Prevent display sleep** to off. Awake no longer forces an immediate lock. Lock manually before leaving if your Mac has a password delay.

## Updates

Settings shows the installed version and **Check for Updates**. Monthly checks are on by default and can be turned off. Awake checks GitHub on first launch, then one calendar month after each successful check while running, or at the next launch if overdue. Failed checks retry after a day. Manual checks work with automatic checks off.

Awake checks public GitHub release metadata without sending session details. When a newer stable release is available, open the lid, stop any active session and click **Update**. Sparkle verifies the signed feed and installer, then handles installation and relaunch. The package updates the app, CLI and privileged helper together. Expect a macOS administrator prompt. Users never need access to a release signing key. Automatic checks never install updates on their own.

## Privilege boundary and limitations

The helper is a root LaunchDaemon at /Library/PrivilegedHelperTools/com.yashwanth.awake.guard with a matching plist under /Library/LaunchDaemons. It requires the console user's client and an [XPC signing requirement](https://developer.apple.com/documentation/foundation/nsxpclistener/setconnectioncodesigningrequirement(_:)) containing the app identifier and code directory hash. The client cannot supply commands or paths. No sudoers rules are added. Awake has no dependency on Amphetamine.

Closed-lid protection uses the system-wide, undocumented pmset disablesleep setting. It can affect manual sleep and other users. The helper checks pmset -g, refuses a preexisting override, writes 1 for an accepted lease and reads back the result. The client renews roughly every ten seconds. A lost override ends the session. The helper attempts to restore 0 on disconnect, expiry, low battery or service restart with an outstanding recovery marker. Lease duration is capped at 35 seconds and the watchdog polls every two seconds. Battery readings and polling can be delayed. A failed helper, hard shutdown or a competing writer can still leave unexpected state. Avoid overlapping utilities. macOS does not provide exclusive ownership of this setting.

After stopping, check that `pmset -g` reports `SleepDisabled 0`. If restoration fails, keep the Mac open, quit other sleep tools, and investigate before transporting it. Do not assume that closing the lid makes an active Mac safe to put in a bag.

## Menu behavior

The native segmented picker stays visible during sessions. Click or drag to a different preset to count from that moment, or select ∞ to remove the timer. This updates the running session in place and saves the selection for the next manual session. Automatic sessions still end on unplug. On macOS 27 or newer the AppKit segmented control uses the native tabs role. Older systems use standard segments. The CLI can launch Awake in the background without hiding it.

Turn on **Use system accent color** in Settings to replace Awake’s orange with your macOS accent color.

The menu bar laptop has closed eyes when idle and open eyes during an active session. Both custom symbols are in `Packaging/Symbols.xcassets` and compiled locally with Xcode. With **Hide icon when no session is active** enabled, Awake waits 30 seconds after becoming idle or closing the popover. Opening the menu or starting a session cancels the pending hide. Settings expands in place. Reduce Motion skips the expansion animation. While the popover is open, a passive mouse-down monitor dismisses it for clicks elsewhere in the menu bar.
