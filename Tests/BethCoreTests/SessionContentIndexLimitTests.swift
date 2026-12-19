import Foundation
import Testing

@testable import BethCore

struct SessionContentIndexLimitTests {
    private func snapshots(count: Int, directory: String) -> [SessionSnapshot] {
        (0..<count).map { number in
            SessionSearchFixtures.snapshot(
                id: "00000000-0000-0000-0000-\(String(format: "%012d", number))", lines: SessionSearchFixtures.conversation,
                directory: directory)
        }
    }

    @Test func memoryLimitEvictsLeastRecentlyUsedFiles() async {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let all = snapshots(count: 4, directory: directory)
        let unlimited = SessionContentIndex()
        _ = await unlimited.search(query: "zebra", in: all)
        let fullCost = await unlimited.indexedByteCount
        let limit = fullCost / 2
        let index = SessionContentIndex(memoryLimit: limit)
        _ = await index.search(query: "zebra", in: all)
        #expect(await index.indexedByteCount <= limit)
        #expect(await index.indexedFileCount < 4)
        #expect(await index.indexedFileCount >= 1)
    }

    @Test func evictedFilesAreStillSearchableAfterRescan() async {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let all = snapshots(count: 3, directory: directory)
        let index = SessionContentIndex(memoryLimit: 1)
        #expect(await index.search(query: "zebra", in: all).hits.count == 3)
        #expect(await index.indexedFileCount == 0)
    }

    @Test func clearDropsEveryEntry() async {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let index = SessionContentIndex()
        _ = await index.search(query: "zebra", in: snapshots(count: 3, directory: directory))
        #expect(await index.indexedFileCount == 3)
        await index.clear()
        #expect(await index.indexedFileCount == 0)
    }

    @Test func scanStopsOnceTheHitCapIsReached() async {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let index = SessionContentIndex(maximumHits: 2)
        let results = await index.search(query: "zebra", in: snapshots(count: 5, directory: directory))
        #expect(results.hits.count == 2)
        #expect(await index.scanCount == 2)
    }
}
