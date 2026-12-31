**Keep your MacBook running with the lid closed.** Start a session from the menu bar or ask your coding agent to keep a build, download, or long-running task going.

For Apple silicon MacBooks running macOS 14 or later. Works on battery or plugged in. No external monitor required.

## Install with your agent

<p align="center">
  <img src="docs/Awake.png" width="104" alt="">
</p>
<h3 align="center">Awake</h3>
<p align="center">Paste this prompt into Codex, Claude Code, OpenCode, or another coding agent on your Mac.</p>

```text
Install Awake on my Mac and set up its skill globally for all supported coding agents.
Follow https://raw.githubusercontent.com/yashwanth941v/awake/main/docs/install.md
Guide me through approvals, verify setup, and give me two example prompts.
```

---

Keep the lid open. Your agent will set up the app and its skill, then show you how to use them. Until the first stable installer is available, setup builds Awake from source using Xcode 27 or later and an Apple Development certificate. To test a prerelease installer, include its exact version in your prompt.

You’ll approve the installer in macOS. It installs the menu bar app, the `awake` command, and a [privileged helper](docs/behavior.md#privilege-boundary-and-limitations) that changes a system-wide sleep setting during closed-lid sessions.

<details>
<summary><strong>Install manually</strong></summary>

Keep the lid open during installation.

**From a release.** On [GitHub Releases](https://github.com/yashwanth941v/awake/releases), choose a stable release unless you’re testing a specific prerelease. Download the `.pkg`, matching `.pkg.sha256` and detached `.pkg.sig` when available. [Verify the download](docs/install.md#verify-a-package) before opening the unsigned, unnotarized installer. If no installer is published, you can build the latest source below.

**From source.** With Xcode 27 or later and an Apple Development signing identity in Keychain, run the following in Terminal.

```sh
git clone --depth 1 https://github.com/yashwanth941v/awake.git &&
cd awake && ./build.sh && open build/Awake.pkg
```

The default build signs the executables locally and leaves the package unsigned. Approve installation, then open **Awake** from Applications. Run `/usr/local/bin/awake status` to confirm the app responds.

**Install the Awake skill too.** It teaches your agent to check closed-lid protection, respect a shared timer, and explain any blockers. With [Node.js](https://nodejs.org/) installed, run this in Terminal to make the skill available across projects for all supported agents on your account.

```sh
npx skills add /Applications/Awake.app/Contents/Resources/Skills/awake --skill awake -g -a '*'
```

Start a fresh chat and try the first question below. [Setup details and manual fallback](docs/install.md#install-the-skill-every-time)

[Build guide](docs/development.md) · [Agent setup](docs/agents.md)

</details>

## Start a session

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/Start-dark.png">
  <img src="docs/Start-light.png" width="308" alt="Awake ready to start a 30-minute session on battery">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/Panel-dark.png">
  <img src="Panel.png" width="308" alt="Awake running indefinitely with closed-lid mode on and display sleep allowed">
</picture>

1. Quit other sleep utilities like Amphetamine. Click the laptop icon in the menu bar.
2. Turn on **Run Mac with lid closed**, choose a duration, and click **Start**.
3. Wait for **Closed-lid mode on** before closing the lid. Try a short job first and check that it made progress when you return.

Choose another duration to restart the timer from now, or **∞** to remove the timer. Click **Stop** when you’re done.

**Keep your Mac on a ventilated surface.** Stop the session and confirm normal sleep before putting it in a bag.

## Use with agents

With the skill installed, try asking in a new chat.

```text
Is Awake running? How much time do I have left?
```

When you’re about to step away during a long build, try this.

```text
Keep my Mac awake for the next two hours. Check if I can close the lid and tell me if anything needs my attention.
```

Your agent checks the sleep override before giving you the go-ahead. It leaves a longer timer alone. If you’re working through the desktop, ask it to check desktop access and job progress separately.

**All agents share one session.** Once everyone’s finished, open the lid and ask your agent to stop Awake.

```text
I’m done. Stop the shared Awake session and check that normal sleep is back.
```

Prefer Terminal? See the [CLI guide](docs/agents.md) for commands, settings, and status checks.

## Common questions

### What happens when I unplug?

Manual sessions continue on battery. Sessions started by **Start when plugged in** end when you unplug. On battery, even an indefinite session stops at **20%** by default. Choose a cutoff from 5% to 30% in Settings.

### Does the screen need to stay on?

For builds, downloads, and terminal jobs, leave **Prevent display sleep** off. With only the built-in display connected and active, Awake requests display sleep when you close the lid.

For agents that interact with apps, **Prevent display sleep** keeps the display from idling to sleep while the lid is closed. Awake tries to dim a lone built-in display to zero. Raise brightness manually when you reopen it. With an external monitor connected, Awake skips dimming and the sleep request.

A dark screen can still be unlocked. macOS controls locking, and a locked desktop can block GUI agents. [More about display behavior](docs/behavior.md)

### Can I use Awake with the lid open?

Yes. Turn off **Run Mac with lid closed** before starting to prevent idle system sleep only. Keep the lid open for that session.

### Where did the menu bar icon go?

Reopen Awake from Applications or Spotlight. To keep the icon visible, turn off **Hide icon when no session is active** in Settings.

## Updates and removal

Awake checks GitHub monthly by default. Choose **Settings → Check for Updates** to check manually. Open the lid and stop your session before choosing **Update**. Sparkle verifies and installs the update with administrator approval. Automatic checks never install anything on their own.

For repairs, quit Awake and reinstall the same or a newer complete package. The app and helper must match. The installer rejects downgrades.

To uninstall, turn off **Launch at login**, stop the session, confirm `pmset -g` shows `SleepDisabled 0`, and quit Awake. Review [uninstall.sh](uninstall.sh) before running it with administrator privileges. It removes the app, helper, and CLI while preserving preferences.

[Device test notes](VERIFICATION.md) · [Build and release guide](docs/development.md)

## Feedback

[Open a GitHub issue](https://github.com/yashwanth941v/awake/issues) to report a bug or suggest a feature. For bugs, include your macOS and Awake versions, what you tried, and what happened. Remove personal details from logs and screenshots before posting.

## License

Awake, including the CLI and privileged helper, is licensed under [GNU GPL version 3 only](LICENSE) (`GPL-3.0-only`). Copyright © 2026 Yashwanth V.

The [standalone agent skill](Skills/awake) is licensed separately under [MIT](Skills/awake/LICENSE). [Sparkle](https://github.com/sparkle-project/Sparkle) retains its own license, included in the app as `Sparkle-LICENSE`.
