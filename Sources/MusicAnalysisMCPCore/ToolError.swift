import Foundation

public enum ToolError: Error, Equatable {
    case missingArgument(String)
    case badArgument(name: String, reason: String)
    case notFound(path: String)
    case outputExists(path: String)
    case macOSRefused(path: String, writing: Bool)
    case filePermissionRefused(path: String, writing: Bool)
    case analysisFailed(caseName: String)
    case storeFailure(String)
    case unknownTool(String)
    case unknownArguments([String], allowed: [String])
    case timedOut(seconds: Int, writes: Bool)
    case aliasNotFollowed(FinderAlias.Problem)

    public var message: String {
        switch self {
        case .aliasNotFollowed(let problem):
            return problem.localizedDescription

        case .missingArgument(let name):
            return "Missing required argument '\(ToolStandard.echo(name))'."

        case .badArgument(let name, let reason):
            return "Argument '\(ToolStandard.echo(name))' is not valid: \(reason)"

        case .notFound(let path):
            return "Nothing exists at '\(ToolStandard.echo(path))'."

        case .outputExists(let path):
            return """
                '\(ToolStandard.echo(path))' already exists. This server never overwrites a \
                file: choose an output_path that does not exist.
                """

        case .macOSRefused(let path, let writing):
            return Self.macOSRefusal(path: path, writing: writing)

        case .filePermissionRefused(let path, let writing):
            return Self.filePermissionRefusal(path: path, writing: writing)

        case .analysisFailed(let caseName):
            return """
                Music Understanding failed with MusicUnderstandingError.\(ToolStandard.echo(caseName)).

                \(Self.explanation(of: caseName))
                """

        case .storeFailure(let detail):
            return "The system returned an error: \(ToolStandard.echo(detail))"

        case .unknownTool(let name):
            return "'\(ToolStandard.echo(name))' is not a tool of this server."

        case .unknownArguments(let unknown, let allowed):
            let names = unknown.prefix(Self.listedCandidates).map { "'\(ToolStandard.echo($0))'" }
                .joined(separator: ", ")
            let more =
                unknown.count > Self.listedCandidates
                ? " and \(unknown.count - Self.listedCandidates) more" : ""
            let accepted = allowed.isEmpty ? "none" : allowed.joined(separator: ", ")
            return "Not an argument: \(names)\(more). It accepts: \(accepted)."

        case .timedOut(let seconds, let writes):
            let consequence =
                writes
                ? "The call was abandoned and the analysis cancelled, but the file may still have been written: look at output_path, and beside it for a leftover .partial file, before trying again."
                : "The analysis was cancelled and nothing was changed."
            return """
                The call did not finish within \(seconds) seconds. \(consequence)

                Ask for fewer analysisTypes, or analyse a shorter file: analysis time grows \
                with the length of the audio.
                """
        }
    }

    static let listedCandidates = 5

    static func explanation(of caseName: String) -> String {
        switch caseName {
        case "invalidAsset":
            return "The file is not audio this framework can read, or holds no audio track."
        case "hasProtectedContent":
            return "The audio is protected by DRM and cannot be decoded for analysis."
        case "emptyAnalysisSet":
            return "No analysis type was requested."
        case "sessionInProgress":
            return "An analysis was already running on this session."
        case "internalError":
            return "An unexpected internal failure stopped the analysis."
        default:
            return "The framework reported a case this server does not know."
        }
    }
}

extension ToolError {
    static func macOSRefusal(path: String, writing: Bool, home: String = UserHome.path) -> String {
        let folders = Folders.reachable(home: home)
        let reach = "The App Sandbox, which macOS enforces, decides what this server can reach: it can \(Folders.summary(folders))."
        guard let folder = Folders.containing(path, in: folders) else {
            let advice = writing ? "Give an output_path inside ~/Downloads." : "Copy the file into one of those folders and pass its new path."
            return "macOS refused access to '\(ToolStandard.echo(path))': it is outside the folders this server can reach. \(reach) \(advice)"
        }
        if writing && !folder.canCreateFiles {
            return """
                macOS refused access to '\(ToolStandard.echo(path))': it is inside \(Folders.shortName(folder)), which this server \
                can only read. \(reach) Give an output_path inside ~/Downloads.
                """
        }
        guard folder.isProtectedByPrivacy else {
            return """
                macOS refused access to '\(ToolStandard.echo(path))' although it is inside \(Folders.shortName(folder)), which the \
                sandbox allows. The file or its folder may carry a system flag such as Locked in Finder's Get Info, or an access \
                control entry that denies this server.
                """
        }
        return """
            macOS refused access to '\(ToolStandard.echo(path))' although it is inside \(Folders.shortName(folder)), which the \
            sandbox allows. That is macOS's privacy permission, not the file's own permissions: open System Settings → Privacy & \
            Security → Files & Folders → apple-musicanalysis-mcp and turn on \(folder.name). It takes effect at once.
            """
    }

    static func filePermissionRefusal(path: String, writing: Bool) -> String {
        let doing = writing ? "create a file in its folder" : "read it"
        return """
            The file's own permissions do not let this account \(doing): '\(ToolStandard.echo(path))'. macOS reported an ordinary \
            permission error, not a sandbox or privacy refusal, so System Settings is not the fix. Change the permissions of \
            the \(writing ? "folder" : "file"), for example in Finder's Get Info → Sharing & Permissions.
            """
    }
}
