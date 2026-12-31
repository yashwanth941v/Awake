# Install Awake with an agent

Install Awake and its bundled skill globally for all supported coding agents in the owner’s macOS account. Group independent checks in one shell call per step. Keep output short. Pause for owner decisions and macOS prompts. Never request credentials, bypass Gatekeeper, or change power settings.

## Check the Mac first

Run these together as the logged-in user. Apple silicon MacBooks require `arm64=1` and macOS 14 or later. Newer models can have a generic Mac identifier.

```sh
printf 'arm64='; sysctl -n hw.optional.arm64
sw_vers -productVersion
ioreg -r -k AppleClamshellState -d 4 | grep '"AppleClamshellState" ='
pmset -g | grep SleepDisabled
command -v npx || echo 'npx unavailable'
if test -x /usr/local/bin/awake; then /usr/local/bin/awake status; fi
if test -d /Applications/Awake.app; then
  plutil -extract CFBundleShortVersionString raw /Applications/Awake.app/Contents/Info.plist
fi
```

**AppleClamshellState = Yes means closed. No means open.** If missing, confirm the MacBook and lid state with the owner. Downloads and builds can proceed with the lid closed. Ask once to open it before installation.

If already installed, verify the existing version first. Skip installation if intact and it meets the request. Never downgrade. Exit 69 means unreachable. Open Awake and retry before assuming it’s idle. Never stop or replace an active session without explicit permission. Investigate an existing sleep override before replacing anything.

## Choose the installer

For a normal install, query `https://api.github.com/repos/yashwanth941v/awake/releases` once. Take the newest published stable release. If the response succeeds but contains no stable releases, build from source. Skip the source section entirely when a package is available. Retry access failures and report unresolved errors. Use an explicitly requested test version only from its matching release. Never substitute another version or build around a missing asset.

Explain that the installer adds an app, a CLI and a privileged helper that changes a system-wide sleep setting during closed-lid sessions.

### Verify a package

Download `Awake-X.Y.Z-arm64.pkg` and its matching `.pkg.sha256` from the same release into a fresh temporary folder. Substitute the actual version in both filenames. Check that the checksum file lists only the expected package name and one SHA-256 digest. In that folder run

```sh
shasum -a 256 -c Awake-X.Y.Z-arm64.pkg.sha256
```

Require exit 0 and `OK`. Stop on any mismatch. A checksum detects corruption. For immutable releases verify the GitHub attestation with a current GitHub CLI when available.

```sh
gh release verify-asset vX.Y.Z Awake-X.Y.Z-arm64.pkg --repo yashwanth941v/awake
```

For independent verification with Swift, download the matching `.pkg.sig` beside the package. Use the verifier from a previously trusted checkout, with the public key pinned independently of this download.

```sh
swift /path/to/awake/Tools/verify-package.swift Awake-X.Y.Z-arm64.pkg
```

Stop if verification fails. Without these tools, compare the package SHA-256 with a digest obtained from the developer over a separate trusted channel. Tell the owner if only the same-release checksum was checked.

The default package is unsigned and unnotarized. If macOS blocks the installer, only the owner should decide whether to follow [Apple’s Open Anyway instructions](https://support.apple.com/en-us/102445) for a trusted, verified download. Stop for damage or malware warnings. Continue to [installation](#install-and-verify) with the verified package. No local build tools are needed.

### Build from source

Clone public main once. Read local files instead of fetching individual files. Record `git rev-parse HEAD` and the version and build from `Packaging/Info.plist`.

Check `xcodebuild -version` for Xcode 27 or newer and check for a valid Apple Development identity with `security find-identity -v -p codesigning`. Keep identity details local. If needed, guide the owner through installing full Xcode, opening it to finish setup and adding an Apple Development certificate under Xcode → Settings → Accounts → Manage Certificates. Let them handle sign-in. Resume after rechecking. Never request a password in chat, export keys or disable signing.

Use a fresh temporary directory. Review `build.sh`, `Tools/sparkle.sh` and `Packaging/scripts/` together before running them. The full developer test suite is separate from installation. Stop on any failure.

```sh
work=$(mktemp -d) &&
git clone --depth 1 https://github.com/yashwanth941v/awake.git "$work/awake" &&
cd "$work/awake"
```

```sh
./build.sh >build.log 2>&1 && pkgutil --payload-files build/Awake.pkg | grep -E '/(MacOS/Awake|bin/awake|com.yashwanth.awake.guard(\.plist)?|Skills/awake/SKILL.md)$'
```

On failure inspect the end of `build.log` and stop. Confirm the app, CLI, helper, LaunchDaemon and skill are all present. The package itself is unsigned. The build signs the executables locally. Never run release tooling.

## Install and verify

1. Confirm the lid is open before installing. On upgrade, recheck the session. If the owner agrees to end an active session, stop it with `/usr/local/bin/awake stop` and verify that normal sleep returned. Have the owner quit an idle Awake. Open the verified download or use `open build/Awake.pkg` for a local build. Guide the owner through Installer and let them approve the administrator prompt directly in macOS. Wait for completion. Never bypass Gatekeeper or install individual components.
2. Warn before launch that **Start when plugged in** can start a saved automatic session. Run `open -g /Applications/Awake.app` and group the following checks together. Check `/usr/local/bin/awake --version`, `/usr/local/bin/awake schema`, `/usr/local/bin/awake status` and `/usr/local/bin/awake config`. Expect matching app and CLI versions, schema 2 or later and successful live responses. Filter schema to `schemaVersion` and `launchctl print system/com.yashwanth.awake.guard` to the running state. If unreachable, retry after launch in the same login. Report any remaining failure.
3. Leave session and display settings alone. An idle installation does not demonstrate closed-lid protection.

## Install the skill every time

Use the installed app’s bundled skill, including its MIT license. Install it across projects for every agent supported by the skills CLI on the current user’s account. Verify global coverage even if the current agent already sees the skill.

1. Use the bundled path below. No agent config files or source lookup are needed. Check existing Awake copies and symlinks, including `~/.agents/skills/awake` and agent-specific directories. Preserve local edits. Ask before overwriting different files or replacing existing links.
2. With Node.js and `npx` available, run the following as the logged-in user. Keep the wildcard quoted. This may create directories for agents the user hasn’t installed.

```sh
npx skills add /Applications/Awake.app/Contents/Resources/Skills/awake --skill awake -g -a '*'
npx skills list -g | grep -i -A 2 awake
```

3. Verify that `SKILL.md` and `LICENSE` in `~/.agents/skills/awake` match the bundled files. Check agent-specific links such as `~/.claude/skills/awake` and report any failed targets. Verify discovery in the available agents where possible. Explain when a fresh chat is needed.

If `npx` is unavailable, offer to help set up Node.js. If the user prefers manual setup, copy both files into each installed agent’s supported user-level skills directory, respecting existing files and links. Codex and OpenCode share `~/.agents/skills/awake`. Claude Code uses `~/.claude/skills/awake`. Report exactly which agents are covered and any gaps.

## Finish briefly

Report the verified version, current session, battery cutoff and skill coverage. Mention the laptop menu icon. Reopening Awake shows a hidden icon. Suggest two prompts for a fresh chat, “Is Awake running?” and “Keep my Mac awake for two hours and check whether I can close the lid.” Don’t run these examples during setup. Only a successful live `awake preflight` with `readyToCloseLid` true supports a go-ahead. Check desktop access and job progress separately.
