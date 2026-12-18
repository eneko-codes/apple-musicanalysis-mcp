import Foundation
import Testing

@testable import MusicAnalysisMCPCore

@Suite("Format")
struct FormatTests {

    private func json(_ text: String) throws -> [String: Value] {
        let start = try #require(text.firstIndex(of: "{"))
        let value = try JSONDecoder().decode(Value.self, from: Data(text[start...].utf8))
        return try #require(value.objectValue)
    }

    @Test func typesNotAskedForAreNull() throws {
        let analysis = Analysis(key: [KeyRange(range: TimeSpan(start: 0, duration: 3), tonic: "a", mode: "minor")])
        let members = try json(try Format().analysis(analysis, limit: 20, offset: 0, notices: []))
        #expect(members["rhythm"] == .null)
        #expect(members["loudness"] == .null)
        #expect(members["pace"] == .null)
        #expect(members["structure"] == .null)
        #expect(members["instrumentActivity"] == .null)
        #expect(members["key"] != .null)
    }

    @Test func aResultThatHoldsEverythingCarriesNoNotice() throws {
        let text = try Format().analysis(FakeStore.sample(count: 3), limit: 20, offset: 0, notices: [])
        #expect(text.hasPrefix("{"))
    }

    @Test func timesAreInSecondsAndRangesCarryStartAndDuration() throws {
        let analysis = Analysis(
            rhythm: RhythmAnalysis(beats: [0.5, 1.0], bars: [0], beatsPerMinute: nil),
            key: [KeyRange(range: TimeSpan(start: 2, duration: 4), tonic: "dFlat", mode: "minor")])
        let members = try json(try Format().analysis(analysis, limit: 20, offset: 0, notices: []))
        #expect(members["rhythm"]?.objectValue?["beats"]?.arrayValue?.compactMap(\.doubleValue) == [0.5, 1.0])
        #expect(members["rhythm"]?.objectValue?["beatsPerMinute"] == .null)
        let range = members["key"]?.objectValue?["ranges"]?.arrayValue?.first?.objectValue
        #expect(range?["range"]?.objectValue?["start"]?.doubleValue == 2)
        #expect(range?["range"]?.objectValue?["duration"]?.doubleValue == 4)
        #expect(range?["value"]?.objectValue?["tonic"] == .string("dFlat"))
    }

    @Test func secondPageStartsWhereTheFirstEnded() throws {
        let analysis = Analysis(
            rhythm: RhythmAnalysis(beats: (0..<10).map(Double.init), bars: [], beatsPerMinute: 90))
        let first = try Format().analysis(analysis, limit: 4, offset: 0, notices: [])
        let second = try Format().analysis(analysis, limit: 4, offset: 4, notices: [])
        let last = try Format().analysis(analysis, limit: 4, offset: 8, notices: [])
        #expect(first.hasPrefix("Showing 1–4 of 10 rhythm.beats. Pass offset=4 for the next page."))
        #expect(second.hasPrefix("Showing 5–8 of 10 rhythm.beats. Pass offset=8 for the next page."))
        #expect(last.hasPrefix("Showing 9–10 of 10 rhythm.beats. That is all."))
        let page = try json(second)["rhythm"]?.objectValue?["beats"]?.arrayValue?.compactMap(\.doubleValue)
        #expect(page == [4, 5, 6, 7])
    }

    @Test func eachArrayIsAnnouncedWithItsOwnTotal() throws {
        let text = try Format().analysis(FakeStore.sample(count: 30), limit: 20, offset: 0, notices: [])
        #expect(text.contains("Showing 1–20 of 30 rhythm.beats."))
        #expect(text.contains("Showing 1–20 of 30 loudness.momentary."))
        #expect(text.contains("Showing 1–20 of 30 instrumentActivity.vocal.activity."))
        #expect(text.contains("Showing 1–20 of 30 instrumentActivity.drum.ranges."))
        #expect(!text.contains("instrumentActivity.bass.ranges"))
    }

    @Test func anOffsetPastAnArrayIsSaidNotHidden() throws {
        let text = try Format().analysis(FakeStore.sample(count: 3), limit: 20, offset: 10, notices: [])
        #expect(text.contains("Showing 0 of 3 rhythm.beats: offset=10 is past the end. That is all."))
    }

    @Test func nonFiniteTimesBecomeNull() {
        #expect(Format.number(.nan) == .null)
        #expect(Format.number(.infinity) == .null)
    }

    @Test func noticesComeBeforeTheData() throws {
        let text = try Format().analysis(
            FakeStore.sample(count: 1), limit: 20, offset: 0, notices: ["limit=0 is outside 1–50; 1 was used."])
        #expect(text.hasPrefix("limit=0 is outside 1–50; 1 was used.\n\n{"))
    }

    @Test func statusNamesTheFoldersWithTheirAccessAndOpensNothing() {
        let text = Format().status(folders: Folders.reachable(home: "/Users/user"), binaryPath: "/x")
        #expect(text.hasPrefix("Music analysis scope: this server read ~/Desktop, ~/Documents, ~/Code, ~/Music and ~/Downloads, and create new files only in ~/Downloads"))
        #expect(text.contains("/Users/user/Music — read only, macOS asks for no permission"))
        #expect(text.contains("/Users/user/Downloads — read and create new files, macOS asks for permission on first use"))
        #expect(text.contains("Files & Folders → apple-musicanalysis-mcp"))
    }
}
