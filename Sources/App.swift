import SwiftUI

@main @MainActor final class AwakeApp: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  static weak var current: AwakeApp?
  private let controlState = ControlSessionState()
  let model = AwakeModel()
  let controls = ControlPort()
  let popover = NSPopover()
  private var pendingHide: UUID?
  private var localClicks: Any?
  private var menuClicks: Any?
  private var item: NSStatusItem?
  static func main() {
    if CommandLine.arguments.dropFirst() == ["--dim-closed-panel"] { exit(PanelWorker.run()) }
    if ["--help", "-h"].contains(CommandLine.arguments.dropFirst().first ?? "") {
      print("Use /usr/local/bin/awake status for live state or /usr/local/bin/awake --help for commands.")
      return
    }
    let app = NSApplication.shared
    let delegate = AwakeApp()
    current = delegate
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    popover.behavior = .transient
    popover.contentSize = NSSize(width: 308, height: 240)
    popover.delegate = self
    model.controlStartFailed = { [weak self] in self?.revealMenu() }
    model.visibility = { [weak self] show in self?.display(show) }
    model.launch()
    controls.listen(model)
    model.updates.schedule()
  }
  func setControlSession(_ enabled: Bool) {
    model.setControlSession(enabled)
    controlState.publish(model.active)
  }

  func display(_ visible: Bool) {
    controlState.publish(model.active)
    if visible || popover.isShown {
      pendingHide = nil
    } else if pendingHide == nil {
      let token = UUID()
      pendingHide = token
      DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
        guard let self, self.pendingHide == token else { return }
        self.pendingHide = nil
        guard !self.popover.isShown, self.model.shouldHideIcon, let item = self.item else { return }
        NSStatusBar.system.removeStatusItem(item)
        self.item = nil
      }
    }
    if item == nil { item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength) }
    guard let button = item?.button else { return }
    button.target = self
    button.action = #selector(statusItemClicked)
    button.sendAction(on: .leftMouseDown)
    let symbol = NSImage(named: model.active ? "AwakeLaptopActive" : "AwakeLaptopIdle")?
      .withSymbolConfiguration(.init(pointSize: 14, weight: .medium))
    symbol?.isTemplate = true
    button.image =
      symbol ?? NSImage(systemSymbolName: "laptopcomputer", accessibilityDescription: "Awake")
    button.setAccessibilityLabel(model.active ? "Awake, session active" : "Awake, idle")
    button.toolTip = "Awake · CLI: awake status"
  }
  @objc private func statusItemClicked() {
    if popover.isShown {
      popover.performClose(nil)
      return
    }
    // Finish the status-item mouse down before presenting from a background
    // launch. Keep the user's current app active.
    if !NSApp.isActive {
      DispatchQueue.main.async { [weak self] in self?.showMenu() }
    } else {
      showMenu()
    }
  }

  private func showMenu() {
    guard !popover.isShown else { return }
    guard let button = item?.button else { return }
    pendingHide = nil
    model.opened()
    let host = NSHostingController(rootView: Panel(model: model))
    host.sizingOptions = [.preferredContentSize]
    host.view.setFrameSize(host.view.fittingSize)
    host.view.layoutSubtreeIfNeeded()
    popover.contentViewController = host
    popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    // Show the active control colors without explicitly activating Awake.
    host.view.window?.makeKey()
    guard menuClicks == nil else { return }
    let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    // Global events go to other apps. Local events can belong to the
    // cutoff menu, which must stay open while a percentage is selected.
    menuClicks = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
      guard let self, self.popover.isShown else { return }
      self.popover.performClose(nil)
    }
    localClicks = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
      if let self, event.window !== self.item?.button?.window,
        event.window !== self.popover.contentViewController?.view.window
      {
        self.dismissInMenuBar(event)
      }
      return event
    }
  }
  private func dismissInMenuBar(_ event: NSEvent) {
    guard popover.isShown else { return }
    let screens = NSScreen.screens
    // Global monitors can run after the pointer has moved. Use the original click.
    let point: CGPoint
    if let location = event.cgEvent?.location, let primary = screens.first {
      point = CGPoint(x: location.x, y: primary.frame.maxY - location.y)
    } else if let window = event.window {
      point = window.convertPoint(toScreen: event.locationInWindow)
    } else {
      point = event.locationInWindow
    }
    if screens.contains(where: { screen in
      let height = max(NSStatusBar.system.thickness, screen.safeAreaInsets.top,
        screen.frame.maxY - screen.visibleFrame.maxY)
      return MenuBarHit.contains(point, screen: screen.frame, height: height)
    }) {
      popover.performClose(nil)
    }
  }
  func popoverDidClose(_ notification: Notification) {
    if let localClicks {
      NSEvent.removeMonitor(localClicks)
      self.localClicks = nil
    }
    if let menuClicks {
      NSEvent.removeMonitor(menuClicks)
      self.menuClicks = nil
    }
    // Release the view tree and its subscriptions while the menu is closed.
    popover.contentViewController = nil
    model.showDetails = false
    model.manualReveal = false
    model.refreshVisibility()
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    revealMenu()
    return true
  }
  private func revealMenu() {
    model.manualReveal = true
    display(true)
    showMenu()
  }
  func applicationWillTerminate(_ notification: Notification) { model.stop() }
}
