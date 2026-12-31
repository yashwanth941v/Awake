# Install Awake with an agent

Use this guide when someone asks you to install Awake on their Mac. Finish with a working app, its command-line tool, and the matching skill installed globally for all supported coding agents on their macOS account. Explain progress in plain language. Handle the terminal work yourself. Pause for decisions, credentials and macOS prompts that need the Mac owner.

## Check the Mac first

- Work in the owner’s login. Confirm Apple silicon (`sysctl -n hw.optional.arm64` returns 1), a MacBook and macOS 14 or later. Keep the lid open throughout installation. Check `ioreg -r -k AppleClamshellState -d 4` or confirm with the owner if uncertain. If closed, wait for reopening.
- If Awake is installed, check its bundle version and run `/usr/local/bin/awake --version` and `/usr/local/bin/awake status`. Exit 69 means unreachable. Never infer an idle session from that. If a session is active, explain who started it and when it ends. Don’t quit, stop or replace it without explicit permission. Check `pmset -g` for an existing sleep override before replacing anything. Never change power settings to clear one.
- For an intact installation that matches the requested version, skip straight to skill setup and verification. Never downgrade a newer installation. Preserve preferences and local changes.

## Choose the installer

Use the newest stable [GitHub release](https://github.com/yashwanth941v/awake/releases) with a matching arm64 package and checksum. Ignore drafts and prereleases unless the owner explicitly requests a specific test build. If the requested package or checksum is missing, stop and report it. For a standard install with no stable release, build from source. If access fails, report the error and retry before choosing another route. Never silently substitute another version.

Explain that the installer adds an app, a CLI and a privileged helper that changes a system-wide sleep setting during closed-lid sessions.

### Verify a package

Download `Awake-X.Y.Z-arm64.pkg` and its matching `.pkg.sha256` from the same release into a fresh temporary folder. Substitute the actual version in both filenames. Check that the checksum file lists only the expected package name and one SHA-256 digest. In that folder run

```sh
shasum -a 256 -c Awake-X.Y.Z-arm64.pkg.sha256
```

Require exit 0 and `OK`. Stop on any mismatch. This detects a corrupted download but cannot authenticate the publisher. The default package is unsigned and unnotarized. If macOS blocks the installer, only the owner should decide whether to follow [Apple’s Open Anyway instructions](https://support.apple.com/en-us/102445) for a trusted, verified download. Stop for damage or malware warnings. Continue to [installation](#install-and-verify) with the verified package. No local build tools are needed.

### Build from source

Use the public main branch. Record the commit and read the expected version and build from `Packaging/Info.plist`.

Check `xcodebuild -version` for Xcode 27 or newer and check for a valid Apple Development identity with `security find-identity -v -p codesigning`. Keep identity details local. If needed, guide the owner through installing full Xcode, opening it to finish setup and adding an Apple Development certificate under Xcode → Settings → Accounts → Manage Certificates. Let them handle sign-in. Resume after rechecking. Never request a password in chat, export keys or disable signing.

Use a fresh temporary directory. Review the build and installer scripts before running them. Stop on any failure.

```sh
work=$(mktemp -d) &&
git clone --depth 1 https://github.com/yashwanth941v/awake.git "$work/awake" &&
cd "$work/awake"
```

```sh
./test.sh && ./build.sh && pkgutil --payload-files build/Awake.pkg
```

Confirm the payload contains the app, CLI, helper and LaunchDaemon. The package itself is unsigned. The build signs the executables locally. Never run release tooling.

## Install and verify

1. Recheck the lid and session before upgrading. With the lid open, if the owner agrees to end an active session, stop it with `/usr/local/bin/awake stop` and verify that normal sleep returned. Have the owner quit an idle Awake. Open the verified download or use `open build/Awake.pkg` for a local build. Guide the owner through Installer and let them approve the administrator prompt directly in macOS. Wait for completion. Never bypass Gatekeeper or install individual components.
2. Open `/Applications/Awake.app`. On an upgrade, warn that a saved **Start when plugged in** preference can start a session on launch. Check `/usr/local/bin/awake --version`, `/usr/local/bin/awake schema`, `/usr/local/bin/awake status` and `/usr/local/bin/awake config`. Expect matching app and CLI versions, schema 2 or later and successful live responses. Check `launchctl print system/com.yashwanth.awake.guard` for helper registration. If unreachable, retry after launch in the same login. Report any remaining failure.
3. Leave session and display settings alone. An idle installation does not demonstrate closed-lid protection.

## Install the skill every time

Use the installed app’s bundled skill, including its MIT license. Install it across projects for every agent supported by the skills CLI on the current user’s account. A working skill in the current agent alone is insufficient.

1. Read `/Applications/Awake.app/Contents/Resources/Skills/awake/SKILL.md`. Check existing Awake copies and symlinks, including `~/.agents/skills/awake` and agent-specific directories. Preserve local edits. Ask before overwriting different files or replacing existing links.
2. With Node.js and `npx` available, run the following as the logged-in user. Keep the wildcard quoted. This may create directories for agents the user hasn’t installed.

```sh
npx skills add /Applications/Awake.app/Contents/Resources/Skills/awake --skill awake -g -a '*'
npx skills list -g
```

3. Verify that `SKILL.md` and `LICENSE` in `~/.agents/skills/awake` match the bundled files. Check agent-specific links such as `~/.claude/skills/awake` and report any failed targets. Verify discovery in the available agents where possible. Explain when a fresh chat is needed.

If `npx` is unavailable, offer to help set up Node.js. If the user prefers manual setup, copy both files into each installed agent’s supported user-level skills directory, respecting existing files and links. Codex and OpenCode share `~/.agents/skills/awake`. Claude Code uses `~/.claude/skills/awake`. Report exactly which agents are covered and any gaps.

## Give a one-minute tour

Report the installed version, skill location, current session and battery cutoff. Show where to find the laptop icon and how to reopen Awake if it’s hidden. Offer these examples with their terminal equivalents. Don’t run the session-changing examples during setup.

| Try asking | What the agent runs |
| --- | --- |
| “Is Awake running? How much time is left?” | `awake status` |
| “Keep this build running for two hours and tell me if I can close the lid.” | `awake ensure 2h` then `awake preflight` |
| “I’m done. Stop Awake for everyone.” | `awake stop` |

Suggest trying the first question in a fresh chat. Only say the lid is ready to close after a successful live preflight with `readyToCloseLid` true. Explain that desktop access and actual job progress need separate checks. Stopping a shared session with the lid down can put the Mac to sleep immediately.
