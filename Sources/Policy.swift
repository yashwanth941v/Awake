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

enum DisplayPolicy {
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
  static func onClose(
    enabled: Bool, justClosed: Bool, lidMode: Bool, verified: Bool,
    eligible: @autoclosure () -> Bool
  ) -> Bool {
    enabled && justClosed && lidMode && verified && eligible()
  }
}

enum ControlCommand: Equatable {
  case status, stop
  case display(Bool)
  case start(DurationChoice)
  case ensure(DurationChoice)
  init?(_ args: [String]) {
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
    guard args.count == 2, ["start", "ensure"].contains(args[0]),
      let d = DurationChoice.allCases.first(where: {
        $0.title.lowercased() == args[1] || ($0 == .forever && args[1] == "forever")
      })
    else { return nil }
    self = args[0] == "start" ? .start(d) : .ensure(d)
  }
}

let controlName = "com.yashwanth.awake.control.\(getuid())"
