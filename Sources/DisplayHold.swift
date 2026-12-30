import Foundation
import IOKit.pwr_mgt

final class DisplayHold {
  private var id: IOPMAssertionID = 0
  var held: Bool { id != 0 }

  func update(_ wanted: Bool) -> Bool {
    if wanted == held { return true }
    if !wanted {
      guard IOPMAssertionRelease(id) == kIOReturnSuccess else { return false }
      id = 0
      return true
    }
    var newID: IOPMAssertionID = 0
    guard
      IOPMAssertionCreateWithName(
        kIOPMAssertPreventUserIdleDisplaySleep as CFString,
        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Awake - GUI session" as CFString, &newID)
        == kIOReturnSuccess
    else { return false }
    id = newID
    return true
  }
  deinit { if held { IOPMAssertionRelease(id) } }
}
