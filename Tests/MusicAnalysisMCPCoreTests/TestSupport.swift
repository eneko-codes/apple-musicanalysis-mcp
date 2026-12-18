import Foundation

@testable import MusicAnalysisMCPCore

final class FakeStore: MusicAnalysisStore, @unchecked Sendable {
    var analysis: Analysis
    var analysed: [(path: String, kinds: Set<AnalysisKind>)] = []
    var exported: [(path: String, output: String, kinds: Set<AnalysisKind>)] = []
    var delay: Duration?
    var failure: ToolError?

    init(analysis: Analysis = FakeStore.sample()) {
        self.analysis = analysis
    }

    func analyse(_ path: ScopedPath, kinds: Set<AnalysisKind>) async throws -> Analysis {
        analysed.append((path.path, kinds))
        if let failure { throw failure }
        if let delay { try await Task.sleep(for: delay) }
        return analysis
    }

    func export(_ path: ScopedPath, kinds: Set<AnalysisKind>, to output: WriteScopedPath)
        async throws -> ExportReceipt
    {
        exported.append((path.path, output.path, kinds))
        if let failure { throw failure }
        return ExportReceipt(path: output.path, bytes: 1234)
    }

    static func sample(count: Int = 5) -> Analysis {
        func span(_ index: Int) -> TimeSpan { TimeSpan(start: Double(index), duration: 1) }
        func timed(_ index: Int) -> TimedNumber { TimedNumber(time: Double(index) / 10, value: -20) }
        return Analysis(
            rhythm: RhythmAnalysis(
                beats: (0..<count).map { Double($0) / 2 }, bars: (0..<count).map(Double.init),
                beatsPerMinute: 120),
            key: (0..<count).map {
                KeyRange(range: span($0), tonic: "cSharp", mode: "major")
            },
            loudness: LoudnessAnalysis(
                integrated: TimedNumber(time: 9, value: -14), peak: TimedNumber(time: 3, value: -1),
                momentary: (0..<count).map(timed), shortTerm: (0..<count).map(timed)),
            pace: (0..<count).map { RangedNumber(range: span($0), value: 30) },
            structure: StructureAnalysis(
                sections: (0..<count).map(span), segments: (0..<count).map(span),
                phrases: (0..<count).map(span)),
            instrumentActivity: ["bass", "drum", "other", "vocal"].map {
                InstrumentTrack(
                    instrument: $0, ranges: $0 == "drum" ? (0..<count).map(span) : nil,
                    activity: (0..<count).map(timed))
            })
    }
}

struct FakeResolver: PathResolver {
    var macOSRefused: [String] = []
    var modeRefused: [String] = []
    var missing: [String] = []
    var existing: Set<String> = []

    func canonicalise(_ path: String) throws -> CanonicalPath {
        guard path.hasPrefix("/") else {
            throw ToolError.badArgument(name: "path", reason: "not absolute")
        }
        let parts = path.split(separator: "/").reduce(into: [String]()) { parts, part in
            if part == ".." { _ = parts.popLast() } else if part != "." { parts.append(String(part)) }
        }
        return CanonicalPath(path: "/" + parts.joined(separator: "/"))
    }

    func probe(_ path: String) -> FolderState {
        func inside(_ folders: [String]) -> Bool { folders.contains { path == $0 || path.hasPrefix($0 + "/") } }
        if inside(macOSRefused) { return .macOSRefused }
        if inside(modeRefused) { return .modeRefused }
        return inside(missing) ? .missing : .reachable
    }

    func itemExists(_ path: String) -> Bool { existing.contains(path) }
}

func scopedTools(
    store: FakeStore = FakeStore(), resolver: FakeResolver = FakeResolver(), timeout: Duration = .seconds(5)
) -> MusicAnalysisTools {
    MusicAnalysisTools(store: store, resolver: resolver, timeout: timeout)
}

func call(_ tools: MusicAnalysisTools, _ name: String, _ arguments: [String: Value]) async
    -> ToolOutput
{
    await tools.handle(ToolCall(name: name, arguments: arguments))
}
