# Awake

Keep local agents running on a MacBook while the screen is dark. Pick ∞, 30m, 1h, 2h, 4h, 8h or 12h. Left-click the laptop in the menu bar to start or stop.

![Awake settings preview](Panel.png)

**0.1.35 · local test build** for macOS 14+ on Apple silicon. The app and helper compile and pass simulated checks. See VERIFICATION.md for device tests and remaining limits. This is not a public binary release.

## Install the agent skill

[Read the Awake skill](Skills/awake/SKILL.md) before installing. It teaches agents to check live status and control Awake from any project, without clicking the menu bar. The skill is optional. Install Awake on your Mac first, then run the command for your agent as your normal user.

| Agent | Install | Skill location |
| --- | --- | --- |
| OpenCode | `/usr/local/bin/awake install-skill opencode` | `~/.config/opencode/skills/awake` |
| Codex | `/usr/local/bin/awake install-skill codex` | `~/.agents/skills/awake` |
| Claude Code | `/usr/local/bin/awake install-skill claude` | `~/.claude/skills/awake` |

Start a new agent session and ask **“What’s my current Awake session?”** The agent should run `/usr/local/bin/awake status`. A process or saved preference cannot establish live protection.

Each command links to the skill bundled in `/Applications/Awake.app` so it follows app updates. It leaves existing skills untouched. To uninstall the skill, remove only the symlink at the path printed by the command. For other agents or custom directories, save [SKILL.md](Skills/awake/SKILL.md) in an `awake` folder under your agent’s skills directory.

## Agent commands

Run as the logged-in user. The installer places `awake` in `/usr/local/bin`. Start and ensure can launch the app in the background. No UI automation or admin prompt is needed after installation.

```sh
awake status
awake ensure 12h   # create, extend or reuse
awake preflight    # read-only check immediately before closing the lid
awake schema       # command contract, field meanings and exit codes
awake --version    # installed CLI version
```

- Require exit 0 and `readyToCloseLid: true` before closing. Preflight reads the current lid, power, timer and macOS sleep override and checks the latest helper confirmation. It never renews protection. A nonzero exit means keep the lid open and inspect `blockers` or `error`. An already closed lid returns `ALREADY_CLOSED`. Use `status` while closed.
- A successful check is a snapshot. Verify GUI access, network connectivity and progress separately. The system sleep override alone cannot tell you which app owns it.
- Use `awake start 30m` to require a fresh session, or `awake stop` to end the shared one. With permission, `awake display on|off` changes the saved closed-lid display preference. For GUI jobs check `displayAssertion` as well as `protected`.
- All commands return JSON except help. Check the exit code, `ok` and `protected`. A true `protected` requires an active, recently verified closed-lid session and live SleepDisabled readback. Status is read-only. Exit 69 means the app is unreachable.
- Start refuses to replace an existing session. Ensure starts or extends to at least the duration requested from now, without shortening another session. Use `forever` for indefinite protection. An automatic session on power needs explicit handling before replacing it. The command respects the user's lid mode and battery preferences.
- One shared session serves every agent in that login. Only stop a session when authorized. An agent that finds an existing session should leave it running. Stop can immediately allow sleep with the lid down.
- For a coordinated test, run `python3 Tests/lid-check.py` with the app active. It reports status once a second for up to four minutes and exits after reopening. Also verify progress of an actual workload while closed.

## Using Awake

- Save work and quit other sleep utilities before testing. The app refuses a closed-lid start while Amphetamine is running.
- The installer adds Awake to Applications and a privileged background service to macOS. Installation needs an administrator. The test build is ad hoc signed and the package is unsigned. Keep macOS security protections enabled. Do not install if you cannot verify the source.
- Open Awake, choose a duration and click Start. Wait for **Closed-lid mode on** before closing the lid. That message means macOS reported the override at the last check. It does not guarantee that a particular agent, network connection or display will work. If the helper is unavailable, you can explicitly turn off closed-lid mode for a lid-open session.
- Launch at login and automatic start are off initially. Automatic sessions start on external power, including when enabled or launched while plugged in, and end on unplug. A manual stop stays stopped until the next power connection. Manual sessions keep their timer when unplugged. The battery stop defaults to 20%, adjustable from 5% to 30% in 5% steps.
- Open Awake again from Applications or Spotlight to recover a hidden icon. There is no telemetry.

