import CoreGraphics
import Foundation

enum MenuBarHit {
  static func contains(_ point: CGPoint, screen: CGRect, height: CGFloat) -> Bool {
    // CGRect.contains excludes maxY, which is the topmost row in AppKit.
    point.x >= screen.minX && point.x < screen.maxX
      && point.y <= screen.maxY && point.y > screen.maxY - height
  }
}

enum DurationChoice: Int, CaseIterable {
  case forever = 0
  case half = 30
  case hour = 60
  case two = 120
  case four = 240
  case eight = 480
  case twelve = 720
  var title: String {
    if self == .forever { return "Indefinitely" }
    return rawValue < 60 ? "\(rawValue)m" : "\(rawValue / 60)h"
  }
}

struct Power: Equatable {
  static let cutoffs = [5, 10, 15, 20, 25, 30]
  static func cutoff(for saved: Int) -> Int {
    cutoffs.first { $0 >= saved } ?? 30
  }

  let ac: Bool
  let percent: Int?
  func low(_ limit: Int) -> Bool {
    !ac && (percent ?? 0) <= max(5, limit)
  }
}

struct Session {
  enum Origin { case manual, plugged }
  let duration: DurationChoice
  let origin: Origin
  let end: Date?
  init(_ duration: DurationChoice, origin: Origin, now: Date) {
    self.duration = duration
    self.origin = origin
    end = duration == .forever ? nil : now.addingTimeInterval(Double(duration.rawValue * 60))
  }
  func retimed(to choice: DurationChoice, now: Date) -> Session {
    Session(choice, origin: origin, now: now)
  }
  var stopConditions: [String] {
    var limits = ["batteryCutoff"]
    if end != nil { limits.append("timer") }
    if origin == .plugged { limits.append("unplug") }
    return limits
  }
  func stopReason(_ power: Power, limit: Int, now: Date) -> String? {
    if let end, now >= end { return "Timer finished" }
    if power.low(limit) {
      return power.percent == nil ? "Battery level unavailable" : "Battery limit reached"
    }
    if origin == .plugged && !power.ac { return "Power disconnected" }
    return nil
  }
}

struct GuardState {
  var owner: UUID?
  var until: Double = 0
  var restoring = false
  enum Action: Equatable { case enable, renew, refuse, restore, none }
  func request(_ id: UUID, current: Bool?) -> Action {
    guard !restoring, let current else { return .refuse }
    if let owner { return owner == id ? (current ? .renew : .restore) : .refuse }
    return current ? .refuse : .enable
  }
  func tick(now: Double, unsafe: Bool) -> Action {
    restoring || (owner != nil && (unsafe || now >= until)) ? .restore : .none
  }
  mutating func grant(_ id: UUID, now: Double, seconds: Double) {
    owner = id
    until = now + min(35, max(0, seconds))
  }
}

// Track timeouts independently of wall-clock adjustments. A changed duration
// or battery limit needs a new grant even if the previous request is in flight.
struct LeaseTiming {
  private(set) var refreshQueued = false
  private var awaitingRefresh = false
  private var sentAt: TimeInterval = 0
  private var confirmedAt: TimeInterval?
  private var validUntil: TimeInterval = 0

  mutating func changed() {
    refreshQueued = true
    awaitingRefresh = true
  }
  mutating func sent(at now: TimeInterval) {
    refreshQueued = false
    sentAt = now
  }
  mutating func confirmed(at now: TimeInterval, seconds: TimeInterval) {
    confirmedAt = now
    validUntil = sentAt + min(35, seconds)
    awaitingRefresh = refreshQueued
  }
  func confirmationAge(at now: TimeInterval) -> TimeInterval? {
    confirmedAt.map { max(0, now - $0) }
  }
  func overdue(at now: TimeInterval) -> Bool { now - sentAt > 9 }
  func due(at now: TimeInterval) -> Bool {
    refreshQueued || (confirmedAt.map { now - $0 >= 10 } ?? true)
  }
  func current(at now: TimeInterval) -> Bool {
    !awaitingRefresh && now < validUntil && (confirmedAt.map { now - $0 < 25 } == true)
  }
}

struct PendingDisplaySleep {
  private var pending = false
  mutating func update(closed: Bool, enabled: Bool, justClosed: Bool = false) {
    if !closed || !enabled { pending = false }
    else if justClosed { pending = true }
  }
  mutating func consume(verified: Bool) -> Bool {
    guard pending && verified else { return false }
    pending = false
    return true
  }
}

enum DisplayPolicy {
  static func note(keep: Bool, external: Bool) -> String {
    if external {
      return keep
        ? "Keeps external displays awake with the lid closed. Your Mac may stay unlocked."
        : "External displays follow macOS display sleep settings."
    }
    return keep
      ? "Dims screen to 0% on lid close. Your Mac may stay unlocked."
      : "Requests display sleep on lid close."
  }

  static let frames = 12
  static func brightness(_ initial: Float, step: Int) -> Float {
    let t = Float(step) / Float(frames)
    return initial * (1 - t * t * (3 - 2 * t))
  }
  static let arguments = ["displaysleepnow"]
  static func hold(active: Bool, lidMode: Bool, keep: Bool, closed: Bool) -> Bool {
    active && lidMode && keep && closed
  }
  static func initialDisplay(saved: Bool, legacyAction: String?) -> Bool {
    saved && legacyAction != "sleepDisplay" && legacyAction != "lockScreen"
  }
}

