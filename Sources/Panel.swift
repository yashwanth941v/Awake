import SwiftUI

private struct DisclosureLayout: Layout {
  var animatableData: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard let content = subviews.first else { return .zero }
    let natural = ProposedViewSize(width: proposal.width, height: nil)
    let size = content.sizeThatFits(natural)
    // A second view supplies the collapsed height for notes that change text.
    let collapsed = subviews.dropFirst().first?.sizeThatFits(natural).height ?? 0
    // Fractional heights make AppKit recenter the popover content by half a point.
    let progress = min(1, max(0, animatableData))
    return CGSize(width: size.width, height: (collapsed + (size.height - collapsed) * progress).rounded())
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    for view in subviews {
      view.place(at: bounds.origin, anchor: .topLeading,
        proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
  }
}

struct Panel: View {
  @Environment(\.colorScheme) private var colorScheme
  @Bindable var model: AwakeModel
  @AppStorage("useAwakeAccent") private var useAwakeAccent = true
  @State private var externalDisplay = DisplaySleep.hasExternalDisplay()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var panelAccent: Color {
    // Orange from the dark app icon's laptop glyph.
    useAwakeAccent ? Color(.sRGB, red: 1, green: 105.0 / 255, blue: 18.0 / 255) : .accentColor
  }

  private var disclosureAnimation: Animation? {
    reduceMotion ? nil : .smooth(duration: 0.34)
  }

  private var updateDot: some View {
    Circle().fill(panelAccent).frame(width: 6, height: 6)
      .offset(y: 1) // Center optically against the lowercase letters.
      .accessibilityHidden(true)
  }

  private func disclosure<Content: View>(
    _ expanded: Bool, @ViewBuilder content: () -> Content
  ) -> some View {
    DisclosureLayout(animatableData: expanded ? 1 : 0) { content() }
      .clipped()
      .allowsHitTesting(expanded)
      .accessibilityHidden(!expanded)
      .animation(disclosureAnimation, value: expanded)
  }

  private func settingsNote(_ text: String, expanded: Bool) -> some View {
    disclosure(expanded) {
      Text(text)
        .font(.callout).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 6)
    }
  }

