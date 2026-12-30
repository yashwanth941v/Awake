import Darwin
import Foundation

// All state changes, including disconnects and watchdog events, run on one queue.
final class Controller: @unchecked Sendable {
  let queue = DispatchQueue(label: "Awake.guard")
  #if TESTING
    let marker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var simulated = false
    var unreadable = false
    var canEnable = true
    var canRestore = true
    var battery = Power(ac: true, percent: 100)
    private func readPower() -> Power { battery }
  #else
    let marker = URL(fileURLWithPath: "/private/var/db/com.yashwanth.awake.guard.lease")
  #endif
  var state = GuardState()
  var floor = 5
  var now: Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }

  private func pm(_ args: [String]) -> String? {
    #if TESTING
      if args == ["-g"] { return unreadable ? nil : " SleepDisabled  " + (simulated ? "1" : "0") }
      if args == ["-a", "disablesleep", "0"] && canRestore {
        simulated = false
        return ""
      }
      if args == ["-a", "disablesleep", "1"] && canEnable {
        simulated = true
        return ""
      }
      return nil
    #else
      let task = Process()
      let pipe = Pipe()
      task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
      task.arguments = args
      task.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"]
      task.standardOutput = pipe
      task.standardError = FileHandle.nullDevice
      do { try task.run() } catch { return nil }
      let deadline = DispatchWorkItem { if task.isRunning { task.terminate() } }
      DispatchQueue.global().asyncAfter(deadline: .now() + 4, execute: deadline)
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      task.waitUntilExit()
      deadline.cancel()
      return task.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    #endif
  }
  func status() -> Bool? {
    guard let output = pm(["-g"]) else { return nil }
    for line in output.split(separator: "\n") {
      let parts = line.split(whereSeparator: { $0.isWhitespace })
      if parts.count == 2 && parts.first == "SleepDisabled" {
        return parts[1] == "1" ? true : parts[1] == "0" ? false : nil
      }
    }
    return nil
  }
  func restore() -> String {
    guard state.owner != nil || state.restoring else { return "" }
    state.restoring = true
    if status() != false {
      guard pm(["-a", "disablesleep", "0"]) != nil, status() == false else {
        return "Trying again to restore normal sleep…"
      }
    }
    do { try FileManager.default.removeItem(at: marker) } catch {
      if FileManager.default.fileExists(atPath: marker.path) {
        return "Couldn’t remove the sleep recovery file."
      }
    }
    state = GuardState()
    return ""
  }
  func hold(_ id: UUID, _ seconds: Double, _ limit: Int) -> String {
    guard seconds.isFinite, seconds > 0, Power.cutoffs.contains(limit),
      !readPower().low(limit)
    else { return "Battery protection active" }
    switch state.request(id, current: status()) {
    case .enable:
      do { try Data("Awake v1".utf8).write(to: marker, options: .withoutOverwriting) } catch {
        return "Couldn’t save the sleep recovery file. Keep the lid open."
      }
      state.restoring = true
      guard pm(["-a", "disablesleep", "1"]) != nil, status() == true else {
        _ = restore()
        return "macOS didn’t confirm closed-lid mode. Keep the lid open."
      }
      state.restoring = false
    case .renew: break
    case .restore:
      _ = restore()
      return "Sleep settings changed outside Awake. Keep the lid open."
    default: return "Can’t enable closed-lid mode. Check for other sleep apps."
    }
    floor = limit
    state.grant(id, now: now, seconds: seconds)
    return ""
  }
  func watchdog() {
    if state.tick(now: now, unsafe: state.owner != nil && readPower().low(floor)) == .restore {
      _ = restore()
    }
  }
}

final class Peer: NSObject, GuardAPI, @unchecked Sendable {
  let id = UUID()
  let controller: Controller
  init(_ controller: Controller) { self.controller = controller }
  func hold(_ seconds: Double, floor: Int, reply: @escaping (String) -> Void) {
    reply(controller.queue.sync { controller.hold(id, seconds, floor) })
  }
  func releaseLease(_ reply: @escaping (String) -> Void) {
    reply(controller.queue.sync { controller.state.owner == id ? controller.restore() : "" })
  }
  func check(_ reply: @escaping (String) -> Void) {
    reply(controller.queue.sync { controller.state.restoring ? "Restoring normal sleep" : "Ready" })
  }
}
final class Listener: NSObject, NSXPCListenerDelegate {
  let controller = Controller()
  func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection)
    -> Bool
  {
    var console = stat()
    guard stat("/dev/console", &console) == 0, console.st_uid != 0,
      console.st_uid == connection.effectiveUserIdentifier
    else { return false }
    let peer = Peer(controller)
    connection.exportedInterface = NSXPCInterface(with: GuardAPI.self)
    connection.exportedObject = peer
    connection.invalidationHandler = { peer.releaseLease { _ in } }
    connection.resume()
    return true
  }
}
#if !TESTING
  @main struct Daemon {
    static func main() {
      guard geteuid() == 0 else { exit(1) }
      let delegate = Listener()
      let c = delegate.controller
      c.state.restoring = FileManager.default.fileExists(atPath: c.marker.path)
      let service = NSXPCListener(machServiceName: serviceName)
      service.setConnectionCodeSigningRequirement(clientRequirement)
      service.delegate = delegate
      let timer = DispatchSource.makeTimerSource(queue: c.queue)
      timer.schedule(deadline: .now(), repeating: 2)
      timer.setEventHandler { @Sendable in c.watchdog() }
      timer.resume()
      signal(SIGTERM, SIG_IGN)
      let shutdown = DispatchSource.makeSignalSource(signal: SIGTERM, queue: c.queue)
      shutdown.setEventHandler { @Sendable in
        _ = c.restore()
        exit(0)
      }
      shutdown.resume()
      service.resume()
      withExtendedLifetime((service, delegate, timer, shutdown)) { dispatchMain() }
    }
  }

#endif
