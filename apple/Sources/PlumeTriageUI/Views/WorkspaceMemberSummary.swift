import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// 排序按钮出现时先精简未读数，完整说明始终提供给悬停和读屏。
package struct WorkspaceMemberSummary: View {
    @Environment(\.plumePalette) private var palette
    let members: String
    let unread: Int
    let localeCode: String
    let accent: Color

    package init(members: String, unread: Int, localeCode: String, accent: Color) {
        self.members = members
        self.unread = unread
        self.localeCode = localeCode
        self.accent = accent
    }

    package var body: some View {
        let unreadLabel = WorkspaceSpaceL10n.format("spaces.studio.unread_pill", localeCode: localeCode, Int64(unread))
        let fullLabel = unread > 0 ? "\(members) · \(unreadLabel)" : members
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                Text(members)
                if unread > 0 { Text("· \(unreadLabel)").foregroundStyle(accent) }
            }
            .fixedSize()
            if unread > 0 {
                HStack(spacing: 4) {
                    Text(members)
                    Image(systemName: "envelope.badge")
                    Text("\(unread)").monospacedDigit().foregroundStyle(accent)
                }
                .fixedSize()
            }
            Text(fullLabel).fixedSize(horizontal: false, vertical: true)
        }
        .plumeFont(PlumeTypography.timestamp)
        .foregroundStyle(palette.inkSecondary)
        .help(fullLabel)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fullLabel)
    }
}
