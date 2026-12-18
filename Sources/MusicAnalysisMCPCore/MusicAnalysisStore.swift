import Foundation

public protocol MusicAnalysisStore: Sendable {
    func analyse(_ path: ScopedPath, kinds: Set<AnalysisKind>) async throws -> Analysis
    func export(_ path: ScopedPath, kinds: Set<AnalysisKind>, to output: WriteScopedPath)
        async throws -> ExportReceipt
}
