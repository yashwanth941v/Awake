import Foundation

@main struct Checks {
  static func main() {
    var count = 0
    func expect(_ x: Bool, line: Int = #line) {
      precondition(x, "Failed at line \(line)")
      count += 1
    }
    let battery = Power(ac: false, percent: 60)
    let low = Power(ac: false, percent: 20)
    let now = Date()
    for d in DurationChoice.allCases {
      let s = Session(d, origin: .manual, now: now)
      let changedAt = now.addingTimeInterval(12)
      for preset in DurationChoice.allCases {
        let changed = s.retimed(to: preset, now: changedAt)
        expect(changed.duration == preset && changed.origin == .manual)
        expect(
          changed.end
            == (preset == .forever
              ? nil : changedAt.addingTimeInterval(Double(preset.rawValue * 60))))
      }
      let plugged = Session(.forever, origin: .plugged, now: now).retimed(to: d, now: changedAt)
      expect(plugged.stopReason(battery, limit: 20, now: changedAt) == "Power disconnected")
      expect(s.stopReason(battery, limit: 20, now: now) == nil)
      expect(s.stopReason(low, limit: 20, now: now) != nil)
      if let end = s.end {
        expect(end.timeIntervalSince(now) == Double(d.rawValue * 60))
        expect(s.stopReason(battery, limit: 20, now: end) != nil)
      } else {
        expect(d == .forever)
      }
    }
    expect(
      Session(.forever, origin: .plugged, now: now).stopReason(battery, limit: 20, now: now) != nil)
    expect(!Power(ac: true, percent: 3).low(20))
    expect(Power(ac: false, percent: nil).low(20))
    let c = Controller()
    let id = UUID()
    c.simulated = true
    expect(!c.hold(id, 35, 20).isEmpty && c.simulated)
    expect(c.restore().isEmpty && c.simulated)
    c.simulated = false
    c.unreadable = true
    expect(!c.hold(id, 35, 20).isEmpty && !c.simulated)
    c.unreadable = false
    c.canEnable = false
    expect(!c.hold(id, 35, 20).isEmpty && !c.simulated)
    c.canEnable = true
    expect(c.hold(id, 100, 20).isEmpty && c.simulated)
    expect(c.state.until <= c.now + 35)
    expect(c.hold(id, 15, 20).isEmpty && c.state.until <= c.now + 15)
    expect(!c.hold(UUID(), 35, 20).isEmpty)
    c.state.until = 0
    c.watchdog()
    expect(!c.simulated && c.state.owner == nil)
    expect(c.hold(id, 35, 20).isEmpty)
    c.battery = low
    c.canRestore = false
    c.watchdog()
    expect(c.state.restoring && c.simulated)
    c.canRestore = true
    c.watchdog()
    expect(!c.state.restoring && !c.simulated)
    expect(!c.hold(id, 35, 20).isEmpty)
    c.battery = battery
    expect(c.hold(id, 35, 20).isEmpty)
    c.simulated = false
    expect(!c.hold(id, 35, 20).isEmpty && !c.simulated && c.state.owner == nil)
    let peer = Peer(c)
    peer.hold(35, floor: 20) { expect($0.isEmpty) }
    Peer(c).releaseLease { expect($0.isEmpty && c.simulated) }
    peer.releaseLease { expect($0.isEmpty && !c.simulated) }
    expect(!FileManager.default.fileExists(atPath: c.marker.path))
    expect(c.hold(id, 35, 20).isEmpty)
    c.state = GuardState()
    c.state.restoring = FileManager.default.fileExists(atPath: c.marker.path)
    c.watchdog()
    expect(!c.simulated && !c.state.restoring)
    expect(DisplayPolicy.arguments == ["displaysleepnow"])
    for flags in 0..<16 {
      let a = flags & 1 != 0
      let b = flags & 2 != 0
      let c = flags & 4 != 0
      let d = flags & 8 != 0
      expect(
        DisplayPolicy.allowed(active: a, lidMode: b, verified: c, busy: d)
          == [1, 5, 7].contains(flags))
      expect(
        DisplayPolicy.onClose(enabled: a, justClosed: b, lidMode: c, verified: d, eligible: true)
          == (flags == 15))
    }
    expect(
      !DisplayPolicy.onClose(
        enabled: true, justClosed: true, lidMode: true, verified: true, eligible: false))
    expect(DurationChoice.allCases.map(\.rawValue) == [0, 30, 60, 120, 240, 480, 720])
    expect(ControlCommand(["start", "15m"]) == nil)
    expect(ControlCommand(["start", "12h"]) == .start(.twelve))
    expect(ControlCommand(["ensure", "forever"]) == .ensure(.forever))
    expect(ControlCommand(["stop", "12h"]) == nil)
    expect(ControlCommand(["status"]) == .status)
    expect(LidAction(stored: nil) == .nothing)
    expect(LidAction(stored: "invalid") == .nothing)
    expect(LidAction.allCases.count == 3)
    for choice in LidAction.allCases { expect(LidAction(stored: choice.rawValue) == choice) }
    expect(LidAction.sleepDisplay.detail.contains("lock"))
    for mask in 0..<16 {
      for action in LidAction.allCases {
        let dim = ScreenPolicy.shouldDim(
          enabled: mask & 1 != 0, displayHeld: mask & 2 != 0, protected: mask & 4 != 0,
          action: action, closed: mask & 8 != 0)
        expect(dim == (mask == 15 && action == .nothing))
      }
    }
    expect(ScreenPolicy.restore(previous: 0.6, current: 0) == 0.6)
    expect(ScreenPolicy.restore(previous: 0.6, current: 0.2) == nil)
    expect(ScreenPolicy.restore(previous: 0, current: 0) == nil)
    expect(ControlCommand(["display", "on"]) == .display(true))
    expect(ControlCommand(["dim", "off"]) == .dim(false))
    expect(ControlCommand(["dim", "1"]) == nil)
    print("Passed \(count) checks. Power changes simulated.")
  }
}
