import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

private func parseJSONObject(_ json: String) throws -> [String: Any] {
    let data = try #require(json.data(using: .utf8))
    let obj = try JSONSerialization.jsonObject(with: data)
    return try #require(obj as? [String: Any])
}

@Test func generatesValidMcpServersJsonForAllClientTargets() throws {
    for target in McpClientTarget.allCases {
        let json = McpConfigBuilder.buildJSON(
            target: target,
            executablePath: "/usr/local/bin/plume",
            connection: .localSocket(path: nil),
            profile: McpPermissionProfile()
        )
        let root = try parseJSONObject(json)
        let servers = try #require(root["mcpServers"] as? [String: Any])
        let entry = try #require(servers["plume-mail"] as? [String: Any])

        #expect(entry["command"] as? String == "/usr/local/bin/plume")
        #expect(entry["args"] as? [String] == ["mcp"])
        if target == .generic {
            #expect(entry["type"] as? String == "stdio")
        } else {
            #expect(entry["type"] == nil)
        }
    }
}

@Test func includesOptInPermissionFlagsAndCustomMaxBodyChars() throws {
    let json = McpConfigBuilder.buildJSON(
        target: .cursor,
        executablePath: "/Applications/Plume Mail.app/Contents/MacOS/plume",
        connection: .localSocket(path: "/tmp/custom.sock"),
        profile: McpPermissionProfile(allowTriage: true, allowSend: true, maxBodyChars: 4000)
    )
    let root = try parseJSONObject(json)
    let servers = try #require(root["mcpServers"] as? [String: Any])
    let entry = try #require(servers["plume-mail"] as? [String: Any])

    #expect(
        entry["args"] as? [String] == [
            "--socket", "/tmp/custom.sock",
            "mcp",
            "--allow-triage",
            "--allow-send",
            "--max-body-chars", "4000",
        ]
    )
}

@Test func buildsRemoteHttpArgumentsWithOptionalTokenFile() throws {
    let json = McpConfigBuilder.buildJSON(
        target: .claudeDesktop,
        executablePath: "  ",
        connection: .remoteHttp(
            baseURL: "https://mail.example.com",
            tokenFilePath: "~/.plume/api.token"
        ),
        profile: McpPermissionProfile(allowTriage: true, allowSend: false)
    )
    let root = try parseJSONObject(json)
    let servers = try #require(root["mcpServers"] as? [String: Any])
    let entry = try #require(servers["plume-mail"] as? [String: Any])

    #expect(entry["command"] as? String == "plume")
    #expect(
        entry["args"] as? [String] == [
            "--url", "https://mail.example.com",
            "--token-file", "~/.plume/api.token",
            "mcp",
            "--allow-triage",
        ]
    )
}

@Test func mcpConfigL10nHasExactEnAndZhHansParity() {
    let enKeys = Set(McpConfigL10n.enTable.keys)
    let zhKeys = Set(McpConfigL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let enVal = McpConfigL10n.string(key, localeCode: "en")
        let zhVal = McpConfigL10n.string(key, localeCode: "zh-Hans")
        #expect(!enVal.isEmpty)
        #expect(!zhVal.isEmpty)
        #expect(enVal.contains("%@") == zhVal.contains("%@"))
    }

    for target in McpClientTarget.allCases {
        #expect(!target.localizedTitle(localeCode: "en").isEmpty)
        #expect(!target.localizedTitle(localeCode: "zh-Hans").isEmpty)
        #expect(!target.configPathHint.isEmpty)
    }

    let formatted = McpConfigL10n.format("mcp.connection.remote_hint", localeCode: "zh-Hans", "https://mail.example.com")
    #expect(formatted.contains("https://mail.example.com"))

    // Footer must not contain raw markdown backticks since SwiftUI renders String literally
    #expect(!McpConfigL10n.string("mcp.section.footer", localeCode: "en").contains("`"))
    #expect(!McpConfigL10n.string("mcp.section.footer", localeCode: "zh-Hans").contains("`"))
}

@Test func formatsLongSocketArgsAcrossMultipleIndentedLinesWhileStayingValidJson() throws {
    let shortJson = McpConfigBuilder.buildJSON(
        target: .claudeDesktop,
        executablePath: "/usr/local/bin/plume",
        connection: .localSocket(path: nil),
        profile: McpPermissionProfile()
    )
    #expect(shortJson.contains("\"args\": [\"mcp\"]"))

    let longSocketPath = "/Users/example-developer/Library/Application Support/PlumeMail/runtime/plume-daemon-custom.sock"
    let longJson = McpConfigBuilder.buildJSON(
        target: .claudeDesktop,
        executablePath: "/Applications/Plume Mail.app/Contents/MacOS/plume",
        connection: .localSocket(path: longSocketPath),
        profile: McpPermissionProfile(allowTriage: true)
    )
    #expect(longJson.contains("\"args\": [\n"))
    #expect(longJson.contains("        \"--socket\",\n"))
    #expect(longJson.contains("        \"\(longSocketPath)\",\n"))

    let root = try parseJSONObject(longJson)
    let servers = try #require(root["mcpServers"] as? [String: Any])
    let entry = try #require(servers["plume-mail"] as? [String: Any])
    #expect(entry["args"] as? [String] == ["--socket", longSocketPath, "mcp", "--allow-triage"])
}
