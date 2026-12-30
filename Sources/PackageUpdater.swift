import AppKit
import Sparkle

// The GUI owns the update flow. The sleep daemon never receives paths, URLs or installers.
@MainActor final class PackageUpdater: NSObject, SPUUpdaterDelegate {
  private lazy var controller = SPUStandardUpdaterController(
    startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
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
      controller.startUpdater()
      started = true
    }
    guard !controller.updater.sessionInProgress else { return }
    model.updates.installError = nil
    model.updates.installing = true
    expectedVersion = version
    controller.checkForUpdates(nil)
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

  func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor check: SPUUpdateCheck, error: Error?) {
    model?.updates.finishInstallCheck(version: expectedVersion, failed: error != nil)
    expectedVersion = nil
  }
}
