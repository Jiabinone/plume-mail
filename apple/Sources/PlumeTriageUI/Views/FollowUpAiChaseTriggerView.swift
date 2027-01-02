import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact Atelier pill button mounted inside `FollowUpRadarBarView` that owns the sheet
/// presentation state for the Follow-Up AI Cross-Language Chase Studio.
package struct FollowUpAiChaseTriggerView: View {
    @Bindable package var store: AppStore
    package let message: MessageSummary
    package let senderHint: FollowUpSenderHint?
    package let onOpenComposeDraft: (_ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage?) -> Void
    package let onFallbackNudge: () -> Void
    package let onExtendDays: (Int) -> Void
    package let onDone: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var isPresented: Bool = false
    @State private var isHovering: Bool = false

    package init(
        store: AppStore,
        message: MessageSummary,
        senderHint: FollowUpSenderHint? = nil,
        onOpenComposeDraft: @escaping (_ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage?) -> Void,
        onFallbackNudge: @escaping () -> Void,
        onExtendDays: @escaping (Int) -> Void,
        onDone: @escaping () -> Void
    ) {
        self.store = store
        self.message = message
        self.senderHint = senderHint
        self.onOpenComposeDraft = onOpenComposeDraft
        self.onFallbackNudge = onFallbackNudge
        self.onExtendDays = onExtendDays
        self.onDone = onDone
    }

    private var localeCode: String { store.effectiveLocaleCode }

    package var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(FollowUpAiChaseL10n.string("chase.trigger.label", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(
                    isHovering
                        ? palette.accentAi.opacity(palette.isDark ? 0.24 : 0.16)
                        : palette.accentAiSoft
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.42 : 0.28),
                    lineWidth: 1
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .onHover { isHovering = $0 }
        .help(FollowUpAiChaseL10n.string("chase.trigger.help", localeCode: localeCode))
        .accessibilityLabel(FollowUpAiChaseL10n.string("chase.trigger.help", localeCode: localeCode))
        .sheet(isPresented: $isPresented) {
            FollowUpAiChaseSheetView(
                store: store,
                message: message,
                senderHint: senderHint,
                onOpenComposeDraft: onOpenComposeDraft,
                onFallbackNudge: onFallbackNudge,
                onExtendDays: onExtendDays,
                onDone: onDone
            )
            .environment(\.plumePalette, palette)
        }
    }
}
