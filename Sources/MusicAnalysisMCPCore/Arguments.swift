import Foundation

public final class Arguments {
    private let values: [String: Value]

    public private(set) var notices: [String] = []

    public init(_ values: [String: Value]?) {
        self.values = values ?? [:]
    }

    public func requireOnly(_ allowed: [String]) throws {
        let unknown = values.keys.filter { !allowed.contains($0) }.sorted()
        guard !unknown.isEmpty else { return }
        throw ToolError.unknownArguments(unknown, allowed: allowed)
    }

    private func given(_ name: String) -> Value? {
        guard let raw = values[name], !raw.isNull else { return nil }
        return raw
    }

    public func requiredString(_ name: String) throws -> String {
        guard let raw = given(name) else { throw ToolError.missingArgument(name) }
        guard let text = raw.stringValue else {
            throw ToolError.badArgument(name: name, reason: "text was expected")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ToolError.badArgument(name: name, reason: "it is empty")
        }
        return trimmed
    }

    public func int(_ name: String, default fallback: Int, in range: ClosedRange<Int>) throws -> Int
    {
        guard let raw = given(name) else { return fallback }
        guard let number = raw.intValue else {
            throw ToolError.badArgument(name: name, reason: "a whole number was expected")
        }
        return ToolStandard.clamp(number, to: range, argument: name, notices: &notices)
    }

    public func page() throws -> (limit: Int, offset: Int) {
        (
            try int("limit", default: ToolCatalog.defaultLimit, in: ToolCatalog.limitRange),
            try int("offset", default: 0, in: ToolCatalog.offsetRange)
        )
    }

    public func analysisKinds() throws -> Set<AnalysisKind> {
        guard let raw = given("analysisTypes") else {
            throw ToolError.missingArgument("analysisTypes")
        }
        guard case .array(let items) = raw else {
            throw ToolError.badArgument(name: "analysisTypes", reason: "a list was expected")
        }
        guard !items.isEmpty else {
            throw ToolError.badArgument(
                name: "analysisTypes",
                reason: "it is empty; name at least one of \(ToolCatalog.analysisTypeNames)")
        }
        var kinds: Set<AnalysisKind> = []
        for item in items {
            guard let name = item.stringValue, let kind = AnalysisKind(rawValue: name) else {
                throw ToolError.badArgument(
                    name: "analysisTypes",
                    reason:
                        "'\(ToolStandard.echo(item.stringValue ?? "not text"))' is not an analysis type; use \(ToolCatalog.analysisTypeNames)"
                )
            }
            kinds.insert(kind)
        }
        return kinds
    }
}
