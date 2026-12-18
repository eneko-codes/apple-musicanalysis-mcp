import AVFoundation
import CoreMedia
import Foundation
import MusicUnderstanding
import Synchronization

public struct SystemMusicAnalysisStore: MusicAnalysisStore {

    private struct CacheKey: Equatable {
        let path: String
        let modified: Date?
        let size: Int
        let kinds: Set<AnalysisKind>
    }

    private final class Cache: Sendable {
        private let entry = Mutex<(key: CacheKey, result: MusicUnderstandingSession.SessionResult)?>(nil)

        func result(for key: CacheKey) -> MusicUnderstandingSession.SessionResult? {
            entry.withLock { $0?.key == key ? $0?.result : nil }
        }

        func keep(_ result: MusicUnderstandingSession.SessionResult, for key: CacheKey) {
            entry.withLock { $0 = (key, result) }
        }
    }

    private let cache = Cache()

    private var fileManager: FileManager { .default }

    public init() {}

    public func analyse(_ path: ScopedPath, kinds: Set<AnalysisKind>) async throws -> Analysis {
        Analysis(try await sessionResult(path, kinds: kinds))
    }

    public func export(_ path: ScopedPath, kinds: Set<AnalysisKind>, to output: WriteScopedPath)
        async throws -> ExportReceipt
    {
        let parent = URL(fileURLWithPath: output.path).deletingLastPathComponent().path
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: parent, isDirectory: &isDirectory), isDirectory.boolValue
        else { throw ToolError.notFound(path: parent) }
        guard !fileManager.fileExists(atPath: output.path) else {
            throw ToolError.outputExists(path: output.path)
        }

        try Self.requireCreatable(in: parent, for: output)
        let result = try await sessionResult(path, kinds: kinds)
        return try Self.write(try Self.encoded(result), to: output)
    }

    static func requireCreatable(in folder: String, for output: WriteScopedPath) throws {
        let probe = folder + "/.musicanalysis-\(UUID().uuidString).partial"
        let descriptor = open(probe, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else {
            switch errno {
            case EPERM: throw ToolError.macOSRefused(path: output.path, writing: true)
            case EACCES: throw ToolError.filePermissionRefused(path: output.path, writing: true)
            default: throw ToolError.storeFailure(String(cString: strerror(errno)))
            }
        }
        close(descriptor)
        unlink(probe)
    }

    static func encoded(_ result: MusicUnderstandingSession.SessionResult) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "Infinity", negativeInfinity: "-Infinity", nan: "NaN")
        return try encoder.encode(result)
    }

    static func write(_ data: Data, to output: WriteScopedPath) throws -> ExportReceipt {
        let fileManager = FileManager.default
        let temporary = URL(fileURLWithPath: output.path).deletingLastPathComponent()
            .appendingPathComponent(".musicanalysis-\(UUID().uuidString).partial")
        do {
            try data.write(to: temporary, options: .withoutOverwriting)
            try fileManager.moveItem(at: temporary, to: URL(fileURLWithPath: output.path))
        } catch {
            try? fileManager.removeItem(at: temporary)
            if (error as NSError).code == NSFileWriteFileExistsError {
                throw ToolError.outputExists(path: output.path)
            }
            if let refusal = SystemPathResolver.refusal(of: error, path: output.path, writing: true) { throw refusal }
            throw ToolError.storeFailure(error.localizedDescription)
        }
        let written =
            (try? fileManager.attributesOfItem(atPath: output.path)[.size] as? Int) ?? nil
        guard written == data.count else {
            throw ToolError.storeFailure(
                "the file at \(ToolStandard.echo(output.path)) does not hold the \(data.count) bytes written")
        }
        return ExportReceipt(path: output.path, bytes: data.count)
    }

    private func sessionResult(_ path: ScopedPath, kinds: Set<AnalysisKind>) async throws
        -> MusicUnderstandingSession.SessionResult
    {
        let url = URL(fileURLWithPath: path.path)
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: path.path, isDirectory: &isDirectory) else {
            throw ToolError.notFound(path: path.path)
        }
        guard !isDirectory.boolValue else {
            throw ToolError.badArgument(name: "path", reason: "it is a folder, not an audio file")
        }
        let attributes = try? fileManager.attributesOfItem(atPath: path.path)
        let key = CacheKey(
            path: path.path, modified: attributes?[.modificationDate] as? Date,
            size: (attributes?[.size] as? Int) ?? 0, kinds: kinds)
        if let kept = cache.result(for: key) { return kept }

        do {
            try FileHandle(forReadingFrom: url).close()
        } catch {
            if let refusal = SystemPathResolver.refusal(of: error, path: path.path, writing: false) { throw refusal }
            throw ToolError.storeFailure(error.localizedDescription)
        }

        let types = Set(kinds.map(Self.analysisType))
        do {
            let session = try await MusicUnderstandingSession(asset: AVURLAsset(url: url))
            let result = try await withTaskCancellationHandler {
                try await session.analyze(for: types)
            } onCancel: {
                Task { await session.cancel() }
            }
            cache.keep(result, for: key)
            return result
        } catch let error as MusicUnderstandingError {
            throw ToolError.analysisFailed(caseName: Self.caseName(of: error))
        }
    }

    static func analysisType(_ kind: AnalysisKind) -> AnalysisType {
        switch kind {
        case .rhythm: return .rhythm
        case .key: return .key
        case .loudness: return .loudness
        case .pace: return .pace
        case .structure: return .structure
        case .instrumentActivity: return .instrumentActivity
        }
    }

    static func caseName(of error: MusicUnderstandingError) -> String {
        switch error {
        case .sessionInProgress: return "sessionInProgress"
        case .emptyAnalysisSet: return "emptyAnalysisSet"
        case .invalidAsset: return "invalidAsset"
        case .hasProtectedContent: return "hasProtectedContent"
        case .internalError: return "internalError"
        @unknown default: return "unknown"
        }
    }
}

