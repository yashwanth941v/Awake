import Portal
import SwiftUI

@MainActor @Observable final class MenuFlight {
  var namespace: Namespace.ID?
  var progress: CGFloat = 0
  func move(to end: CGFloat) {
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      progress = end
    } else {
      withAnimation(.easeInOut(duration: 0.22)) { progress = end }
    }
  }
}

@available(macOS 15, *)
struct StatusSun: View {
  let model: AwakeModel
  let flight: MenuFlight
  @Namespace private var space
  var body: some View {
    Image(systemName: model.active ? "sun.max.fill" : "sun.horizon")
      .resizable().scaledToFit().frame(width: 16, height: 16)
      .sharedElementSource(id: "sun", in: space, hidesWhilePresented: false)
      .sharedElementTransition(progress: flight.progress, in: space)
      .onAppear { flight.namespace = space }
      .accessibilityHidden(true)
  }
}

@available(macOS 15, *)
final class StatusHost: NSHostingView<StatusSun> {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct HeaderSun: View {
  let active: Bool
  let flight: MenuFlight?
  var body: some View {
    let sun = Image(systemName: active ? "sun.max.fill" : "sun.horizon")
      .resizable().scaledToFit().frame(width: 21, height: 21)
      .foregroundStyle(active ? Color.orange : Color.secondary)
    if #available(macOS 15, *), let space = flight?.namespace {
      sun.sharedElementDestination(id: "sun", in: space)
    } else {
      sun
    }
  }
}
