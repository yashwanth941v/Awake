# Awake CLI

Use the command line instead of clicking the menu bar. Run in the Mac owner's login session. All agents share one Awake session.

- Check with `/usr/local/bin/awake status` before long jobs. Output is JSON. An unreachable app exits 69.
- When the user requests closed-lid protection, use `/usr/local/bin/awake ensure 12h` or their chosen duration. Valid values are 30m, 1h, 2h, 4h, 8h, 12h and forever. Ensure extends from now if necessary. Avoid polling ensure.
- Before closing, require `/usr/local/bin/awake preflight` to exit 0 with `readyToCloseLid` true. While closed use status and verify `ok`, `active` and `protected` are true. A running timer alone is insufficient. If protection fails, keep the lid open and report the error. Do not edit system power settings as a fallback.
- Only stop a shared session with authorization. Use `/usr/local/bin/awake stop`. Stopping may put a closed Mac to sleep immediately.
- Build using ./build.sh and test with ./test.sh. Tests use simulated power. Coordinate all physical lid tests and any install or upgrade with the user.
- Read the ensure response. Actions are started, extended or unchanged. A second start refuses to overwrite a session. No per-agent ownership is enforced.
- For GUI jobs, check keepDisplayAwake before closing the lid. With authorization, awake display on saves a preference to prevent idle display sleep only while the lid is closed. This also dims the built-in screen to zero on closure. Raise brightness manually on reopening. Check displayAssertion and lastDimStatus after closing. This does not unlock a Mac. Check real GUI access separately.
