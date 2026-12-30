import ServiceManagement
import SwiftUI

struct Panel: View {
  @Bindable var model: AwakeModel
  @State private var history = false
  private var accent: Color { Color(red: 0.98, green: 0.60, blue: 0.12) }
  private func setting(_ text: String, _ symbol: String?, _ binding: Binding<Bool>) -> some View {
    HStack(spacing: 9) {
      if let symbol { Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 19) }
      Text(text)
      Spacer(minLength: 2)
      Toggle(text, isOn: binding).labelsHidden().accessibilityLabel(text)
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 11) {
        Image(systemName: model.active ? "sun.max.fill" : "sun.horizon.fill")
          .font(.system(size: 24, weight: .medium))
          .foregroundStyle(accent)
          .frame(width: 38, height: 38)
          .background(accent.opacity(0.13), in: Circle())
        VStack(alignment: .leading, spacing: 2) {
          Text(model.title).font(.system(size: 15, weight: .semibold))
          Text(model.subtitle).font(.callout).foregroundStyle(.secondary)
        }
        Spacer()
        Button(model.active ? "Stop" : "Start") {
          if model.active { model.stop() } else { model.start() }
        }.buttonStyle(.borderedProminent)
          .tint(model.active ? .red : .accentColor)
          .controlSize(.large)
          .disabled(!model.active && model.closedMode && !model.helperReady)
      }.padding(15)
      Divider()
      if !model.active {
        HStack(spacing: 3) {
          ForEach(DurationChoice.allCases, id: \.rawValue) { choice in
            Button {
              model.duration = choice
            } label: {
              Group {
                if choice == .forever {
                  Image(systemName: "infinity")
                } else {
                  Text(choice.title).monospacedDigit()
                }
              }
              .font(.system(size: 12, weight: .medium))
              .frame(maxWidth: .infinity, minHeight: 26)
              .background(
                model.duration == choice ? Color.primary.opacity(0.12) : .clear, in: Capsule()
              )
              .contentShape(Rectangle())
            }.buttonStyle(.plain)
              .accessibilityLabel(choice.title)
              .accessibilityAddTraits(choice == model.duration ? .isSelected : [])
              .help(choice.title)
          }
        }.padding(3).background(.quaternary.opacity(0.6), in: Capsule())
          .padding(.horizontal, 14).padding(.top, 12)
      }
      VStack(spacing: 12) {
        setting("Keep running with lid closed", "laptopcomputer", $model.closedMode).disabled(
          model.active
        ).onChange(of: model.closedMode) { _, on in if on { model.probe() } }
        setting("Keep display awake", "display", $model.keepDisplay)
        if model.keepDisplay {
          Text("Prevents idle display sleep. Your Mac may stay unlocked while unattended.")
            .font(.callout).foregroundStyle(.secondary).frame(
              maxWidth: .infinity, alignment: .leading
            ).fixedSize(horizontal: false, vertical: true)
        }
        if model.closedMode {
          VStack(alignment: .leading, spacing: 5) {
            HStack {
              Text("On lid close")
              Spacer()
              Picker("On lid close", selection: $model.lidAction) {
                ForEach(LidAction.allCases, id: \.self) { action in
                  Text(action.title).tag(action)
                }
              }.labelsHidden().fixedSize()
            }
            Text(model.lidAction.detail)
              .font(.callout).foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
          }
          if model.keepDisplay && model.lidAction == .nothing {
            setting("Dim to zero on lid close", "sun.min", $model.dimOnClose)
            if model.dimOnClose {
              Text(
                "Experimental. Restores brightness on open. Use the brightness keys if the screen stays dark."
              )
              .font(.callout).foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
            }
          }
          if !model.helperReady && !model.active {
            HStack(alignment: .firstTextBaseline) {
              Text("Closed-lid sessions need the paired Awake installer.").foregroundStyle(
                .secondary)
              Spacer()
              Button("Check") { model.probe() }
            }.font(.callout)
          }
        }
        if model.active {
          Button {
            model.sleepDisplay()
          } label: {
            Label("Sleep Display Now", systemImage: "display").frame(maxWidth: .infinity)
          }.controlSize(.large).disabled(!model.canSleepDisplay)
            .help("Sleep all displays. macOS may also lock your screen.")
            .accessibilityHint("Affects all displays. macOS may also lock your screen.")
        }
        if !model.info.isEmpty || !model.lockWarning.isEmpty {
          Text(model.info.isEmpty ? model.lockWarning : model.info)
            .font(.callout).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
        }
      }.padding(16)
      Divider()
      if model.showDetails {
        VStack(spacing: 11) {
          setting(
            "Launch at login", nil, Binding(get: { model.login }, set: { model.setLogin($0) }))
          setting("Start when plugged in", nil, $model.automatic)
          HStack {
            Text("Stop on battery at")
            Spacer()
            Picker("Stop on battery at", selection: $model.cutoff) {
              ForEach(Array(stride(from: 5, through: 90, by: 5)), id: \.self) { n in
                Text("\(n)%").tag(n)
              }
            }.labelsHidden().frame(width: 78)
          }
          setting("Hide icon when inactive", nil, $model.hide)
          if model.hide {
            Text("Open Awake again to bring the icon back.").foregroundStyle(.secondary).font(
              .callout)
          }
          if model.automatic {
            Text("Automatic sessions end when unplugged. Manual sessions keep their timer.").font(
              .callout
            ).foregroundStyle(.secondary)
          }
          Button("Login Items & Extensions…") { SMAppService.openSystemSettingsLoginItems() }
            .buttonStyle(.link).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(16)
        Divider()
      }
      if history {
        VStack(alignment: .leading, spacing: 6) {
          if model.history.isEmpty { Text("No sessions yet") }
          ForEach(Array(model.history.prefix(4).enumerated()), id: \.offset) { _, entry in
            Text(entry)
          }
        }.font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
          .padding(14)
        Divider()
      }
      HStack(spacing: 12) {
        Button {
          model.showDetails.toggle()
          history = false
        } label: {
          Label("Settings", systemImage: model.showDetails ? "chevron.up" : "gearshape")
        }
        Spacer()
        Button {
          history.toggle()
          model.showDetails = false
        } label: {
          Image(systemName: "clock.arrow.circlepath").frame(width: 24, height: 22)
        }
        .help("Recent activity").accessibilityLabel("Recent activity")
        Button("Quit Awake") { NSApp.terminate(nil) }.keyboardShortcut("q")
      }.buttonStyle(.plain).foregroundStyle(.secondary).padding(.horizontal, 16).padding(
        .vertical, 10)
    }.toggleStyle(.switch).controlSize(.small).font(.body)
      .frame(width: 336).fixedSize(horizontal: false, vertical: true)
  }
}
