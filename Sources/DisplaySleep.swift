import CoreGraphics
import Foundation

enum DisplaySleep {
  // Online includes mirrored displays that NSScreen may group together.
  static func hasExternalDisplay() -> Bool {
    var ids = [CGDirectDisplayID](repeating: 0, count: 32)
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(32, &ids, &count) == .success else { return false }
    return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
  }

  static func builtInOnly() -> Bool { singlePanel() != nil }
  static func singlePanel() -> CGDirectDisplayID? {
    var ids = [CGDirectDisplayID](repeating: 0, count: 32)
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(32, &ids, &count) == .success, count == 1 else { return nil }
    return CGDisplayIsBuiltin(ids[0]) != 0 && CGDisplayIsInMirrorSet(ids[0]) == 0
      && CGDisplayIsActive(ids[0]) != 0 && CGDisplayIsAsleep(ids[0]) == 0 ? ids[0] : nil
  }
  static func request() async -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    process.arguments = DisplayPolicy.arguments
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    return await withCheckedContinuation { reply in
      process.terminationHandler = { task in reply.resume(returning: task.terminationStatus == 0) }
      do { try process.run() } catch { reply.resume(returning: false) }
    }
  }
}
