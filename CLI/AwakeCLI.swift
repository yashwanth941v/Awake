import Foundation

#if !SKILL_TEST
@main
#endif
struct AwakeCLI {
  static let targets = ["codex": ".agents/skills", "opencode": ".config/opencode/skills", "claude": ".claude/skills"]

  static func output(_ value: [String: Any], code: Int32 = 0) -> Never {
    let data = try! JSONSerialization.data(withJSONObject: value, options: .sortedKeys)
    print(String(decoding: data, as: UTF8.self))
    exit(code)
  }
  static func fail(_ reason: String, code: Int32 = 1, kind: String = "REQUEST_FAILED") -> Never {
    output(["ok": false, "error": reason, "errorCode": code == 64 ? "INVALID_ARGUMENTS" :
      (code == 69 ? "APP_UNREACHABLE" : kind)], code: code)
  }

  static func installSkill(_ target: String, home: URL, source: URL) -> Never {
    guard let folder = targets[target] else {
      fail("Choose awake install-skill codex, opencode or claude.", code: 64)
    }
    let fm = FileManager.default
    let parent = home.appendingPathComponent(folder)
    let link = parent.appendingPathComponent("awake")
    guard fm.isReadableFile(atPath: source.appendingPathComponent("SKILL.md").path) else {
      fail("Reinstall Awake to restore its bundled skill.", kind: "SKILL_MISSING")
    }
    var changed = false
    if (try? fm.destinationOfSymbolicLink(atPath: link.path)) != source.path {
      do {
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: link, withDestinationURL: source)
        changed = true
      } catch {
        fail("Could not link \(link.path). Check permissions or an existing skill. Nothing was replaced.",
          kind: "SKILL_LINK_FAILED")
      }
    }
    output(["ok": true, "changed": changed, "path": link.path, "message": "Start a new agent session."])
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
        "ok": true, "version": cliVersion, "schemaVersion": 1,
        "commands": [
          "status": "Read live state. Does not launch Awake.",
          "preflight": "Read status and fail unless readyToCloseLid. Does not renew protection.",
          "start <duration>": "Start only if idle. Requires closed-lid mode.",
          "ensure <duration>": "Start or extend from now. Never poll this. Automatic sessions cannot extend.",
          "display on|off": "Save the closed-lid display preference with permission. On dims to zero.",
          "stop": "Shared session. Requires authorization. May sleep immediately if closed.",
          "install-skill <target>": "Link bundled skill for current user with consent.",
          "version": "CLI version", "schema": "Command contract"
        ],
        "targets": targets, "durations": DurationChoice.allCases.map { $0 == .forever ? "forever" : $0.title },
        "fields": [
          "ok": "bool: command succeeded", "active": "bool: session exists",
          "origin": "manual (UI or CLI) or plugged (automatic). Absent when idle.",
          "endsAt": "ISO 8601 or null for no timer. Absent when idle.",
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
    if args.count == 2 && args[0] == "install-skill" {
      guard getuid() != 0 && geteuid() != 0 else { fail("Run as the logged-in user without sudo.") }
      installSkill(args[1], home: FileManager.default.homeDirectoryForCurrentUser,
        source: URL(fileURLWithPath: "/Applications/Awake.app/Contents/Resources/Skills/awake"))
    }
    if help {
      print(
        """
        awake status                   Check session and closed-lid status
        awake preflight                Check lid readiness without starting or extending
        awake schema | version         JSON contract or CLI version
        awake install-skill <target>   Link agent skill for codex, opencode or claude
        awake start 12h                Start a closed-lid session if none is running
        awake ensure 12h               Start or extend a session to at least 12 hours
        awake display on|off           Set whether to keep the screen on with the lid closed
        awake stop                     End the shared session
        Durations: 30m 1h 2h 4h 8h 12h forever
        Display on dims the built-in screen to 0% at lid close. Raise brightness manually on reopen.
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
      if command == .status || command == .stop {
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
    if ["start", "ensure"].contains(args[0]) && result["ok"] as? Bool == true {
      for _ in 0..<60 {
        if result["protected"] as? Bool == true || result["active"] as? Bool != true { break }
        Thread.sleep(forTimeInterval: 0.2)
        result = send("status")
      }
      result["action"] = action
      if result["protected"] as? Bool != true {
        result["ok"] = false
        if result["error"] == nil {
          result["error"] = "Couldn’t confirm closed-lid mode. Keep the lid open."
        }
      }
    }
    if command == .stop && result["action"] as? String == "stopped" {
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
        result["error"] = "Keep the lid open. Check blockers and run awake status."
      }
    }
    if result["ok"] as? Bool != true && result["errorCode"] == nil {
      result["errorCode"] = "COMMAND_FAILED"
    }
    output(result, code: result["ok"] as? Bool == true ? 0 : 1)
  }
}
