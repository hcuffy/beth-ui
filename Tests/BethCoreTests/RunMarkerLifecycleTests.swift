import Foundation
import Testing

@testable import BethCore

struct RunMarkerLifecycleTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    private var marker: RunMarker {
        RunMarker(paths: BethSupportPaths(directory: directory.path))
    }

    @Test func staysAfterAStartThatNeverFinished() {
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(!marker.isPresent)

        marker.start()

        #expect(marker.isPresent)
    }

    @Test func isRemovedByACleanFinish() {
        defer { try? FileManager.default.removeItem(at: directory) }
        marker.start()

        marker.finish()

        #expect(!marker.isPresent)
    }
}
