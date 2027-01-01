import PlumeProductivityKit
import PlumeProductivityUI
import Testing

@Suite
struct AiSettingsPresentationTests {
    @Test func mcpStartsCollapsedWithReadOnlyAccess() {
        let disclosure = McpConfigDisclosure()
        #expect(!disclosure.isExpanded)
        #expect(disclosure.selectedTarget == .claudeDesktop)
        #expect(disclosure.profile == McpPermissionProfile())
        #expect(disclosure.writeWarningKey == nil)
    }

    @Test func mcpRetainsClientPermissionsAndWarningWhenCollapsed() {
        let cases = [
            (McpPermissionProfile(allowTriage: true), "mcp.permission.triage", ["mcp", "--allow-triage"]),
            (McpPermissionProfile(allowSend: true), "mcp.permission.send", ["mcp", "--allow-send"]),
            (
                McpPermissionProfile(allowTriage: true, allowSend: true),
                "mcp.permission.triage_and_send",
                ["mcp", "--allow-triage", "--allow-send"]
            ),
        ]

        for (profile, warningKey, expectedArguments) in cases {
            var disclosure = McpConfigDisclosure()
            disclosure.selectedTarget = .cursor
            disclosure.profile = profile

            for isExpanded in [true, false] {
                disclosure.isExpanded = isExpanded
                #expect(disclosure.selectedTarget == .cursor)
                #expect(disclosure.writeWarningKey == warningKey)
                #expect(McpConfigBuilder.buildArguments(
                    connection: .localSocket(path: nil),
                    profile: disclosure.profile
                ) == expectedArguments)
            }
        }
    }

    @Test func mcpDisclosureLabelsAndWarningsAreBilingual() {
        #expect(Set(McpConfigL10n.enTable.keys) == Set(McpConfigL10n.zhHansTable.keys))
        for key in ["mcp.preview.expand", "mcp.preview.collapse"] {
            let zh = McpConfigL10n.string(key, localeCode: "zh-Hans")
            #expect(zh.count <= 4)
            #expect(McpConfigL10n.string(key, localeCode: "en") != key)
        }
        for locale in ["en", "zh-Hans"] {
            let warnings = ["mcp.permission.triage", "mcp.permission.send", "mcp.permission.triage_and_send"]
            let localized = warnings.map { McpConfigL10n.string($0, localeCode: locale) }
            #expect(Set(localized).count == 3)
            #expect(Set(localized).isDisjoint(with: warnings))
        }
    }
}
