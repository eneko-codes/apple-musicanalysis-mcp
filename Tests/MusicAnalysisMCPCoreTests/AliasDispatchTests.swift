import Foundation
import Testing

@testable import MusicAnalysisMCPCore

@Suite("Finder aliases through a tool call")
struct AliasDispatchTests {

    private let folder: URL
    private let audio: URL
    private let alias: URL
    private let types: Value = .array([.string("key")])

    init() throws {
        let temporary = FileManager.default.temporaryDirectory.appending(path: "music-alias-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: temporary.appending(path: "originals"), withIntermediateDirectories: true)
        folder = temporary.resolvingSymlinksInPath()
        audio = folder.appending(path: "originals/invented.wav")
        alias = folder.appending(path: "shortcut.wav")
        try Data("x".utf8).write(to: audio)
        try Self.makeAlias(alias, of: audio)
        try Self.makeAlias(folder.appending(path: "folder shortcut"), of: folder.appending(path: "originals"))
    }

    private static func makeAlias(_ alias: URL, of original: URL) throws {
        try URL.writeBookmarkData(try original.bookmarkData(options: .suitableForBookmarkFile), to: alias)
    }

    private func path(_ found: String?) -> String? {
        found.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
    }

    @Test("An alias is analysed as its original, a folder alias holds the export, and the result says so")
    func followed() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = FakeStore()
        let output = await call(
            MusicAnalysisTools(store: store), ToolCatalog.exportName,
            [
                "path": .string(alias.path), "analysisTypes": types,
                "output_path": .string(folder.appending(path: "folder shortcut/out.json").path),
            ])
        #expect(!output.isError)
        #expect(output.text.components(separatedBy: "is a Finder alias of").count == 3)
        #expect(path(store.exported.first?.path) == path(audio.path))
        #expect(path(store.exported.first?.output) == path(folder.appending(path: "originals/out.json").path))
    }

    @Test("An alias whose original is gone fails with the reason, and nothing runs")
    func originalGone() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.removeItem(at: audio)
        let store = FakeStore()
        let output = await call(
            MusicAnalysisTools(store: store), ToolCatalog.analyzeName,
            ["path": .string(alias.path), "analysisTypes": types])
        #expect(output.isError)
        #expect(output.text.contains("is a Finder alias whose original cannot be found"))
        #expect(store.analysed.isEmpty)
    }

    @Test("An alias at the name of the output is never written through")
    func outputOnAnAlias() {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(throws: ToolError.self) {
            try PathScope(resolver: SystemPathResolver()).resolveForWrite(alias.path)
        }
    }
}
