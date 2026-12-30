import CoreGraphics
import Foundation

// Keep private display calls out of the app's session and helper renewal loop.
enum PanelWorker {
  static func run() -> Int32 {
    guard getuid() != 0, lidClosed() == true, sleepDisabled() == true,
      let id = DisplaySleep.singlePanel(),
      let library = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
      let reader = dlsym(library, "DisplayServicesGetBrightness"),
      let writer = dlsym(library, "DisplayServicesSetBrightness")
    else { return 2 }
    let get = unsafeBitCast(
      reader, to: (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32).self)
    let set = unsafeBitCast(writer, to: (@convention(c) (UInt32, Float) -> Int32).self)
    var initial: Float = 0
    guard get(id, &initial) == 0, (0...1).contains(initial) else { return 2 }
    if initial == 0 { return 0 }
    var input = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
    for step in 1...DisplayPolicy.frames {
      // EOF cancels the fade on stop, preference change or app exit.
      guard poll(&input, 1, 0) == 0, getppid() != 1, DisplaySleep.singlePanel() == id,
        lidClosed() == true else { return 3 }
      guard set(id, DisplayPolicy.brightness(initial, step: step)) == 0 else { return 2 }
      usleep(16_000)
    }
    usleep(100_000)
    guard lidClosed() == true, DisplaySleep.singlePanel() == id else { return 3 }
    var final: Float = 0
    return get(id, &final) == 0 && (0...0.01).contains(final) ? 0 : 2
  }
}

@MainActor final class PanelDimmer {
  private var worker: Process?
  private var signal: FileHandle?
  func cancel() {
    try? signal?.close()
    signal = nil
  }
  func start(completion: @escaping @MainActor @Sendable (Int32) -> Void) {
    guard worker == nil, let url = Bundle.main.executableURL else { completion(2); return }
    let child = Process()
    let pipe = Pipe()
    child.executableURL = url
    child.arguments = ["--dim-closed-panel"]
    child.standardInput = pipe
    child.terminationHandler = { @Sendable [weak self] process in
      let code = process.terminationStatus
      Task { @MainActor in
        guard let self else { return }
        self.worker = nil
        guard self.signal != nil else { return }
        self.cancel()
        completion(code)
      }
    }
    do {
      try child.run()
      worker = child
      signal = pipe.fileHandleForWriting
    } catch { completion(2) }
  }
}