- **Run Mac with lid closed** keeps the Mac running so background tasks can continue when the lid shuts.
- **Keep screen on** prevents idle display sleep only with the lid closed during a closed-lid session. With the lid open, macOS controls display sleep. Changing the switch or running `awake display off` never requests immediate sleep. With Keep screen on enabled, Awake fades the single active built-in screen to zero once after it detects lid closure and verifies protection. Raise brightness manually when you reopen the lid. The isolated worker uses private DisplayServices functions. Check `lastDimStatus` for the most recent attempt in this session. Only `confirmed` indicates a near-zero readback. A dark screen can still be unlocked.
- At or below the battery cutoff, Start stays disabled until you connect power or the battery rises above the cutoff.
- With the switch off, closing the lid in a verified closed-lid session also requests sleep if the built-in display is the only online display and is active, awake and unmirrored. Input can wake the screen again. Awake leaves locking to macOS. A locked desktop can block GUI agents while background work continues.
- Upgrading from the old sleep or lock action sets **Keep screen on** to off. Awake no longer forces an immediate lock. Lock manually before leaving if your Mac has a password delay.

## Build and verify

Use Xcode 27 or newer with Swift 6 and macOS developer tools. Run from this directory.

```sh
./test.sh
./build.sh
pkgutil --payload-files build/Awake.pkg
```

Edit [Awake.icon](Packaging/Awake.icon) in Icon Composer. The build compiles the SVG and glass effects alongside the menu symbols and generates a fallback icon for older macOS versions.

Builds target the host architecture. The installer pairs each app with a helper that accepts that exact signed build. Rebuild and install them together. The app uses a normal IOKit idle assertion. [Apple documents that lid close can still cause sleep](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridlesystemsleep).

## Privilege boundary and limitations

The helper is a root LaunchDaemon at /Library/PrivilegedHelperTools/com.yashwanth.awake.guard with a matching plist under /Library/LaunchDaemons. It requires the console user's client and an [XPC signing requirement](https://developer.apple.com/documentation/foundation/nsxpclistener/setconnectioncodesigningrequirement(_:)) containing the app identifier and code directory hash. The client cannot supply commands or paths. No sudoers rules are added. Awake has no dependency on Amphetamine.

Closed-lid protection uses the system-wide, undocumented pmset disablesleep setting. It can affect manual sleep and other users. The helper checks pmset -g, refuses a preexisting override, writes 1 for an accepted lease and reads back the result. The client renews roughly every ten seconds. A lost override ends the session. The helper attempts to restore 0 on disconnect, expiry, low battery or service restart with an outstanding recovery marker. Lease duration is capped at 35 seconds and the watchdog polls every two seconds. Battery readings and polling can be delayed. A failed helper, hard shutdown or a competing writer can still leave unexpected state. Avoid overlapping utilities. macOS does not provide exclusive ownership of this setting.

After stopping, check that pmset -g reports SleepDisabled 0. If restoration fails, keep the Mac open, quit other sleep tools, and investigate before transporting it. Do not assume that closing the lid makes an active Mac safe to put in a bag.

## Removal

Turn off Launch at login, stop the session, verify normal sleep and quit Awake. Review uninstall.sh before running it with administrator privileges. It removes this app and service, leaving preferences intact. It refuses to proceed with an outstanding recovery marker.

## Release gate

See [Verification](VERIFICATION.md). For distribution, review the system-wide override, choose a license, set SIGN_IDENTITY and INSTALLER_IDENTITY to the appropriate Developer ID identities, then notarize and staple the resulting package. The local package should remain private until physical tests and independent review are complete.

## Menu behavior

The native segmented picker stays visible during sessions. Click or drag to a different preset to count from that moment, or select ∞ to remove the timer. This updates the running session in place and saves the selection for the next manual session. Automatic sessions still end on unplug. On macOS 27 or newer the AppKit segmented control uses the native tabs role. Older systems use standard segments. The CLI launches in the background without hiding the app.

The menu bar laptop has closed eyes when idle and open eyes during an active session. Both custom symbols are in `Packaging/Symbols.xcassets` and compiled locally with Xcode. With **Hide icon when no session is active** enabled, Awake waits 30 seconds after becoming idle or closing the popover. Opening the menu or starting a session cancels the pending hide. Settings expands in place. Reduce Motion skips the expansion animation. While the popover is open, a passive mouse-down monitor dismisses it for clicks elsewhere in the menu bar.
