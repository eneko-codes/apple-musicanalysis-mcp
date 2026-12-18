import Foundation
import MusicUnderstanding
import Testing

@testable import MusicAnalysisMCPCore

@Suite("Conversion of Apple's result")
struct ConversionTests {

    private func time(_ value: Int) -> String {
        "{\"value\":\(value),\"timescale\":100,\"flags\":1,\"epoch\":0}"
    }

    private func range(_ start: Int, _ duration: Int) -> String {
        "{\"start\":\(time(start)),\"duration\":\(time(duration))}"
    }

    private func decode(_ json: String) throws -> MusicUnderstandingSession.SessionResult {
        try JSONDecoder().decode(
            MusicUnderstandingSession.SessionResult.self, from: Data(json.utf8))
    }

    @Test func everyMemberIsConvertedToSeconds() throws {
        let json = """
            {
              "rhythm": {"beats": [\(time(50)), \(time(100))], "bars": [\(time(0))], "beatsPerMinute": 120},
              "key": {"ranges": [{"range": \(range(0, 300)), "value": {"tonic": "cSharp", "mode": "minor"}}]},
              "loudness": {
                "integrated": {"time": \(time(300)), "value": -14.5},
                "peak": {"time": \(time(120)), "value": -1.0},
                "momentary": [{"time": \(time(10)), "value": -20.0}],
                "shortTerm": [{"time": \(time(30)), "value": -21.0}, {"time": \(time(40)), "value": -22.0}]
              },
              "pace": {"ranges": [{"range": \(range(0, 150)), "value": 30}]},
              "structure": {"sections": [\(range(0, 300))], "segments": [\(range(0, 100)), \(range(100, 200))], "phrases": []},
              "instrumentActivity": {
                "ranges": {"drum": [\(range(25, 75))]},
                "activity": {"drum": [{"time": \(time(0)), "value": 0.25}], "vocal": [{"time": \(time(5)), "value": 1.0}]}
              }
            }
            """
        let analysis = Analysis(try decode(json))
        #expect(analysis.rhythm == RhythmAnalysis(beats: [0.5, 1.0], bars: [0], beatsPerMinute: 120))
        #expect(
            analysis.key == [KeyRange(range: TimeSpan(start: 0, duration: 3), tonic: "cSharp", mode: "minor")])
        #expect(analysis.loudness?.integrated == TimedNumber(time: 3, value: -14.5))
        #expect(analysis.loudness?.peak == TimedNumber(time: 1.2, value: -1))
        #expect(analysis.loudness?.shortTerm.count == 2)
        #expect(analysis.pace == [RangedNumber(range: TimeSpan(start: 0, duration: 1.5), value: 30)])
        #expect(analysis.structure?.segments.count == 2)
        #expect(analysis.structure?.phrases.isEmpty == true)
        let tracks = try #require(analysis.instrumentActivity)
        #expect(tracks.map(\.instrument) == ["drum", "vocal"])
        #expect(tracks[0].ranges == [TimeSpan(start: 0.25, duration: 0.75)])
        #expect(tracks[1].ranges == nil)
        #expect(tracks[1].activity == [TimedNumber(time: 0.05, value: 1)])
    }

    @Test func aMissingBeatsPerMinuteStaysNull() throws {
        let analysis = Analysis(try decode("{\"rhythm\": {\"beats\": [], \"bars\": []}}"))
        #expect(analysis.rhythm?.beatsPerMinute == nil)
        #expect(analysis.key == nil)
    }

    @Test func theAnalysisTypesMapOneToOne() {
        let names = AnalysisKind.allCases.map { SystemMusicAnalysisStore.analysisType($0).rawValue }
        #expect(Set(names).count == AnalysisKind.allCases.count)
        #expect(names == AnalysisKind.allCases.map(\.rawValue))
    }

    @Test func everyErrorCaseHasAName() {
        #expect(SystemMusicAnalysisStore.caseName(of: .invalidAsset) == "invalidAsset")
        #expect(SystemMusicAnalysisStore.caseName(of: .hasProtectedContent) == "hasProtectedContent")
        #expect(SystemMusicAnalysisStore.caseName(of: .emptyAnalysisSet) == "emptyAnalysisSet")
        #expect(SystemMusicAnalysisStore.caseName(of: .sessionInProgress) == "sessionInProgress")
        #expect(SystemMusicAnalysisStore.caseName(of: .internalError) == "internalError")
        for name in ["invalidAsset", "hasProtectedContent", "emptyAnalysisSet", "sessionInProgress", "internalError"] {
            #expect(!ToolError.explanation(of: name).contains("does not know"))
        }
    }
}
