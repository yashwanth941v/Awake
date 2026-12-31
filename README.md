<p align="center">
  <img src="docs/Awake.png" width="104" alt="">
</p>
<h1 align="center">Awake</h1>
<p align="center">
  Keep your MacBook running with the lid closed.<br>
  On battery or plugged in, with no external monitor required.
</p>
<p align="center">
  <strong><a href="https://github.com/yashwanth941v/awake/releases/latest">Download for Mac</a></strong> ·
  <a href="#install-with-your-agent">Install with your agent</a> ·
  <a href="docs/agents.md">CLI guide</a>
</p>
<p align="center">Apple silicon MacBooks · macOS 14 or later</p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/Start-dark.png">
  <img src="docs/Start-light.png" width="308" alt="Awake ready to start a 30-minute session on battery">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/Panel-dark.png">
  <img src="Panel.png" width="308" alt="Awake running indefinitely with closed-lid mode on and display sleep allowed">
</picture>
</p>

Awake lives in your menu bar. Start a timer for a build, a download, or a coding agent working on your Mac. When the timer ends, Awake lets macOS sleep normally again.

## Install

1. [Download the latest release](https://github.com/yashwanth941v/awake/releases/latest). Choose the file ending in `.pkg` and [verify the download](docs/install.md#verify-a-package).
2. With the lid open, run the installer and approve the installation in macOS. You don’t need Xcode or an Apple developer account.
3. Open **Awake** from Applications and click the laptop icon in the menu bar.

The installer adds the app, the `awake` command, and a [privileged helper](docs/behavior.md#privilege-boundary-and-limitations) that changes a system-wide sleep setting during closed-lid sessions.

> [!NOTE]
> The installer is unsigned and unnotarized. If macOS can’t verify the developer and you trust the download, go to **System Settings → Privacy & Security → Open Anyway**. Stop if macOS reports malware or damage. [Apple’s instructions](https://support.apple.com/en-us/102445)

## Install with your agent

Paste this into Codex, Claude Code, OpenCode, or another coding agent on your Mac. Your agent will set up the app and its skill. You’ll approve the installation in macOS.

```text
Install Awake on my Mac and set up its skill globally for all supported coding agents.
Follow https://raw.githubusercontent.com/yashwanth941v/awake/main/docs/install.md
Guide me through approvals, verify setup, and give me two example prompts.
```

<details>
<summary>Already have Awake? Install just the agent skill</summary>

With [Node.js](https://nodejs.org/) installed, run this in Terminal to install the skill bundled with your copy of Awake.

```sh
npx skills add /Applications/Awake.app/Contents/Resources/Skills/awake --skill awake -g -a '*'
```

This makes the skill available across projects for all supported agents on your account. Start a new chat after installation. [Skill setup and manual fallback](docs/install.md#install-the-skill-every-time)

</details>

## Start a session

1. Quit other sleep utilities such as Amphetamine. In Awake, turn on **Run Mac with lid closed**.
2. Choose a duration or **∞** for no time limit, then click **Start**.
3. Wait for **Closed-lid mode on** before closing the lid. Try a short job first and check its progress when you return.

Choosing another duration restarts the timer from now. Click **Stop** to end the session early. To prevent idle sleep only, turn off **Run Mac with lid closed** before starting and keep the lid open.

> [!IMPORTANT]
> Keep your MacBook on a ventilated surface. Stop the session and confirm normal sleep before putting it in a bag.

## Use with agents

With the skill installed, try these prompts in a new chat.

```text
Is Awake running? How much time is left?
```

```text
Keep my Mac awake for two hours and check whether I can close the lid.
```

```text
I’m done. Stop the shared Awake session and check that normal sleep is back.
```

**You and your agents share one session.** Asking for two hours leaves a longer timer intact. Open the lid and make sure everyone’s finished before stopping it.

### From Terminal

With Awake open, run these commands as the logged-in user.

```sh
awake status       # Check the current session
awake ensure 2h    # Start a session or extend it if needed
awake preflight    # Check immediately before closing the lid
```

Keep the lid open unless `awake preflight` exits successfully with `readyToCloseLid` set to `true`. That confirms sleep protection. Check desktop access and job progress separately. [All commands and status fields](docs/agents.md)

## Common questions

### What happens when I unplug?

Manual sessions continue on battery. Sessions started by **Start when plugged in** end when you unplug. On battery, even an indefinite session stops at **20%** by default. Adjust the cutoff from 5% to 30% in Settings.

### Does the screen need to stay on?

For builds, downloads, and terminal jobs, leave **Prevent display sleep** off. Awake requests display sleep when you close the lid if the built-in display is the only active, online display.

For agents that interact with desktop apps, turn on **Prevent display sleep**. While the lid is closed, Awake prevents idle display sleep and tries to dim the built-in screen to zero. Raise the brightness manually when you reopen the lid. With an external monitor connected, Awake skips both dimming and the display sleep request.

A dark screen can still be unlocked. macOS controls locking, and a locked desktop can block agents that need the screen. [How display and locking settings work](docs/behavior.md#display-sleep-and-brightness)

### Where did the menu bar icon go?

Reopen Awake from Applications or Spotlight. To keep the icon visible, turn off **Hide icon when no session is active** in Settings.

## Updates and removal

**Update.** Awake checks for stable releases monthly by default. To check now, open **Settings → Check for Updates**. Open the lid and stop your session before choosing **Update**. Sparkle verifies the download and asks for administrator approval. Automatic checks never install updates on their own.

**Repair.** Stop the session, quit Awake, and reinstall the same or a newer package. The app and helper must match. The installer rejects downgrades.

**Uninstall.** Turn off **Launch at login**, stop the session, confirm `pmset -g` shows `SleepDisabled 0`, and quit Awake. Review [uninstall.sh](uninstall.sh) before running it with administrator privileges. It removes the app, helper, and CLI while preserving preferences.

## Development and feedback

[Build from source](docs/development.md) · [Device test notes](VERIFICATION.md) · [Report a bug or suggest a feature](https://github.com/yashwanth941v/awake/issues)

For bug reports, include your macOS and Awake versions, what you tried, and what happened. Remove personal details from logs and screenshots before posting.

## Contributors

[Yashwanth V](https://github.com/yashwanth941v) created and maintains Awake. OpenAI Codex assisted with implementation, testing, and release tooling.

## License

Awake, including the CLI and privileged helper, is licensed under [GNU GPL version 3 only](LICENSE) (`GPL-3.0-only`). Copyright © 2026 Yashwanth V.

The [standalone agent skill](Skills/awake) is licensed separately under [MIT](Skills/awake/LICENSE). [Sparkle](https://github.com/sparkle-project/Sparkle) retains its own license, included in the app as `Sparkle-LICENSE`.
