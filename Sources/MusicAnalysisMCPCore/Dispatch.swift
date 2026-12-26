import Foundation

public struct MusicAnalysisTools: ToolHandler {
    private let store: any MusicAnalysisStore
    private let scope: PathScope
    private let format: Format
    private let timeout: Duration

    public init(
        store: any MusicAnalysisStore, resolver: any PathResolver = SystemPathResolver(),
        timeout: Duration = ToolCatalog.callTimeout
    ) {
        self.store = store
        self.format = Format()
        self.scope = PathScope(resolver: resolver)
        self.timeout = timeout
    }

    public func handle(_ parameters: ToolCall) async -> ToolOutput {
        let started = ContinuousClock.now
        let objects = Self.files(in: parameters.arguments)
        let trail = FinderAlias.Trail()
        let outcome = await FinderAlias.$trail.withValue(trail) {
            await ToolStandard.$noticesAddedLater.withValue({ trail.notices }) {
                await Deadline.run(within: timeout) {
                    do {
                        return Result<String, any Error>.success(try await run(parameters))
                    } catch {
                        return .failure(error)
                    }
                }
            }
        }
        switch outcome {
        case .success(let text)?:
            return ToolOutput(text: ToolStandard.withNotices(trail.notices, text), objects: objects)
        case .failure(let error)?:
            return failure(error, tool: parameters.name, since: started, objects: objects, notices: trail.notices)
        case nil:
            let writes =
                ToolCatalog.all().first { $0.name == parameters.name }?.annotations.readOnlyHint
                != true
            return failure(
                ToolError.timedOut(seconds: Int(timeout.components.seconds), writes: writes),
                tool: parameters.name, since: started, objects: objects, notices: trail.notices)
        }
    }

    static let pathArguments = ["path", "output_path"]

    static func files(in arguments: [String: Value]?) -> [TouchedObject] {
        var found: [TouchedObject] = []
        for name in pathArguments {
            guard let text = arguments?[name]?.stringValue else { continue }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let path = URL(fileURLWithPath: UserHome.expandingTilde(in: trimmed)).standardizedFileURL.path
            found.append(TouchedObject(name: URL(fileURLWithPath: path).lastPathComponent, identifier: path))
        }
        return found
    }

    private func failure(
        _ error: any Error, tool: String, since started: ContinuousClock.Instant, objects: [TouchedObject],
        notices: [String]
    ) -> ToolOutput {
        Diagnostics.toolFailed(tool, error: error, since: started)
        let reported = error as? ToolError ?? ToolError.storeFailure(error.localizedDescription)
        return ToolOutput(
            failure: Diagnostics.kind(of: reported), text: ToolStandard.withNotices(notices, reported.message),
            objects: objects)
    }

    private func run(_ parameters: ToolCall) async throws -> String {
        guard ToolCatalog.all().contains(where: { $0.name == parameters.name }) else {
            throw ToolError.unknownTool(parameters.name)
        }
        let arguments = Arguments(parameters.arguments)
        try arguments.requireOnly(ToolCatalog.argumentNames(of: parameters.name))

        switch parameters.name {
        case ToolCatalog.statusName:
            return status()
        case ToolCatalog.analyzeName:
            return try await analyze(arguments)
        case ToolCatalog.exportName:
            return try await export(arguments)
        default:
            throw ToolError.unknownTool(parameters.name)
        }
    }

    private func status() -> String {
        format.status(folders: Folders.reachable(), binaryPath: Self.binaryPath)
    }

    private func analyze(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("path"))
        let kinds = try arguments.analysisKinds()
        let (limit, offset) = try arguments.page()
        let analysis = try await store.analyse(path, kinds: kinds)
        return try format.analysis(analysis, limit: limit, offset: offset, notices: arguments.notices)
    }

    private func export(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("path"))
        let kinds = try arguments.analysisKinds()
        let output = try scope.resolveForWrite(try arguments.requiredString("output_path"))
        guard output.path.lowercased().hasSuffix("." + ToolCatalog.outputExtension) else {
            throw ToolError.badArgument(
                name: "output_path", reason: "it must end in .\(ToolCatalog.outputExtension)")
        }
        let receipt = try await store.export(path, kinds: kinds, to: output)
        return format.export(receipt, kinds: kinds, source: path)
    }

    static var binaryPath: String {
        Bundle.main.executablePath ?? CommandLine.arguments.first ?? "unknown"
    }
}
