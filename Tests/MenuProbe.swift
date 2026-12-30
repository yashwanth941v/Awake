import SwiftUI

// Two isolated hosts, no status item, helper, session, or input events.
@main struct MenuProbe {
  @MainActor static func main() {
    guard #available(macOS 15, *) else { return }
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      print("Skipped motion check under Reduce Motion")
      return
    }
    let model = AwakeModel()
    let flight = MenuFlight()
    let source = StatusHost(rootView: StatusSun(model: model, flight: flight))
    let destination = NSHostingView(rootView: HeaderSun(active: false, flight: flight))
    func host(_ view: NSView, _ x: CGFloat) -> NSPanel {
      let panel = NSPanel(
        contentRect: NSRect(x: x, y: -8000, width: 24, height: 24),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      panel.contentView = view
      panel.ignoresMouseEvents = true
      panel.orderFrontRegardless()
      return panel
    }
    let panels: [NSWindow] = [host(source, -8000), host(destination, -7900)]
    defer { panels.forEach { $0.orderOut(nil) } }
    func settle(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
    settle(0.4)
    precondition(flight.namespace != nil)
    precondition(source.hitTest(.zero) == nil)
    func overlay() -> Bool {
      NSApp.windows.contains {
        $0.isVisible && $0.ignoresMouseEvents && !panels.contains($0)
          && String(describing: type(of: $0.contentView as AnyObject)).contains("FlightSurface")
      }
    }
    for end: CGFloat in [1, 0] {
      flight.move(to: end)
      var seen = false
      for _ in 0..<40 {
        settle(0.01)
        if overlay() { seen = true }
      }
      guard seen && !overlay() else {
        print("Motion check failed", end, seen, overlay())
        exit(1)
      }
      print("Verified cross-window overlay and cleanup", end)
    }
  }
}
