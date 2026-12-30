---
name: awake
description: Check or manage an Awake session on macOS, including whether a MacBook can keep jobs running with its lid closed. Use for the Awake app and closed-lid protection requests.
---

Run `/usr/local/bin/awake status` as the logged-in user first. Report who started the session, its timer and any power limits. A null endsAt means no timer. The battery cutoff still applies. Preferences, running processes and event history cannot establish current protection. Avoid UI scripting. Use `/usr/local/bin/awake schema` for the command contract.

- For a status question, stay read-only. If unreachable, report that the session is unknown.
- When asked to enable protection, use `/usr/local/bin/awake ensure 2h` with the requested preset. This extends from now. Do not poll ensure.
- Before lid closure run `/usr/local/bin/awake preflight`. Require exit 0 and readyToCloseLid true. Otherwise keep the lid open and report blockers with their matching nextSteps. Do not quit other apps without permission. Never change system sleep settings as a fallback.
- Protection does not ensure GUI access. For interactive work check keepDisplayAwake and, after closure, displayAssertion and actual job progress. Display on dims to zero at closure and may leave the Mac unlocked. Raise brightness manually on reopening.
- All agents share a session. Only change display preferences or stop when authorized. Stop may immediately allow sleep with the lid closed.
