import PlumeProductivityKit

package struct McpConfigDisclosure {
    package var isExpanded = false
    package var selectedTarget: McpClientTarget = .claudeDesktop
    package var profile = McpPermissionProfile()

    package init() {}

    package var writeWarningKey: String? {
        switch (profile.allowTriage, profile.allowSend) {
        case (true, true):
            "mcp.permission.triage_and_send"
        case (true, false):
            "mcp.permission.triage"
        case (false, true):
            "mcp.permission.send"
        case (false, false):
            nil
        }
    }
}
