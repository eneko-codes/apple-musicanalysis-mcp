import Foundation
import Testing

@testable import MusicAnalysisMCPCore

@Suite("Dispatch")
struct DispatchTests {

    private let types: Value = .array([.string("rhythm"), .string("key")])

    @Test func statusNamesTheFiveFoldersAndOpensNone() async {
        let output = await call(scopedTools(), ToolCatalog.statusName, [:])
        #expect(!output.isError)
        for folder in ["Desktop", "Documents", "Code", "Music", "Downloads"] {
            #expect(output.text.contains("/\(folder) — "), "\(folder)")
        }
        #expect(output.text.contains("/Downloads — read and create new files"))
        #expect(output.text.contains("/Music — read only"))
        #expect(output.text.contains("Files & Folders → apple-musicanalysis-mcp"))
        #expect(output.objects.isEmpty)
    }

    @Test func analyzePassesOnlyTheRequestedTypes() async {
        let store = FakeStore()
        let output = await call(
            scopedTools(store: store), ToolCatalog.analyzeName,
            ["path": "/music/a.wav", "analysisTypes": types])
        #expect(!output.isError)
        #expect(store.analysed.count == 1)
        #expect(store.analysed.first?.kinds == [.rhythm, .key])
        #expect(store.analysed.first?.path == "/music/a.wav")
    }

    @Test func analysisTypesAreRequired() async {
        let output = await call(
            scopedTools(), ToolCatalog.analyzeName, ["path": "/music/a.wav"])
        #expect(output.isError)
        #expect(output.text == "Missing required argument 'analysisTypes'.")
    }

    @Test func anEmptyListOfTypesIsRefusedAndNamesTheAllowedOnes() async {
        let output = await call(
            scopedTools(), ToolCatalog.analyzeName,
            ["path": "/music/a.wav", "analysisTypes": .array([])])
        #expect(output.isError)
        #expect(output.text.contains(ToolCatalog.analysisTypeNames))
    }

    @Test func anUnknownTypeIsRefused() async {
        let output = await call(
            scopedTools(), ToolCatalog.analyzeName,
            ["path": "/music/a.wav", "analysisTypes": .array([.string("genre")])])
        #expect(output.isError)
        #expect(output.text.contains("'genre' is not an analysis type"))
    }

    @Test func aRepeatedTypeIsAskedForOnce() async {
        let store = FakeStore()
        let output = await call(
            scopedTools(store: store), ToolCatalog.analyzeName,
            ["path": "/music/a.wav", "analysisTypes": .array([.string("key"), .string("key")])])
        #expect(!output.isError)
        #expect(store.analysed.first?.kinds == [.key])
    }

    @Test func aWrongTypeIsRefused() async {
        let output = await call(
            scopedTools(), ToolCatalog.analyzeName,
            ["path": "/music/a.wav", "analysisTypes": "rhythm"])
        #expect(output.isError)
        #expect(output.text.contains("a list was expected"))
    }

    @Test func anUnlistedArgumentIsRefusedWithTheAllowedNames() async {
        let store = FakeStore()
        let output = await call(
            scopedTools(store: store), ToolCatalog.analyzeName,
            ["path": "/music/a.wav", "analysisTypes": types, "types": types])
        #expect(output.isError)
        #expect(output.text == "Not an argument: 'types'. It accepts: analysisTypes, limit, offset, path.")
        #expect(store.analysed.isEmpty)
    }

    @Test func aPathMacOSRefusesIsRefusedBeforeAnythingRunsAndNamesTheFolders() async {
        let store = FakeStore()
        let output = await call(
            scopedTools(store: store, resolver: FakeResolver(macOSRefused: ["/etc"])), ToolCatalog.analyzeName,
            ["path": "/etc/a.wav", "analysisTypes": types])
        #expect(output.isError)
        #expect(output.failure == "ToolError.macOSRefused")
        #expect(output.text.contains("outside the folders this server can reach"))
        #expect(output.text.contains("read ~/Desktop, ~/Documents, ~/Code, ~/Music and ~/Downloads"))
        #expect(output.objects == [TouchedObject(name: "a.wav", identifier: "/etc/a.wav")])
        #expect(store.analysed.isEmpty)
    }

    @Test func aLimitOutsideItsRangeIsMovedAndReported() async {
        let output = await call(
            scopedTools(), ToolCatalog.analyzeName,
            ["path": "/music/a.wav", "analysisTypes": types, "limit": 100_000, "offset": -4])
        #expect(!output.isError)
        #expect(output.text.contains("limit=100000 is outside 1–50; 50 was used."))
        #expect(output.text.contains("offset=-4 is outside 0–10000000; 0 was used."))
    }

    @Test func aFailureOfTheFrameworkIsReportedByCaseName() async {
        let store = FakeStore()
        store.failure = .analysisFailed(caseName: "hasProtectedContent")
        let output = await call(
            scopedTools(store: store), ToolCatalog.analyzeName,
            ["path": "/music/a.wav", "analysisTypes": types])
        #expect(output.isError)
        #expect(output.text.contains("MusicUnderstandingError.hasProtectedContent"))
    }

    @Test func aCallPastItsTimeIsAnsweredWithAnErrorAndTheWorkIsCancelled() async {
        let store = FakeStore()
        store.delay = .seconds(60)
        let started = ContinuousClock.now
        let output = await call(
            scopedTools(store: store, timeout: .milliseconds(200)), ToolCatalog.analyzeName,
            ["path": "/music/a.wav", "analysisTypes": types])
        #expect(output.isError)
        #expect(output.text.contains("did not finish within"))
        #expect(output.text.contains("nothing was changed"))
        #expect(ContinuousClock.now - started < .seconds(5))
    }

