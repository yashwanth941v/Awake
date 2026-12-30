import SwiftUI

private struct MenuAction: ButtonStyle {
  @State private var hovered = false
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(enabled && hovered ? Color.white : Color.primary)
      .opacity(enabled ? 1 : 0.45)
      .background {
        if enabled && hovered {
          RoundedRectangle(cornerRadius: 6)
            .fill(Color(nsColor: .selectedContentBackgroundColor))
            .brightness(configuration.isPressed ? -0.1 : 0)
            .padding(.horizontal, -7)
        }
      }.onHover { hovered = $0 }
  }
}

private struct DisclosureLayout: Layout {
  var animatableData: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard let content = subviews.first else { return .zero }
    let size = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
    return CGSize(width: size.width, height: size.height * animatableData)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    subviews.first?.place(
      at: bounds.origin, anchor: .topLeading,
      proposal: ProposedViewSize(width: bounds.width, height: nil))
  }
}

struct Panel: View {
  @Bindable var model: AwakeModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private func setting(_ text: String, _ symbol: String?, _ binding: Binding<Bool>) -> some View {
    HStack(spacing: 9) {
      if let symbol { Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 19) }
      Text(text)
      Spacer(minLength: 2)
      Toggle(text, isOn: binding).controlSize(.mini).labelsHidden().accessibilityLabel(text)
    }.frame(minHeight: 20)
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 3) {
          Text(model.title).font(.body.weight(.semibold))
          Text(model.subtitle).font(.callout).foregroundStyle(.secondary)
        }
        Spacer()
        Button(model.active ? "Stop" : "Start") {
          if model.active { model.stop() } else { model.start() }
        }.buttonStyle(.borderedProminent)
          .buttonBorderShape(.capsule)
          .tint(model.active ? .red : .accentColor)
          .controlSize(.regular)
          .disabled(!model.active && model.closedMode && !model.helperReady)
      }.padding(.top, 11).padding(.bottom, 8)
      Divider()
      DurationSegments(selection: $model.selectedDuration).controlSize(.large).frame(height: 32)
        .padding(.top, 10).padding(.bottom, 3)
      VStack(spacing: 6) {
        setting("Run Mac with lid closed", "laptopcomputer", $model.closedMode).disabled(
          model.active
        ).onChange(of: model.closedMode) { _, on in if on { model.probe() } }
        setting("Keep screen on when idle", "display", $model.keepDisplay)
        if model.keepDisplay {
          Text("Your Mac may stay unlocked.")
            .font(.callout).foregroundStyle(.secondary).frame(
              maxWidth: .infinity, alignment: .leading
            ).fixedSize(horizontal: false, vertical: true)
        }
        if model.closedMode {
          VStack(alignment: .leading, spacing: 5) {
            HStack {
              Text("When lid closes")
              Spacer()
              Picker("When lid closes", selection: $model.lidAction) {
                ForEach(LidAction.allCases, id: \.self) { action in
                  Text(action.title).tag(action)
                }
              }.labelsHidden().fixedSize()
            }
            if model.lidAction != .nothing {
              Text(model.lidAction.detail)
                .font(.callout).foregroundStyle(.secondary).fixedSize(
                  horizontal: false, vertical: true)
            }
          }
          if model.keepDisplay && model.lidAction == .nothing {
            setting("Dim to 0% on lid close", "sun.min", $model.dimOnClose)
            if model.dimOnClose {
              Text(
                "Experimental. If the screen stays dark when you reopen the lid, use the brightness keys."
              )
              .font(.callout).foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
            }
          }
          if !model.helperReady && !model.active {
            HStack(alignment: .firstTextBaseline) {
              Text("Awake needs its helper to run with the lid closed.").foregroundStyle(
                .secondary)
              Spacer()
              Button("Retry") { model.probe() }
            }.font(.callout)
          }
        }
        if model.active {
          Button {
            model.sleepDisplay()
          } label: {
            Text("Turn Off All Displays Now").frame(maxWidth: .infinity, minHeight: 23, alignment: .leading)
              .contentShape(Rectangle())
          }.buttonStyle(MenuAction()).disabled(!model.canSleepDisplay)
            .help("Your Mac keeps running. macOS may lock the screen.")
            .accessibilityHint("Your Mac keeps running. macOS may lock the screen.")
        }
        if !model.info.isEmpty || !model.lockWarning.isEmpty {
          Text(model.info.isEmpty ? model.lockWarning : model.info)
            .font(.callout).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
        }
      }.padding(.vertical, 8)
      Divider()
      DisclosureLayout(animatableData: model.showDetails ? 1 : 0) {
        VStack(spacing: 0) {
          VStack(alignment: .leading, spacing: 6) {
            setting(
              "Launch at login", nil, Binding(get: { model.login }, set: { model.setLogin($0) }))
            setting("Start when plugged in", nil, $model.automatic)
            HStack {
              Text("Stop when battery reaches")
              Spacer()
              Picker("Stop when battery reaches", selection: $model.cutoff) {
                ForEach(Array(stride(from: 5, through: 90, by: 5)), id: \.self) { n in
                  Text("\(n)%").tag(n)
                }
              }.labelsHidden().fixedSize()
            }
            setting("Hide icon between sessions", nil, $model.hide)
            if model.hide {
              Text("The icon hides after 30 seconds. Reopen Awake to bring it back.").foregroundStyle(.secondary)
                .font(
                  .callout)
            }
            if model.automatic {
              Text("Unplugging only stops sessions that started automatically.").font(
                .callout
              ).foregroundStyle(.secondary)
            }
          }.padding(.vertical, 8)
          Divider()
        }
      }.clipped()
        .allowsHitTesting(model.showDetails)
        .accessibilityHidden(!model.showDetails)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.21), value: model.showDetails)
      HStack(spacing: 19) {
        Button {
          model.showDetails.toggle()
        } label: {
          Label("Settings", systemImage: model.showDetails ? "chevron.up" : "gearshape")
        }
        Spacer()
        Button("Quit Awake") { NSApp.terminate(nil) }.keyboardShortcut("q")
          .help(model.active ? "Quitting ends this session." : "Quit Awake")
      }.buttonStyle(.plain).frame(minHeight: 22).padding(.vertical, 6)
    }.toggleStyle(.switch).controlSize(.small).font(.body)
      .padding(.horizontal, 14).frame(width: 308).fixedSize(horizontal: false, vertical: true)
  }
}

