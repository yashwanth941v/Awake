import AppIntents
import Darwin
import Foundation
import WidgetKit

let awakeControlKind = "com.yashwanth.awake.session"

enum ControlError: LocalizedError {
  case state, unavailable
  var errorDescription: String? {
    switch self {
    case .state: "Couldn’t read Awake’s session. Check the menu bar."
    case .unavailable: "Open Awake and try again."
    }
  }
}

// The app holds the lock for the session lifetime. A crash releases it.
// Readers never open the app, change power settings or contact the helper.
enum SessionLock {
  static func file() throws -> Int32 {
    guard let group = Bundle.main.object(forInfoDictionaryKey: "AwakeControlGroup") as? String,
      let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    else { throw ControlError.state }
    let fd = open(folder.appendingPathComponent("session.lock").path,
                  O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { throw ControlError.state }
    return fd
  }

  static func active() throws -> Bool {
    let fd = try file()
    defer { close(fd) }
    if flock(fd, LOCK_SH | LOCK_NB) == 0 { return false }
    guard errno == EWOULDBLOCK else { throw ControlError.state }
    return true
  }
}

@available(macOS 27.0, *)
struct SetAwakeSession: SetValueIntent {
  static let title: LocalizedStringResource = "Set Awake Session"
  static var allowedExecutionTargets: ExecutionTargets { .main }
  static var supportedModes: IntentModes { .background }
  @Parameter(title: "Active") var value: Bool

  @MainActor
  func perform() async throws -> some IntentResult {
    try apply(value)
    return .result()
  }

  @MainActor private func apply(_ enabled: Bool) throws {
    #if AWAKE_EXTENSION
      throw ControlError.unavailable
    #else
      guard let app = AwakeApp.current else { throw ControlError.unavailable }
      app.setControlSession(enabled)
    #endif
  }
}
