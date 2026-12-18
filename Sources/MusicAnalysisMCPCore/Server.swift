import Foundation

public enum MusicAnalysisMCPServer {

    public static let name = "apple-musicanalysis-mcp"
    public static let version = "1.0.0"

    public static let instructions = """
        Analyses audio files on this Mac with Apple's Music Understanding framework: rhythm, key, loudness, pace, structure and instrument activity. No network. Each tool's description holds what it needs.

        FOLDERS. It reads audio in ~/Desktop, ~/Documents, ~/Code, ~/Downloads and ~/Music, and creates new .json files only in ~/Downloads. A file is never overwritten.

        musicanalysis_analyze returns the analysis types asked for, one page of each array at a time (\(ToolCatalog.defaultLimit) entries, limit \(ToolCatalog.limitRange.lowerBound)–\(ToolCatalog.limitRange.upperBound)); every time is in seconds. musicanalysis_export writes the complete result, which can be megabytes, to a new file.

        Every result says in its first lines what it left out and the exact argument that returns the rest. An argument a tool does not list is refused, and a number outside its range is moved and reported. Analysis time grows with the length of the audio: a call not finished after \(Int(ToolCatalog.callTimeout.components.seconds)) seconds is cancelled with an error, so ask for fewer analysisTypes or use a shorter file.

        The framework analyses local files only: no streams, no DRM-protected audio. It reports no verse or chorus labels, confidence, chords, melody, time signature or genre.
        """

    public static func run(
        store: any MusicAnalysisStore = SystemMusicAnalysisStore(),
        resolver: any PathResolver = SystemPathResolver()
    ) async {
        Diagnostics.started(version: version)
        await serveStandardStreams(
            handler: handler(
                tools: MusicAnalysisTools(store: store, resolver: resolver), log: CallLog(server: name).append))
    }

    public static func handler(tools: MusicAnalysisTools, log: @escaping @Sendable (String) -> Void) -> MCPHandler {
        MCPHandler(
            name: name, version: version, instructions: instructions,
            catalog: ToolCatalog.all(), tools: tools, log: log)
    }
}
