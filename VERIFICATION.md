# Supervised verification

## Installed checks on Apple silicon, 30 December 2026

- The 0.1.2 helper timer and the app's XPC error callback hit Swift queue assertions. The installed 0.1.3 upgrade marks background callbacks Sendable. The helper remained on its first run for over three minutes during the open-lid checks.
- The app started through the CLI. macOS reported SleepDisabled 1 and the idle assertion belonged to Awake. A 12h extension succeeded. A shorter ensure left the deadline unchanged. Stop restored SleepDisabled 0 and a subsequent 30m session confirmed protection.
- Check the actual lid result independently. Protection readback alone does not demonstrate agent progress.

## Simulated checks

- Built the native application, paired helper and installer. Verified the app and helper signatures locally. Ad hoc signing does not establish a trusted publisher.
- Read the battery and lid state, rendered a SwiftUI preview with simulated controls, and ran 98 checks using a fake power backend plus an anonymous XPC round trip and disconnect cleanup.
- These simulation checks do not run a root service or modify system power.

## Next, with the owner present

1. Save work. Keep the Mac on a ventilated desk. End Amphetamine and quit it normally. Record the power source and initial SleepDisabled value with pmset -g. If an override is already present, investigate it before starting. Do not change security settings.
2. After explicit approval, install both components. Confirm that the helper accepts the paired client. Check normal sleep before a session. Test a 30-minute manual session with the lid open. Check pmset -g assertions and the SleepDisabled value at start, again after 90 seconds, and after Stop.
3. With work saved and a session running, switch Keep screen on from on to off. Confirm neither the switch nor `awake display off` interrupts active use. With permission, close the lid and confirm the built-in display sleeps while the agent continues. Confirm automatic display sleep is skipped with an external monitor connected.
4. Start Tests/heartbeat.sh in Terminal. Run an ordinary, non-sensitive local agent workload. Confirm progress independently. When ready, start a fresh session and lock the Mac manually. Close the lid for 90 seconds. Reopen and check login, brightness, heartbeat gaps, agent progress and pmset -g log. A long gap requires investigation. A smooth heartbeat alone cannot establish agent success.
5. Repeat with the charger connected, then with one power-source transition. Change one variable per trial. Test automatic lock separately while physically present. Verify the existing macOS password delay applies after display sleep. Stop if the panel hangs. Avoid UI automation during closed-lid trials.
6. Confirm timer expiry, unplug behavior, low-battery cutoff, login item registration and hidden-icon recovery. With approval, test app exit and helper recovery on a disposable machine. Verify SleepDisabled returns to its initial value. Test fresh installation, upgrade and removal before release.

## Research

