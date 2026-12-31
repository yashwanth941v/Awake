**Keep your MacBook running with the lid closed.** Start a session from the menu bar or ask your coding agent to keep a build, download, or long-running task going.

For Apple silicon MacBooks running macOS 14 or later. Works on battery or plugged in. No external monitor required.

## Install with your agent

<p align="center">
  <img src="docs/Awake.png" width="104" alt="">
</p>
<h3 align="center">Awake</h3>
<p align="center">Paste this into Codex, Claude Code, OpenCode, or another coding agent on your Mac.</p>

```text
Install Awake on my Mac and set up its skill globally for all supported coding agents.
Follow https://raw.githubusercontent.com/yashwanth941v/awake/main/docs/install.md
Guide me through approvals, verify setup, and give me two example prompts.
```

Keep the lid open. Your agent will download and verify the [latest stable installer](https://github.com/yashwanth941v/awake/releases/latest), guide you through macOS approvals, and install the Awake skill across your supported agents. It’ll verify the app and skill, then give you two prompts to try in a fresh chat.

The installer adds the menu bar app, the `awake` command, and a [privileged helper](docs/behavior.md#privilege-boundary-and-limitations) that changes a system-wide sleep setting during closed-lid sessions.

<details>
<summary><strong>Install manually</strong></summary>

1. [Download the latest release](https://github.com/yashwanth941v/awake/releases/latest). Choose the file ending in `.pkg` and [verify the download](docs/install.md#verify-a-package).
2. Keep the lid open, run the installer, and approve the installation in macOS. You don’t need Xcode or an Apple developer account.
3. Open **Awake** from Applications.

Awake’s installer is unsigned and unnotarized. If macOS says it can’t verify the developer, open **System Settings → Privacy & Security** and click **Open Anyway** for Awake. [Apple’s installation guide](https://support.apple.com/en-us/102445)

**We recommend installing the Awake skill for your coding agents.** It teaches your agent to check sleep protection and preserve a longer timer. With [Node.js](https://nodejs.org/) installed, run this in Terminal to install the skill bundled with Awake for all supported agents on your account.

```sh
npx skills add /Applications/Awake.app/Contents/Resources/Skills/awake --skill awake -g -a '*'
```

Start a fresh chat and [try a prompt](#use-with-agents). If you don’t have Node.js, see [manual skill setup](docs/install.md#install-the-skill-every-time).

Prefer to [build from source](docs/development.md)? You’ll need Xcode 27 or later and an Apple Development certificate.

</details>

## Start a session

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

1. Quit other sleep utilities such as Amphetamine. Click the laptop icon in the menu bar and turn on **Run Mac with lid closed**.
2. Choose a duration or **∞** for no time limit, then click **Start**.
3. Wait for **Closed-lid mode on** before closing the lid. Try a short job first and check its progress when you return.

Choosing another duration restarts the timer from now. Click **Stop** to end the session early. To prevent idle sleep only, turn off **Run Mac with lid closed** before starting and keep the lid open.

> [!IMPORTANT]
> Keep your MacBook on a ventilated surface. Stop the session and confirm normal sleep before putting it in a bag.

## Use with agents

In a fresh chat, ask your agent how much time you have left.

```text
Is Awake running? How much time is left?
```

Need to step away while a build finishes? Try this.

```text
Keep my Mac awake for the next two hours while this build finishes. Can I close the lid now?
```

Your agent checks sleep protection before giving you the go-ahead. If you already have more than two hours left, it keeps the longer timer. For jobs that use the desktop, check that the agent can still interact with the app and that the job is making progress.

**You and your agents share one session.** When everyone’s finished, open the lid and send this.

```text
I’m done. Stop the shared Awake session and check that normal sleep is back.
```

Prefer Terminal? See the [CLI guide](docs/agents.md) for commands, settings, and status checks.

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
