---
name: awake
license: MIT
description: Check or manage an Awake session on macOS, including whether a MacBook can keep jobs running with its lid closed. Use for the Awake app and closed-lid protection requests.
---

Run `/usr/local/bin/awake status` as the logged-in user first. Report who started the session, its timer and any power limits. A null endsAt means no timer. The battery cutoff still applies. Preferences, running processes and event history cannot establish current protection. Avoid UI scripting. Use `/usr/local/bin/awake schema` for the command contract.

- For a status question, stay read-only. If unreachable, report that the session is unknown.
- When asked to enable protection, use `/usr/local/bin/awake ensure 2h` with the requested preset. This extends from now. Do not poll ensure.
- Before lid closure run `/usr/local/bin/awake preflight`. Require exit 0 and readyToCloseLid true. Otherwise keep the lid open and report blockers with their matching nextSteps. Do not quit other apps without permission. Never change system sleep settings as a fallback.
- Protection does not ensure GUI access. For interactive work check keepDisplayAwake and, after closure, displayAssertion and actual job progress. Display on may leave the Mac unlocked. It attempts to dim a lone built-in panel on closure. Raise brightness manually on reopening if needed.
- All agents share a session. Only change display preferences or stop when authorized. Stop may immediately allow sleep with the lid closed.

For CLI schema 2 or later, use the commands below. Check the installed schema before using new features. Only closed-lid start and ensure can launch Awake. If other live commands return exit 69, ask the user to open Awake first. Never edit macOS defaults or click through the menu as a fallback.

- Read `awake config` before changing preferences. With permission, use `awake config set <key> <value>` and verify the returned `config`. Settings persist across sessions. Use the schema’s exact keys and allowed values. Enabling start-on-power can start a session immediately. Launch at login may need user approval in System Settings.
- If closed-mode is off, enable it only with permission while idle. For explicitly lid-open-only work, use `awake start 2h --lid-open` with closed-mode off. This does not protect against closing the lid.
- Use `awake duration 30m` only when explicitly asked to reset the shared timer. It can shorten a session and changes the next manual preset. Use `ensure` for ordinary extensions. Never stop another job to work around a refusal.
- `awake update check` checks for releases without installing. Check `ok` before trusting `availableVersion`. Leave installation to the user.
