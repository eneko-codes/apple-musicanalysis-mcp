import Foundation

public struct Format: Sendable {
    public init() {}

    static func number(_ value: Double) -> Value {
        value.isFinite ? .double(value) : .null
    }

    static func span(_ span: TimeSpan) -> Value {
        .object(["start": number(span.start), "duration": number(span.duration)])
    }

    static func timed(_ item: TimedNumber) -> Value {
        .object(["time": number(item.time), "value": number(item.value)])
    }

    static func ranged(_ item: RangedNumber) -> Value {
        .object(["range": span(item.range), "value": number(item.value)])
    }

    static func keyRange(_ item: KeyRange) -> Value {
        .object([
            "range": span(item.range),
            "value": .object(["tonic": .string(item.tonic), "mode": .string(item.mode)]),
        ])
    }

    private struct Slicer {
        let offset: Int
        let size: Int
        private(set) var notices: [String] = []

        init(offset: Int, size: Int) {
            self.offset = offset
            self.size = size
        }

        mutating func slice<Element>(_ items: [Element], label: String) -> ArraySlice<Element> {
            let page = items.dropFirst(offset).prefix(size)
            if let notice = Notice.page(
                offset: offset, count: page.count, total: items.count, things: label)
            {
                notices.append(notice)
            }
            return page
        }
    }

    public func analysis(
        _ analysis: Analysis, limit: Int, offset: Int, notices: [String]
    ) throws -> String {
        var failure: (any Error)?
        let text = ToolStandard.fitting(limit) { size in
            var slicer = Slicer(offset: offset, size: size)
            let body = Self.members(of: analysis, slicer: &slicer)
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
                let json = String(decoding: try encoder.encode(body), as: UTF8.self)
                return ToolStandard.withNotices(notices + slicer.notices, json)
            } catch {
                failure = error
                return ""
            }
        }
        if let failure { throw failure }
        return text
    }

    private static func members(of analysis: Analysis, slicer: inout Slicer) -> Value {
        var members: [String: Value] = [:]

        if let rhythm = analysis.rhythm {
            members["rhythm"] = .object([
                "beats": .array(slicer.slice(rhythm.beats, label: "rhythm.beats").map(number)),
                "bars": .array(slicer.slice(rhythm.bars, label: "rhythm.bars").map(number)),
                "beatsPerMinute": rhythm.beatsPerMinute.map(number) ?? .null,
            ])
        } else {
            members["rhythm"] = .null
        }

        if let key = analysis.key {
            members["key"] = .object([
                "ranges": .array(slicer.slice(key, label: "key.ranges").map(keyRange))
            ])
        } else {
            members["key"] = .null
        }

        if let loudness = analysis.loudness {
            members["loudness"] = .object([
                "integrated": timed(loudness.integrated),
                "peak": timed(loudness.peak),
                "momentary": .array(
                    slicer.slice(loudness.momentary, label: "loudness.momentary").map(timed)),
                "shortTerm": .array(
                    slicer.slice(loudness.shortTerm, label: "loudness.shortTerm").map(timed)),
            ])
        } else {
            members["loudness"] = .null
        }

        if let pace = analysis.pace {
            members["pace"] = .object([
                "ranges": .array(slicer.slice(pace, label: "pace.ranges").map(ranged))
            ])
        } else {
            members["pace"] = .null
        }

        if let structure = analysis.structure {
            members["structure"] = .object([
                "sections": .array(
                    slicer.slice(structure.sections, label: "structure.sections").map(span)),
                "segments": .array(
                    slicer.slice(structure.segments, label: "structure.segments").map(span)),
                "phrases": .array(
                    slicer.slice(structure.phrases, label: "structure.phrases").map(span)),
            ])
        } else {
            members["structure"] = .null
        }

        if let tracks = analysis.instrumentActivity {
            var instruments: [String: Value] = [:]
            for track in tracks {
                let prefix = "instrumentActivity.\(track.instrument)"
                let ranges: Value =
                    track.ranges.map {
                        .array(slicer.slice($0, label: "\(prefix).ranges").map(span))
                    } ?? .null
                instruments[track.instrument] = .object([
                    "ranges": ranges,
                    "activity": .array(
                        slicer.slice(track.activity, label: "\(prefix).activity").map(timed)),
                ])
            }
            members["instrumentActivity"] = .object(instruments)
        } else {
            members["instrumentActivity"] = .null
        }

        return .object(members)
    }

    public func export(_ receipt: ExportReceipt, kinds: Set<AnalysisKind>, source: ScopedPath) -> String {
        let names = AnalysisKind.allCases.filter(kinds.contains).map(\.rawValue)
            .joined(separator: ", ")
        let file = URL(fileURLWithPath: receipt.path).lastPathComponent
        let audio = URL(fileURLWithPath: source.path).lastPathComponent
        return """
            Created \(file) (\(receipt.bytes) bytes) at \(receipt.path) from \(audio).
            Analysis types: \(names).
            """
    }

    public func status(folders: [ReachableFolder], binaryPath: String) -> String {
        var text = "Music analysis scope: this server \(Folders.summary(folders)), fixed by the App Sandbox, and nothing else.\n\n"
        text += "  binary  \(binaryPath)\n  process pid \(ProcessInfo.processInfo.processIdentifier)"
        text += "\n\nFolders:\n"
        text += folders.map { folder in
            let privacy = folder.isProtectedByPrivacy ? "macOS asks for permission on first use" : "macOS asks for no permission"
            return "  \(folder.path) — \(folder.access), \(privacy)"
        }.joined(separator: "\n")
        text += """


            Analysis types: \(ToolCatalog.analysisTypeNames).
            Paging: limit \(ToolCatalog.limitRange.lowerBound)–\(ToolCatalog.limitRange.upperBound) \
            entries of each array, \(ToolCatalog.defaultLimit) by default.
            A call is cancelled after \(Int(ToolCatalog.callTimeout.components.seconds)) seconds.
            The framework has no availability or permission query of its own: a file it cannot \
            read is reported when it is analysed.

            Nothing was opened to produce this text, so it shows no permission dialog and cannot say whether \
            macOS lets this server into a folder. A tool that opens a file reports a refusal with the folder \
            named; then open System Settings → Privacy & Security → Files & Folders → apple-musicanalysis-mcp and \
            turn the folder on (add the server with + first if it is not listed). It takes effect at once. Before \
            macOS 27.3 that list cannot be edited, and the only way is Full Disk Access, which is the whole disk.
            """
        return text
    }
}
