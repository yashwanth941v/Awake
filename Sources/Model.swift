import AppKit
import IOKit.pwr_mgt
import Observation
import ServiceManagement

@MainActor @Observable final class AwakeModel {
  private let prefs = UserDefaults.standard
  private var link: NSXPCConnection?
  private var linkID = UUID()
  private var assertion: IOPMAssertionID = 0
  @ObservationIgnored private var activity: NSObjectProtocol?
  private var session: Session?
  private var lastAC: Bool?
  private var wasClosed = false
  private var request: UUID?
  private var sentAt = Date.distantPast
  private var confirmed = Date.distantPast
  private var timer: Timer?
  var visibility: ((Bool) -> Void)?
  var active: Bool { session != nil }
  var verified = false
  private let displayHold = DisplayHold()
  private let dimmer = PanelDimmer()
  private(set) var displayHeld = false
  var keepDisplay = false {
    didSet {
      prefs.set(keepDisplay, forKey: "keepDisplay")
      reconcileDisplay()
    }
  }
  var dimOnClose = false {
    didSet {
      prefs.set(dimOnClose, forKey: "dimOnClose")
      reconcileDisplay()
    }
  }
  private func reconcileDisplay() {
    let wanted = active && keepDisplay
    if !displayHold.update(wanted) {
      info = wanted ? "Couldn’t prevent display sleep." : "Couldn’t release the display assertion."
    }
    if displayHeld != displayHold.held { displayHeld = displayHold.held }
    dimmer.update(
      ScreenPolicy.shouldDim(
        enabled: dimOnClose, displayHeld: displayHeld && wanted,
        protected: closedMode && verified && sleepDisabled() == true, action: lidAction,
        closed: wasClosed))
  }
  var lidAction: LidAction = .nothing {
    didSet {
      prefs.set(lidAction.rawValue, forKey: "lidAction")
      reconcileDisplay()
      if lidAction != .lockScreen { lockWarning = "" }
    }
  }
  private var sleepOnClose: Bool { lidAction == .sleepDisplay }
  private var lock: Bool { lidAction == .lockScreen }
  var requestingDisplay = false
  var canSleepDisplay: Bool {
    DisplayPolicy.allowed(
      active: active, lidMode: closedMode, verified: verified, busy: requestingDisplay)
  }
  func sleepDisplay(automaticRequest: Bool = false) {
    guard canSleepDisplay else { return }
    requestingDisplay = true
    Task {
      defer { requestingDisplay = false }
      guard active && (!closedMode || verified) else { return }
      if automaticRequest && (!sleepOnClose || lidClosed() != true || !DisplaySleep.builtInOnly()) {
        return
      }
      let ok = await DisplaySleep.request()
      record(ok ? "Display sleep requested" : "Display sleep failed")
      if !ok { info = "macOS declined display sleep. Check the session status." }
    }
  }
  #if PREVIEW
    func previewActive() {
      session = Session(.forever, origin: .manual, now: Date())
      verified = true
    }
  #endif
  var helperReady = false
  var info = ""
  var lockWarning = ""
  var power = Power(ac: false, percent: nil)
  var history = [String]()
  var showDetails = false
  var login = false
  var manualReveal = false
  var duration: DurationChoice = .forever {
    didSet { prefs.set(duration.rawValue, forKey: "duration") }
  }
  var selectedDuration: DurationChoice {
    get { session?.duration ?? duration }
    set {
      guard newValue != selectedDuration else { return }
      duration = newValue
      guard let running = session else { return }
      session = running.retimed(to: newValue, now: Date())
      record("Duration changed · " + subtitle)
      tick(force: true)
    }
  }
  var closedMode = true { didSet { prefs.set(closedMode, forKey: "lid") } }
  var automatic = false {
    didSet {
      prefs.set(automatic, forKey: "auto")
      if automatic {
        lastAC = false
        tick()
      } else if session?.origin == .plugged {
        stop("Automatic start disabled")
      }
    }
  }
  var cutoff = 20 {
    didSet {
      prefs.set(cutoff, forKey: "limit")
      tick(force: true)
    }
  }
  var hide = false {
    didSet {
      prefs.set(hide, forKey: "hide")
      refreshVisibility()
    }
  }
  var title: String {
    if !active { return "Awake" }
    if !closedMode { return "Lid open only" }
    return verified ? "Lid protection on" : "Checking protection"
  }
  var subtitle: String {
    if let session {
      let end =
        session.end.map { "Until " + $0.formatted(date: .omitted, time: .shortened) }
        ?? "Indefinitely"
      guard session.origin == .plugged else { return end }
      return session.end == nil ? "While plugged in" : end + " or unplug"
    }
    return power.ac ? "Connected to power" : power.percent.map { "Battery · \($0)%" } ?? "Ready"
  }
  init() {
    prefs.register(defaults: ["lid": true, "limit": 20])
    lidAction = LidAction(stored: prefs.string(forKey: "lidAction"))
    duration = DurationChoice(rawValue: prefs.integer(forKey: "duration")) ?? .half
    closedMode = prefs.bool(forKey: "lid")
    keepDisplay = prefs.bool(forKey: "keepDisplay")
    dimOnClose = prefs.bool(forKey: "dimOnClose")
    automatic = prefs.bool(forKey: "auto")
    cutoff = min(90, max(5, prefs.integer(forKey: "limit")))
    hide = prefs.bool(forKey: "hide")
    history = prefs.stringArray(forKey: "history") ?? []
  }
  func launch() {
    login = SMAppService.mainApp.status == .enabled
    dimmer.warning = { [weak self] message in
      self?.info = message
      self?.record(message)
    }
    wasClosed = lidClosed() ?? false
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.tick() }
    }
    if let timer { RunLoop.main.add(timer, forMode: .common) }
    tick()
    refreshVisibility()
  }
  var shouldHideIcon: Bool {
    hide && !active && !manualReveal && info.isEmpty && lockWarning.isEmpty
  }
  func refreshVisibility() {
    visibility?(!shouldHideIcon)
  }
  func record(_ message: String) {
    history.insert(Date().formatted(date: .abbreviated, time: .standard) + " · " + message, at: 0)
    history = Array(history.prefix(20))
    prefs.set(history, forKey: "history")
  }
  func setLogin(_ on: Bool) {
    do {
      if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
      info = SMAppService.mainApp.status == .requiresApproval ? "Approve Awake in Login Items." : ""
    } catch { info = error.localizedDescription }
    login = SMAppService.mainApp.status == .enabled
  }
  func opened() {
    power = readPower()
    login = SMAppService.mainApp.status == .enabled
    if !active && closedMode { probe() }
  }
  func tick(force: Bool = false) {
    let now = Date()
    let current = readPower()
    if current != power { power = current }
    let plug = current.ac && lastAC != true
    lastAC = current.ac
    let closed = lidClosed() ?? wasClosed
    let justClosed = closed && !wasClosed
    wasClosed = closed
    if automatic && plug && !active { start(.plugged) }
    guard let session else { return }
    if let reason = session.stopReason(current, limit: cutoff, now: now) {
      stop(reason)
      return
    }
    reconcileDisplay()
    if justClosed && lock && closedMode { lockScreen() }
    if DisplayPolicy.onClose(
      enabled: sleepOnClose, justClosed: justClosed, lidMode: closedMode, verified: verified,
      eligible: DisplaySleep.builtInOnly())
    {
      sleepDisplay(automaticRequest: true)
    }
    guard closedMode else { return }
    if request != nil && now.timeIntervalSince(sentAt) > 9 {
      fail("Helper timed out. Check installation.")
    } else if request == nil && (force || justClosed || now.timeIntervalSince(confirmed) >= 10) {
      renew()
    }
  }
  private func lockScreen() {
    // Best effort only. Never change the user's authentication policy.
    guard
      let lib = dlopen(
        "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
      let fn = dlsym(lib, "SACLockScreenImmediate")
    else {
      lockWarning = "Lock unavailable. Lock manually before closing."
      record(lockWarning)
      return
    }
    defer { dlclose(lib) }
    typealias ScreenLock = @convention(c) () -> Int32
    let result = unsafeBitCast(fn, to: ScreenLock.self)()
    if result != 0 { lockWarning = "Lock request failed. Lock manually." }
    record(result == 0 ? "Screen lock requested" : lockWarning)
  }
  func start(_ origin: Session.Origin = .manual, requested: DurationChoice? = nil) {
    guard !active else { return }
    info = ""
    lockWarning = ""
    power = readPower()
    guard !power.low(cutoff) else {
      fail("Connect power to start at this battery level.")
      return
    }
    if closedMode
      && !NSRunningApplication.runningApplications(withBundleIdentifier: "com.if.Amphetamine")
        .isEmpty
    {
      fail("Quit Amphetamine before starting lid protection.")
      return
    }
    var newID: IOPMAssertionID = 0
    guard
      IOPMAssertionCreateWithName(
        kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Awake · Agent session" as CFString, &newID)
        == kIOReturnSuccess
    else {
      fail("macOS declined the idle sleep request.")
      return
    }
    assertion = newID
    activity = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiatedAllowingIdleSystemSleep],
      reason: "Monitor Awake lid protection and battery cutoff")
    session = Session(
      origin == .plugged ? .forever : (requested ?? duration), origin: origin, now: Date())
    reconcileDisplay()
    record("Started · " + subtitle)
    refreshVisibility()
    if closedMode {
      if lock && lidClosed() == true { lockScreen() }
      renew()
    }
  }
  func stop(_ reason: String = "Stopped") {
    let wasActive = active
    session = nil
    verified = false
    reconcileDisplay()
    request = nil
    if let activity {
      ProcessInfo.processInfo.endActivity(activity)
      self.activity = nil
    }
    if assertion != 0 {
      IOPMAssertionRelease(assertion)
      assertion = 0
    }
    // Disconnection releases this connection's lease, even on process exit.
    link?.invalidate()
    link = nil
    if wasActive { record(reason) }
    refreshVisibility()
  }
  private func fail(_ reason: String) {
    info = reason
    if !active { record(reason) }
    stop(reason)
  }
  private func connection() -> NSXPCConnection {
    if let link { return link }
    let c = NSXPCConnection(machServiceName: serviceName, options: .privileged)
    c.remoteObjectInterface = NSXPCInterface(with: GuardAPI.self)
    let token = UUID()
    linkID = token
    let lost: @Sendable () -> Void = { [weak self] in
      Task { @MainActor in
        guard let self, self.link != nil, self.linkID == token else { return }
        self.link = nil
        self.helperReady = false
        if self.active && self.closedMode {
          self.fail("Lost the helper connection. Check lid protection.")
        }
      }
    }
    c.interruptionHandler = lost
    c.invalidationHandler = lost
    c.resume()
    link = c
    return c
  }
  func probe() {
    let c = connection()
    let token = linkID
    let service =
      c.remoteObjectProxyWithErrorHandler { @Sendable [weak self] _ in
        Task { @MainActor in
          guard let self, let c = self.link, self.linkID == token else { return }
          self.helperReady = false
          if !self.active {
            self.link = nil
            c.invalidate()
          }
        }
      } as? GuardAPI
    service?.check { @Sendable [weak self] status in
      Task { @MainActor in
        guard let self, let c = self.link, self.linkID == token else { return }
        _ = c
        self.helperReady = status == "Ready"
        if !self.helperReady { self.info = status }
      }
    }
  }
  private func renew() {
    guard let session else { return }
    let id = UUID()
    request = id
    sentAt = Date()
    let service =
      connection().remoteObjectProxyWithErrorHandler { @Sendable [weak self] _ in
        Task { @MainActor in
          guard let self, self.request == id else { return }
          self.helperReady = false
          self.fail("Install the paired Awake package for closed-lid sessions.")
        }
      } as? GuardAPI
    let seconds = min(35, session.end?.timeIntervalSinceNow ?? 35)
    service?.hold(seconds, floor: cutoff) { @Sendable [weak self] result in
      Task { @MainActor in
        guard let self, self.request == id else { return }
        self.request = nil
        if !result.isEmpty {
          self.fail(result)
          return
        }
        self.confirmed = Date()
        if !self.verified { self.record("Lid protection confirmed by macOS") }
        self.verified = true
        self.helperReady = true
      }
    }
  }
}

