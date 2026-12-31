# Using Awake with agents

## Install the agent skill

The optional [Awake skill](../Skills/awake/SKILL.md) teaches agents to check live status and manage sessions from the command line. Install the Mac app first. The command below installs the skill bundled with your app version and requires [Node.js](https://nodejs.org/) with `npx`.

```sh
npx skills add /Applications/Awake.app/Contents/Resources/Skills/awake --skill awake -g -a '*'
```

`-g` installs across projects for your macOS account. `-a '*'` includes all agents supported by the skills CLI, even ones you haven’t installed yet. Keep the quotes around the asterisk. The installer can create directories for those agents. Codex and OpenCode use the shared skill directory. Claude Code gets a link to the same skill.

Run `npx skills list -g` to verify the installation. Start a new agent session and ask **“What’s my current Awake session?”** The agent should run `/usr/local/bin/awake status`.

If you previously set up only one agent, [check existing copies and links](install.md#install-the-skill-every-time) before installing for the others.

## Agent commands

Run as the logged-in user. The installer places `awake` in `/usr/local/bin`. Only closed-lid `start` and `ensure` can launch the app in the background. Open Awake first for other live commands. Session commands run without UI automation or administrator approval.

```sh
awake status
awake config       # inspect saved settings and login approval
awake update check # check GitHub without installing
awake ensure 12h   # create, extend or reuse
awake preflight    # read-only check immediately before closing the lid
awake schema       # command contract, field meanings and exit codes
awake --version    # installed CLI version
```

- Require exit 0 and `readyToCloseLid: true` before closing. Preflight reads the current lid, power, timer and macOS sleep override and checks the latest helper confirmation. It never renews protection. A nonzero exit means keep the lid open and inspect `blockers` or `error`. If the lid is already closed, `blockers` includes `ALREADY_CLOSED` and `errorCode` is `NOT_READY`. Use `status` while closed.
- A successful check is a snapshot. Verify GUI access, network connectivity and progress separately. The system sleep override alone cannot tell you which app owns it.
- Use `awake start 30m` to require a fresh session, or `awake stop` to end the shared one. With permission, `awake display on|off` changes the saved closed-lid display preference. For GUI jobs check `displayAssertion` as well as `protected`.
- All commands return JSON except help. For closed-lid status, require exit 0 and check that `ok`, `active` and `protected` are true. A true `protected` requires an active, recently verified closed-lid session and live SleepDisabled readback. Status is read-only. Exit 69 means the app is unreachable.
- Start refuses to replace an existing session. Ensure starts or extends to at least the duration requested from now, without shortening another session. Use `forever` for indefinite protection. Ensure refuses to extend an automatic session because unplugging ends it. The command respects the user's lid mode and battery preferences.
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
