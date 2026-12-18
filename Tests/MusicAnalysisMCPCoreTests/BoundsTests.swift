import Testing

@testable import MusicAnalysisMCPCore

@Suite("Bounds")
struct BoundsTests {

    @Test func instructionsAndDescriptionsAreWithinTheLimit() {
        #expect(
            ToolStandard.overlongTexts(
                instructions: MusicAnalysisMCPServer.instructions, catalog: ToolCatalog.all())
                .isEmpty)
    }

    @Test func timeLimitIsInsideTheStandard() {
        #expect(ToolCatalog.callTimeout < ToolStandard.timeLimit)
    }

    @Test func aFullPageOfEveryArrayAtTheMaximumFitsWithoutShrinking() throws {
        let analysis = FakeStore.sample(count: 5000)
        let text = try Format().analysis(
            analysis, limit: ToolCatalog.limitRange.upperBound, offset: 0, notices: [])
        #expect(text.utf16.count <= ToolStandard.longestResult)
        #expect(text.contains("\"beats\":["))
        #expect(!text.contains("Showing 1–\(ToolCatalog.limitRange.upperBound / 2) of"))
    }

    @Test func aDefaultPageIsAboutAUsualPage() throws {
        let text = try Format().analysis(
            FakeStore.sample(count: 5000), limit: ToolCatalog.defaultLimit, offset: 0, notices: [])
        #expect(text.utf16.count <= ToolStandard.usualPage)
    }

    @Test func aPageTooWideForOneResultIsHalvedAndSaysSo() throws {
        let wide = Analysis(
            key: (0..<200).map {
                KeyRange(
                    range: TimeSpan(start: Double($0), duration: 1),
                    tonic: String(repeating: "x", count: 4000), mode: "major")
            })
        let text = try Format().analysis(wide, limit: ToolCatalog.limitRange.upperBound, offset: 0, notices: [])
        #expect(text.utf16.count <= ToolStandard.longestResult)
        #expect(text.hasPrefix("Showing 1–"))
        #expect(text.contains(" of 200 key.ranges. Pass offset="))
    }

    @Test func aSilentAnalysisFitsAndShowsNullForWhatIsNotFinite() throws {
        let silent = Analysis(
            loudness: LoudnessAnalysis(
                integrated: TimedNumber(time: 1, value: -.infinity),
                peak: TimedNumber(time: 1, value: -.infinity),
                momentary: [TimedNumber(time: 0, value: -.infinity)], shortTerm: []))
        let text = try Format().analysis(silent, limit: 20, offset: 0, notices: [])
        #expect(text.contains("\"peak\":{\"time\":1,\"value\":null}"))
        #expect(text.contains("\"momentary\":[{\"time\":0,\"value\":null}]"))
    }

    @Test func theGuardCutsAnythingThatSlippedThrough() {
        let long = ToolOutput(text: String(repeating: "x\n", count: 30_000), objects: [])
        #expect(long.withinTheStandard().text.utf16.count <= ToolStandard.longestResult)
    }
}
