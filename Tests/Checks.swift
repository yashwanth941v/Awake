import CoreGraphics
import Foundation

@main struct Checks {
  static func main() {
    var count = 0
    func expect(_ x: Bool, line: Int = #line) {
      precondition(x, "Failed at line \(line)")
      count += 1
    }
    let nowForLid = Date()
    func blockers(_ session: Session? = Session(.hour, origin: .manual, now: Date()),
      mode: Bool = true, lease: Bool = true, disabled: Bool? = true, lid: Bool? = false,
      ac: Bool = false, percent: Int? = 80, conflict: Bool = false, thermal: ThermalPressure = .nominal) -> [String] {
      LidReadiness.blockers(session: session, closedMode: mode, leaseCurrent: lease,
        disabled: disabled, closed: lid, power: Power(ac: ac, percent: percent),
        cutoff: 20, now: nowForLid, amphetamineRunning: conflict, thermal: thermal)
    }
    expect(blockers().isEmpty)
    expect(blockers(nil, conflict: true) == ["AMPHETAMINE_RUNNING", "NO_SESSION"])
    expect(blockers(conflict: true) == ["AMPHETAMINE_RUNNING"])
    expect(blockers(mode: false, conflict: true) == ["LID_MODE_OFF"])
    expect(blockers(thermal: .fair).isEmpty)
    for state in [ProcessInfo.ThermalState.serious, .critical] {
      expect(blockers(thermal: ThermalPressure(state)) == ["THERMAL_PRESSURE"])
    }
    let allIssues = blockers(nil, percent: 10, conflict: true, thermal: .serious)
    expect(allIssues.map(LidReadiness.guidance).count == 4)
    expect(allIssues.map(LidReadiness.guidance).allSatisfy { $0 != "Check awake status." })
    var heartbeat = LeaseTiming()
    expect(heartbeat.confirmationAge(at: 1) == nil)
    heartbeat.sent(at: 10)
    heartbeat.confirmed(at: 11, seconds: 35)
    expect(heartbeat.confirmationAge(at: 19) == 8)
    expect(!heartbeat.current(at: 40) && heartbeat.confirmationAge(at: 40) == 29)
    let untimed = Session(.forever, origin: .manual, now: nowForLid)
    expect(untimed.stopConditions == ["batteryCutoff"])
    expect(untimed.retimed(to: .hour, now: nowForLid).stopConditions == ["batteryCutoff", "timer"])
    expect(Session(.forever, origin: .plugged, now: nowForLid).stopConditions == ["batteryCutoff", "unplug"])
    expect(blockers(nil) == ["NO_SESSION"])
    expect(blockers(mode: false) == ["LID_MODE_OFF"])
    expect(blockers(lease: false) == ["LEASE_UNCONFIRMED"])
    expect(blockers(disabled: nil) == ["SLEEP_OVERRIDE_UNCONFIRMED"])
    expect(blockers(disabled: false) == ["SLEEP_OVERRIDE_UNCONFIRMED"])
    expect(blockers(lid: nil) == ["LID_UNKNOWN"])
    expect(blockers(lid: true) == ["ALREADY_CLOSED"])
    expect(blockers(percent: nil) == ["BATTERY_UNKNOWN"])
    expect(blockers(percent: 20) == ["BATTERY_CUTOFF"])
    expect(blockers(ac: true, percent: 10).isEmpty)
    expect(blockers(Session(.forever, origin: .plugged, now: nowForLid)) == ["UNPLUGGED"])
    expect(blockers(Session(.hour, origin: .manual, now: nowForLid.addingTimeInterval(-3600))) == ["EXPIRED"])
    for screen in [CGRect(x: 0, y: 0, width: 1470, height: 956),
      CGRect(x: -1920, y: -240, width: 1920, height: 1080),
      CGRect(x: 0, y: 956, width: 1440, height: 900)] {
      func hit(_ x: CGFloat, _ down: CGFloat) -> Bool {
        MenuBarHit.contains(CGPoint(x: x, y: screen.maxY - down), screen: screen, height: 33)
      }
      expect(hit(screen.minX, 0))
      expect(hit(screen.midX, 0))
      expect(hit(screen.midX, 0.5))
      expect(hit(screen.maxX - 0.5, 32.5))
      expect(!hit(screen.midX, -0.5))
      expect(!hit(screen.midX, 33))
      expect(!hit(screen.midX, 100))
      expect(!hit(screen.minX - 1, 0))
      expect(!hit(screen.maxX, 0))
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
    expect(DisplayPolicy.note(keep: false, external: true).contains("macOS display sleep settings"))
    expect(DisplayPolicy.note(keep: true, external: true).contains("external displays awake"))
    expect(!DisplayPolicy.note(keep: true, external: true).contains("0%"))
    expect(DisplayPolicy.note(keep: true, external: false)
      == "Dims screen to 0% on lid close. Your Mac may stay unlocked.")
    expect(DisplayPolicy.note(keep: false, external: false).contains("display sleep on lid close"))
    expect(DisplayPolicy.arguments == ["displaysleepnow"])
    for flags in 0..<16 {
      var sleep = PendingDisplaySleep()
      let closed = flags & 1 != 0
      let enabled = flags & 2 != 0
      let justClosed = flags & 4 != 0
      let verified = flags & 8 != 0
      sleep.update(closed: closed, enabled: enabled, justClosed: justClosed)
      expect(sleep.consume(verified: verified) == (flags == 15))
      // A late verification may deliver the original event once, never twice.
      sleep.update(closed: closed, enabled: enabled)
      expect(sleep.consume(verified: true) == (flags == 7))
      expect(!sleep.consume(verified: true))
    }
    for reopen in [true, false] {
      var sleep = PendingDisplaySleep()
      sleep.update(closed: true, enabled: true, justClosed: true)
      sleep.update(closed: !reopen, enabled: reopen)
      expect(!sleep.consume(verified: true))
    }

    var timing = LeaseTiming()
    expect(!timing.current(at: 0))
    timing.sent(at: 0)
    expect(!timing.overdue(at: 9) && timing.overdue(at: 10))
    timing.confirmed(at: 1, seconds: 4)
    expect(timing.current(at: 3) && !timing.current(at: 4))
    expect(!timing.due(at: 3))
    timing.changed()
    expect(timing.due(at: 3) && !timing.current(at: 3))
    timing.sent(at: 3)
    timing.changed()  // Retime again with the previous reply still in flight.
    timing.confirmed(at: 4, seconds: 5)
    expect(timing.refreshQueued && !timing.current(at: 4))
    timing.sent(at: 4)
    timing.confirmed(at: 5, seconds: 35)
    expect(timing.current(at: 5) && !timing.refreshQueued)
    expect(!timing.due(at: 14) && timing.due(at: 15))
    expect(!timing.current(at: 30))
    expect(DurationChoice.allCases.map(\.rawValue) == [0, 30, 60, 120, 240, 480, 720])
    expect(ControlCommand(["start", "15m"]) == nil)
    expect(ControlCommand(["start", "12h"]) == .start(.twelve))
    expect(ControlCommand(["ensure", "forever"]) == .ensure(.forever))
    expect(ControlCommand(["stop", "12h"]) == nil)
    expect(ControlCommand(["status"]) == .status)
    for saved in [false, true] {
      for legacy in [nil, "nothing", "sleepDisplay", "lockScreen"] {
        expect(DisplayPolicy.initialDisplay(saved: saved, legacyAction: legacy)
          == (saved && (legacy == nil || legacy == "nothing")))
      }
    }
    for mask in 0..<16 {
      expect(DisplayPolicy.hold(active: mask & 1 != 0, lidMode: mask & 2 != 0,
        keep: mask & 4 != 0, closed: mask & 8 != 0) == (mask == 15))
    }
    expect(Power.cutoffs == [5, 10, 15, 20, 25, 30])
    for n in Power.cutoffs { expect(Power.cutoff(for: n) == n) }
    expect(Power.cutoff(for: 90) == 30)
    expect(Power.cutoff(for: 0) == 5)
    expect(Power(ac: false, percent: 15).low(20))
    expect(Power(ac: false, percent: 20).low(20))
    expect(!Power(ac: false, percent: 21).low(20))
    expect(!Power(ac: true, percent: 15).low(20))
    expect(ControlCommand(["display", "on"]) == .display(true))
    for initial: Float in [0, 0.01, 0.5, 1] {
      var last = initial
      for frame in 1...DisplayPolicy.frames {
        let next = DisplayPolicy.brightness(initial, step: frame)
        expect(next >= 0 && next <= last)
        last = next
      }
      expect(last == 0)
    }
    expect(ControlCommand(["dim", "off"]) == nil)
    expect(ControlCommand(["dim", "1"]) == nil)
    print("Passed \(count) checks. Power changes simulated.")
  }
}
