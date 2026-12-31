import SwiftUI
import WidgetKit

struct AwakeValue: ControlValueProvider {
  var previewValue: Bool { false }
  func currentValue() async throws -> Bool { try SessionLock.active() }
}

@main
struct AwakeControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: awakeControlKind, provider: AwakeValue()) { active in
      ControlWidgetToggle("Awake", isOn: active, action: SetAwakeSession()) { on in
        Label {
          Text(on ? "On" : "Off")
        } icon: {
          Image(on ? "AwakeLaptopActive" : "AwakeLaptopIdle")
            .fontWeight(on ? .regular : .light)
            .symbolEffectsRemoved()
            .contentTransition(.opacity)
        }
      }
    }
    .displayName("Awake")
    .description("Start an indefinite session or stop the current session.")
  }
}
