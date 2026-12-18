import Foundation
import MusicUnderstanding
import Testing

@testable import MusicAnalysisMCPCore

@Suite("System store on the real file system")
struct SystemStoreTests {

    private static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("musicanalysis-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.resolvingSymlinksInPath()
    }

    private static func scope() -> PathScope {
        PathScope(resolver: SystemPathResolver())
    }

    private static func decode(_ json: String) throws -> MusicUnderstandingSession.SessionResult {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: "Infinity", negativeInfinity: "-Infinity", nan: "NaN")
        return try decoder.decode(MusicUnderstandingSession.SessionResult.self, from: Data(json.utf8))
    }

    @Test("A relative path is refused, a symlink is followed and a missing child keeps its resolved parent")
    func canonicalise() throws {
        let resolver = SystemPathResolver()
        #expect(throws: ToolError.self) { try resolver.canonicalise("music/a.wav") }
        let base = try Self.folder()
        defer { try? FileManager.default.removeItem(at: base) }
        let real = base.appendingPathComponent("real")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let link = base.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        #expect(try resolver.canonicalise(link.path).path == real.path)
        #expect(
            try resolver.canonicalise(link.appendingPathComponent("../real/new/a.json").path).path
                == real.appendingPathComponent("new/a.json").path)
    }

    @Test("A symlink to a file is judged by the file it leads to, and a dangling link counts as an output that exists")
    func symlinks() throws {
        let base = try Self.folder()
        defer { try? FileManager.default.removeItem(at: base) }
        let audio = base.appendingPathComponent("a.wav")
        try Data("x".utf8).write(to: audio)
        try FileManager.default.createSymbolicLink(at: base.appendingPathComponent("link.wav"), withDestinationURL: audio)
        #expect(try Self.scope().resolve(base.appendingPathComponent("link.wav").path).path == audio.path)
        try FileManager.default.createSymbolicLink(
            at: base.appendingPathComponent("dangling.json"), withDestinationURL: base.appendingPathComponent("nowhere.json"))
        let dangling = base.appendingPathComponent("dangling.json").path
        #expect(throws: ToolError.outputExists(path: dangling)) { try Self.scope().resolveForWrite(dangling) }
    }

    @Test("Probing tells a reachable file, a missing one and a file whose own mode refuses apart")
    func probe() throws {
        let resolver = SystemPathResolver()
        let base = try Self.folder()
        let locked = base.appendingPathComponent("locked.txt")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: locked.path)
            try? FileManager.default.removeItem(at: base)
        }
        let file = base.appendingPathComponent("a.txt")
        try Data("x".utf8).write(to: file)
        try Data("x".utf8).write(to: locked)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        #expect(resolver.probe(base.path) == .reachable)
        #expect(resolver.probe(file.path) == .reachable)
        #expect(resolver.probe(base.appendingPathComponent("none").path) == .missing)
        #expect(resolver.probe(locked.path) == .modeRefused)
    }

    @Test("A refusal by the sandbox is told from one by the file's own mode")
    func refusalKinds() {
        let sandbox = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError, userInfo: [
            NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM)),
        ])
        let mode = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError, userInfo: [
            NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES)),
        ])
        #expect(SystemPathResolver.refusal(of: sandbox, path: "/p", writing: true) == .macOSRefused(path: "/p", writing: true))
        #expect(SystemPathResolver.refusal(of: mode, path: "/p", writing: true) == .filePermissionRefused(path: "/p", writing: true))
        #expect(SystemPathResolver.refusal(of: NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError), path: "/p", writing: false) == nil)
    }

    @Test("A folder the account cannot write into is refused before any analysis starts")
    func unwritableFolderIsRefusedBeforeAnalysis() async throws {
        let store = SystemMusicAnalysisStore()
        let base = try Self.folder()
        let locked = base.appendingPathComponent("locked")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path)
            try? FileManager.default.removeItem(at: base)
        }
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked.path)
        let output = try Self.scope().resolveForWrite(locked.appendingPathComponent("a.json").path)
        let audio = try Self.scope().resolve(base.path)
        await #expect(throws: ToolError.filePermissionRefused(path: output.path, writing: true)) {
            try await store.export(audio, kinds: [.rhythm], to: output)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: locked.path).isEmpty)
    }

    @Test("A missing file and a folder are refused before any analysis starts")
    func refusedBeforeAnalysis() async throws {
        let store = SystemMusicAnalysisStore()
        let base = try Self.folder()
        defer { try? FileManager.default.removeItem(at: base) }
        let scope = Self.scope()
        let gone = base.appendingPathComponent("none.wav")
        try Data("x".utf8).write(to: gone)
        let missing = try scope.resolve(gone.path)
        try FileManager.default.removeItem(at: gone)
        await #expect(throws: ToolError.notFound(path: missing.path)) {
            try await store.analyse(missing, kinds: [.rhythm])
        }
        let folder = try scope.resolve(base.path)
        await #expect(throws: ToolError.self) { try await store.analyse(folder, kinds: [.rhythm]) }
    }

    @Test("An export whose folder is missing or whose file exists stops before analysing and keeps the file")
    func exportPreconditions() async throws {
        let store = SystemMusicAnalysisStore()
        let base = try Self.folder()
        defer { try? FileManager.default.removeItem(at: base) }
        let scope = Self.scope()
        try Data("x".utf8).write(to: base.appendingPathComponent("a.wav"))
        let audio = try scope.resolve(base.appendingPathComponent("a.wav").path)
        let orphan = try scope.resolveForWrite(base.appendingPathComponent("none/a.json").path)
        await #expect(throws: ToolError.notFound(path: base.appendingPathComponent("none").path)) {
            try await store.export(audio, kinds: [.rhythm], to: orphan)
        }
        let taken = try scope.resolveForWrite(base.appendingPathComponent("taken.json").path)
        try Data("keep".utf8).write(to: URL(fileURLWithPath: taken.path))
        await #expect(throws: ToolError.outputExists(path: taken.path)) {
            try await store.export(audio, kinds: [.rhythm], to: taken)
        }
        #expect(try Data(contentsOf: URL(fileURLWithPath: taken.path)) == Data("keep".utf8))
    }

    @Test("A file is written whole through a temporary name, never over another, and leaves nothing behind")
    func writeNeverOverwrites() throws {
        let base = try Self.folder()
        defer { try? FileManager.default.removeItem(at: base) }
        let scope = Self.scope()
        let output = try scope.resolveForWrite(base.appendingPathComponent("a.json").path)
        let receipt = try SystemMusicAnalysisStore.write(Data("{}".utf8), to: output)
        #expect(receipt == ExportReceipt(path: output.path, bytes: 2))
        #expect(throws: ToolError.outputExists(path: output.path)) {
            try SystemMusicAnalysisStore.write(Data("replaced".utf8), to: output)
        }
        #expect(try String(contentsOf: URL(fileURLWithPath: output.path), encoding: .utf8) == "{}")
        #expect(try FileManager.default.contentsOfDirectory(atPath: base.path) == ["a.json"])
    }

    @Test("Loudness that is not finite is written as text and the file stays valid JSON")
    func nonFiniteLoudness() throws {
        func time(_ value: Int) -> String {
            "{\"value\":\(value),\"timescale\":100,\"flags\":1,\"epoch\":0}"
        }
        let result = try Self.decode(
            """
            {"loudness": {
              "integrated": {"time": \(time(0)), "value": "-Infinity"},
              "peak": {"time": \(time(0)), "value": -3.5},
              "momentary": [{"time": \(time(10)), "value": "-Infinity"}],
              "shortTerm": []}}
            """)
        let data = try SystemMusicAnalysisStore.encoded(result)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"-Infinity\""))
        #expect(!text.contains("\"-Infinity\"\"-Infinity\""))
        let parsed = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let loudness = try #require(parsed["loudness"] as? [String: Any])
        #expect((loudness["integrated"] as? [String: Any])?["value"] as? String == "-Infinity")
        #expect((loudness["peak"] as? [String: Any])?["value"] as? Double == -3.5)
        let analysis = Analysis(result)
        let shown = try Format().analysis(analysis, limit: 20, offset: 0, notices: [])
        #expect(shown.contains("\"integrated\":{\"time\":0,\"value\":null}"))
    }
}