extension AwakeModel {
  func control(_ args: [String]) -> Data {
    var action = "status"
    var error: String?
    switch ControlCommand(args) {
    case .status: break
    case .display(let enabled):
      keepDisplay = enabled
      action = "display"
      if active && displayHeld != enabled { error = info }
    case .dim(let enabled):
      dimOnClose = enabled
      action = "dim"

    case .stop:
      if active {
        stop("Stopped via CLI")
        action = "stopped"
      } else {
        action = "idle"
      }
    case .start(let d), .ensure(let d):
      if !closedMode {
        error = "Enable closed-lid sessions in Awake first."
      } else if !active {
        start(requested: d)
        if active { action = "started" } else { error = info }
      } else if args.first == "start" {
        error = "A session is active. Use ensure to extend it."
      } else if session?.origin == .plugged {
        error = "Existing session ends on unplug. Stop it before requesting a timer."
      } else {
        let candidate = Session(d, origin: .manual, now: Date())
        if let end = session?.end, candidate.end == nil || candidate.end! > end {
          session = candidate
          record("Extended via CLI · " + subtitle)
          action = "extended"
        } else {
          action = "unchanged"
        }
      }
    case nil: error = "Invalid command"
    }
    let disabled = sleepDisabled()
    let protected =
      active && closedMode && verified && disabled == true
      && Date().timeIntervalSince(confirmed) < 25
    var result: [String: Any] = [
      "ok": error == nil, "action": action, "active": active, "protected": protected,
      "closedMode": closedMode, "batteryCutoff": cutoff, "lidClosed": lidClosed() as Any,
      "sleepDisabled": disabled as Any, "lidAction": lidAction.rawValue, "lockOnClose": lock,
      "displaySleepOnClose": sleepOnClose,
      "keepDisplayAwake": keepDisplay, "displayAssertion": displayHeld, "dimOnClose": dimOnClose,
    ]
    if let session {
      result["endsAt"] = session.end.map { ISO8601DateFormatter().string(from: $0) } as Any
      result["origin"] = session.origin == .plugged ? "plugged" : "manual"
    }
    if let error { result["error"] = error } else if !info.isEmpty { result["message"] = info }
    return (try? JSONSerialization.data(withJSONObject: result)) ?? Data("{}".utf8)
  }
}
