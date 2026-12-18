import Foundation
import Testing

@testable import MusicAnalysisMCPCore

@Suite("Path scope")
struct PathScopeTests {

    private func scope(_ resolver: FakeResolver = FakeResolver()) -> PathScope {
        PathScope(resolver: resolver)
    }

    @Test func aReachableFileIsResolvedToItsCanonicalPath() throws {
        #expect(try scope().resolve("/music/a/../a/song.wav").path == "/music/a/song.wav")
        #expect(try scope().resolve("  /music/song.wav/ ").path == "/music/song.wav")
    }

    @Test func aMissingFileIsNotFound() {
        #expect(throws: ToolError.notFound(path: "/music/none.wav")) {
            try scope(FakeResolver(missing: ["/music/none.wav"])).resolve("/music/none.wav")
        }
    }

    @Test func theSandboxAndTheFilesOwnModeAreToldApart() {
        let resolver = FakeResolver(macOSRefused: ["/etc"], modeRefused: ["/music/locked.wav"])
        #expect(throws: ToolError.macOSRefused(path: "/etc/x.wav", writing: false)) {
            try scope(resolver).resolve("/etc/x.wav")
        }
        #expect(throws: ToolError.filePermissionRefused(path: "/music/locked.wav", writing: false)) {
            try scope(resolver).resolve("/music/locked.wav")
        }
    }

    @Test func anOutputThatExistsIsRefusedAndANewOneIsAccepted() throws {
        let resolver = FakeResolver(existing: ["/out/taken.json"])
        #expect(throws: ToolError.outputExists(path: "/out/taken.json")) {
            try scope(resolver).resolveForWrite("/out/taken.json")
        }
        #expect(try scope(resolver).resolveForWrite("/out/new.json").path == "/out/new.json")
    }

    @Test func emptyAndRelativePathsAreRefusedAgainstTheArgumentUsed() {
        #expect(throws: ToolError.badArgument(name: "path", reason: "it is empty")) { try scope().resolve("  ") }
        #expect(throws: ToolError.badArgument(name: "output_path", reason: "it is empty")) {
            try scope().resolveForWrite("")
        }
        #expect(throws: ToolError.badArgument(name: "output_path", reason: "not absolute")) {
            try scope().resolveForWrite("out/a.json")
        }
    }
}
