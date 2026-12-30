import AppKit
import Sparkle

// Sparkle reuses the progress window after authorization. Restore focus once
// at the actionable step, unless the user had already left during download.
@MainActor final class UpdateUserDriver: SPUStandardUserDriver {
  var restoreFocus = false

  override func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
    super.showReady(toInstallAndRelaunch: reply)
    if restoreFocus {
      restoreFocus = false
      showUpdateInFocus()
    }
  }
}

// The GUI owns the update flow. The sleep daemon never receives paths, URLs or installers.
@MainActor final class PackageUpdater: NSObject, SPUUpdaterDelegate {
  private let driver = UpdateUserDriver(hostBundle: .main, delegate: nil)
  private lazy var updater = SPUUpdater(
    hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: self)
  private var started = false
  private var expectedVersion: String?
  private weak var model: AwakeModel?

  func begin(version: String, model: AwakeModel) {
    guard !model.active, lidClosed() == false else {
      model.updates.installError = "Open the lid and stop the session before updating."
      return
    }
    self.model = model
    if !started {
      do { try updater.start() } catch {
        model.updates.installError = "Couldn’t start the updater. Reopen Awake and try again."
        return
      }
      started = true
    }
    if updater.sessionInProgress {
      driver.showUpdateInFocus()
      return
    }
    model.updates.installError = nil
    model.updates.installing = true
    expectedVersion = version
    updater.checkForUpdates()
  }

  func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem,
               updateCheck: SPUUpdateCheck) throws {
    guard let expectedVersion, item.displayVersionString == expectedVersion,
      item.installationType == "package", item.fileURL == AwakeRelease.packageURL(expectedVersion),
      model?.active == false, lidClosed() == false else {
      throw NSError(domain: "com.yashwanth.awake.update", code: 1, userInfo: [
        NSLocalizedDescriptionKey: "Couldn’t confirm the update. Keep the lid open and check again."
      ])
    }
  }

  func updater(_ updater: SPUUpdater, willExtractUpdate item: SUAppcastItem) {
    driver.restoreFocus = NSApp.isActive && expectedVersion == item.displayVersionString
  }

  func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor check: SPUUpdateCheck, error: Error?) {
    model?.updates.finishInstallCheck(version: expectedVersion, failed: error != nil)
    driver.restoreFocus = false
    expectedVersion = nil
  }
}
