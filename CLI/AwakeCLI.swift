import Foundation

@main struct AwakeCLI {
  static func output(_ value: [String: Any], code: Int32 = 0) -> Never {
    let data = try! JSONSerialization.data(withJSONObject: value, options: .sortedKeys)
    print(String(decoding: data, as: UTF8.self))
    exit(code)
  }
  static func fail(_ reason: String, code: Int32 = 1, kind: String = "REQUEST_FAILED") -> Never {
    output(["ok": false, "error": reason, "errorCode": code == 64 ? "INVALID_ARGUMENTS" :
      (code == 69 ? "APP_UNREACHABLE" : kind)], code: code)
  }

  static func main() {
    let raw = Array(CommandLine.arguments.dropFirst())
    let args = raw.filter { $0 != "--json" }
    let help = args == ["--help"] || args == ["help"] || args == ["-h"]
    if args == ["version"] || args == ["--version"] {
      output(["ok": true, "version": cliVersion])
    }
    if args == ["schema"] || (help && raw.contains("--json")) {
      output([
        "ok": true, "version": cliVersion, "schemaVersion": 2,
        "launchesApp": ["start <duration>", "ensure <duration>"],
        "commands": [
          "config": "Read operational settings without launching Awake.",
          "config set <key> <value>": "Persist one authorized setting. See settings. Closed-mode changes require idle. Start-on-power can start a session immediately.",
          "duration <duration>": "Reset shared timer from now and save preset. May shorten a session. Unplug and battery limits still apply.",
          "start <duration> --lid-open": "Requires a running app, open lid and closed-mode off. Does not protect lid closure.",
          "update check": "Check GitHub and return availableVersion or null. Does not install.",
          "status": "Read live state. Does not launch Awake.",
          "preflight": "Read status and fail unless readyToCloseLid. Does not renew protection.",
          "start <duration>": "Start only if idle. Requires closed-lid mode.",
          "ensure <duration>": "Start or extend from now. Never poll this. Automatic sessions cannot extend.",
          "display on|off": "Save the closed-lid display preference with permission. On prevents idle display sleep and tries to dim a lone built-in panel.",
          "stop": "Shared session. Requires authorization. May sleep immediately if closed.",
          "version": "CLI version", "schema": "Command contract"
        ],
        "settings": Dictionary(uniqueKeysWithValues: AgentSetting.allCases.map { ($0.rawValue, $0.values) }),
        "durations": DurationChoice.allCases.map { $0 == .forever ? "forever" : $0.title },
        "fields": [
          "config": "Operational settings keyed by CLI names. Booleans except numeric battery-cutoff.",
          "loginApprovalRequired": "bool: macOS approval pending for launch at login.",
          "installedVersion": "App version", "availableVersion": "Cached stable update version or null",
          "checkingForUpdates": "bool: update check in progress",
          "lastUpdateCheckSucceeded": "bool or null before first check this launch",
          "ok": "bool: command succeeded", "active": "bool: session exists",
          "origin": "manual (UI or CLI) or plugged (automatic). Absent when idle.",
          "endsAt": "ISO 8601 or null for no timer. Battery cutoff still applies.",
          "startedBy": "menu, cli or automatic. The session is shared across callers.",
          "stopConditions": "Active session limits: batteryCutoff, timer and/or unplug.",
          "lastStopReason": "Most recent stop in this app run, when idle.",
          "helperConfirmationAgeSeconds": "Whole seconds since last successful hold, or null.",
          "thermalState": "nominal, fair, serious, critical or unknown. Serious and critical block preflight.",
          "amphetamineRunning": "bool: app detected, not evidence of an active override.",
          "nextSteps": "string[]: guidance in blockers order.",
          "sleepDisabled": "bool or null: system override, regardless of owner",
          "protected": "bool: active closed-lid session with recent helper confirmation and live override",
          "readyToCloseLid": "bool: protected, lid open, power and timer valid. No guarantee of GUI access.",
          "blockers": "string[]: current reasons closure is not ready",
          "batteryPercent": "int or null", "batteryCutoff": "int percent", "externalPower": "bool",
          "lidClosed": "bool or null", "closedMode": "bool: closed-lid preference",
          "lidAction": "sleepDisplay or nothing. Locking follows macOS settings.",
          "keepDisplayAwake": "bool: saved preference", "displayAssertion": "bool: actual display hold",
          "lastDimStatus": "idle, pending, fading, confirmed, skipped, cancelled or unconfirmed"
        ],
        "exitCodes": ["0": "success", "1": "failed or blocked", "64": "usage", "69": "app unreachable"]
      ])
    }
    if help {
      print(
        """
        awake config                   Read settings as JSON
        awake config set <key> <value> Save a setting with permission
        awake duration 30m             Reset active timer from now, even if shorter
        awake start 2h --lid-open      Start with closed-mode off and lid open
        awake update check             Check for updates without installing
        On/off settings: closed-mode, display-sleep-prevention, start-on-power,
                         launch-at-login, hide-when-inactive, auto-update-checks
        battery-cutoff: 5, 10, 15, 20, 25, 30
        awake status                   Check session and closed-lid status
        awake preflight                Check lid readiness without starting or extending
        awake schema | version         JSON contract or CLI version
        awake start 12h                Start a closed-lid session if none is running
        awake ensure 12h               Start or extend a session to at least 12 hours
        awake display on|off           Set display sleep prevention with the lid closed
        awake stop                     End the shared session
        Only closed-lid start and ensure can launch Awake. Other live commands require it to be running.
        Durations: 30m 1h 2h 4h 8h 12h forever
        Display on tries to dim a lone built-in screen to 0% at lid close. Raise brightness manually on reopen.
        Forever removes the timer. The battery cutoff still applies.
        Before closing the lid, require awake preflight to succeed.
        All agents share one session. Only stop it with permission. Your Mac may sleep if the lid is closed.
        """)
      return
    }
    let preflight = args == ["preflight"]
    let request = preflight ? ["status"] : args
    guard let command = ControlCommand(request) else {
      fail("Invalid arguments. Run awake --help.", code: 64)
    }
    let name = controlName as CFString
    var port = CFMessagePortCreateRemote(nil, name)
    if port == nil {
      if !command.mayLaunchApp {
        fail("Can’t reach Awake. Open the app, then run awake status.", code: 69)
      }
      let launch = Process()
      launch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
      launch.arguments = ["-g", "/Applications/Awake.app"]
      do {
        try launch.run()
        launch.waitUntilExit()
      } catch { fail("Couldn’t open /Applications/Awake.app. Check that Awake is installed.") }
      for _ in 0..<60 {
        Thread.sleep(forTimeInterval: 0.1)
        port = CFMessagePortCreateRemote(nil, name)
        if port != nil { break }
      }
    }
    guard let port else { fail("Can’t reach Awake. Run awake status in the same macOS login session as the app.", code: 69) }
    func send(_ text: String) -> [String: Any] {
      var reply: Unmanaged<CFData>?
      let code = CFMessagePortSendRequest(
        port, 1, Data(text.utf8) as CFData, 2, 4, CFRunLoopMode.defaultMode.rawValue, &reply)
      guard code == kCFMessagePortSuccess, let data = reply?.takeRetainedValue(),
        let value = try? JSONSerialization.jsonObject(with: data as Data) as? [String: Any]
      else { fail("Awake did not respond. Run awake status before retrying.") }
      return value
    }
    var result = send(request.joined(separator: " "))
    let action = result["action"]
    if command == .updateCheck && result["ok"] as? Bool == true {
      for _ in 0..<100 {
        if result["checkingForUpdates"] as? Bool != true { break }
        Thread.sleep(forTimeInterval: 0.2)
        result = send("status")
      }
      result["action"] = action
      if result["checkingForUpdates"] as? Bool != false || result["lastUpdateCheckSucceeded"] as? Bool != true {
        result["ok"] = false
        result["errorCode"] = "UPDATE_CHECK_FAILED"
        result["error"] = "Couldn’t verify the latest release. Any cached offer may be stale."
      }
    }
    if result["ok"] as? Bool == true,
      command.needsConfirmation(closedMode: result["closedMode"] as? Bool == true,
                                active: result["active"] as? Bool == true) {
      let poll = result["config"] == nil ? "status" : "config"
      for _ in 0..<60 {
        if result["protected"] as? Bool == true || result["active"] as? Bool != true { break }
        Thread.sleep(forTimeInterval: 0.2)
        result = send(poll)
      }
      result["action"] = action
      if result["protected"] as? Bool != true {
        result["ok"] = false
        if result["error"] == nil {
          result["error"] = "Couldn’t confirm closed-lid mode. Keep the lid open."
        }
      }
    }
    if command == .stop && result["action"] as? String == "stopped" && result["closedMode"] as? Bool == true {
      for _ in 0..<30 {
        if result["sleepDisabled"] as? Bool == false { break }
        Thread.sleep(forTimeInterval: 0.1)
        result = send("status")
      }
      result["action"] = action
      if result["sleepDisabled"] as? Bool != false {
        result["ok"] = false
        result["error"] = "Couldn’t confirm that normal sleep resumed. Run awake status and check sleepDisabled."
      }
    }
    if preflight {
      result["action"] = "preflight"
      if result["readyToCloseLid"] as? Bool != true {
        result["ok"] = false
        result["errorCode"] = "NOT_READY"
        result["error"] = (result["nextSteps"] as? [String])?.first
          ?? "Check blockers and run awake status."
      }
    }
    if result["ok"] as? Bool != true && result["errorCode"] == nil {
      result["errorCode"] = "COMMAND_FAILED"
    }
    output(result, code: result["ok"] as? Bool == true ? 0 : 1)
  }
}
