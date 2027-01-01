import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import PlumeProductivityKit
import PlumeTriageKit
import SwiftUI

/// 菜单顺序与通用设置卡片顺序一致。
enum GeneralSettingsSection: CaseIterable {
    case appearance, reading, swipeGestures, shortcuts, replyTemplates, verificationCodes
    case notificationRules, webhooks, focus, spotlight, sync, sending

    func title(localeCode: String) -> String {
        switch self {
        case .appearance: L10n.string("appearance.section", localeCode: localeCode)
        case .reading: L10n.string("reader.section", localeCode: localeCode)
        case .swipeGestures: SwipeTriageL10n.string("swipe.settings.section", localeCode: localeCode)
        case .shortcuts: KeyboardShortcutL10n.string("shortcuts.card.section", localeCode: localeCode)
        case .replyTemplates: ReplyTemplatesStudioL10n.string("card.section", localeCode: localeCode)
        case .verificationCodes: L10n.string("settings.otp.section", localeCode: localeCode)
        case .notificationRules: NotificationRulesL10n.string("notif_rules.card.section", localeCode: localeCode)
        case .webhooks: WebhookNotifierL10n.string("webhook.card.section", localeCode: localeCode)
        case .focus: FocusModeL10n.string("focus.settings.section", localeCode: localeCode)
        case .spotlight: SpotlightIndexingL10n.string("spotlight.settings.section", localeCode: localeCode)
        case .sync: L10n.string("settings.sync.section", localeCode: localeCode)
        case .sending: L10n.string("settings.sending_tempmail.section", localeCode: localeCode)
        }
    }
}

struct GeneralSettingsFooter: View {
    let localeCode: String
    let onNavigate: (GeneralSettingsSection) -> Void
    @Environment(\.plumePalette) private var palette

    nonisolated static func menuTitle(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? "跳转至" : "Jump to"
    }

    nonisolated static func compactSaveHint(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? "自动保存" : "Autosave on"
    }

    var body: some View {
        let saveHint = L10n.string("settings.autosave_hint", localeCode: localeCode)
        return SettingsFooterBar {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 12))
                .foregroundStyle(palette.inkTertiary)
                .accessibilityHidden(true)

            ViewThatFits(in: .horizontal) {
                Text(saveHint).fixedSize()
                Text(Self.compactSaveHint(localeCode: localeCode)).fixedSize()
            }
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkTertiary)
            .help(saveHint)
            .accessibilityLabel(saveHint)

            Spacer(minLength: 0)

            Menu {
                Button(L10n.string("detail.header.top", localeCode: localeCode)) {
                    onNavigate(.appearance)
                }
                Divider()
                ForEach(GeneralSettingsSection.allCases, id: \.self) { section in
                    Button(section.title(localeCode: localeCode)) {
                        onNavigate(section)
                    }
                }
            } label: {
                Text(Self.menuTitle(localeCode: localeCode))
            }
            .controlSize(.small)
            .menuOrder(.fixed)
            .fixedSize()
        }
    }
}
