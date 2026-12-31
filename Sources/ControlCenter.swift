import Foundation
import WidgetKit
import OSLog

@MainActor
final class ControlSessionState {
  private var descriptor: Int32 = -1
  private var published: Bool?

  func publish(_ active: Bool) {
    guard #available(macOS 27.0, *), published != active else { return }
    if active {
      do {
        let fd = try SessionLock.file()
        // Readers only hold a shared lock for one syscall.
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
          close(fd)
          throw ControlError.state
        }
        descriptor = fd
      } catch {
        Logger(subsystem: "com.yashwanth.awake", category: "Control").error("Session sync failed")
        return
      }
    } else if descriptor >= 0 {
      close(descriptor)
      descriptor = -1
    }
    published = active
    ControlCenter.shared.reloadControls(ofKind: awakeControlKind)
  }
}
