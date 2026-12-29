import Foundation
import IOKit.ps
import IOKit.pwr_mgt

let serviceName = "com.yashwanth.awake.guard"
@objc protocol GuardAPI {
  func hold(_ seconds: Double, floor: Int, reply: @escaping (String) -> Void)
  func releaseLease(_ reply: @escaping (String) -> Void)
  func check(_ reply: @escaping (String) -> Void)
}

func readPower() -> Power {
  guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
    let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
  else { return Power(ac: false, percent: nil) }
  let ac = (IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?) == "AC Power"
  for source in list {
    guard
      let p = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
      p["Type"] as? String == "InternalBattery",
      let value = p["Current Capacity"] as? Int
    else { continue }
    return Power(ac: ac, percent: value)
  }
  return Power(ac: ac, percent: nil)
}

func lidClosed() -> Bool? {
  let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
  guard root != 0 else { return nil }
  defer { IOObjectRelease(root) }
  return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, nil, 0)?
    .takeRetainedValue() as? Bool
}
