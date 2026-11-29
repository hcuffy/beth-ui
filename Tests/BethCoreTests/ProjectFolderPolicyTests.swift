import BethCore
import Foundation
import Testing

struct ProjectFolderPolicyTests {
    @Test func rejectsRootHomeAndEmpty() {
        #expect(throws: ProjectFolderError.tooBroad) { try ProjectFolderPolicy.validated("/") }
        #expect(throws: ProjectFolderError.tooBroad) { try ProjectFolderPolicy.validated("//") }
        #expect(throws: ProjectFolderError.tooBroad) { try ProjectFolderPolicy.validated("~") }
        #expect(throws: ProjectFolderError.tooBroad) { try ProjectFolderPolicy.validated("~/") }
        #expect(throws: ProjectFolderError.tooBroad) { try ProjectFolderPolicy.validated(NSHomeDirectory()) }
        #expect(throws: ProjectFolderError.tooBroad) { try ProjectFolderPolicy.validated(NSHomeDirectory() + "/Projects/..") }
        #expect(throws: ProjectFolderError.empty) { try ProjectFolderPolicy.validated("   ") }
    }

    @Test func acceptsNormalFoldersAndExpandsTilde() throws {
        #expect(try ProjectFolderPolicy.validated("~/Projects") == NSHomeDirectory() + "/Projects")
        #expect(try ProjectFolderPolicy.validated("/work/projects/") == "/work/projects")
    }
}
