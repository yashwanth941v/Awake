# Awake

**Keep your MacBook running with the lid closed.** Start a session from the menu bar or let a coding agent start one from the terminal. Awake checks that macOS has applied the sleep override. Check the job itself to confirm it’s still making progress.

For Apple silicon MacBooks running macOS 14 or later. Works on battery or plugged in. No external monitor required.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/Panel-dark.png">
  <img src="Panel.png" width="308" alt="Awake menu showing an indefinite closed-lid session with display sleep allowed">
</picture>

[Install](#install) · [Start a session](#start-a-session) · [Use with agents](#use-with-agents) · [Build from source](#build-from-source)

## Install

Awake installs a menu bar app, the `awake` command, and a privileged helper. The helper changes a system-wide sleep setting during closed-lid sessions. [How the helper works](docs/behavior.md#privilege-boundary-and-limitations)

### Build from source

Until an installer is available on [GitHub Releases](https://github.com/yashwanth941v/awake/releases), build it locally. You’ll need Xcode 27 or later and an Apple Development signing identity in Keychain. See the [build guide](docs/development.md) for details.

```sh
git clone https://github.com/yashwanth941v/awake.git
cd awake
./test.sh
./build.sh
```

1. Keep the lid open. If upgrading, stop the session and quit Awake.
2. Open `build/Awake.pkg` and approve the administrator prompt. The default build signs the executables but leaves the installer unsigned.
3. Open **Awake** from Applications and click the laptop icon in the menu bar. Run `/usr/local/bin/awake --version` to compare the CLI version with the version in **Settings**.

<details>
<summary>How to verify a downloaded release</summary>

Download the `.pkg` and matching `.pkg.sha256` from the same release. In the folder containing both files, replace `X.Y.Z` with the release version and run

```sh
shasum -a 256 -c Awake-X.Y.Z-arm64.pkg.sha256
```

Continue only if the result says `OK`. This checks the download against the published file. It cannot verify the publisher. Follow the installation steps above using the downloaded package.

If macOS can’t verify the developer, use [Apple’s Open Anyway instructions](https://support.apple.com/en-us/102445) only if you trust the project and verified the download. Stop if the option is missing or macOS reports damage or malware. Keep Gatekeeper enabled.

</details>

## Start a session

1. Quit Amphetamine and other sleep utilities. Turn on **Run Mac with lid closed**.
2. Choose **30m**, **1h**, **2h**, **4h**, **8h**, **12h**, or **∞**. Click **Start**.
3. Wait for **Closed-lid mode on** before closing the lid. For the first run, try a short job and check that it made progress.

Choosing a different duration resets the timer from now. **∞** removes the timer. On battery, sessions still stop at **20%** by default. You can choose a cutoff from 5% to 30% in Settings.

With **Start when plugged in** enabled, connecting power while Awake is idle starts a session without a timer. Enabling it while plugged in can start one immediately. Unplugging ends an automatic session. Manual sessions continue on battery until the timer or battery cutoff ends them.

For an open-lid session, turn off **Run Mac with lid closed** before starting. Awake prevents idle system sleep only. Keep the lid open.

**Keep your Mac on a ventilated surface.** Stop the session and confirm normal sleep before putting it in a bag.

### Does the screen stay on?

For builds, downloads, and terminal jobs, leave **Prevent display sleep** off. Your Mac can keep working while the screen sleeps. macOS controls locking.

| With the lid closed | Off | On |
| --- | --- | --- |
| Built-in display only | Awake requests display sleep on closure if the screen is active, awake and unmirrored. | Awake prevents idle display sleep and tries to dim the screen to 0%. Raise brightness manually when you reopen it. |
| External monitor connected | Displays follow macOS display sleep settings. | Awake prevents idle display sleep and leaves brightness alone. |

A dark screen can still be unlocked. A locked screen can block agents that use the desktop. Test GUI access separately. [Display behavior and limitations](docs/behavior.md)

## Use with agents

The CLI comes with Awake. Run these commands as the logged-in user with the lid open.

```sh
awake status
awake ensure 2h && awake preflight
```

- **Check the session.** If `status` exits with code 69, open Awake and retry in the same macOS login.
- **Request time once.** With closed-lid mode enabled, `ensure 2h` starts a session or extends a manual session to at least two hours from now. It leaves longer sessions unchanged and refuses to extend automatic sessions. Repeating it can keep moving the deadline.
- **Before closing**, require `preflight` to exit with code 0 and return `"readyToCloseLid": true`. Otherwise keep the lid open and read `error`, `blockers` and `nextSteps`.
- **While closed**, use `awake status` and check that `ok`, `active` and `protected` are all true. For desktop jobs, also check `displayAssertion` if you enabled **Prevent display sleep**. Test desktop access separately.

**All agents share one session.** Only run `awake stop` with permission. It ends the session for everyone and can let a closed Mac sleep immediately.

### Optional agent skill

With [Node.js](https://nodejs.org/) installed, run the following command and select your agents. This installs the [skill](Skills/awake/SKILL.md) across projects for your account.

```sh
npx skills add yashwanth941v/awake --skill awake -g
```

Start a new agent session and ask “Is Awake running, and can I close the lid?”

Run `awake schema` for the JSON command reference, or see the [agent guide](docs/agents.md) for settings, timer changes and status fields.

## Updates and removal

Awake checks GitHub monthly by default. Choose **Settings → Check for Updates** to check manually. Open the lid and stop your session before choosing **Update**. Sparkle verifies and installs the update with administrator approval. Automatic checks never install anything on their own.

For repairs, quit Awake and reinstall the same or a newer complete package. The app and helper must match. The installer rejects downgrades.

To uninstall, turn off **Launch at login**, stop the session, confirm `pmset -g` shows `SleepDisabled 0`, and quit Awake. Review [uninstall.sh](uninstall.sh) before running it with administrator privileges. It removes the app, helper, and CLI while preserving preferences.

[Device test notes](VERIFICATION.md) · [Build and release guide](docs/development.md)

## License

Awake, including the CLI and privileged helper, is licensed under [GNU GPL version 3 only](LICENSE) (`GPL-3.0-only`). Copyright © 2026 Yashwanth V.

The [standalone agent skill](Skills/awake) is licensed separately under [MIT](Skills/awake/LICENSE). [Sparkle](https://github.com/sparkle-project/Sparkle) retains its own license, included in the app as `Sparkle-LICENSE`.
