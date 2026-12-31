import AppKit
import IOKit.pwr_mgt
import Observation
import ServiceManagement

@MainActor @Observable final class AwakeModel {
  let updates = UpdateChecker()
  @ObservationIgnored lazy var installer = PackageUpdater()
  private let prefs = UserDefaults.standard
  private var link: NSXPCConnection?
  private var linkID = UUID()
  private var assertion: IOPMAssertionID = 0
  @ObservationIgnored private var activity: NSObjectProtocol?
  private var session: Session?
  private var startedBy = "menu"
  private var lastStopReason: String?
  private(set) var thermal = ThermalPressure(ProcessInfo.processInfo.thermalState)
  private var amphetamineRunning: Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: "com.if.Amphetamine").isEmpty
  }
  private var lastAC: Bool?
  private var wasClosed = false
  private var request: UUID?
  private var timing = LeaseTiming()
  private var uptime: TimeInterval { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }
  private var pendingSleep = PendingDisplaySleep()
  private var timer: Timer?
  @ObservationIgnored var controlStartFailed: (() -> Void)?
  private var awaitingControlStart = false
  private var launchAutoStart = false
  var visibility: ((Bool) -> Void)?
  var active: Bool { session != nil }
  var verified = false {
    didSet { if verified && !oldValue { clearStartupFeedback() } }
  }
  @ObservationIgnored private var startupTask: Task<Void, Never>?
  private(set) var showingStartup = false

  // Delay only the visual feedback. Verification and Stop stay immediate.
  private func scheduleStartupFeedback() {
    clearStartupFeedback()
    guard closedMode && !verified else { return }
    startupTask = Task { [weak self] in
      do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
      guard !Task.isCancelled, let self, self.active, !self.verified else { return }
      self.showingStartup = true
    }
  }
  private func clearStartupFeedback() {
    startupTask?.cancel()
    startupTask = nil
    showingStartup = false
  }
  private let dimmer = PanelDimmer()
  private var dimStatus = "idle"
  private let displayHold = DisplayHold()
  private(set) var displayHeld = false
  var keepDisplay = false {
    didSet {
      prefs.set(keepDisplay, forKey: "keepDisplay")
      pendingSleep.update(closed: wasClosed, enabled: sleepOnClose)
      reconcileDisplay()
    }
  }
  private var wantsDisplay: Bool {
    DisplayPolicy.hold(active: active, lidMode: closedMode, keep: keepDisplay, closed: wasClosed)
  }
  private func reconcileDisplay() {
    let wanted = wantsDisplay
    if !wanted {
      dimmer.cancel()
      if dimStatus == "pending" || dimStatus == "fading" { dimStatus = "cancelled" }
    }
    if !displayHold.update(wanted) {
      info = wanted ? "Couldn’t keep the screen on while idle." : "The screen may stay on while idle."
    }
    if displayHeld != displayHold.held { displayHeld = displayHold.held }
  }
  private func dimIfReady() {
    guard dimStatus == "pending", wantsDisplay, displayHeld, verified else { return }
    guard lidClosed() == true, sleepDisabled() == true, DisplaySleep.builtInOnly() else {
      dimStatus = "skipped"
      return
    }
    dimStatus = "fading"
    dimmer.start { [weak self] code in
      guard let self else { return }
      self.dimStatus = code == 0 ? "confirmed" : (code == 3 ? "cancelled" : "unconfirmed")
      if code != 0 && code != 3 { self.info = "Couldn’t confirm zero brightness." }
    }
  }
  private var sleepOnClose: Bool { closedMode && !keepDisplay }
  private(set) var requestingDisplay = false
  private func sleepDisplayOnLidClose() {
    guard pendingSleep.consume(verified: verified), !requestingDisplay else { return }
    requestingDisplay = true
    Task {
      defer { requestingDisplay = false }
      guard active, sleepOnClose, verified, !displayHeld, lidClosed() == true,
        DisplaySleep.builtInOnly()
      else { return }
      let ok = await DisplaySleep.request()
      if !ok { info = "Couldn’t turn off the screen. Lock your Mac before leaving it unattended." }
    }
  }
  #if PREVIEW
    func previewActive(pending: Bool = false) {
      session = Session(.forever, origin: .manual, now: Date())
      if pending { scheduleStartupFeedback() } else { verified = true }
    }
  #endif
  var helperReady = false
  var info = ""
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
        stop(reason: "Automatic start turned off")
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
  var needsPower: Bool { power.low(cutoff) }
  var title: String {
    if !active { return "Awake" }
    if !closedMode { return "Keep the lid open" }
    if verified { return "Closed-lid mode on" }
    return showingStartup ? "Keep lid open" : "Awake"
  }
  var subtitle: String {
    if let session, !closedMode || verified || showingStartup {
      let end =
        session.end.map { "Until " + $0.formatted(date: .omitted, time: .shortened) }
        ?? "Indefinitely"
      if session.origin == .manual && session.end == nil && !power.ac {
        return "Stops at \(cutoff)%"
      }
      guard session.origin == .plugged else { return end }
      return session.end == nil ? "While plugged in" : end + " or until unplugged"
    }
    if needsPower { return "Plug in to start a session" }
    return power.ac ? "Connected to power" : power.percent.map { "Battery · \($0)%" } ?? "Ready"
  }
  init() {
    prefs.register(defaults: ["lid": true, "limit": 20])
    duration = DurationChoice(rawValue: prefs.integer(forKey: "duration")) ?? .half
    closedMode = prefs.bool(forKey: "lid")
    let legacyAction = prefs.string(forKey: "lidAction")
    keepDisplay = DisplayPolicy.initialDisplay(
      saved: prefs.bool(forKey: "keepDisplay"), legacyAction: legacyAction)
    if legacyAction != nil {
      prefs.set(keepDisplay, forKey: "keepDisplay")
      prefs.removeObject(forKey: "lidAction")
    }
    automatic = prefs.bool(forKey: "auto")
    cutoff = Power.cutoff(for: prefs.integer(forKey: "limit"))
    hide = prefs.bool(forKey: "hide")
  }
  func launch() {
    login = SMAppService.mainApp.status == .enabled
    wasClosed = lidClosed() ?? false
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.tick() }
    }
    if let timer { RunLoop.main.add(timer, forMode: .common) }
    tick()
    // An intent can arrive after the first power check on cold launch.
    if session?.origin == .plugged {
      launchAutoStart = true
      Task { [weak self] in
        try? await Task.sleep(for: .seconds(3))
        self?.launchAutoStart = false
      }
    }
    refreshVisibility()
  }
  var shouldHideIcon: Bool {
    hide && !active && !manualReveal && info.isEmpty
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
    let pressure = ThermalPressure(ProcessInfo.processInfo.thermalState)
    if pressure != thermal { thermal = pressure }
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
      stop(reason: reason)
      return
    }
    reconcileDisplay()
    if justClosed && wantsDisplay { dimStatus = "pending" }
    dimIfReady()
    pendingSleep.update(closed: closed, enabled: sleepOnClose, justClosed: justClosed)
    sleepDisplayOnLidClose()
    guard closedMode else { return }
    if force { timing.changed() }
    if request != nil && timing.overdue(at: uptime) {
      fail("The helper didn’t respond. Keep the lid open and try again.")
    } else if request == nil && (justClosed || timing.due(at: uptime)) {
      renew()
    }
  }
  func setControlSession(_ enabled: Bool) {
    defer { launchAutoStart = false }
    guard enabled else {
      if active { stop() }
      return
    }
    if launchAutoStart, session?.origin == .plugged, session?.end == nil {
      session = Session(.forever, origin: .manual, now: Date())
      startedBy = "menu"
    } else if !active {
      start(requested: .forever)
      if active { startedBy = "menu" }
    } else {
      return // Never replace an existing timer on repeated On requests.
    }
    if !active { controlStartFailed?() }
    awaitingControlStart = active && closedMode && !verified
  }
  func start(_ origin: Session.Origin = .manual, requested: DurationChoice? = nil) {
    guard !active else { return }
    guard !updates.installing else {
      info = "Finish or cancel the update before starting a session."
      return
    }
    info = ""
    dimStatus = "idle"
    power = readPower()
    guard !needsPower else { return }
    if closedMode && amphetamineRunning {
      fail(LidReadiness.guidance("AMPHETAMINE_RUNNING"))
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
    startedBy = origin == .plugged ? "automatic" : (requested == nil ? "menu" : "cli")
    session = Session(
      origin == .plugged ? .forever : (requested ?? duration), origin: origin, now: Date())
    reconcileDisplay()
    refreshVisibility()
    if closedMode {
      scheduleStartupFeedback()
      renew()
    }
  }
  func stop(reason: String = "Stopped") {
    awaitingControlStart = false
    launchAutoStart = false
    if active { lastStopReason = reason }
    clearStartupFeedback()
    session = nil
    timing = LeaseTiming()
    pendingSleep = PendingDisplaySleep()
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
    let reveal = awaitingControlStart
    info = reason
    stop(reason: reason)
    if reveal { controlStartFailed?() }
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
    timing.sent(at: uptime)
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
        self.timing.confirmed(at: self.uptime, seconds: seconds)
        if self.timing.refreshQueued {
          self.renew()
          return
        }
        self.awaitingControlStart = false
        self.verified = true
        self.dimIfReady()
        self.sleepDisplayOnLidClose()
        self.helperReady = true
      }
    }
  }
}