enum AgentSetting: String, CaseIterable {
  case closedMode = "closed-mode"
  case display = "display-sleep-prevention"
  case cutoff = "battery-cutoff"
  case automatic = "start-on-power"
  case login = "launch-at-login"
  case hide = "hide-when-inactive"
  case updates = "auto-update-checks"

  var values: [String] { self == .cutoff ? Power.cutoffs.map(String.init) : ["on", "off"] }
}

enum ControlCommand: Equatable {
  case config, updateCheck
  case set(AgentSetting, String)
  case duration(DurationChoice)
  case startOpen(DurationChoice)
  case status, stop
  case display(Bool)
  case start(DurationChoice)
  case ensure(DurationChoice)

  // Launching the app can itself start an automatic session on AC power.
  var mayLaunchApp: Bool {
    switch self {
    case .start, .ensure: true
    default: false
    }
  }

  func needsConfirmation(closedMode: Bool, active: Bool) -> Bool {
    switch self {
    case .start, .ensure: true
    case .duration, .set(.cutoff, _), .set(.automatic, "on"): closedMode && active
    default: false
    }
  }

  init?(_ args: [String]) {
    if args == ["config"] { self = .config; return }
    if args == ["update", "check"] { self = .updateCheck; return }
    if args.count == 4, args[0] == "config", args[1] == "set",
      let key = AgentSetting(rawValue: args[2]), key.values.contains(args[3]) {
      self = .set(key, args[3])
      return
    }
    if args.count == 2, ["on", "off"].contains(args[1]) {
      if args[0] == "display" {
        self = .display(args[1] == "on")
        return
      }
    }
    if args == ["status"] {
      self = .status
      return
    }
    if args == ["stop"] {
      self = .stop
      return
    }
    let openOnly = args.count == 3 && args[0] == "start" && args[2] == "--lid-open"
    guard openOnly || (args.count == 2 && ["start", "ensure", "duration"].contains(args[0])),
      let d = DurationChoice.allCases.first(where: {
        $0.title.lowercased() == args[1] || ($0 == .forever && args[1] == "forever")
      })
    else { return nil }
    if openOnly { self = .startOpen(d) }
    else if args[0] == "duration" { self = .duration(d) }
    else { self = args[0] == "start" ? .start(d) : .ensure(d) }
  }
}

let controlName = "com.yashwanth.awake.control.\(getuid())"

enum ThermalPressure: String {
  case nominal, fair, serious, critical, unknown
  init(_ state: ProcessInfo.ThermalState) {
    switch state {
    case .nominal: self = .nominal
    case .fair: self = .fair
    case .serious: self = .serious
    case .critical: self = .critical
    @unknown default: self = .unknown
    }
  }
  var elevated: Bool { self == .serious || self == .critical }
}

enum LidReadiness {
  static func guidance(_ code: String) -> String {
    switch code {
    case "LID_MODE_OFF": return "When idle, run awake config set closed-mode on with permission."
    case "LID_UNKNOWN": return "Check the lid sensor with the lid fully open."
    case "ALREADY_CLOSED": return "The lid is already closed. Check protection with awake status."
    case "BATTERY_UNKNOWN", "BATTERY_CUTOFF": return "Connect power before closing the lid."
    case "NO_SESSION": return "Start a session in Awake or use awake ensure with an authorized duration."
    case "EXPIRED": return "The timer ended. Check whether another session is needed."
    case "UNPLUGGED": return "Reconnect power for the automatic session."
    case "LEASE_UNCONFIRMED": return "Wait for helper confirmation and retry awake preflight."
    case "SLEEP_OVERRIDE_UNCONFIRMED": return "Check for other sleep utilities and retry awake preflight."
    case "AMPHETAMINE_RUNNING": return "Quit Amphetamine before using closed-lid mode."
    case "THERMAL_PRESSURE": return "Reduce the workload and let your Mac cool on a ventilated surface."
    default: return "Check awake status."
    }
  }

  static func blockers(session: Session?, closedMode: Bool, leaseCurrent: Bool,
    disabled: Bool?, closed: Bool?, power: Power, cutoff: Int, now: Date,
    amphetamineRunning: Bool = false, thermal: ThermalPressure = .unknown) -> [String] {
    var reasons = [String]()
    if thermal.elevated { reasons.append("THERMAL_PRESSURE") }
    if closedMode && amphetamineRunning { reasons.append("AMPHETAMINE_RUNNING") }
    if !closedMode { reasons.append("LID_MODE_OFF") }
    if closed == nil { reasons.append("LID_UNKNOWN") }
    if closed == true { reasons.append("ALREADY_CLOSED") }
    if power.low(cutoff) {
      reasons.append(power.percent == nil ? "BATTERY_UNKNOWN" : "BATTERY_CUTOFF")
    }
    guard let session else { return reasons + ["NO_SESSION"] }
    if let end = session.end, end <= now { reasons.append("EXPIRED") }
    if session.origin == .plugged && !power.ac { reasons.append("UNPLUGGED") }
    if closedMode {
      if !leaseCurrent { reasons.append("LEASE_UNCONFIRMED") }
      if disabled != true { reasons.append("SLEEP_OVERRIDE_UNCONFIRMED") }
    }
    return reasons
  }
}
