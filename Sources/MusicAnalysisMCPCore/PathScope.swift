import Foundation

public struct ScopedPath: Sendable, Equatable, Hashable {
    public let path: String

    fileprivate init(path: String) {
        self.path = path
    }
}

public struct WriteScopedPath: Sendable, Equatable, Hashable {
    public let path: String

    fileprivate init(path: String) {
        self.path = path
    }
}

public struct PathScope: Sendable {
    private let resolver: any PathResolver

    public init(resolver: any PathResolver) {
        self.resolver = resolver
    }

    private static func normalise(_ path: String) -> String {
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    private static func followingAliases(_ path: String, includingLast: Bool) throws -> String {
        let expanded = UserHome.expandingTilde(in: path)
        guard expanded.hasPrefix("/") else { return path }
        let standardised = URL(fileURLWithPath: expanded).standardizedFileURL.path
        do {
            let followed = try FinderAlias.following(standardised, includingLast: includingLast)
            return followed == standardised ? path : followed
        } catch let problem as FinderAlias.Problem {
            throw ToolError.aliasNotFollowed(problem)
        }
    }

    private func canonical(_ raw: String, argument: String, followingLast: Bool) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ToolError.badArgument(name: argument, reason: "it is empty")
        }
        do {
            return Self.normalise(try resolver.canonicalise(try Self.followingAliases(trimmed, includingLast: followingLast)).path)
        } catch ToolError.badArgument(_, let reason) {
            throw ToolError.badArgument(name: argument, reason: reason)
        }
    }

    public func resolve(_ raw: String) throws -> ScopedPath {
        let path = try canonical(raw, argument: "path", followingLast: true)
        switch resolver.probe(path) {
        case .reachable: return ScopedPath(path: path)
        case .missing: throw ToolError.notFound(path: path)
        case .macOSRefused: throw ToolError.macOSRefused(path: path, writing: false)
        case .modeRefused: throw ToolError.filePermissionRefused(path: path, writing: false)
        }
    }

    public func resolveForWrite(_ raw: String) throws -> WriteScopedPath {
        let path = try canonical(raw, argument: "output_path", followingLast: false)
        guard !resolver.itemExists(path) else { throw ToolError.outputExists(path: path) }
        return WriteScopedPath(path: path)
    }
}