extension AwakeModel {
  private var agentConfig: [String: Any] {
    var values: [String: Any] = [:]
    for key in AgentSetting.allCases {
      switch key {
      case .closedMode: values[key.rawValue] = closedMode
      case .display: values[key.rawValue] = keepDisplay
      case .cutoff: values[key.rawValue] = cutoff
      case .automatic: values[key.rawValue] = automatic
      case .login: values[key.rawValue] = SMAppService.mainApp.status == .enabled
      case .hide: values[key.rawValue] = hide
      case .updates: values[key.rawValue] = updates.monthly
      }
    }
    return values
  }

  private func configure(_ key: AgentSetting, value: String) -> String? {
    let enabled = value == "on"
    switch key {
    case .closedMode:
      guard enabled != closedMode else { return nil }
      guard !active else { return "Change closed-lid mode only when idle." }
      closedMode = enabled
    case .display:
      guard !requestingDisplay else { return "Wait for the current display action to finish." }
      keepDisplay = enabled
      if displayHeld != wantsDisplay { return info }
    case .cutoff:
      guard let limit = Int(value), Power.cutoffs.contains(limit) else { return "Invalid cutoff." }
      if limit != cutoff {
        guard !active || !readPower().low(limit) else {
          return "That cutoff would stop the shared session. Stop it first with permission."
        }
        cutoff = limit
      }
    case .automatic:
      if automatic != enabled {
        guard !enabled || !updates.installing else { return "Finish the update first." }
        guard enabled || session?.origin != .plugged else {
          return "Disabling automatic start would stop this session. Stop it first with permission."
        }
        automatic = enabled
        if enabled && power.ac && !active {
          return "Automatic start was saved, but the session didn’t start. " + info
        }
      }
    case .login:
      let state = SMAppService.mainApp.status
      if enabled && state == .requiresApproval {
        return "Allow Awake in System Settings → Login Items & Extensions."
      }
      if (enabled && state != .enabled) || (!enabled && state != .notRegistered) {
        setLogin(enabled)
        if !info.isEmpty { return info }
        if login != enabled { return "macOS didn’t confirm the login item change." }
      }
    case .hide: hide = enabled
    case .updates:
      if updates.monthly != enabled { updates.monthly = enabled }
    }
    return nil
  }

