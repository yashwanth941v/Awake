import Foundation

enum DurationChoice: Int, CaseIterable {
  case forever = 0
  case quarter = 15
  case half = 30
  case hour = 60
  case two = 120
  case four = 240
  case eight = 480
  var title: String {
    if self == .forever { return "Indefinitely" }
    return rawValue < 60 ? "\(rawValue)m" : "\(rawValue / 60)h"
  }
}

struct Power: Equatable {
  let ac: Bool
  let percent: Int?
  func low(_ limit: Int) -> Bool {
    !ac && (percent ?? 0) <= max(5, limit)
  }
}

struct Session {
  enum Origin { case manual, plugged }
  let origin: Origin
  let end: Date?
  init(_ duration: DurationChoice, origin: Origin, now: Date) {
    self.origin = origin
    end = duration == .forever ? nil : now.addingTimeInterval(Double(duration.rawValue * 60))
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
  static let arguments = ["displaysleepnow"]
  static func allowed(active: Bool, lidMode: Bool, verified: Bool, busy: Bool) -> Bool {
    active && !busy && (!lidMode || verified)
  }
  static func onClose(
    enabled: Bool, justClosed: Bool, lidMode: Bool, verified: Bool,
    eligible: @autoclosure () -> Bool
  ) -> Bool {
    enabled && justClosed && lidMode && verified && eligible()
  }
}
