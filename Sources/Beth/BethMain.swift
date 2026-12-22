import AppKit
import BethCore
import SwiftUI

@main
enum BethMain {
    @MainActor
    static func main() {
        if let domain = Bundle.main.bundleIdentifier {
            startSafely(domain: domain)
        }
        BethApp.main()
    }

    @MainActor
    private static func startSafely(domain: String) {
        let marker = RunMarker()
        let isOnlyCopy = NSRunningApplication.runningApplications(withBundleIdentifier: domain).count < 2
        let isRequested = SettingsReset.isRequested(
            arguments: CommandLine.arguments, isOptionHeld: NSEvent.modifierFlags.contains(.option))
        let choice = marker.isPresent && isOnlyCopy && !isRequested ? SafeStartAlert.ask() : .keepSettings
        if isRequested || choice == .resetSettings {
            do {
                try SettingsReset(domain: domain).run()
            } catch {
                SafeStartAlert.reportFailedReset()
            }
        }
        if choice == .pauseBackgroundChecks { BackgroundChecksGate.shared.pause() }
        marker.start()
    }
}
