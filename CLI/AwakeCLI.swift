import Foundation

@main struct AwakeCLI {
  static func fail(_ reason: String, code: Int32 = 1) -> Never {
    let data = try! JSONSerialization.data(withJSONObject: ["ok": false, "error": reason])
    print(String(decoding: data, as: UTF8.self))
    exit(code)
  }
  static func main() {
    let args = Array(CommandLine.arguments.dropFirst()).filter { $0 != "--json" }
    if args.isEmpty || args == ["--help"] || args == ["help"] {
      print(
        """
        awake status                   Check session and closed-lid status
        awake start 12h                Start a closed-lid session if none is running
        awake ensure 12h               Start or extend a session to at least 12 hours
        awake display on|off           Keep the screen on or sleep all displays when switched off
        awake dim on|off               Dim to 0% on lid close (experimental)
        awake stop                     End the shared session
        Durations: 30m 1h 2h 4h 8h 12h forever
        Display and dim preferences persist. Dimming requires display on and closed-lid mode.
        Switching display off during a session may lock your Mac according to macOS settings.
        Before closing the lid, check that ok, active and protected are all true in the JSON response.
        All agents share one session. Only stop it with permission. Your Mac may sleep if the lid is closed.
        """)
      return
    }
    guard let command = ControlCommand(args) else {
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
    var result = send(args.joined(separator: " "))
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
    let data = try! JSONSerialization.data(withJSONObject: result, options: .sortedKeys)
    print(String(decoding: data, as: UTF8.self))
    exit(result["ok"] as? Bool == true ? 0 : 1)
  }
}
