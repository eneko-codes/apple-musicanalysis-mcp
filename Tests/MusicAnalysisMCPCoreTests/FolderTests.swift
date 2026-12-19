import Foundation
import Testing

@testable import MusicAnalysisMCPCore

@Suite("What the repository's files grant and say, and what the log holds")
struct FolderTests {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func property(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.root.appending(path: path))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test("The entitlements hold the sandbox, Music read-only, Downloads read and write, three read-only folders and the log folder")
    func entitlements() throws {
        let entitlements = try property("Resources/entitlements.plist")
        #expect(
            Set(entitlements.keys) == [
                "com.apple.security.app-sandbox",
                "com.apple.security.assets.music.read-only",
                "com.apple.security.files.downloads.read-write",
                "com.apple.security.temporary-exception.files.home-relative-path.read-only",
                "com.apple.security.temporary-exception.files.home-relative-path.read-write",
            ])
        #expect(entitlements["com.apple.security.assets.music.read-only"] as? Bool == true)
        #expect(entitlements["com.apple.security.files.downloads.read-write"] as? Bool == true)
        #expect(
            entitlements["com.apple.security.temporary-exception.files.home-relative-path.read-only"] as? [String]
                == ["/Desktop/", "/Documents/", "/Code/"])
        #expect(
            entitlements["com.apple.security.temporary-exception.files.home-relative-path.read-write"] as? [String]
                == ["/Library/Logs/codes.eneko.mcp/"])
    }

    @Test("The folders the status tool names are the ones the entitlements grant")
    func entitlementsMatchStatus() throws {
        let entitlements = try property("Resources/entitlements.plist")
        let readOnly = try #require(
            entitlements["com.apple.security.temporary-exception.files.home-relative-path.read-only"] as? [String])
        let folders = Folders.reachable(home: "")
        let granted = folders.filter { !$0.canCreateFiles && $0.name != "Music" }.map { $0.path + "/" }
        #expect(readOnly == granted)
        #expect(folders.filter(\.canCreateFiles).map(\.name) == ["Downloads"])
        #expect(folders.map(\.name).contains("Music"))
    }

    @Test("Info.plist asks for Desktop, Documents and Downloads and for no volume")
    func usageDescriptions() throws {
        let info = try property("Resources/Info.plist")
        let keys = info.keys.filter { $0.hasSuffix("UsageDescription") }
        #expect(
            Set(keys) == ["NSDesktopFolderUsageDescription", "NSDocumentsFolderUsageDescription", "NSDownloadsFolderUsageDescription"])
        #expect((info["NSDesktopFolderUsageDescription"] as? String)?.contains("create") == false)
        #expect((info["NSDownloadsFolderUsageDescription"] as? String)?.contains("create") == true)
    }

    @Test("The manifest has no folder setting and passes the program no arguments")
    func manifestHasNoFolderSettings() throws {
        let data = try Data(contentsOf: Self.root.appending(path: "extension/manifest.json"))
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(manifest["user_config"] == nil)
        let server = try #require(manifest["server"] as? [String: Any])
        let configuration = try #require(server["mcp_config"] as? [String: Any])
        #expect(configuration["args"] == nil)
    }

    @Test("Nothing in the code, scripts or texts names a folder list or a root")
    func noRoots() throws {
        let enumerator = FileManager.default.enumerator(at: Self.root.appending(path: "Sources"), includingPropertiesForKeys: nil)
        let code = (enumerator?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
        let texts = ["README.md", "CLAUDE.md", "extension/manifest.json", "scripts/pack.sh"].map { Self.root.appending(path: $0) }
        for file in code + texts {
            let text = try String(contentsOf: file, encoding: .utf8)
            for word in ["read_roots", "write_roots", "readRoots", "writeRoots", "--read-roots", "Folders Claude may"] {
                #expect(!text.contains(word), "\(file.lastPathComponent): \(word)")
            }
        }
    }

    @Test("The log line names the files and holds nothing of the analysis")
    func logHoldsNoAnalysis() async throws {
        let lines = LockedLines()
        let handler = MusicAnalysisMCPServer.handler(tools: scopedTools(), log: { lines.add($0) })
        let request = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}},"name":"musicanalysis_analyze","arguments":{"path":"/music/Invented Song.wav","analysisTypes":["rhythm"]}}}"#
        let reply = try #require(await handler.respond(to: request))
        #expect(reply.contains("beatsPerMinute"))
        let logged = lines.all.joined(separator: "\n")
        #expect(logged.contains("\"name\":\"Invented Song.wav\""))
        #expect(logged.contains("\"effect\":\"read\""))
        #expect(logged.contains("\"object\":\"audio file\""))
        #expect(!logged.contains("beatsPerMinute"))
        #expect(!logged.contains("analysisTypes"))
    }

    @Test("Only the export creates a file, and it says that it does so in Downloads")
    func onlyDownloadsCreatesFiles() {
        #expect(ToolCatalog.export.effect == .create)
        #expect(ToolCatalog.analyze.effect == .read)
        #expect(ToolCatalog.export.description?.contains("~/Downloads") == true)
        let output = ToolCatalog.export.inputSchema.objectValue?["properties"]?.objectValue?["output_path"]?.objectValue
        #expect(output?["description"]?.stringValue?.contains("inside ~/Downloads") == true)
    }
}

final class LockedLines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func add(_ line: String) { lock.withLock { lines.append(line) } }

    var all: [String] { lock.withLock { lines } }
}