private struct DurationSegments: NSViewRepresentable {
  @Binding var selection: DurationChoice
  private static let choices = DurationChoice.allCases

  @MainActor final class Coordinator: NSObject {
    var binding: Binding<DurationChoice>
    init(_ binding: Binding<DurationChoice>) { self.binding = binding }
    @objc func changed(_ sender: NSSegmentedControl) {
      let index = sender.selectedSegment
      guard DurationSegments.choices.indices.contains(index) else { return }
      binding.wrappedValue = DurationSegments.choices[index]
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator($selection) }

  func makeNSView(context: Context) -> NSSegmentedControl {
    let control = NSSegmentedControl(
      labels: Self.choices.map { $0 == .forever ? "∞" : $0.title },
      trackingMode: .selectOne, target: context.coordinator,
      action: #selector(Coordinator.changed(_:)))
    control.controlSize = .large
    control.font = .systemFont(ofSize: 13, weight: .medium)
    if let infinity = NSImage(
      systemSymbolName: "infinity", accessibilityDescription: "Indefinitely")?
      .withSymbolConfiguration(.init(pointSize: 12, weight: .medium))
    {
      control.setLabel("", forSegment: 0)
      control.setImage(infinity, forSegment: 0)
    }
    control.segmentDistribution = .fillEqually
    control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    control.setContentHuggingPriority(.defaultLow, for: .horizontal)
    if #available(macOS 26, *) { control.borderShape = .capsule }
    if #available(macOS 27, *) { control.role = .tabs }
    control.setAccessibilityLabel("Session duration")
    for (i, choice) in Self.choices.enumerated() {
      control.setWidth(35, forSegment: i)
      let label = switch choice {
      case .forever: "Indefinitely"
      case .half: "30 minutes"
      case .hour: "1 hour"
      default: "\(choice.rawValue / 60) hours"
      }
      control.setToolTip(label, forSegment: i)
    }
    return control
  }

  func updateNSView(_ control: NSSegmentedControl, context: Context) {
    context.coordinator.binding = $selection
    if let index = Self.choices.firstIndex(of: selection), control.selectedSegment != index {
      control.selectedSegment = index
    }
  }
}
