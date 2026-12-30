# Supervised verification

## Completed before installation

- Built the native application, paired helper and installer. Verified the app and helper signatures locally. Ad hoc signing does not establish a trusted publisher.
- Read the battery and lid state, rendered a SwiftUI preview with simulated controls, and ran 91 checks using a fake power backend plus an anonymous XPC round trip and disconnect cleanup.
- No root helper was installed, no power override was applied, and no lid test has been run with Awake.

## Next, with the owner present

1. Save work. Keep the Mac on a ventilated desk. End Amphetamine and quit it normally. Record the power source and initial SleepDisabled value with pmset -g. If an override is already present, investigate it before starting. Do not change security settings.
2. After explicit approval, install both components. Confirm that the helper accepts the paired client. Check normal sleep before a session. Test a 30-minute manual session with the lid open. Check pmset -g assertions and the SleepDisabled value at start, again after 90 seconds, and after Stop.
3. Test Sleep Display Now with work saved. Confirm the display turns off while the agent continues. Confirm automatic display sleep is skipped with an external monitor connected.
4. Start Tests/heartbeat.sh in Terminal. Run an ordinary, non-sensitive local agent workload. Confirm progress independently. When ready, start a fresh session and lock the Mac manually. Close the lid for 90 seconds. Reopen and check login, brightness, heartbeat gaps, agent progress and pmset -g log. A long gap requires investigation. A smooth heartbeat alone cannot establish agent success.
5. Repeat with the charger connected, then with one power-source transition. Change one variable per trial. Test automatic lock separately while physically present. Verify that disabling the optional lock never bypasses authentication. Stop if the panel hangs. Avoid UI automation during closed-lid trials.
6. Confirm timer expiry, unplug behavior, low-battery cutoff, login item registration and hidden-icon recovery. With approval, test app exit and helper recovery on a disposable machine. Verify SleepDisabled returns to its initial value. Test fresh installation, upgrade and removal before release.

## Research

The installed Amphetamine 5.3.2 Power Protect AppleScript invoked sudo pmset -a disablesleep 1 or 0 using an existing admin-group sudoers exception. Awake implements its own helper and copies no Amphetamine code. Reports [19](https://github.com/x74353/Amphetamine/issues/19) and [33](https://github.com/x74353/Amphetamine/issues/33) describe similar inconsistencies. They do not prove the cause of any particular freeze. Automatic locking uses a private symbol also used by [Hammerspoon](https://github.com/Hammerspoon/hammerspoon/blob/master/extensions/caffeinate/libcaffeinate.m).
