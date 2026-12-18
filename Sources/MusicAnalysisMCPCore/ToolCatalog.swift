import Foundation

public enum ToolCatalog {

    public static let statusName = "musicanalysis_status"
    public static let analyzeName = "musicanalysis_analyze"
    public static let exportName = "musicanalysis_export"

    public static let offsetRange = 0...10_000_000
    public static let limitRange = 1...50
    public static let defaultLimit = 20

    public static let callTimeout = Duration.seconds(170)
    public static let outputExtension = "json"

    public static var analysisTypeNames: String {
        AnalysisKind.allCases.map(\.rawValue).joined(separator: ", ")
    }

    static func argumentNames(of name: String) -> [String] {
        guard let tool = all().first(where: { $0.name == name }),
            case .object(let schema) = tool.inputSchema,
            case .object(let properties)? = schema["properties"]
        else { return [] }
        return properties.keys.sorted()
    }

    public static func all() -> [Tool] {
        [status, analyze, export]
    }

    private static func object(properties: [String: Value], required: [String] = []) -> Value {
        var schema: [String: Value] = [
            "type": .string("object"),
            "properties": .object(properties),
        ]
        if !required.isEmpty {
            schema["required"] = .array(required.map { .string($0) })
        }
        schema["additionalProperties"] = .bool(false)
        return .object(schema)
    }

    private static func string(_ description: String) -> Value {
        .object(["type": .string("string"), "description": .string(description)])
    }

    private static func integer(
        _ description: String, minimum: Int, maximum: Int, default fallback: Int
    ) -> Value {
        .object([
            "type": .string("integer"), "description": .string(description),
            "minimum": .int(minimum), "maximum": .int(maximum), "default": .int(fallback),
        ])
    }

    private static let pathHelp = """
        Absolute path, or one starting with ~, of a local audio file inside ~/Desktop, \
        ~/Documents, ~/Code, ~/Downloads or ~/Music. Symlinks are followed and the file the link \
        leads to must be inside one of those folders.
        """

    private static let analysisTypesProperty: Value = .object([
        "type": .string("array"),
        "description": .string(
            "The analyses to run, at least one. Only these are computed; the others come back null."
        ),
        "items": .object([
            "type": .string("string"),
            "enum": .array(AnalysisKind.allCases.map { .string($0.rawValue) }),
        ]),
        "minItems": .int(1),
        "uniqueItems": .bool(true),
    ])

    private static let readOnly = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)

    static let status = Tool(
        name: statusName,
        title: "Music analysis folders",
        description: """
            Names the folders this server reaches and what it can do in each, the analysis types, the paging limits and the time limit of a call. It opens no folder, reads no file and starts no analysis.

            Returns text: the folders (path, access, which is read only or read and create new files, and whether macOS asks for permission on first use), this server's program path and process number, the analysis types, the page size range and default (entries of each array), the time limit in seconds, and where to turn a refused folder on in System Settings.
            """,
        inputSchema: object(properties: [:]),
        annotations: readOnly, effect: .read, on: "server")

    static let analyze = Tool(
        name: analyzeName,
        title: "Analyse an audio file",
        description: """
            Analyses one audio file with MusicUnderstandingSession.analyze(for:), running only \
            the analysisTypes given. It writes nothing.

            Returns Apple's SessionResult with a member for each analysis type and null for \
            the types not asked for. Every time is in seconds; a range is {start, duration}; a value that is not a \
            finite number (loudness of silence is minus infinity) is null. \
            rhythm: beats and bars (start times) and beatsPerMinute, a single value that may be \
            null and is never paged. key: ranges, each {range, value: {tonic, mode}}, where tonic \
            is Apple's case name (a, cSharp, dFlat) and mode is major or minor; a piece with \
            several ranges is in each key over its range. loudness: integrated and peak, each \
            {time, value} (LUFS and dB, time in seconds from the start of the file), and momentary \
            (400 ms window) and shortTerm (3 s window) in LUFS, each advancing 100 ms. pace: ranges \
            with a value in perceptual events per minute, which is not BPM. structure: sections, \
            segments and phrases, plain time ranges that carry no label such as verse or chorus. \
            instrumentActivity: for each of vocal, drum, bass and other, ranges (null when the \
            framework gives none) and activity, {time, value} from 0.0 to 1.0 at the times the \
            framework chose. The result holds no total duration of the audio. Each array is as \
            Apple returned it, in time order and never averaged or reduced, \(defaultLimit) \
            entries to a page.

            Refuses audio that Music Understanding cannot read, or that DRM protects; a call \
            that has not finished within \(Int(callTimeout.components.seconds)) seconds is \
            cancelled.
            """,
        inputSchema: object(
            properties: [
                "path": string("Audio file to analyse. \(pathHelp)"),
                "analysisTypes": analysisTypesProperty,
                "limit": integer(
                    "How many entries of each array to return, \(limitRange.lowerBound)–\(limitRange.upperBound).",
                    minimum: limitRange.lowerBound, maximum: limitRange.upperBound,
                    default: defaultLimit),
                "offset": integer(
                    "How many entries of each array to skip, to reach the next page.",
                    minimum: offsetRange.lowerBound, maximum: offsetRange.upperBound, default: 0),
            ],
            required: ["path", "analysisTypes"]),
        annotations: readOnly, effect: .read, on: "audio file")

    static let export = Tool(
        name: exportName,
        title: "Export an audio analysis",
        description: """
            Analyses one audio file with MusicUnderstandingSession.analyze(for:) and writes \
            the whole SessionResult, as Apple encodes it, to one new JSON file in ~/Downloads. Before \
            it analyses, it creates and removes an empty probe file in the folder of output_path, \
            to be sure the folder can be written. Then it writes a temporary file ending in .partial \
            in that folder, moves it into place and removes it if anything fails; deleting the new \
            file undoes the call. A file never gets overwritten.

            Returns text: the file created (name, size in bytes and path), the audio file it was made from and the analysis types. In the file a time is a CMTime \
            as Apple encodes it: value, timescale, flags and epoch; a value that is not a \
            finite number is written as the text Infinity, -Infinity or NaN.

            Refuses an output_path that already exists, or that does not end in .json.
            """,
        inputSchema: object(
            properties: [
                "path": string("Audio file to analyse. \(pathHelp)"),
                "analysisTypes": analysisTypesProperty,
                "output_path": string(
                    """
                    Absolute path, or one starting with ~, of the new .json file, inside ~/Downloads. \
                    It must not exist and its folder must.
                    """),
            ],
            required: ["path", "analysisTypes", "output_path"]),
        annotations: .init(
            readOnlyHint: false, destructiveHint: false, idempotentHint: false,
            openWorldHint: false),
        effect: .create, on: "analysis file")
}
