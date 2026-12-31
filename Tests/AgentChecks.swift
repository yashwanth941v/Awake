import Foundation

@main struct AgentChecks {
  static func main() throws {
    let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
    let schema = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    precondition(schema["schemaVersion"] as? Int == 2)
    precondition(schema["launchesApp"] as? [String] == ["start <duration>", "ensure <duration>"])
    for command: ControlCommand in [.updateCheck, .config, .set(.automatic, "off"),
      .startOpen(.hour), .duration(.half), .stop, .status, .display(true)] {
      precondition(!command.mayLaunchApp)
    }
    for command: ControlCommand in [.start(.hour), .ensure(.hour)] {
      precondition(command.mayLaunchApp)
    }
    for command: ControlCommand in [.duration(.hour), .set(.cutoff, "15"), .set(.automatic, "on")] {
      precondition(command.needsConfirmation(closedMode: true, active: true))
      precondition(!command.needsConfirmation(closedMode: false, active: true))
      precondition(!command.needsConfirmation(closedMode: true, active: false))
    }
    let settings = schema["settings"] as! [String: [String]]
    precondition(Set(settings.keys) == Set(AgentSetting.allCases.map(\.rawValue)))
    for key in AgentSetting.allCases {
      let expected = key == .cutoff ? ["5", "10", "15", "20", "25", "30"] : ["on", "off"]
      precondition(settings[key.rawValue] == expected)
      for value in expected {
        precondition(ControlCommand(["config", "set", key.rawValue, value]) == .set(key, value))
      }
    }
    precondition(ControlCommand(["config"]) == .config)
    precondition(ControlCommand(["update", "check"]) == .updateCheck)
    precondition(ControlCommand(["duration", "30m"]) == .duration(.half))
    precondition(ControlCommand(["duration", "forever"]) == .duration(.forever))
    precondition(ControlCommand(["start", "4h", "--lid-open"]) == .startOpen(.four))
    precondition(ControlCommand(["ensure", "4h"]) == .ensure(.four))
    for invalid in ["config set closed-mode 1", "config set battery-cutoff 35",
      "config set battery-cutoff 0", "config set battery-cutoff 05", "config set bogus on",
      "config set closed-mode", "duration 3h", "duration", "update install", "update",
      "ensure 4h --lid-open", "duration 1h --lid-open", "config set launch-at-login on now"] {
      precondition(ControlCommand(invalid.components(separatedBy: " ")) == nil)
    }
    print("Agent configuration, timer, update and schema checks passed.")
  }
}
