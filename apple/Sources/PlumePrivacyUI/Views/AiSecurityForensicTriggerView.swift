import Observation
import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Shared `@MainActor` host allowing security shield popovers to dismiss cleanly before
/// presenting the modal `AiSecurityForensicSheetView` on the stable parent container.
@MainActor
@Observable
package final class AiSecurityForensicSheetHost {
    package static let shared = AiSecurityForensicSheetHost()

    package var activeDetail: MessageDetail? = nil

    private init() {}

    package func present(_ detail: MessageDetail) {
        activeDetail = detail
    }
}

/// Presentation style for the AI Security Forensic Explainer trigger button.
package enum AiSecurityForensicTriggerStyle: Sendable {
    case bannerPill
    case popoverAction
}

/// Self-contained trigger button owning the forensic sheet state so host views
/// (`MessageDetailView+Security.swift`) require no extra stored properties.
package struct AiSecurityForensicTriggerView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let style: AiSecurityForensicTriggerStyle
    package let onExternalPresent: (() -> Void)?
    package let onApplyDomainPolicy: (String, DomainTrustLevel) async -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showSheet = false
    @State private var isHovered = false

    private var localeCode: String { store.effectiveLocaleCode }

    package init(
        store: AppStore,
        detail: MessageDetail,
        style: AiSecurityForensicTriggerStyle,
        onExternalPresent: (() -> Void)? = nil,
        onApplyDomainPolicy: @escaping (String, DomainTrustLevel) async -> Void
    ) {
        self.store = store
        self.detail = detail
        self.style = style
        self.onExternalPresent = onExternalPresent
        self.onApplyDomainPolicy = onApplyDomainPolicy
    }

    @ViewBuilder
    package var body: some View {
        let content = Group {
            switch style {
            case .bannerPill:
                bannerPillButton
            case .popoverAction:
                popoverActionButton
            }
        }
        if onExternalPresent == nil {
            content.sheet(isPresented: $showSheet) {
                AiSecurityForensicSheetView(
                    store: store,
                    detail: detail,
                    onApplyDomainPolicy: onApplyDomainPolicy
                )
            }
        } else {
            content
        }
    }

    private func triggerAction() {
        if let onExternalPresent {
            onExternalPresent()
        } else {
            showSheet = true
        }
    }

    private var bannerPillButton: some View {
        Button {
            triggerAction()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(l("ai_sec.trigger.banner_pill"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(isHovered ? palette.accentAiSoft.opacity(1.25) : palette.accentAiSoft)
            )
            .overlay(
                Capsule()
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.42 : 0.28), lineWidth: 1)
            )
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .onHover { isHovered = $0 }
        .help(l("ai_sec.trigger.banner_pill_help"))
        .accessibilityLabel(l("ai_sec.trigger.banner_pill"))
    }

    private var popoverActionButton: some View {
        Button {
            triggerAction()
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                        .fill(palette.accentAiSoft)
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(l("ai_sec.trigger.popover_title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(l("ai_sec.trigger.popover_subtitle"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isHovered ? palette.surfaceHover : palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        isHovered
                            ? palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24)
                            : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .onHover { isHovered = $0 }
        .help(l("ai_sec.trigger.popover_help"))
        .accessibilityLabel(l("ai_sec.trigger.popover_title"))
    }

    private func l(_ key: String) -> String {
        AiSecurityForensicL10n.string(key, localeCode: localeCode)
    }
}
