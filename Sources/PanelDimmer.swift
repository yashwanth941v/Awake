import CoreGraphics
import Foundation

// Isolate private brightness calls from the app, the root helper and their lease timers.
// The app keeps the write end of a pipe. EOF means restore, including on app exit.
enum PanelWorker {
  static func run() -> Int32 {
    guard getuid() != 0, lidClosed() == true, sleepDisabled() == true,
      let id = panel(),
      let framework = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
      let reader = dlsym(framework, "DisplayServicesGetBrightness"),
      let writer = dlsym(framework, "DisplayServicesSetBrightness")
    else { return 2 }
    let get = unsafeBitCast(
      reader, to: (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32).self)
    let set = unsafeBitCast(writer, to: (@convention(c) (UInt32, Float) -> Int32).self)
    var old: Float = 0
    guard get(id, &old) == 0, (0...1).contains(old), panel() == id,
      lidClosed() == true, getppid() != 1
    else { return 2 }
    if old > 0 && set(id, 0) != 0 { return 2 }
    var level: Float = 0
    usleep(200_000)
    let dimmed = get(id, &level) == 0 && (0...0.01).contains(level)
    if dimmed {
      var poller = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
      while lidClosed() == true && sleepDisabled() == true && getppid() != 1 {
        if poll(&poller, 1, 200) != 0 { break }
      }
    }
    // If the user raised brightness manually, leave that level intact.
    if old > 0 {
      for _ in 0..<16 {
        if panel() == id && get(id, &level) == 0 {
          if ScreenPolicy.restore(previous: old, current: level) == nil { return dimmed ? 0 : 2 }
          if set(id, old) == 0 { return dimmed ? 0 : 2 }
        }
        usleep(250_000)
      }
      return 3
    }
    return dimmed ? 0 : 2
  }
  static func panel() -> CGDirectDisplayID? {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(16, &ids, &count) == .success, count == 1,
      CGDisplayIsBuiltin(ids[0]) != 0, CGDisplayIsInMirrorSet(ids[0]) == 0,
      CGDisplayIsActive(ids[0]) != 0, CGDisplayIsAsleep(ids[0]) == 0
    else { return nil }
    return ids[0]
  }
}

@MainActor final class PanelDimmer {
  var warning: ((String) -> Void)?
  private var signal: FileHandle?
  private var worker: Process?
  private var requested = false
  func update(_ shouldDim: Bool) {
    guard requested != shouldDim else { return }
    requested = shouldDim
    if !shouldDim {
      try? signal?.close()
      signal = nil
      return
    }
    guard worker == nil, let executable = Bundle.main.executableURL else { return }
    let pipe = Pipe()
    let child = Process()
    child.executableURL = executable
    child.arguments = ["--internal-panel-worker"]
    child.standardInput = pipe
    child.terminationHandler = { @Sendable [weak self] process in
      let code = process.terminationStatus
      Task { @MainActor in
        guard let self else { return }
        self.worker = nil
        try? self.signal?.close()
        self.signal = nil
        if code == 3 {
          self.warning?("Couldn’t restore brightness. Use the brightness keys.")
        } else if code != 0 {
          self.warning?("Dimming unavailable. Check the built-in display.")
        }
      }
    }
    do {
      try child.run()
      worker = child
      signal = pipe.fileHandleForWriting
    } catch { warning?("Couldn’t start display dimming.") }
  }
}
