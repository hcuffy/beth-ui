import AppKit
import BethCore

struct WorkspaceInstalledApps: InstalledAppsProvider {
    func applicationURL(bundleIdentifier: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
    }

    func applicationExists(atPath path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return path.hasSuffix(".app") && FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
