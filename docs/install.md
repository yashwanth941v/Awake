# Install Awake with an agent

Use the [README prompt](../README.md#install-with-your-agent) on an Apple silicon MacBook running macOS 14 or later. Keep the lid open. The app uses a privileged helper to manage sleep during closed-lid sessions.

## Fast setup

Before running setup, tell the owner “Keep the lid open and approve Awake in Installer. If macOS can’t verify the developer, dismiss the alert and go to **System Settings → Privacy & Security**. Scroll to **Security**, click **Open Anyway** beside Awake, then confirm **Open**.”

Run the following block in one shell call as the logged-in owner, with a timeout of at least four minutes. It checks prerequisites itself. Wait for completion. On success use the verified results directly and go to **Finish briefly**. Only investigate errors or missing results.

This guide pins the setup script. Stop on a checksum mismatch. Never substitute a new digest from the download.

```sh
(
  set -eu
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  cd "$work"
  curl -q -fsSL --proto '=https' --connect-timeout 4 --max-time 10 --retry 1 --retry-all-errors \
    -H 'Accept: application/vnd.github.raw+json' \
    -o setup.sh 'https://api.github.com/repos/yashwanth941v/awake/contents/setup.sh?ref=main'
  echo "5df2d356f7cbc1aadcc5654a5b78211cbd5923b455b04686f39fa8e10983b1e8  setup.sh" | shasum -a 256 -c - || exit 1
  bash setup.sh
)
```

**If macOS blocks Awake**, ask which warning appeared. For an unverified developer warning on the verified Awake package, walk the owner through [Open Anyway](https://support.apple.com/en-us/102445) as described above. Let them approve it themselves and finish Installer. Keep the current setup running while they do this. If it timed out, rerun the verified block once Installer finishes. Stop for damage or malware warnings, failed verification, or an unfamiliar prompt.

**If you see `AWAKE_NEEDS_NODE`**, use your native question picker (plain text if unavailable). Ask “Awake setup needs Node.js 22.20 or later with npm. How would you like to continue?” Offer “Install or update Node.js with npm and continue”, “I’ll install it myself”, and “Cancel”. Wait for the choice. With permission, use the owner's existing version manager or the [official Node.js LTS macOS installer](https://nodejs.org/en/download). Let the owner handle approvals. After installation, refresh the shell environment and rerun the verified block. If still blocked, report what’s missing.

Awake itself runs without Node.js. Setup uses Node.js and npm for verification and skill installation. It downloads the latest stable package, checksum and signature concurrently, checks GitHub’s release digest and the pinned Awake signing key, and verifies the attestation if `gh` is available. The owner approves the installation directly in macOS. Never ask for passwords or disable Gatekeeper.

Setup waits up to three minutes for the package receipt and running helper. It opens Awake, checks the CLI and app, installs the bundled skill using `skills@1.13.1`, and verifies the files for each global target. This can create directories for agents you haven’t installed. An existing healthy installation is reused. Setup never stops a session or upgrades an installed app.

## Finish briefly

Report the version, current session, cutoff and verified skill coverage from the final output. Mention the laptop menu icon. Offer two prompts for a fresh chat, “Is Awake running?” and “Keep my Mac awake for two hours and check whether I can close the lid.” Do not run them during setup. Only a successful live `awake preflight` with `readyToCloseLid` true supports closing the lid.

## If setup stops

- **Download or signature failure.** Stop before installing. Check connectivity and use `bash setup.sh --check` to test downloads without installing the app or skills. Never skip verification.
- **Installer pending.** Finish the macOS prompts and rerun setup. If the saved automatic start preference is enabled, opening Awake on power may start a session. Let the owner open it.
- **Previous installation.** Keep the lid open. Never replace an active or unreachable session. Resolve existing sleep overrides and confirm the owner wants any repair before reinstalling a complete package.
- **Local skill changes.** Preserve custom files and links. Ask the owner before replacing anything.
- **Missing Node.js or npm.** Follow the picker instructions above. Report incomplete setup until the skill is verified.

## Manual installation

Download the `.pkg` and its verification files from the [latest stable release](https://github.com/yashwanth941v/awake/releases/latest). Use a prerelease only if explicitly requested. For a source build see the [development guide](development.md).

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

The default package is unsigned and unnotarized. If macOS blocks the installer, only the owner should decide whether to follow [Apple’s Open Anyway instructions](https://support.apple.com/en-us/102445) for a trusted, verified download. Stop for damage or malware warnings. Open the verified package with the lid open. Approve the installation, launch Awake from Applications, and check that `/usr/local/bin/awake status` responds.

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
