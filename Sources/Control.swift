import Foundation
import IOKit

func sleepDisabled() -> Bool? {
  let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
  guard root != 0 else { return nil }
  defer { IOObjectRelease(root) }
  return IORegistryEntryCreateCFProperty(root, "SleepDisabled" as CFString, nil, 0)?
    .takeRetainedValue() as? Bool
}

@MainActor final class ControlPort {
  private var port: CFMessagePort?
  func listen(_ model: AwakeModel) {
    var context = CFMessagePortContext(
      version: 0, info: Unmanaged.passUnretained(model).toOpaque(), retain: nil, release: nil,
      copyDescription: nil)
    port = CFMessagePortCreateLocal(
      nil, controlName as CFString,
      { _, _, input, context in
        guard let context, let input, CFDataGetLength(input) < 100 else { return nil }
        let text = String(decoding: input as Data, as: UTF8.self)
        let model = Unmanaged<AwakeModel>.fromOpaque(context).takeUnretainedValue()
        let data = MainActor.assumeIsolated {
          model.control(text.components(separatedBy: " "))
        }
        return Unmanaged.passRetained(data as CFData)
      }, &context, nil)
    guard let port, let source = CFMessagePortCreateRunLoopSource(nil, port, 0) else {
      model.info = "Agents can’t reach Awake. Check whether another copy is running."
      return
    }
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
  }
}
