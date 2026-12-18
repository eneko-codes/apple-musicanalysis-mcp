import Foundation
import Testing

@testable import MusicAnalysisMCPCore

@Suite("Version")
struct VersionTests {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func manifestPlistAndSourceAgree() throws {
        let manifest = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.root.appending(path: "extension/manifest.json")))
        let plist = try PropertyListSerialization.propertyList(
            from: Data(contentsOf: Self.root.appending(path: "Resources/Info.plist")), format: nil)
        let manifestVersion = (manifest as? [String: Any])?["version"] as? String
        let plistVersion = (plist as? [String: Any])?["CFBundleShortVersionString"] as? String
        #expect(manifestVersion == MusicAnalysisMCPServer.version)
        #expect(plistVersion == MusicAnalysisMCPServer.version)
    }

    @Test func bundleIdentifierMatchesThePinnedOne() throws {
        let plist = try PropertyListSerialization.propertyList(
            from: Data(contentsOf: Self.root.appending(path: "Resources/Info.plist")), format: nil)
        #expect((plist as? [String: Any])?["CFBundleIdentifier"] as? String == "codes.eneko.apple-musicanalysis-mcp")
    }

    @Test func manifestListsExactlyTheCatalogue() throws {
        let manifest = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.root.appending(path: "extension/manifest.json")))
        let tools = ((manifest as? [String: Any])?["tools"] as? [[String: Any]])?
            .compactMap { $0["name"] as? String }
        #expect(tools == ToolCatalog.all().map(\.name))
    }
}
