import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact `Settings -> AI` card surfacing the active Responses API / streaming protocol &
/// model badge and launching `AiStreamingWorkbenchSheetView`.
package struct AiStreamingWorkbenchSettingsCardView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var showWorkbenchSheet: Bool = false
    @State private var selectedPresetId: AiStreamingWorkbenchPresetId = .bilingualGlossaryTranslate

    package init(store: AppStore) {
        self.store = store
    }

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var locale: String { store.effectiveLocaleCode }

    private func t(_ key: String) -> String {
        AiStreamingWorkbenchL10n.string(key, localeCode: locale)
    }

    private var protocolBadgeText: String {
        if store.settings.ai.backend == .cli {
            return t("card.badge.cli")
        }
        return store.settings.ai.apiProtocol.localizedTitle(localeCode: locale)
    }

    private var activeModelLabel: String {
        if store.settings.ai.backend == .cli {
            let cliModel = store.settings.ai.cliModel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cliModel.isEmpty {
                return cliModel
            }
            return store.settings.ai.cliPreset.localizedTitle(localeCode: locale)
        }
        let model = store.settings.ai.model.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.isEmpty ? "gpt-4o-mini" : model
    }

    package var body: some View {
        SettingsSectionCard(
            title: t("card.title"),
            footer: t("card.footer"),
            headerAccessory: {
                headerBadges
            }
        ) {
            capabilityStrip

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    selectedPresetId = .responsesReasoningProbe
                    showWorkbenchSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(t("card.action.open"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()

                Button {
                    selectedPresetId = .bilingualGlossaryTranslate
                    showWorkbenchSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "character.book.closed")
                            .font(.system(size: 11, weight: .semibold))
                        Text(t("card.action.quick_glossary"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Spacer(minLength: 0)
            }
        }
        .sheet(isPresented: $showWorkbenchSheet) {
            AiStreamingWorkbenchSheetView(
                store: store,
                initialPresetId: selectedPresetId
            )
        }
    }

    private var headerBadges: some View {
        HStack(spacing: 6) {
            if isDemoActive && !store.settings.ai.enabled {
                Text(t("card.badge.demo"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            HStack(spacing: 4) {
                Circle()
                    .fill(store.settings.ai.enabled ? palette.accentSuccess : palette.accentAi)
                    .frame(width: 6, height: 6)
                Text(protocolBadgeText)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(store.settings.ai.enabled ? palette.accentSuccess : palette.accentAi)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(
                    store.settings.ai.enabled ? palette.accentSuccessSoft : palette.accentAiSoft
                )
            )

            Text(activeModelLabel)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var capabilityStrip: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            capabilityTile(
                icon: "brain.head.profile",
                title: t("card.kpi.reasoning"),
                value: t("card.kpi.reasoning_val"),
                tint: palette.accentAi,
                shape: shape
            )
            capabilityTile(
                icon: "character.book.closed",
                title: t("card.kpi.glossary"),
                value: t("card.kpi.glossary_val"),
                tint: palette.accentPrimary,
                shape: shape
            )
            capabilityTile(
                icon: "stop.circle",
                title: t("card.kpi.cancel"),
                value: t("card.kpi.cancel_val"),
                tint: palette.accentSuccess,
                shape: shape
            )
        }
    }

    private func capabilityTile(
        icon: String,
        title: String,
        value: String,
        tint: Color,
        shape: RoundedRectangle
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

/// Compact live telemetry metric pill rendered in the Streaming Workbench HUD strip.
struct AiStreamingTelemetryPill: View {
    let label: String
    let value: String
    let tint: Color

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

/// Collapsible Responses API thinking/reasoning trace panel for the Streaming Workbench.
struct AiStreamingReasoningDisclosureCard: View {
    let reasoningText: String
    let isReasoningActive: Bool
    let localeCode: String
    @Binding var isExpanded: Bool

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isPulsing: Bool = false
    @State private var isCopied: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var trimmed: String {
        reasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func t(_ key: String) -> String {
        AiStreamingWorkbenchL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                            .frame(width: 10)

                        ZStack {
                            if isReasoningActive {
                                Circle()
                                    .fill(palette.accentAi)
                                    .frame(width: 7, height: 7)
                                    .opacity(isPulsing ? 0.35 : 1.0)
                            } else {
                                Image(systemName: "brain.head.profile")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(palette.accentAi)
                            }
                        }
                        .frame(width: 14, height: 14)

                        Text(isReasoningActive ? t("reasoning.live") : t("reasoning.title"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(isReasoningActive ? palette.accentAi : palette.inkSecondary)

                        if !trimmed.isEmpty {
                            Text(AiStreamingWorkbenchL10n.format("reasoning.chars", localeCode: localeCode, Int64(trimmed.count)))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(palette.surfaceCard))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }

                        Spacer(minLength: PlumeMetrics.space2)

                        Text(isExpanded ? t("reasoning.collapse") : t("reasoning.expand"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()

                if !trimmed.isEmpty {
                    Button {
                        copyReasoning()
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                            Text(isCopied ? t("reasoning.copied") : t("reasoning.copy"))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.surfaceCard))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2)

            if isExpanded {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)

                HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(palette.accentAi.opacity(palette.isDark ? 0.55 : 0.42))
                        .frame(width: 2.5)

                    if trimmed.isEmpty {
                        HStack(spacing: PlumeMetrics.space2) {
                            ProgressView().controlSize(.mini)
                            Text(t("reasoning.waiting"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                        }
                    } else {
                        ScrollView {
                            Text(trimmed)
                                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                                .lineSpacing(3)
                                .foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 140)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space3)
                .padding(.vertical, PlumeMetrics.space2 + 2)
                .transition(PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion))
            }
        }
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                isReasoningActive
                    ? palette.accentAi.opacity(palette.isDark ? 0.45 : 0.30)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .onAppear { updatePulse() }
        .onChange(of: isReasoningActive) { _, _ in updatePulse() }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private func updatePulse() {
        guard isReasoningActive && !reduceMotion else {
            isPulsing = false
            return
        }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            isPulsing = true
        }
    }

    private func copyReasoning() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(trimmed, forType: .string)
        copyResetTask?.cancel()
        isCopied = true
        copyResetTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            await MainActor.run { isCopied = false }
        }
    }
}
