# Awake

Keep local agents running on a MacBook while the screen is dark. Pick ∞, 30m, 1h, 2h, 4h, 8h or 12h. Left-click the laptop in the menu bar to start or stop.

![Awake settings preview](Panel.png)

Requires an Apple silicon MacBook running macOS 14 or later. See [device tests and limits](VERIFICATION.md).

## Install Awake

1. When a build is published, download the matching `Awake-X.Y.Z-arm64.pkg` and `.pkg.sha256` files from [Awake releases](https://github.com/yashwanth941v/awake/releases). Choose a stable release unless you intend to test a prerelease.
2. Verify the download in Terminal. For 0.1.47, run the following from the folder containing both files.

   ```sh
   shasum -a 256 -c Awake-0.1.47-arm64.pkg.sha256
   ```

   Expect `OK`. Stop if verification fails. A checksum confirms that the download matches the published file. Anyone who can replace both files can change the checksum too.
3. Keep the lid open. If upgrading, stop the session and quit Awake. Open the package. Installation requires administrator approval because it installs a system-wide helper alongside the app and command-line tool.
4. Open **Awake** from Applications and click the laptop icon in the menu bar. Run `/usr/local/bin/awake --version` to confirm the CLI version matches Settings.

**macOS security warning.** This package is unsigned and has no Apple notarization. macOS may block it because Apple cannot verify the publisher. Only proceed if you trust this project and verified the download. For an unidentified developer warning, follow [Apple’s instructions](https://support.apple.com/en-us/102445) for **System Settings → Privacy & Security → Open Anyway** for this specific installer. If that option is unavailable or macOS reports malware or damage, stop. Keep Gatekeeper enabled.

Use the complete installer for updates and repairs. The helper accepts only its matching app build. Starting with 0.1.46, the installer refuses to replace a newer version or build. If a previous installation left mismatched components, quit Awake and reinstall the same or a newer complete package.

## Install the agent skill

The optional [Awake skill](Skills/awake/SKILL.md) teaches agents to check live status and manage sessions from the command line. Install the Mac app first. The command below installs only the skill and requires [Node.js](https://nodejs.org/) with `npx`.

```sh
npx skills add yashwanth941v/awake --skill awake -g
```

Review the install targets and confirm. `-g` makes the skill available across projects for your user account. Codex and OpenCode share a skills directory. To include Claude Code explicitly alongside both, append `-a codex opencode claude-code` to the command. The separate `find-skills` prompt is optional.

Run `npx skills list -g` to verify the installation. Start a new agent session and ask **“What’s my current Awake session?”** The agent should run `/usr/local/bin/awake status`.

Already linked the skill with Awake 0.1.35? Your link still works. You can skip this step.

## Agent commands

Run as the logged-in user. The installer places `awake` in `/usr/local/bin`. Only closed-lid `start` and `ensure` can launch the app in the background. Open Awake first for other live commands. No UI automation or admin prompt is needed after installation.

```sh
awake status
awake config       # inspect saved settings and login approval
awake update check # check GitHub without installing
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

### Changing settings with an agent

Check `awake schema` for schema version 2 or later. Use these commands only with permission.

- `awake config set battery-cutoff 20` saves a 20% cutoff. Use `awake config` to verify the result. The schema lists all keys and accepted values. Turning on `start-on-power` can start a session immediately.
- `awake duration 30m` resets the shared timer from now, even if this shortens it. It also saves the preset. Use `ensure` to extend without shortening.
- `awake start 2h --lid-open` requires an open lid and `closed-mode` off. This session cannot protect a closed MacBook.

### Reading status

- `endsAt: null` means no timer. Check `stopConditions` for the battery cutoff and unplug rule. `startedBy` identifies the starting interface, not an owner. All callers still share one session.
- `helperConfirmationAgeSeconds` measures the last successful helper response. It can be null and does not replace `protected`. When idle, `lastStopReason` describes the most recent stop since launch, if any.
- Each blocker has a matching entry in `nextSteps`. Detecting Amphetamine blocks closed-lid preflight even if its own session is idle. Awake cannot tell which app owns a system override.
- Serious or critical macOS thermal pressure blocks preflight and displays a warning in the active panel. It never stops a job automatically. Check again as conditions change. Keep a running Mac ventilated and out of bags.

## Using Awake

- Save work and quit other sleep utilities before testing. The app refuses a closed-lid start while Amphetamine is running.
- Open Awake, choose a duration and click Start. Wait for **Closed-lid mode on** before closing the lid. That message means macOS reported the override at the last check. It does not guarantee that a particular agent, network connection or display will work. If the helper is unavailable, you can explicitly turn off closed-lid mode for a lid-open session.
- Launch at login and automatic start are off initially. Automatic sessions start on external power, including when enabled or launched while plugged in, and end on unplug. A manual stop stays stopped until the next power connection. Manual sessions keep their timer when unplugged. The battery stop defaults to 20%, adjustable from 5% to 30% in 5% steps.
- Open Awake again from Applications or Spotlight to recover a hidden icon. There is no telemetry.

- **Run Mac with lid closed** keeps the Mac running so background tasks can continue when the lid shuts.
- **Prevent display sleep** prevents idle display sleep only with the lid closed during a closed-lid session. With the lid open, macOS controls display sleep. Changing the switch or running `awake display off` never requests immediate sleep. When enabled, Awake tries to fade the single active built-in screen to zero once after it detects lid closure and verifies protection. Raise brightness manually when you reopen the lid. The isolated worker uses private DisplayServices functions. Check `lastDimStatus` for the most recent attempt in this session. Only `confirmed` indicates a near-zero readback. A dark screen can still be unlocked.
- At or below the battery cutoff, Start stays disabled until you connect power or the battery rises above the cutoff.
- With **Prevent display sleep** off, closing the lid in a verified closed-lid session requests display sleep if the built-in display is the only online display and is active, awake and unmirrored. With an external monitor connected, Awake skips both dimming and the display sleep request. External displays follow macOS display sleep settings unless the session prevents idle display sleep. Input can wake the screen again. Awake leaves locking to macOS. A locked desktop can block GUI agents while background work continues.
- Upgrading from the old sleep or lock action sets **Prevent display sleep** to off. Awake no longer forces an immediate lock. Lock manually before leaving if your Mac has a password delay.

## Updates

Settings shows the installed version and **Check for Updates**. Monthly checks are on by default and can be turned off. Awake checks GitHub on first launch, then one calendar month after each successful check while running, or at the next launch if overdue. Failed checks retry after a day. Manual checks work with automatic checks off.

Awake checks public GitHub release metadata without sending session details. When a newer stable release is available, open the lid, stop any active session and click **Update**. Sparkle verifies the signed feed and installer, then handles installation and relaunch. The package updates the app, CLI and privileged helper together. Expect a macOS administrator prompt. Users never need access to a release signing key. Automatic checks never install updates on their own.

## Build and verify

Use Xcode 27 or newer with Swift 6 and macOS developer tools. Local builds need an Apple Development signing identity in Keychain for hardened runtime library validation. The build downloads Sparkle 2.11.2 and checks its SHA-256 digest. Run from this directory.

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

## Preparing a release

Increment the version and build number in Packaging/Info.plist. Run the tests and build on Apple silicon. The default build uses an Apple Development identity for the executables and produces an unsigned installer. It does not require Developer ID or notarization. If distributing a notarized package in the future, sign and staple it before preparing updates.

Run `Tools/prepare-update.sh build` on the release Mac after the package is final. It verifies the embedded version and installer guard, signs the update and feed using the publisher’s Sparkle key in Keychain, and writes a SHA-256 checksum. It does not upload anything. Keep the private key on the release Mac. Sparkle signatures protect in-app updates. They do not grant Apple approval to the first download.

Attach `Awake-X.Y.Z-arm64.pkg`, `Awake-X.Y.Z-arm64.pkg.sha256` and `appcast.xml` unchanged to the GitHub release tagged `vX.Y.Z`. Test a browser download before marking the release stable and latest. The in-app checker ignores prereleases.

Build from the exact tagged commit. Link the corresponding source archive, including the build and installer scripts, and the matching [Sparkle source](https://github.com/sparkle-project/Sparkle/tags) alongside the installer. Keep those sources available for as long as the installer is offered.

## Menu behavior

The native segmented picker stays visible during sessions. Click or drag to a different preset to count from that moment, or select ∞ to remove the timer. This updates the running session in place and saves the selection for the next manual session. Automatic sessions still end on unplug. On macOS 27 or newer the AppKit segmented control uses the native tabs role. Older systems use standard segments. The CLI can launch Awake in the background without hiding it.

The menu bar laptop has closed eyes when idle and open eyes during an active session. Both custom symbols are in `Packaging/Symbols.xcassets` and compiled locally with Xcode. With **Hide icon when no session is active** enabled, Awake waits 30 seconds after becoming idle or closing the popover. Opening the menu or starting a session cancels the pending hide. Settings expands in place. Reduce Motion skips the expansion animation. While the popover is open, a passive mouse-down monitor dismisses it for clicks elsewhere in the menu bar.

## License

Awake, including the CLI and privileged helper, is licensed under [GNU GPL version 3 only](LICENSE) (`GPL-3.0-only`). Copyright © 2026 Yashwanth V.

The [standalone agent skill](Skills/awake) is licensed separately under [MIT](Skills/awake/LICENSE). [Sparkle](https://github.com/sparkle-project/Sparkle) retains its own license, included in the app as `Sparkle-LICENSE`.
