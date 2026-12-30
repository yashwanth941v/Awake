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
      info = wanted ? "Couldn’t keep the screen on while idle." : "The screen may stay on while idle."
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
      if !ok { info = "Couldn’t turn off the screen. Lock your Mac before leaving it unattended." }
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
        stop()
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
    if !closedMode { return "Keep the lid open" }
    return verified ? "Closed-lid mode on" : "Keep lid open for now"
  }
  var subtitle: String {
    if let session {
      let end =
        session.end.map { "Until " + $0.formatted(date: .omitted, time: .shortened) }
        ?? "Indefinitely"
      guard session.origin == .plugged else { return end }
      return session.end == nil ? "While plugged in" : end + " or until unplugged"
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
  }
  func launch() {
    login = SMAppService.mainApp.status == .enabled
    dimmer.warning = { [weak self] message in
      self?.info = message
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
  func setLogin(_ on: Bool) {
    do {
      if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
      info = SMAppService.mainApp.status == .requiresApproval ? "Allow Awake in System Settings → Login Items & Extensions." : ""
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
    if session.stopReason(current, limit: cutoff, now: now) != nil {
      stop()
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
      fail("The helper didn’t respond. Keep the lid open and try again.")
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
      lockWarning = "Awake can’t lock the screen. Press Control–Command–Q to lock it."
      return
    }
    defer { dlclose(lib) }
    typealias ScreenLock = @convention(c) () -> Int32
    let result = unsafeBitCast(fn, to: ScreenLock.self)()
    if result != 0 { lockWarning = "Couldn’t lock the screen. Press Control–Command–Q to lock it." }
  }
  func start(_ origin: Session.Origin = .manual, requested: DurationChoice? = nil) {
    guard !active else { return }
    info = ""
    lockWarning = ""
    power = readPower()
    guard !power.low(cutoff) else {
      fail("Plug in your Mac to start a session.")
      return
    }
    if closedMode
      && !NSRunningApplication.runningApplications(withBundleIdentifier: "com.if.Amphetamine")
        .isEmpty
    {
      fail("Quit Amphetamine to use closed-lid mode.")
      return
    }
    var newID: IOPMAssertionID = 0
    guard
      IOPMAssertionCreateWithName(
        kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Awake · Agent session" as CFString, &newID)
        == kIOReturnSuccess
    else {
      fail("Couldn’t keep your Mac running while idle.")
      return
    }
    assertion = newID
    activity = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiatedAllowingIdleSystemSleep],
      reason: "Monitor Awake lid protection and battery cutoff")
    session = Session(
      origin == .plugged ? .forever : (requested ?? duration), origin: origin, now: Date())
    reconcileDisplay()
    refreshVisibility()
    if closedMode {
      if lock && lidClosed() == true { lockScreen() }
      renew()
    }
  }
  func stop() {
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
    refreshVisibility()
  }
  private func fail(_ reason: String) {
    info = reason
    stop()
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
          self.fail("Session ended. Awake lost contact with its helper. Keep the lid open.")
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
          self.fail("Keep the lid open. Run the Awake installer to reinstall the helper.")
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
        stop()
        action = "stopped"
      } else {
        action = "idle"
      }
    case .start(let d), .ensure(let d):
      if !closedMode {
        error = "Turn on “Run Mac with lid closed” in Awake first."
      } else if !active {
        start(requested: d)
        if active { action = "started" } else { error = info }
      } else if args.first == "start" {
        error = "A session is running. Use awake ensure <duration> to extend it."
      } else if session?.origin == .plugged {
        error = "Unplugging ends this automatic session. It can’t be extended with awake ensure."
      } else {
        let candidate = Session(d, origin: .manual, now: Date())
        if let end = session?.end, candidate.end == nil || candidate.end! > end {
          session = candidate
          action = "extended"
        } else {
          action = "unchanged"
        }
      }
    case nil: error = "Unknown command. Run awake --help."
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