  func control(_ args: [String]) -> Data {
    var action = "status"
    var error: String?
    let command = ControlCommand(args)
    switch command {
    case .status: break
    case .config: action = "config"
    case .set(let key, let value):
      action = "configure"
      error = configure(key, value: value)
    case .display(let enabled):
      action = "display"
      error = configure(.display, value: enabled ? "on" : "off")
    case .updateCheck:
      action = "update-check"
      if updates.installing { error = "An update is already in progress." }
      else { updates.check() }
    case .duration(let choice):
      guard let running = session else { error = "No active session. Use awake start."; break }
      let now = Date()
      if let reason = running.stopReason(readPower(), limit: cutoff, now: now) {
        stop(reason: reason)
        error = reason
        break
      }
      session = running.retimed(to: choice, now: now)
      duration = choice
      tick(force: true)
      action = "retimed"
      if !active { error = lastStopReason ?? "Session ended." }
    case .startOpen(let choice):
      guard !active else { error = "A session is already running."; break }
      guard !closedMode, lidClosed() == false else {
        error = "Open the lid and run awake config set closed-mode off first."
        break
      }
      start(requested: choice)
      if active { action = "started" } else { error = needsPower ? "Plug in to start a session." : info }
    case .stop:
      if active {
        stop()
        action = "stopped"
      } else {
        action = "idle"
      }
    case .start(let d), .ensure(let d):
      if !closedMode {
        error = LidReadiness.guidance("LID_MODE_OFF")
      } else if !active {
        start(requested: d)
        if active { action = "started" } else { error = needsPower ? "Plug in to start a session." : info }
      } else if args.first == "start" {
        error = "A session is running. Use awake ensure <duration> to extend it."
      } else if session?.origin == .plugged {
        error = "Unplugging ends this automatic session. It can’t be extended with awake ensure."
      } else {
        let candidate = Session(d, origin: .manual, now: Date())
        if let end = session?.end, candidate.end == nil || candidate.end! > end {
          session = candidate
          tick(force: true)
          action = "extended"
        } else {
          action = "unchanged"
        }
      }
    case nil: error = "Unknown command. Run awake --help."
    }
    let disabled = sleepDisabled()
    let currentPower = readPower()
    let closed = lidClosed()
    let now = uptime
    let pressure = ThermalPressure(ProcessInfo.processInfo.thermalState)
    let conflict = amphetamineRunning
    let leaseCurrent = verified && timing.current(at: now)
    let protected = active && closedMode && leaseCurrent && disabled == true
    let blockers = LidReadiness.blockers(session: session, closedMode: closedMode,
      leaseCurrent: leaseCurrent, disabled: disabled, closed: closed, power: currentPower,
      cutoff: cutoff, now: Date(), amphetamineRunning: conflict, thermal: pressure)
    var result: [String: Any] = [
      "ok": error == nil, "action": action, "active": active, "protected": protected,
      "closedMode": closedMode, "batteryCutoff": cutoff, "lidClosed": closed as Any,
      "readyToCloseLid": blockers.isEmpty, "blockers": blockers,
      "nextSteps": blockers.map(LidReadiness.guidance),
      "thermalState": pressure.rawValue, "amphetamineRunning": conflict,
      "helperConfirmationAgeSeconds": timing.confirmationAge(at: now).map { Int($0) } as Any,
      "externalPower": currentPower.ac, "batteryPercent": currentPower.percent as Any,
      "sleepDisabled": disabled as Any,
      "lidAction": sleepOnClose ? "sleepDisplay" : "nothing", "lockOnClose": false,
      "displaySleepOnClose": sleepOnClose,
      "keepDisplayAwake": keepDisplay, "displayAssertion": displayHeld,
      "dimOnClose": closedMode && keepDisplay, "lastDimStatus": dimStatus,
    ]
    switch command {
    case .config, .set, .display:
      result["config"] = agentConfig
      result["loginApprovalRequired"] = SMAppService.mainApp.status == .requiresApproval
    default: break
    }
    result["checkingForUpdates"] = updates.checking
    result["lastUpdateCheckSucceeded"] = updates.lastCheckSucceeded as Any
    result["availableVersion"] = updates.available as Any
    result["installedVersion"] = updates.installed
    if let session {
      result["startedBy"] = startedBy
      result["stopConditions"] = session.stopConditions
      result["endsAt"] = session.end.map { ISO8601DateFormatter().string(from: $0) } as Any
      result["origin"] = session.origin == .plugged ? "plugged" : "manual"
    }
    if !active, let lastStopReason { result["lastStopReason"] = lastStopReason }
    if let error { result["error"] = error } else if !info.isEmpty { result["message"] = info }
    return (try? JSONSerialization.data(withJSONObject: result)) ?? Data("{}".utf8)
  }
}
