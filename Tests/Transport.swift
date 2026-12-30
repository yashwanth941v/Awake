import Foundation

// Exercise the actual XPC interface with anonymous local endpoints and a fake power backend.
final class TestListener: NSObject, NSXPCListenerDelegate {
  let controller = Controller()
  func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection)
    -> Bool
  {
    let peer = Peer(controller)
    connection.exportedInterface = NSXPCInterface(with: GuardAPI.self)
    connection.exportedObject = peer
    connection.invalidationHandler = { peer.releaseLease { _ in } }
    connection.resume()
    return true
  }
}
@main struct Transport {
  static func main() {
    let d = TestListener()
    let l = NSXPCListener.anonymous()
    l.delegate = d
    l.resume()
    let conn = NSXPCConnection(listenerEndpoint: l.endpoint)
    conn.remoteObjectInterface = NSXPCInterface(with: GuardAPI.self)
    conn.resume()
    let peer =
      conn.synchronousRemoteObjectProxyWithErrorHandler { error in
        fatalError(error.localizedDescription)
      } as! GuardAPI
    peer.check { precondition($0 == "Ready") }
    peer.hold(20, floor: 20) { precondition($0.isEmpty) }
    precondition(d.controller.queue.sync { d.controller.simulated })
    let done = DispatchSemaphore(value: 0)
    let asyncPeer = conn.remoteObjectProxyWithErrorHandler { @Sendable error in
      fatalError(error.localizedDescription)
    } as! GuardAPI
    asyncPeer.hold(20, floor: 20) { @Sendable response in
      precondition(response.isEmpty)
      done.signal()
    }
    precondition(done.wait(timeout:.now()+3) == .success)
    let timer = DispatchSource.makeTimerSource(queue:d.controller.queue)
    let c = d.controller
    timer.setEventHandler { @Sendable in
      c.watchdog()
      done.signal()
    }
    timer.schedule(deadline:.now())
    timer.resume()
    precondition(done.wait(timeout:.now()+3) == .success)
    timer.cancel()
    conn.invalidate()
    for _ in 0..<100 {
      if d.controller.queue.sync(execute: { !d.controller.simulated }) { break }
      Thread.sleep(forTimeInterval: 0.01)
    }
    precondition(d.controller.queue.sync { !d.controller.simulated })
    l.invalidate()
    print("Anonymous XPC hold and disconnect recovery passed.")
  }
}
