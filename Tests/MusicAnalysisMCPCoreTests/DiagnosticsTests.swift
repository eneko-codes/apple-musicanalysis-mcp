import Foundation
import Testing

@testable import MusicAnalysisMCPCore

@Suite("Diagnostics")
struct DiagnosticsTests {

    @Test func aToolNameThatIsNotAnIdentifierIsNotEchoed() {
        #expect(Diagnostics.toolName("musicanalysis_analyze") == "musicanalysis_analyze")
        #expect(Diagnostics.toolName("bad\nname") == "invalid")
        #expect(Diagnostics.toolName("") == "invalid")
    }

    @Test func anErrorIsReducedToItsKind() {
        let error = ToolError.notFound(path: "/Users/user/secret.wav")
        #expect(Diagnostics.kind(of: error) == "ToolError.notFound")
        #expect(!Diagnostics.kind(of: error).contains("secret"))
    }

    @Test func aLineHoldsOneEventAndEndsWithANewline() {
        let line = Diagnostics.line("info", "started version=1.0.0", processID: 7)
        #expect(line.hasSuffix("started version=1.0.0\n"))
        #expect(line.filter { $0 == "\n" }.count == 1)
    }
}
