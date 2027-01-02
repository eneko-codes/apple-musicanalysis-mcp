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
        [ChosenFolders.tool(prefix: "musicanalysis"), status, analyze, export]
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

    private static let pathHelp = "Absolute path, or one starting with ~, of a local audio file."

    private static let analysisTypesProperty: Value = .object([
        "type": .string("array"),
        "description": .string(
            "The analyses to run."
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
        description: "Shows the folders the person chose for this server, the analysis types and the time limit.",
        inputSchema: object(properties: [:]),
        annotations: readOnly, effect: .read, on: "server")

    static let analyze = Tool(
        name: analyzeName,
        title: "Analyse an audio file",
        description: "Analyses one audio file for the analysis types given, a page of each array at a time.",
        inputSchema: object(
            properties: [
                "path": string("Audio file to analyse. \(pathHelp)"),
                "analysisTypes": analysisTypesProperty,
                "limit": integer(
                    "Entries of each array to return.",
                    minimum: limitRange.lowerBound, maximum: limitRange.upperBound,
                    default: defaultLimit),
                "offset": integer(
                    "Entries of each array to skip.",
                    minimum: offsetRange.lowerBound, maximum: offsetRange.upperBound, default: 0),
            ],
            required: ["path", "analysisTypes"]),
        annotations: readOnly, effect: .read, on: "audio file")

    static let export = Tool(
        name: exportName,
        title: "Export an audio analysis",
        description: "Analyses one audio file and writes the whole analysis to a new JSON file.",
        inputSchema: object(
            properties: [
                "path": string("Audio file to analyse. \(pathHelp)"),
                "analysisTypes": analysisTypesProperty,
                "output_path": string("Absolute path, or one starting with ~, of the new .json file."),
            ],
            required: ["path", "analysisTypes", "output_path"]),
        annotations: .init(
            readOnlyHint: false, destructiveHint: false, idempotentHint: false,
            openWorldHint: false),
        effect: .create, on: "analysis file")
}