  private func setting(
    _ text: String, _ symbol: String?, _ binding: Binding<Bool>, disabled: Bool = false
  ) -> some View {
    HStack(spacing: 9) {
      if let symbol { Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 19) }
      Text(text)
      Spacer(minLength: 2)
      Toggle(text, isOn: binding).controlSize(.mini).labelsHidden().accessibilityLabel(text)
        .tint(useAwakeAccent ? panelAccent : nil)
        .opacity(disabled ? 0.55 : 1)
    }.frame(minHeight: 20).disabled(disabled)
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 6) {
            Text(model.title).font(.body.weight(.semibold))
            if model.showingStartup {
              ProgressView().controlSize(.mini)
                .accessibilityLabel("Checking closed-lid mode")
            }
          }
          Text(model.subtitle).font(.callout).foregroundStyle(.secondary)
        }
        Spacer()
        Group {
          if model.active {
            Button("Stop") { model.stop() }
              .buttonStyle(.bordered)
          } else {
            Button { model.start() } label: {
              HStack(spacing: 4) {
                if #available(macOS 15, *), model.power.ac {
                  Image(systemName: "powerplug.portrait.fill")
                    .imageScale(.small)
                    .accessibilityHidden(true)
                }
                Text("Start")
              }
            }
            .buttonStyle(.borderedProminent)
            .tint(panelAccent)
            .disabled(model.needsPower || (model.closedMode && !model.helperReady))
          }
        }.accessibilityLabel(model.active ? "Stop Awake session" : "Start Awake session")
          .accessibilityIdentifier("awake.session")
          .buttonBorderShape(.capsule)
          .controlSize(.regular)
      }.padding(.top, 11).padding(.bottom, 8)
      Divider()
      DurationSegments(selection: $model.selectedDuration).controlSize(.large).frame(height: 32)
        .background {
          if #available(macOS 27, *), colorScheme == .dark {
            // Lift the track behind AppKit's glass selection, inside its 2 pt vertical inset.
            Capsule().fill(.white.opacity(0.07)).padding(.vertical, 2)
          }
        }
        .padding(.top, 10).padding(.bottom, 3)
      VStack(spacing: 0) {
        setting("Run Mac with lid closed", "laptopcomputer", $model.closedMode, disabled: model.active)
          .help(model.active ? "Stop the session to change this setting." : "Keep your Mac running with the lid closed.")
          .onChange(of: model.closedMode) { _, on in if on { model.probe() } }
        disclosure(model.closedMode) {
          VStack(spacing: 6) {
            setting("Prevent display sleep", "display", $model.keepDisplay, disabled: model.requestingDisplay)
              .help(model.keepDisplay && !externalDisplay
                ? "Raise brightness manually after reopening. macOS controls screen locking."
                : "macOS controls screen locking.")
            DisclosureLayout(animatableData: model.keepDisplay ? 1 : 0) {
              ForEach([true, false], id: \.self) { keep in
                Text(DisplayPolicy.note(keep: keep, external: externalDisplay))
                  .font(.callout).foregroundStyle(.secondary)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .fixedSize(horizontal: false, vertical: true)
                  .opacity(model.keepDisplay == keep ? 1 : 0)
                  .transaction(value: model.keepDisplay) { $0.animation = nil }
                  .accessibilityHidden(model.keepDisplay != keep)
              }
            }
            .clipped()
            .animation(disclosureAnimation, value: model.keepDisplay)
            if !model.helperReady && !model.active {
              HStack(alignment: .firstTextBaseline) {
                Text("Awake needs its helper to run with the lid closed.").foregroundStyle(
                  .secondary)
                Spacer()
                Button("Retry") { model.probe() }
              }.font(.callout)
            }
          }.padding(.top, 6)
        }
        if model.active && model.thermal.elevated {
          Text("Your Mac needs to cool down.")
            .font(.callout).foregroundStyle(.orange)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
        }
        if !model.info.isEmpty {
          Text(model.info)
            .font(.callout).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
        }
      }.padding(.vertical, 8)
      disclosure(model.showDetails) {
        VStack(spacing: 0) {
          Divider().opacity(model.showDetails ? 1 : 0)
          VStack(alignment: .leading, spacing: 6) {
            setting(
              "Launch at login", nil, Binding(get: { model.login }, set: { model.setLogin($0) }))
            setting("Start when plugged in", nil, $model.automatic)
            HStack {
              Text("Stop when battery reaches")
              Spacer()
              BatteryCutoffPicker(selection: $model.cutoff).fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
              setting("Hide icon when no session is active", nil, $model.hide)
              settingsNote("Reopen Awake to show the icon.", expanded: model.hide)
              settingsNote("Unplugging only stops sessions that started automatically.",
                expanded: model.automatic)
            }
            setting("Use system accent color", nil, Binding(
              get: { !useAwakeAccent }, set: { useAwakeAccent = !$0 }))
              .help("Turn off to use Awake’s orange accent.")
            Divider()
            setting("Auto-check for updates", nil, Binding(get: { model.updates.monthly }, set: { model.updates.monthly = $0 }))
              .help("Checks GitHub Releases once a month. Nothing installs automatically.")
            if let version = model.updates.available {
              HStack {
                HStack(spacing: 5) {
                  Text("Awake \(version) available")
                  updateDot
                }
                Spacer()
                Button(model.updates.installing ? "Show Update" : "Update") {
                  model.installer.begin(version: version, model: model)
                }
                  .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                  .tint(useAwakeAccent ? panelAccent : nil)
                  .disabled(model.active)
              }
              if model.active {
                Text("Stop the session to update.").font(.callout).foregroundStyle(.secondary)
              } else if let error = model.updates.installError {
                Text(error).font(.callout).foregroundStyle(.secondary)
              }
            } else {
              HStack {
                Text(model.updates.feedback ?? "Awake \(model.updates.installed)")
                  .font(.callout).foregroundStyle(.secondary)
                  .contentTransition(.opacity)
                  .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.updates.feedback)
                Spacer()
                Button("Check for Updates") { model.updates.check() }
                  .buttonStyle(.bordered).buttonBorderShape(.capsule).fixedSize()
              }
            }
          }.padding(.vertical, 8)
        }
      }
      // Keep the footer rule outside the clipped region throughout the reveal.
      Divider()
      HStack(spacing: 19) {
        Button {
          model.showDetails.toggle()
        } label: {
          HStack(spacing: 5) {
            ZStack {
              Image(systemName: "gearshape")
                .background { Image(systemName: "gearshape.fill").opacity(0.3) }
                .scaleEffect(model.showDetails ? 0.65 : 1)
                .opacity(model.showDetails ? 0 : 1)
              Image(systemName: "chevron.up")
                .scaleEffect(model.showDetails ? 1 : 0.65)
                .opacity(model.showDetails ? 1 : 0)
            }
            .foregroundStyle(.secondary)
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
            .animation(disclosureAnimation, value: model.showDetails)
            Text("Settings")
            updateDot
              .opacity(!model.showDetails && model.updates.available != nil ? 1 : 0)
              .animation(disclosureAnimation, value: model.showDetails)
          }.contentShape(Rectangle())
        }
        .accessibilityValue(!model.showDetails && model.updates.available != nil ? "Update available" : "")
        .help(!model.showDetails && model.updates.available != nil ? "Update available" : "Settings")
        Spacer()
        Button("Quit Awake") { NSApp.terminate(nil) }.keyboardShortcut("q")
          .help(model.active ? "Quitting ends this session." : "Quit Awake")
      }.buttonStyle(.plain).frame(minHeight: 22).padding(.vertical, 6)
    }.toggleStyle(.switch).controlSize(.small).font(.body)
      .onAppear { externalDisplay = DisplaySleep.hasExternalDisplay() }
      .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
        externalDisplay = DisplaySleep.hasExternalDisplay()
      }
      .padding(.horizontal, 14).frame(width: 308).fixedSize(horizontal: false, vertical: true)
  }
}

