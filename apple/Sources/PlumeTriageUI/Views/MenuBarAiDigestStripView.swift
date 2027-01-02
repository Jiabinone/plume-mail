import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact Atelier AI Micro-Digest strip mounted inside the Menu Bar popover.
package struct MenuBarAiDigestStripView: View {
    package let digest: MenuBarAiMicroDigest?
    package let isLoading: Bool
    package let errorMessage: String?
    package let targetLanguage: MenuBarAiTargetLanguage
    package let isAiEnabled: Bool
    package let isDemoMode: Bool
    package let localeCode: String
    package let onSelectTargetLanguage: (MenuBarAiTargetLanguage) -> Void
    package let onRefresh: () -> Void
    package let onDismiss: () -> Void
    package let onOpenTopPick: (String) -> Void
    package let onQuickReplyTopPick: (String) -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var refreshHovered: Bool = false
    @State private var dismissHovered: Bool = false

    package init(
        digest: MenuBarAiMicroDigest?,
        isLoading: Bool,
        errorMessage: String?,
        targetLanguage: MenuBarAiTargetLanguage,
        isAiEnabled: Bool,
        isDemoMode: Bool,
        localeCode: String,
        onSelectTargetLanguage: @escaping (MenuBarAiTargetLanguage) -> Void,
        onRefresh: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onOpenTopPick: @escaping (String) -> Void,
        onQuickReplyTopPick: @escaping (String) -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.digest = digest
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.targetLanguage = targetLanguage
        self.isAiEnabled = isAiEnabled
        self.isDemoMode = isDemoMode
        self.localeCode = localeCode
        self.onSelectTargetLanguage = onSelectTargetLanguage
        self.onRefresh = onRefresh
        self.onDismiss = onDismiss
        self.onOpenTopPick = onOpenTopPick
        self.onQuickReplyTopPick = onQuickReplyTopPick
        self.onOpenAiSettings = onOpenAiSettings
    }

    private func lc(_ key: String) -> String {
        MenuBarAiL10n.string(key, localeCode: localeCode)
    }

    private func lcf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = MenuBarAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: lc(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var urgencyTint: Color {
        switch digest?.urgency {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low, .none: palette.accentAi
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 9, leading: 10, bottom: 9, trailing: 10),
            elevation: .card,
            accentBarColor: urgencyTint,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 - 1) {
                headerRow

                if isLoading && digest == nil {
                    loadingRow
                } else if let digest {
                    digestBody(digest)
                }

                if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                if !isAiEnabled && !isDemoMode {
                    aiDisabledRow
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(lc("menubar.ai.digest.title"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let digest {
                badgeCapsule(
                    digest.urgency.localizedTitle(localeCode: localeCode),
                    fg: urgencyTint,
                    bg: urgencyTint.opacity(palette.isDark ? 0.22 : 0.12)
                )

                if digest.isDemo {
                    badgeCapsule(
                        lc("menubar.ai.digest.demo_badge"),
                        fg: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                } else if !digest.isAiGenerated {
                    badgeCapsule(
                        lc("menubar.ai.digest.offline_badge"),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }
            }

            Spacer(minLength: 2)

            languageMenu

            Button(action: onRefresh) {
                Group {
                    if isLoading {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.62)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10, weight: .semibold))
                    }
                }
                .foregroundStyle(refreshHovered ? palette.inkPrimary : palette.inkSecondary)
                .frame(width: 20, height: 20)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                        .fill(refreshHovered ? palette.surfaceHover : Color.clear)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
            .focusEffectDisabled()
            .disabled(isLoading)
            .onHover { refreshHovered = $0 }
            .help(lc("menubar.ai.digest.refresh_help"))

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(dismissHovered ? palette.inkPrimary : palette.inkTertiary)
                    .frame(width: 20, height: 20)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(dismissHovered ? palette.surfaceHover : Color.clear)
                    )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
            .focusEffectDisabled()
            .onHover { dismissHovered = $0 }
            .help(lc("menubar.ai.digest.dismiss_help"))
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(MenuBarAiTargetLanguage.allCases) { lang in
                Button {
                    onSelectTargetLanguage(lang)
                } label: {
                    HStack {
                        Text(lang.displayLabel(localeCode: localeCode))
                        if lang == targetLanguage {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Text(targetLanguage.resolvedTag(for: localeCode))
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentAiSoft))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var loadingRow: some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.75)
            Text(lc("menubar.ai.digest.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 3)
    }

    @ViewBuilder
    private func digestBody(_ digest: MenuBarAiMicroDigest) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(digest.headline)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if digest.urgentCount > 0 {
                    Text(lcf("menubar.ai.digest.urgent_count", Int64(digest.urgentCount)))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.accentDanger)
                }
            }

            Text(digest.summary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            if let pickId = digest.topPickMessageId {
                topPickCard(digest: digest, messageId: pickId)
                    .padding(.top, 2)
            }
        }
    }

    private func topPickCard(digest: MenuBarAiMicroDigest, messageId: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(palette.accentAi)
                Text(lc("menubar.ai.digest.top_pick"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                if let sender = digest.topPickSender, !sender.isEmpty {
                    Text("· \(sender)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
            }

            if let subject = digest.topPickSubject, !subject.isEmpty {
                Text(subject)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }

            if let reason = digest.topPickReason, !reason.isEmpty {
                Text(reason)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }

            HStack(spacing: 6) {
                Button {
                    onOpenTopPick(messageId)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(lc("menubar.ai.digest.open_pick"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(shape.fill(palette.surfaceCardElevated))
                    .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()

                Button {
                    onQuickReplyTopPick(messageId)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(lc("menubar.ai.digest.quick_reply_pick"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(shape.fill(palette.accentAi))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()

                Spacer(minLength: 0)
            }
            .padding(.top, 1)
        }
        .padding(7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer(minLength: 2)
            Button(lc("menubar.ai.digest.retry"), action: onRefresh)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }

    private var aiDisabledRow: some View {
        HStack(spacing: 6) {
            Text(lc("menubar.ai.digest.ai_disabled_hint"))
                .font(.system(size: 10))
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Spacer(minLength: 2)
            Button(lc("menubar.ai.digest.open_settings"), action: onOpenAiSettings)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .buttonStyle(.plain)
        }
    }

    private func badgeCapsule(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }
}