extension Analysis {
    init(_ result: MusicUnderstandingSession.SessionResult) {
        self.init(
            rhythm: result.rhythm.map {
                RhythmAnalysis(
                    beats: $0.beats.map(\.seconds), bars: $0.bars.map(\.seconds),
                    beatsPerMinute: $0.beatsPerMinute.map(Double.init(shortest:)))
            },
            key: result.key.map { key in
                key.ranges.map {
                    KeyRange(
                        range: TimeSpan($0.range), tonic: $0.value.tonic.rawValue,
                        mode: $0.value.mode.rawValue)
                }
            },
            loudness: result.loudness.map {
                LoudnessAnalysis(
                    integrated: TimedNumber($0.integrated), peak: TimedNumber($0.peak),
                    momentary: $0.momentary.map(TimedNumber.init),
                    shortTerm: $0.shortTerm.map(TimedNumber.init))
            },
            pace: result.pace.map { pace in
                pace.ranges.map { RangedNumber(range: TimeSpan($0.range), value: $0.value) }
            },
            structure: result.structure.map {
                StructureAnalysis(
                    sections: $0.sections.map(TimeSpan.init),
                    segments: $0.segments.map(TimeSpan.init),
                    phrases: $0.phrases.map(TimeSpan.init))
            },
            instrumentActivity: result.instrumentActivity.map { activity in
                let names = Set(activity.activity.keys.map(\.rawValue))
                    .union(activity.ranges.keys.map(\.rawValue))
                return names.sorted().map { name in
                    InstrumentTrack(
                        instrument: name,
                        ranges: activity.ranges.first { $0.key.rawValue == name }?.value
                            .map(TimeSpan.init),
                        activity: (activity.activity.first { $0.key.rawValue == name }?.value ?? [])
                            .map(TimedNumber.init))
                }
            })
    }
}

extension TimeSpan {
    init(_ range: CMTimeRange) {
        self.init(start: range.start.seconds, duration: range.duration.seconds)
    }
}

extension TimedNumber {
    init(_ item: MusicUnderstandingSession.TimedValue<Float>) {
        self.init(time: item.time.seconds, value: Double(shortest: item.value))
    }
}

extension Double {
    init(shortest value: Float) {
        self = Double("\(value)") ?? Double(value)
    }
}
