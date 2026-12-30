import SwiftUI

@main @MainActor final class AwakeApp: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let model = AwakeModel()
  let controls = ControlPort()
  let popover = NSPopover()
  private var menuClicks: Any?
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
    let host = NSHostingController(rootView: Panel(model: model))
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
    button.sendAction(on: .leftMouseDown)
    let symbol = NSImage(named: model.active ? "AwakeLaptopActive" : "AwakeLaptopIdle")?
      .withSymbolConfiguration(.init(pointSize: 14, weight: .medium))
    symbol?.isTemplate = true
    button.image =
      symbol ?? NSImage(systemSymbolName: "laptopcomputer", accessibilityDescription: "Awake")
    button.setAccessibilityLabel(model.active ? "Awake, session active" : "Awake, idle")
    button.toolTip = "Awake"
  }
  @objc func toggle() {
    if popover.isShown {
      popover.performClose(nil)
      return
    }
    guard let button = item?.button else { return }
    model.opened()
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    popover.contentViewController?.view.window?.makeKey()
    // Transient popovers can miss clicks consumed by another app's menu tracking.
    // Observe only while open. Awake's own button goes through toggle() above.
    if popover.isShown, menuClicks == nil {
      menuClicks = NSEvent.addGlobalMonitorForEvents(matching: [
        .leftMouseDown, .rightMouseDown, .otherMouseDown,
      ]) { [weak self] _ in
        let point = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }),
          point.y >= screen.frame.maxY
            - max(NSStatusBar.system.thickness, screen.safeAreaInsets.top)
        else { return }
        self?.popover.performClose(nil)
      }
    }
  }
  func popoverDidClose(_ notification: Notification) {
    if let menuClicks {
      NSEvent.removeMonitor(menuClicks)
      self.menuClicks = nil
    }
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
