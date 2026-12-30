import SwiftUI

@main @MainActor final class AwakeApp: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let model = AwakeModel()
  let controls = ControlPort()
  let popover = NSPopover()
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
    button.sendAction(on: .leftMouseUp)
    button.image = NSImage(
      systemSymbolName: model.active ? "sun.max.fill" : "sun.horizon",
      accessibilityDescription: "Awake")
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
  }
  func popoverDidClose(_ notification: Notification) {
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