private struct BatteryCutoffPicker: NSViewRepresentable {
  @Binding var selection: Int

  final class Button: NSPopUpButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
  }

  @MainActor final class Coordinator: NSObject {
    var selection: Binding<Int>
    init(_ selection: Binding<Int>) { self.selection = selection }
    @objc func choose(_ sender: NSPopUpButton) {
      guard let value = sender.selectedItem?.tag, Power.cutoffs.contains(value),
        value != selection.wrappedValue else { return }
      selection.wrappedValue = value
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator($selection) }
  func makeNSView(context: Context) -> Button {
    let button = Button(frame: .zero, pullsDown: false)
    button.controlSize = .small
    button.font = .systemFont(ofSize: NSFont.systemFontSize(for: .small))
    if #available(macOS 26, *) { button.borderShape = .capsule }
    button.setAccessibilityLabel("Stop when battery reaches")
    for percent in Power.cutoffs {
      button.addItem(withTitle: "\(percent)%")
      button.lastItem?.tag = percent
    }
    button.target = context.coordinator
    button.action = #selector(Coordinator.choose(_:))
    return button
  }

  func updateNSView(_ button: Button, context: Context) {
    context.coordinator.selection = $selection
    if button.selectedItem?.tag != selection { button.selectItem(withTag: selection) }
  }
}

private struct DurationSegments: NSViewRepresentable {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Binding var selection: DurationChoice
  private static let choices = DurationChoice.allCases

  @MainActor final class Coordinator: NSObject {
    var lastSelection: DurationChoice?
    var binding: Binding<DurationChoice>
    init(_ binding: Binding<DurationChoice>) { self.binding = binding }
    @objc func changed(_ sender: NSSegmentedControl) {
      let index = sender.selectedSegment
      guard DurationSegments.choices.indices.contains(index) else { return }
      binding.wrappedValue = DurationSegments.choices[index]
    }
  }

  final class Picker: NSSegmentedControl {
    private var emphasis = Array(repeating: CGFloat(-1), count: DurationChoice.allCases.count)

    private var fade: Task<Void, Never>?

