import SwiftUI

@main struct Render {
  @MainActor static func main() throws {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    if CommandLine.arguments.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
    if CommandLine.arguments.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
    let m = AwakeModel()
    m.helperReady = true
    m.power = CommandLine.arguments.contains("--low") ? Power(ac: false, percent: 1) : Power(ac: !CommandLine.arguments.contains("--battery"), percent: 82)
    m.showDetails = CommandLine.arguments.contains("--settings")
    #if PREVIEW
      m.keepDisplay = !CommandLine.arguments.contains("--screen-off")
      if CommandLine.arguments.contains("--half") { m.duration = .half }
      if !CommandLine.arguments.contains("--idle") { m.previewActive() }
    #endif
    let panel = Panel(model: m).background(Color(nsColor: .windowBackgroundColor))
    let host = NSHostingView(rootView: panel)
    host.setFrameSize(host.fittingSize)
    host.layoutSubtreeIfNeeded()
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError() }
    host.cacheDisplay(in: host.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: CommandLine.arguments[1]))
  }
}
