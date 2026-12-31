# Awake

Awake is a native macOS menu bar app for Apple silicon MacBooks. Its main job is to keep local agents and long-running tasks working with the lid closed, including on battery. Favor a small native UI and reliable, scriptable session controls. Distinguish system sleep, display sleep, brightness and screen locking. A verified sleep override cannot guarantee desktop access or job progress.

## Working on Awake

- Start with README.md, git status and recent commits. Preserve work in progress. Check Packaging/Info.plist for the build version and VERIFICATION.md for historical test evidence.
- Sources/ contains the SwiftUI and AppKit interface, session model, power policy, display handling and Sparkle updates. CLI/AwakeCLI.swift exposes JSON commands. Helper/Daemon.swift manages the privileged sleep override. The app and helper must be installed as a matching pair.
- Keep CLI behavior, schema, tests and Skills/awake/SKILL.md consistent. The app, helper and CLI are GPL-3.0-only. The standalone skill is MIT.
- Prefer small reversible changes. Check assumptions against the source and distinguish simulated results from supervised hardware tests. Bump versions at release checkpoints. Coordinate physical tests and installs, and get explicit approval before publishing a release.

## Operating the installed app

Use the command line instead of clicking the menu bar. Run in the Mac owner's login session. All agents share one Awake session.

- Check with `/usr/local/bin/awake status` before long jobs. Output is JSON. An unreachable app exits 69.
- When the user requests closed-lid protection, use `/usr/local/bin/awake ensure 12h` or their chosen duration. Valid values are 30m, 1h, 2h, 4h, 8h, 12h and forever. Ensure extends from now if necessary. Avoid polling ensure.
- Before closing, require `/usr/local/bin/awake preflight` to exit 0 with `readyToCloseLid` true. While closed use status and verify `ok`, `active` and `protected` are true. A running timer alone is insufficient. If protection fails, keep the lid open and report the error. Do not edit system power settings as a fallback.
- Only stop a shared session with authorization. Use `/usr/local/bin/awake stop`. Stopping may put a closed Mac to sleep immediately.
- Build using ./build.sh and test with ./test.sh. Tests use simulated power. Coordinate all physical lid tests and any install or upgrade with the user.
- Read the ensure response. Actions are started, extended or unchanged. A second start refuses to overwrite a session. No per-agent ownership is enforced.
- For GUI jobs, check keepDisplayAwake before closing the lid. With authorization, awake display on saves a preference to prevent idle display sleep only while the lid is closed. Awake attempts to dim the built-in screen to zero on closure when it is the only active, online display. It skips dimming with an external display connected. Raise brightness manually on reopening. Check displayAssertion and lastDimStatus after closing. This does not unlock a Mac. Check real GUI access separately.