The installed Amphetamine 5.3.2 Power Protect AppleScript invoked sudo pmset -a disablesleep 1 or 0 using an existing admin-group sudoers exception. Awake implements its own helper and copies no Amphetamine code. Reports [19](https://github.com/x74353/Amphetamine/issues/19) and [33](https://github.com/x74353/Amphetamine/issues/33) describe similar inconsistencies. They do not prove the cause of any particular freeze. Automatic locking uses a private symbol also used by [Hammerspoon](https://github.com/Hammerspoon/hammerspoon/blob/master/extensions/caffeinate/libcaffeinate.m).

## 0.1.4 installed desktop check · 30 December 2026

With an indefinite session and Do nothing selected, the native test window recorded five correct submissions while the hardware lid sensor reported closed. The first closure was brief. The second started at 13:39:00 IST. The final successful submission was at 13:59:14 IST. Both the edit and button handlers checked lid state. The local test suite ran while closed. The power log showed no sleep transition during this test. This covered an unlocked desktop with intermittent agent activity. It did not test an unattended idle interval, a locked Mac or overnight reliability.

## 0.1.5 · 30 December 2026

152 simulated checks and XPC transport checks passed. A standalone display assertion changed PreventUserIdleDisplaySleep from 0 to 1 and back. Installed on the M3 MacBook Air. After stopping the old session, ensure forever started a protected session. With display on, pmset attributed both idle assertions to Awake and reported a 20-minute display timeout prevented by Awake. Ensure 12h returned unchanged. Start 30m exited 1 and preserved the indefinite session. Dimming and brightness restoration remain untested on hardware.

## 0.1.7 · Menu transition

The local package built and signature checks passed. Rendered both Start and Stop. The 152 simulated checks and anonymous XPC test passed. On macOS 27.3.1, Tests/MenuProbe.swift observed Portal create and remove its cross-window overlay in both directions with isolated offscreen hosts. It checks click passthrough on the status host. Native popover timing, rapid dismissal, multiple displays and Reduce Motion still need installed testing.

## 0.1.8 · Borderless menu

The 0.1.7 installed popover opened without a detectable Portal overlay. A matched menu probe showed the transition starting only after the native popover finished opening. A dedicated borderless panel now drives opacity and Portal progress together. The first prototype opened at zero size. Using intrinsic sizing produced the overlay on the first animation frame. In the isolated optimized test the panel expanded from 206 to 343 points and back without moving its top edge. A mid-close reversal ended fully open. The last close removed the overlay and hid the panel.

## 0.1.9 · Hidden CLI launches

A bundled accessory launched with open -gj remained hidden even after ordering the panel front. A timer substitution advanced progress to 1 with isVisible still false. With unhideWithoutActivation on presentation and the original display link, the same hidden-launch probe showed the panel, both overlay directions, resize and reversal. CLI launches now use -g alone. Keep the accessory in the background without explicitly hiding it.

Installed 0.1.9 via the paired installer and restored the indefinite session through the CLI. With Reduce Motion off, five consecutive complete open/close cycles showed a transient overlay above the borderless panel in both directions. The opening overlay appeared 18–42 ms after each first observed panel frame. The header sun rendered after opening. Window sampling establishes presentation and cleanup, not per-frame visual quality. Multi-display behavior remains unverified.

## 0.1.10 · Direct menu interaction

Removed the cross-window animation after observing the sun obscure the title and leave an empty menu bar slot. A bundled isolated test performed 20 AppKit button actions from a hidden launch. Each action immediately matched panel visibility, selection and outside-monitor lifetime, with full opacity and a stable 308-point width. This tests button actions rather than physical pointer tracking.

## 0.1.11 · Native popover and Liquid Glass

Restored the 0.1.6 popover and retained background CLI launching without the hidden flag. The 152 simulated checks and XPC test passed. Verified the installed package version, signature and inactive session. The live picker selected 12h and returned to Indefinitely. Reopening the popover confirmed that choice without starting a session.

## 0.1.12 · Settings and menu bar

An isolated native popover expanded from 232 to 369 points and returned to 232 points, with intermediate heights recorded in both directions. The top edge stayed within one point. The outside mouse monitor was removed after dismissal. Both coffee-cup symbols rendered at menu bar size. The 152 checks and XPC test passed.

## 0.1.14 · Duration and laptop symbols

257 simulated checks and XPC recovery passed. Rendered the two custom symbols at 22 × 16 points in light and dark previews. Dragging the native segmented picker from infinity to 4h worked in a standalone control test. The installed idle popover exposed all seven choices. An isolated active model with power polling disabled accepted every preset and stayed active. Continuous helper protection while retiming a live session remains unverified.

## 0.1.15–0.1.16 · Native tab sizing and delayed hide

The compact AppKit tabs were enlarged to a 28-point capsule. The preview shows seven evenly spaced choices and a centered infinity symbol. The 30-second hide test cancelled the first request and removed the idle item about 32 seconds after the second request. System scheduling can delay the callback. Empty menu-bar dismissal needs a physical click test. 257 simulated checks and XPC recovery passed.

## 0.1.32 · Session timing and installed build

- Reproduced a late CLI extension with four seconds left on the helper grant. The model now requests a fresh 35-second grant, including when an earlier request is still in flight. A simulated lid close during startup now produces one display sleep request after verification, or zero if the lid reopens first.
- 341 checks passed, plus anonymous XPC disconnect recovery. Swift 6 type checks passed with warnings treated as errors for the app, CLI and helper. Checked the delayed startup and low-battery previews.
- On an Apple silicon Mac with the lid open and AC connected, the installed app started a 30-minute session, rejected a duplicate start, extended to one hour and preserved the deadline on a shorter ensure. All 27 samples over 52 seconds reported protection. Independent power readings showed SleepDisabled 1 at 0, 26 and 52 seconds.
- Stop returned SleepDisabled to 0. No Awake assertion or recovery marker remained. The helper stayed on its first run. Installed executable files matched the staged build and passed local signature verification.
- The installer is unsigned and binaries are ad hoc signed. This run did not exercise lid movement, screen locking, overnight use, physical battery cutoff, an OS upgrade or uninstallation.
