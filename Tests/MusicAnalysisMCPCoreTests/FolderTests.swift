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

    @Test("The entitlements hold the sandbox, the folders the person chooses and the log folder")
    func entitlements() throws {
        let entitlements = try property("Resources/entitlements.plist")
        #expect(
            Set(entitlements.keys) == [
                "com.apple.security.app-sandbox",
                "com.apple.security.files.user-selected.read-write",
                "com.apple.security.files.bookmarks.app-scope",
                "com.apple.security.temporary-exception.files.home-relative-path.read-write",
            ])
        #expect(
            entitlements["com.apple.security.temporary-exception.files.home-relative-path.read-write"] as? [String]
                == ["/Library/Logs/codes.eneko.mcp/"])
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
}

final class LockedLines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func add(_ line: String) { lock.withLock { lines.append(line) } }

    var all: [String] { lock.withLock { lines } }
}
