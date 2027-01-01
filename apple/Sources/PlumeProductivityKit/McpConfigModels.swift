import Foundation
import PlumeModels

public enum McpClientTarget: String, CaseIterable, Identifiable, Sendable, Codable {
    case claudeDesktop = "claude"
    case cursor = "cursor"
    case generic = "generic"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .claudeDesktop:
            McpConfigL10n.string("mcp.client.claude", localeCode: localeCode)
        case .cursor:
            McpConfigL10n.string("mcp.client.cursor", localeCode: localeCode)
        case .generic:
            McpConfigL10n.string("mcp.client.generic", localeCode: localeCode)
        }
    }

    public var configPathHint: String {
        switch self {
        case .claudeDesktop:
            "~/Library/Application Support/Claude/claude_desktop_config.json"
        case .cursor:
            "~/.cursor/mcp.json"
        case .generic:
            "mcp.json"
        }
    }
}

public struct McpPermissionProfile: Equatable, Hashable, Sendable, Codable {
    public var allowTriage: Bool
    public var allowSend: Bool
    public var maxBodyChars: Int

    public init(
        allowTriage: Bool = false,
        allowSend: Bool = false,
        maxBodyChars: Int = McpConfigBuilder.defaultMaxBodyChars
    ) {
        self.allowTriage = allowTriage
        self.allowSend = allowSend
        self.maxBodyChars = maxBodyChars
    }
}

public enum McpConnectionTarget: Equatable, Hashable, Sendable {
    case localSocket(path: String?)
    case remoteHttp(baseURL: String, tokenFilePath: String?)
}

public enum McpConfigBuilder {
    public static let defaultMaxBodyChars: Int = 8000
    public static let serverKey: String = "plume-mail"

    public static func resolveExecutablePath(
        bundleURL: URL = Bundle.main.bundleURL,
        fileManager: FileManager = .default
    ) -> String {
        let candidates = [
            bundleURL.appendingPathComponent("Contents/MacOS/plume").path,
            "/Applications/Plume Mail.app/Contents/MacOS/plume",
            "/opt/homebrew/bin/plume",
            "/usr/local/bin/plume",
        ]
        for path in candidates where fileManager.isExecutableFile(atPath: path) {
            return path
        }
        return "plume"
    }

    public static func buildArguments(
        connection: McpConnectionTarget,
        profile: McpPermissionProfile
    ) -> [String] {
        var args: [String] = []
        switch connection {
        case let .localSocket(path):
            if let trimmed = path?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trimmed.isEmpty {
                args.append(contentsOf: ["--socket", trimmed])
            }
        case let .remoteHttp(baseURL, tokenFilePath):
            let trimmedURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedURL.isEmpty {
                args.append(contentsOf: ["--url", trimmedURL])
                if let tf = tokenFilePath?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !tf.isEmpty {
                    args.append(contentsOf: ["--token-file", tf])
                }
            }
        }

        args.append("mcp")

        if profile.allowTriage {
            args.append("--allow-triage")
        }
        if profile.allowSend {
            args.append("--allow-send")
        }
        if profile.maxBodyChars > 0 && profile.maxBodyChars != defaultMaxBodyChars {
            args.append(contentsOf: ["--max-body-chars", String(profile.maxBodyChars)])
        }
        return args
    }

    private static func jsonStringLiteral(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(
            withJSONObject: [value],
            options: [.withoutEscapingSlashes]
        ),
            let arrayText = String(data: data, encoding: .utf8),
            arrayText.count >= 2
        else {
            return "\"\""
        }
        return String(arrayText.dropFirst().dropLast())
    }

    public static func buildJSON(
        target: McpClientTarget,
        executablePath: String,
        connection: McpConnectionTarget,
        profile: McpPermissionProfile
    ) -> String {
        let trimmedExe = executablePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let command = trimmedExe.isEmpty ? "plume" : trimmedExe
        let args = buildArguments(connection: connection, profile: profile)
        let encodedArgs = args.map(jsonStringLiteral)
        let singleLineArgs = "[\(encodedArgs.joined(separator: ", "))]"
        let singleLineArgsRow = "      \"args\": \(singleLineArgs)"
        let argsRow: String
        if singleLineArgsRow.count > 64 && encodedArgs.count > 1 {
            let indentedArgs = encodedArgs
                .map { "        \($0)" }
                .joined(separator: ",\n")
            argsRow = "      \"args\": [\n\(indentedArgs)\n      ]"
        } else {
            argsRow = singleLineArgsRow
        }

        var entryLines: [String] = []
        if target == .generic {
            entryLines.append("      \"type\": \"stdio\",")
        }
        entryLines.append("      \"command\": \(jsonStringLiteral(command)),")
        entryLines.append(argsRow)

        return [
            "{",
            "  \"mcpServers\": {",
            "    \(jsonStringLiteral(serverKey)): {",
            entryLines.joined(separator: "\n"),
            "    }",
            "  }",
            "}",
        ].joined(separator: "\n")
    }
}
