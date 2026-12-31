import Foundation
import Observation

struct AwakeRelease: Decodable {
  let tag_name: String
  let prerelease: Bool
  let draft: Bool
  let assets: [Asset]
  struct Asset: Decodable { let name: String }

  static func components(_ tag: String) -> [Int]? {
    let text = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    let numbers = text.split(separator: ".", omittingEmptySubsequences: false).compactMap { Int($0) }
    guard numbers.count == 3, numbers.allSatisfy({ $0 >= 0 }),
      numbers.map(String.init).joined(separator: ".") == text else { return nil }
    return numbers
  }

  static func packageURL(_ version: String) -> URL? {
    guard components(version) != nil, !version.hasPrefix("v") else { return nil }
    return URL(string: "https://github.com/yashwanth941v/awake/releases/download/v\(version)/Awake-\(version)-arm64.pkg")
  }

  static func newer(_ data: Data, than installed: String) throws -> String? {
    guard let current = components(installed) else { throw URLError(.cannotParseResponse) }
    let releases = try JSONDecoder().decode([AwakeRelease].self, from: data)
    var best = current
    for release in releases where !release.draft && !release.prerelease {
      guard let version = components(release.tag_name), best.lexicographicallyPrecedes(version) else { continue }
      let name = "Awake-" + version.map(String.init).joined(separator: ".") + "-arm64.pkg"
      let files = Set(release.assets.map(\.name))
      if release.tag_name.hasPrefix("v"), files.contains(name), files.contains("appcast.xml") {
        best = version
      }
    }
    return best == current ? nil : best.map(String.init).joined(separator: ".")
  }

  static func fetch(installed: String) async throws -> String? {
    let url = URL(string: "https://api.github.com/repos/yashwanth941v/awake/releases?per_page=30")!
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    var request = URLRequest(url: url, timeoutInterval: 15)
    request.setValue("Awake", forHTTPHeaderField: "User-Agent")
    let (data, response) = try await session.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    return try newer(data, than: installed)
  }
}

@MainActor @Observable final class UpdateChecker {
  var installing = false
  var installError: String?
  private let prefs: UserDefaults
  let installed: String
  var monthly: Bool {
    didSet {
      prefs.set(monthly, forKey: "checkMonthly")
      schedule()
    }
  }
  private(set) var available: String?
  private(set) var checking = false
  private(set) var lastCheckSucceeded: Bool?
  private(set) var feedback: String?
  @ObservationIgnored private var feedbackTask: Task<Void, Never>?
  private var manual = false
  @ObservationIgnored private var timer: Timer?

  init(prefs: UserDefaults = .standard,
       installed: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0") {
    self.prefs = prefs
    self.installed = installed
    monthly = prefs.object(forKey: "checkMonthly") as? Bool ?? true
    if let cached = prefs.string(forKey: "availableVersion"),
       let candidate = AwakeRelease.components(cached), let current = AwakeRelease.components(installed),
       current.lexicographicallyPrecedes(candidate) { available = cached }
  }

  static func nextCheck(after date: Date, success: Bool) -> Date {
    Calendar.current.date(byAdding: success ? .month : .day, value: 1, to: date)!
  }

  func schedule() {
    timer?.invalidate()
    guard monthly else { return }
    let now = Date()
    let due = prefs.object(forKey: "nextUpdateCheck") as? Date ?? now
    if due <= now { check(manual: false); return }
    let wake = Timer(fire: due, interval: 0, repeats: false) { [weak self] _ in
      Task { @MainActor in self?.schedule() }
    }
    wake.tolerance = 300
    timer = wake
    RunLoop.main.add(wake, forMode: .default)
  }

  func finishInstallCheck(version: String?, failed: Bool) {
    installing = false
    // An obsolete offer must not permanently hide the manual check button.
    guard failed, let version, available == version else { return }
    available = nil
    prefs.removeObject(forKey: "availableVersion")
  }

  func check(manual: Bool = true) {
    if manual { installError = nil }
    if manual && !self.manual {
      self.manual = true
      feedbackTask?.cancel()
      feedbackTask = Task { [weak self] in
        do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
        self?.feedback = "Checking…"
      }
    }
    guard !checking else { return }
    checking = true
    Task { [self] in
      var success = false
      do {
        available = try await AwakeRelease.fetch(installed: installed)
        prefs.set(available, forKey: "availableVersion")
        success = true
      } catch { success = false }
      if self.manual {
        feedbackTask?.cancel()
        feedback = success ? (available == nil ? "You’re up to date" : nil) : "Check failed. Try again."
        if feedback != nil {
          feedbackTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            self?.feedback = nil
          }
        }
      }
      prefs.set(Self.nextCheck(after: Date(), success: success), forKey: "nextUpdateCheck")
      lastCheckSucceeded = success
      self.manual = false
      checking = false
      schedule()
    }
  }
}
