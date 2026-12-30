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
        awake status                   Read session and lid protection as JSON
        awake start 12h                Start a new protected session
        awake ensure 12h               Start or extend without shortening an existing session
        awake display on|off           Prevent idle display sleep during sessions
        awake dim on|off               Opt into zero brightness on lid close with display on and Do nothing
        awake stop                     End the shared session
        Durations: 30m 1h 2h 4h 8h 12h forever
        Commands print JSON. Check ok and protected before closing the lid.
        Only stop sessions you own. All local agents share one session.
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
        fail("Awake is not reachable. Run awake start <duration> or open the app.", code: 69)
      }
      let launch = Process()
      launch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
      launch.arguments = ["-gj", "/Applications/Awake.app"]
      do {
        try launch.run()
        launch.waitUntilExit()
      } catch { fail("Unable to open Awake.") }
      for _ in 0..<60 {
        Thread.sleep(forTimeInterval: 0.1)
        port = CFMessagePortCreateRemote(nil, name)
        if port != nil { break }
      }
    }
    guard let port else { fail("No Awake control port in this login session.", code: 69) }
    func send(_ text: String) -> [String: Any] {
      var reply: Unmanaged<CFData>?
      let code = CFMessagePortSendRequest(
        port, 1, Data(text.utf8) as CFData, 2, 4, CFRunLoopMode.defaultMode.rawValue, &reply)
      guard code == kCFMessagePortSuccess, let data = reply?.takeRetainedValue(),
        let value = try? JSONSerialization.jsonObject(with: data as Data) as? [String: Any]
      else { fail("Awake did not respond. Check status before retrying.") }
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
          result["error"] = "Lid protection is unconfirmed. Leave the lid open."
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
        result["error"] = "Sleep restoration not confirmed."
      }
    }
    let data = try! JSONSerialization.data(withJSONObject: result, options: .sortedKeys)
    print(String(decoding: data, as: UTF8.self))
    exit(result["ok"] as? Bool == true ? 0 : 1)
  }
}
