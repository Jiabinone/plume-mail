import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact, zero-noise Reader banner surfaced inside `MessageDetailView+Header` only when
/// deterministic contract/terms signals are detected (or for contract-featured `--demo` emails).
package struct ContractRedlineAiBannerView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenReplyDraft: (_ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage?) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showStudioSheet: Bool = false

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenReplyDraft: @escaping (_ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage?) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenReplyDraft = onOpenReplyDraft
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var detection: ContractSignalDetection {
        ContractRedlineAiEngine.detectSignal(
            subject: detail.summary.subject,
            body: detail.textBody,
            isDemo: isDemoActive,
            messageId: detail.summary.id
        )
    }

    private func s(_ key: String) -> String {
        ContractRedlineAiL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        if detection.isDetected {
            bannerStrip
                .transition(PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion))
                .sheet(isPresented: $showStudioSheet) {
                    ContractRedlineAiStudioSheetView(
                        store: store,
                        detail: detail,
                        detection: detection,
                        onOpenReplyDraft: onOpenReplyDraft
                    )
                }
        }
    }

    private var bannerStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                    .fill(palette.accentAiSoft)
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 24, height: 24)

            HStack(spacing: 6) {
                Text(s("contract_ai.banner.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                pillBadge(
                    text: detection.documentTypeHint,
                    foreground: palette.accentAi,
                    background: palette.accentAiSoft
                )

                pillBadge(
                    text: ContractRedlineAiL10n.formatted(
                        "contract_ai.banner.signals_count",
                        localeCode: localeCode,
                        Int64(detection.signalCount)
                    ),
                    foreground: palette.accentWarning,
                    background: palette.accentWarningSoft
                )

                if detection.isDemoTrigger {
                    pillBadge(
                        text: s("contract_ai.banner.demo_badge"),
                        foreground: palette.inkSecondary,
                        background: palette.surfaceSubtle
                    )
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: s("contract_ai.banner.open_studio"),
                systemImage: "sparkles",
                prominentTint: palette.accentAi,
                horizontalPadding: 10
            ) {
                showStudioSheet = true
            }
            .help(s("contract_ai.banner.help"))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            Text(
                verbatim: ContractRedlineAiL10n.formatted(
                    "contract_ai.banner.a11y",
                    localeCode: localeCode,
                    detection.documentTypeHint,
                    Int64(detection.signalCount)
                )
            )
        )
    }

    private func pillBadge(text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
            .fixedSize(horizontal: true, vertical: false)
    }
}
