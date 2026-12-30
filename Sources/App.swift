import SwiftUI

private final class MenuWindow: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
  var dismiss: (() -> Void)?
  override func cancelOperation(_ sender: Any?) { dismiss?() }
}

@main @MainActor final class AwakeApp: NSObject, NSApplicationDelegate {
  let model = AwakeModel()
  let controls = ControlPort()
  private let panel = MenuWindow(
    contentRect: NSRect(x: 0, y: 0, width: 308, height: 240), styleMask: [.borderless, .nonactivatingPanel],
    backing: .buffered, defer: false)
  private var outside: Any?
  private var link: CADisplayLink?
  private var lastTime: CFTimeInterval?
  private var reveal: CGFloat = 0
  private var presented = false
  let flight = MenuFlight()
  private weak var statusHost: NSView?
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
    panel.isReleasedWhenClosed = false
    panel.animationBehavior = .none
    panel.hidesOnDeactivate = false
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = true
    panel.level = .popUpMenu
    panel.collectionBehavior = [.transient, .fullScreenAuxiliary, .moveToActiveSpace]
    panel.dismiss = { [weak self] in self?.closeMenu() }
    let content = Panel(model: model, flight: flight)
      .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 17))
      .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.primary.opacity(0.14)))
      .onGeometryChange(for: CGSize.self) {
        $0.size
      } action: { [weak self] size in
        guard let self, self.presented else { return }
        self.position(size)
      }
      .onExitCommand { [weak self] in self?.closeMenu() }
    let host = NSHostingView(rootView: content)
    host.sizingOptions = [.intrinsicContentSize]
    panel.contentView = host
    model.visibility = { [weak self] show in self?.display(show) }
    model.launch()
    controls.listen(model)
  }
  func display(_ visible: Bool) {
    if !visible && !panel.isVisible {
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
  private func position(_ size: CGSize) {
    guard let button = item?.button, let window = button.window, let screen = window.screen,
      size.width > 0, size.height > 0
    else { return }
    let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
    let area = screen.visibleFrame
    let x = min(max(area.minX + 6, anchor.midX - size.width / 2), area.maxX - size.width - 6)
    let y = max(area.minY, min(area.maxY, anchor.minY) - 4 - size.height)
    let rect = NSRect(origin: NSPoint(x: x.rounded(), y: y.rounded()), size: size)
    if panel.frame != rect {
      panel.setFrame(rect, display: true)
      panel.invalidateShadow()
    }
  }

  @objc func toggle() {
    if presented {
      closeMenu()
      return
    }
    guard let host = panel.contentView, item?.button?.window != nil else { return }
    model.opened()
    presented = true
    position(host.intrinsicContentSize)
    panel.ignoresMouseEvents = false
    if !panel.isVisible { panel.alphaValue = 0 }
    if NSApp.isHidden { NSApp.unhideWithoutActivation() }
    panel.makeKeyAndOrderFront(nil)
    host.layoutSubtreeIfNeeded()
    outside = NSEvent.addGlobalMonitorForEvents(matching: [
      .leftMouseDown, .rightMouseDown, .otherMouseDown,
    ]) { [weak self] _ in
      self?.closeMenu()
    }
    animate()
  }

  private func closeMenu() {
    guard presented else { return }
    presented = false
    if let outside {
      NSEvent.removeMonitor(outside)
      self.outside = nil
    }
    panel.ignoresMouseEvents = true
    animate()
  }

  private func animate() {
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      reveal = presented ? 1 : 0
      drawFrame()
    } else if link == nil {
      let clock = panel.displayLink(target: self, selector: #selector(step(_:)))
      link = clock
      clock.add(to: .main, forMode: .common)
    }
  }

  @objc private func step(_ clock: CADisplayLink) {
    let dt = clock.targetTimestamp - (lastTime ?? clock.timestamp)
    lastTime = clock.targetTimestamp
    reveal = min(1, max(0, reveal + (presented ? 1 : -1) * max(0, dt) / 0.22))
    drawFrame()
  }

  private func drawFrame() {
    let t = reveal * reveal * (3 - 2 * reveal)
    flight.progress = t
    panel.alphaValue = min(1, t * 1.6)
    guard reveal == (presented ? 1 : 0) else { return }
    link?.invalidate()
    link = nil
    lastTime = nil
    if !presented {
      panel.orderOut(nil)
      model.manualReveal = false
      model.refreshVisibility()
    }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    model.manualReveal = true
    display(true)
    if !presented { toggle() }
    return true
  }
  func applicationWillTerminate(_ notification: Notification) { model.stop("Quit") }
}
