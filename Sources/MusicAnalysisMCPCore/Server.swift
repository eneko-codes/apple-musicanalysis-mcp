import Foundation

public enum MusicAnalysisMCPServer {

    public static let name = "apple-musicanalysis-mcp"
    public static let version = "3.0.0"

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
            name: name, version: version,
            catalog: ToolCatalog.all(), tools: FolderChoosing(tools, server: name), log: log)
    }
}
