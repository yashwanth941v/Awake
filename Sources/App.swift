import SwiftUI

@main @MainActor final class AwakeApp: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let model = AwakeModel()
  let controls = ControlPort()
  let popover = NSPopover()
  let flight = MenuFlight()
  private weak var statusHost: NSView?
  private var returning: Task<Void, Never>?
  private var item: NSStatusItem?
  static func main() {
    if CommandLine.arguments.dropFirst() == ["--internal-panel-worker"] { exit(PanelWorker.run()) }
    let app = NSApplication.shared
    let delegate = AwakeApp()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    popover.behavior = .transient
    popover.contentSize = NSSize(width: 308, height: 240)
    popover.delegate = self
    let host = NSHostingController(rootView: Panel(model: model, flight: flight))
    host.sizingOptions = [.preferredContentSize]
    popover.contentViewController = host
    model.visibility = { [weak self] show in self?.display(show) }
    model.launch()
    controls.listen(model)
  }
  func display(_ visible: Bool) {
    if !visible && !popover.isShown {
      if let item { NSStatusBar.system.removeStatusItem(item) }
      item = nil
      return
    }
    if item == nil { item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength) }
    guard let button = item?.button else { return }
    button.target = self
    button.action = #selector(toggle)
    button.sendAction(on: .leftMouseUp)
    button.setAccessibilityLabel("Awake")
    if #available(macOS 15, *) {
      if statusHost?.superview !== button {
        let host = StatusHost(rootView: StatusSun(model: model, flight: flight))
        host.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(host)
        NSLayoutConstraint.activate([
          host.centerXAnchor.constraint(equalTo: button.centerXAnchor),
          host.centerYAnchor.constraint(equalTo: button.centerYAnchor),
          host.widthAnchor.constraint(equalToConstant: 16),
          host.heightAnchor.constraint(equalToConstant: 16),
        ])
        statusHost = host
      }
    } else {
      button.image = NSImage(
        systemSymbolName: model.active ? "sun.max.fill" : "sun.horizon",
        accessibilityDescription: "Awake")
    }
    button.toolTip = "Awake"
  }
  @objc func toggle() {
    if popover.isShown {
      if let returning {
        returning.cancel()
        self.returning = nil
        flight.move(to: 1)
      } else if flight.namespace != nil
        && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      {
        flight.move(to: 0)
        returning = Task { [weak self] in
          do { try await Task.sleep(for: .milliseconds(225)) } catch { return }
          self?.popover.performClose(nil)
        }
      } else {
        popover.performClose(nil)
      }
      return
    }
    guard let button = item?.button else { return }
    model.opened()
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    popover.contentViewController?.view.window?.makeKey()
  }
  func popoverDidShow(_ notification: Notification) {
    if returning == nil { flight.move(to: 1) }
  }
  func popoverDidClose(_ notification: Notification) {
    returning?.cancel()
    returning = nil
    flight.progress = 0
    model.manualReveal = false
    model.refreshVisibility()
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    model.manualReveal = true
    display(true)
    if !popover.isShown { toggle() }
    return true
  }
  func applicationWillTerminate(_ notification: Notification) { model.stop("Quit") }
}
