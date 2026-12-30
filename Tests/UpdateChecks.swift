import Foundation

@main struct UpdateChecks {
  @MainActor static func main() async throws {
    func release(_ tag: String, draft: Bool = false, beta: Bool = false, asset: String? = nil) -> [String: Any] {
      let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
      return ["tag_name": tag, "draft": draft, "prerelease": beta,
        "assets": [["name": asset ?? "Awake-\(version)-arm64.pkg"]]]
    }
    func check(_ entries: [[String: Any]], _ expected: String?) throws {
      let data = try JSONSerialization.data(withJSONObject: entries)
      let result = try AwakeRelease.newer(data, than: "0.1.43")
      precondition(result == expected)
    }
    try check([], nil)
    try check([release("v0.1.42"), release("0.1.43"), release("1.0.0", draft: true),
      release("1.0.1", beta: true), release("v2.0.0-beta"), release("v0.1.44", asset: "other.pkg")], nil)
    try check([release("v0.1.100"), release("0.1.99")], "0.1.100")
    try check([release("v1.0.0")], "1.0.0")
    precondition((try? AwakeRelease.newer(Data("bad".utf8), than: "1.0.0")) == nil)
    let date = Date()
    let calendar = Calendar.current
    precondition(UpdateChecker.nextCheck(after: date, success: true) == calendar.date(byAdding: .month, value: 1, to: date))
    precondition(UpdateChecker.nextCheck(after: date, success: false) == calendar.date(byAdding: .day, value: 1, to: date))
    let name = "AwakeTests." + UUID().uuidString
    let prefs = UserDefaults(suiteName: name)!
    defer { prefs.removePersistentDomain(forName: name) }
    prefs.set("0.1.44", forKey: "availableVersion")
    let checker = UpdateChecker(prefs: prefs, installed: "0.1.43")
    precondition(checker.monthly && checker.available == "0.1.44")
    checker.monthly = false
    let upgraded = UpdateChecker(prefs: prefs, installed: "0.1.44")
    upgraded.schedule()
    precondition(!upgraded.monthly && !upgraded.checking && upgraded.available == nil)
    if CommandLine.arguments.contains("--live") {
      upgraded.check()
      while upgraded.checking { try await Task.sleep(for: .milliseconds(100)) }
      print("Live manual check:", upgraded.feedback ?? upgraded.available ?? "missing")
      precondition(upgraded.feedback == "No newer release" || upgraded.available != nil)
    }
    print("Update checks passed.")
  }
}