    @Test func exportWritesToAWritableNewJSONPath() async {
        let store = FakeStore()
        let output = await call(
            scopedTools(store: store), ToolCatalog.exportName,
            ["path": "/music/a.wav", "analysisTypes": types, "output_path": "/out/a.json"])
        #expect(!output.isError)
        #expect(
            output.text
                == "Created a.json (1234 bytes) at /out/a.json from a.wav.\nAnalysis types: rhythm, key.")
        #expect(store.exported.first?.output == "/out/a.json")
        #expect(output.objects.map(\.name) == ["a.wav", "a.json"])
    }

    @Test func aRefusedWriteInAReadOnlyFolderSaysSoAndNamesDownloads() {
        let text = ToolError.macOSRefusal(path: "/Users/user/Music/a.json", writing: true, home: "/Users/user")
        #expect(text.contains("inside ~/Music, which this server can only read"))
        #expect(text.contains("Give an output_path inside ~/Downloads."))
        let outside = ToolError.macOSRefusal(path: "/tmp/a.json", writing: true, home: "/Users/user")
        #expect(outside.contains("outside the folders this server can reach"))
    }

    @Test func exportRefusesAnotherExtension() async {
        let store = FakeStore()
        let output = await call(
            scopedTools(store: store), ToolCatalog.exportName,
            ["path": "/music/a.wav", "analysisTypes": types, "output_path": "/out/a.txt"])
        #expect(output.isError)
        #expect(output.text.contains("must end in .json"))
        #expect(store.exported.isEmpty)
    }

    @Test func exportReportsAnExistingOutput() async {
        let store = FakeStore()
        store.failure = .outputExists(path: "/out/a.json")
        let output = await call(
            scopedTools(store: store), ToolCatalog.exportName,
            ["path": "/music/a.wav", "analysisTypes": types, "output_path": "/out/a.json"])
        #expect(output.isError)
        #expect(output.text.contains("never overwrites"))
    }

    @Test func aTimedOutExportSaysTheFileMayHaveBeenWritten() {
        #expect(ToolError.timedOut(seconds: 170, writes: true).message.contains("may still have been written"))
    }

    @Test func anUnknownToolIsRefused() async {
        let output = await call(scopedTools(), "musicanalysis_delete", [:])
        #expect(output.isError)
    }

    @Test func errorsStayWithinTheLimit() async {
        let long = String(repeating: "a", count: 50_000)
        let output = await call(
            scopedTools(), ToolCatalog.analyzeName, ["path": .string("/etc/" + long), "analysisTypes": types])
        #expect(output.withinTheStandard().text.utf16.count <= ToolStandard.longestError)
    }

    private func analyzeWith(_ extra: [String: Value]) async -> ToolOutput {
        var arguments: [String: Value] = ["path": "/music/a.wav", "analysisTypes": types]
        arguments.merge(extra) { $1 }
        return await call(scopedTools(), ToolCatalog.analyzeName, arguments)
    }

    @Test func limitIsMovedAtEachEdge() async {
        let upper = ToolCatalog.limitRange.upperBound
        #expect(await analyzeWith(["limit": 0]).text.contains("limit=0 is outside 1–\(upper); 1 was used."))
        #expect(!(await analyzeWith(["limit": 1]).text.contains("is outside")))
        #expect(!(await analyzeWith(["limit": .int(upper)]).text.contains("is outside")))
        #expect(
            await analyzeWith(["limit": .int(upper + 1)]).text
                .contains("limit=\(upper + 1) is outside 1–\(upper); \(upper) was used."))
    }

    @Test func offsetIsMovedAtEachEdge() async {
        let upper = ToolCatalog.offsetRange.upperBound
        #expect(!(await analyzeWith(["offset": .int(upper)]).text.contains("is outside")))
        #expect(
            await analyzeWith(["offset": .int(upper + 1)]).text
                .contains("offset=\(upper + 1) is outside 0–\(upper); \(upper) was used."))
    }

    @Test func aWrongTypeForLimitOrOffsetIsRefused() async {
        for name in ["limit", "offset"] {
            let output = await analyzeWith([name: "ten"])
            #expect(output.isError)
            #expect(output.text.contains("a whole number was expected"))
        }
    }

    @Test func statusTakesNoArgumentAndShowsItsObjectsAsNone() async {
        let output = await call(scopedTools(), ToolCatalog.statusName, ["limit": 5])
        #expect(output.isError)
        #expect(output.text == "Not an argument: 'limit'. It accepts: none.")
    }

    @Test func aCallNamesTheAudioFileAndTheOutputByFileNameAndPath() async {
        let output = await call(
            scopedTools(), ToolCatalog.exportName,
            ["path": "/music/a.wav", "analysisTypes": types, "output_path": "~/Downloads/a.json"])
        #expect(output.objects == [
            TouchedObject(name: "a.wav", identifier: "/music/a.wav"),
            TouchedObject(name: "a.json", identifier: UserHome.path + "/Downloads/a.json"),
        ])
        let failed = await call(
            scopedTools(store: { let store = FakeStore(); store.failure = .analysisFailed(caseName: "invalidAsset"); return store }()),
            ToolCatalog.analyzeName, ["path": "/music/b.wav", "analysisTypes": types])
        #expect(failed.failure == "ToolError.analysisFailed")
        #expect(failed.objects.map(\.name) == ["b.wav"])
    }
}