    func highlightSelection(animated: Bool) {
      fade?.cancel()
      let start = emphasis
      let selected = selectedSegment
      func draw(_ progress: CGFloat) {
        for (i, choice) in DurationChoice.allCases.enumerated() {
          let target: CGFloat = i == selected ? 1 : 0
          let value = start[i] + (target - start[i]) * progress
          guard emphasis[i] != value else { continue }
          emphasis[i] = value
          let image = DurationSegments.labelImage(choice, emphasis: value)
          image.accessibilityDescription = toolTip(forSegment: i)
          setImage(image, forSegment: i)
        }
      }
      guard animated else { draw(1); return }
      fade = Task {
        let began = CACurrentMediaTime()
        while !Task.isCancelled {
          let t = min(1, (CACurrentMediaTime() - began) / 0.21)
          draw(t * t * (3 - 2 * t))
          if t == 1 { return }
          try? await Task.sleep(for: .milliseconds(16))
        }
      }
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator($selection) }

  func makeNSView(context: Context) -> Picker {
    let control = Picker(
      labels: Self.choices.map { $0 == .forever ? "∞" : $0.title },
      trackingMode: .selectOne, target: context.coordinator,
      action: #selector(Coordinator.changed(_:)))
    control.controlSize = .large
    control.font = .systemFont(ofSize: 13, weight: .medium)
    control.segmentDistribution = .fillEqually
    control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    control.setContentHuggingPriority(.defaultLow, for: .horizontal)
    if #available(macOS 26, *) { control.borderShape = .capsule }
    if #available(macOS 27, *) { control.role = .tabs }
    control.setAccessibilityLabel("Session duration")
    for (i, choice) in Self.choices.enumerated() {
      control.setWidth(choice == .half || choice == .twelve ? 43 : 32, forSegment: i)
      control.setLabel("", forSegment: i)
      let label = switch choice {
      case .forever: "Indefinitely"
      case .half: "30 minutes"
      case .hour: "1 hour"
      default: "\(choice.rawValue / 60) hours"
      }
      control.setToolTip(label, forSegment: i)
    }
    // Install the selected tab and its final labels before the picker
    // enters the window. Only later changes should animate.
    if let index = Self.choices.firstIndex(of: selection) {
      control.selectedSegment = index
      control.highlightSelection(animated: false)
      context.coordinator.lastSelection = selection
    }
    return control
  }

  private static func labelImage(_ choice: DurationChoice, emphasis: CGFloat) -> NSImage {
    let alpha = 0.74 + 0.26 * emphasis
    let medium = NSFont.Weight.medium.rawValue
    let weight = NSFont.Weight(rawValue: medium + emphasis * (NSFont.Weight.semibold.rawValue - medium))
    let title = choice.title
    let image = NSImage(size: NSSize(width: 32, height: 18), flipped: false) { rect in
      let color = NSColor.labelColor.withAlphaComponent(NSColor.labelColor.alphaComponent * alpha)
      if choice == .forever, let symbol = NSImage(systemSymbolName: "infinity", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 12, weight: weight)) {
        let size = symbol.size
        symbol.draw(at: NSPoint(x: round(rect.midX - size.width / 2), y: round(rect.midY - size.height / 2)),
          from: .zero, operation: .sourceOver, fraction: 1)
        color.setFill()
        rect.fill(using: .sourceIn)
      } else {
        let text = NSAttributedString(string: title, attributes: [
          .font: NSFont.systemFont(ofSize: 13, weight: weight), .foregroundColor: color])
        let size = text.size()
        text.draw(at: NSPoint(x: round(rect.midX - size.width / 2), y: round(rect.midY - size.height / 2)))
      }
      return true
    }
    image.cacheMode = .never
    return image
  }

  func updateNSView(_ control: Picker, context: Context) {
    context.coordinator.binding = $selection
    if let index = Self.choices.firstIndex(of: selection), control.selectedSegment != index {
      control.selectedSegment = index
    }
    if context.coordinator.lastSelection != selection {
      control.highlightSelection(animated: context.coordinator.lastSelection != nil && !reduceMotion)
      context.coordinator.lastSelection = selection
    }
  }
}
