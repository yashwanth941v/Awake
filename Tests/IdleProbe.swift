import CoreGraphics
// Read-only sample. Never send input or hold a power assertion.
import Foundation
import IOKit

let session = CGSessionCopyCurrentDictionary() as? [String: Any]
let lock = (session?["CGSSessionScreenIsLocked"] as? Bool).map { String($0) } ?? "unknown"
let display = CGMainDisplayID()
let idle = CGEventSource.secondsSinceLastEventType(
  .combinedSessionState,
  eventType: CGEventType(rawValue: UInt32.max)!)
print("lock=\(lock) asleep=\(CGDisplayIsAsleep(display)) idle=\(Int(idle))")
