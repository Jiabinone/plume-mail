import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Plume Atelier studio sheet (`680×560` min) for confidential watermark sensitivity classification,
/// bilingual vector stamp configuration, and back-translated NDA non-forwarding notices.
struct ComposeWatermarkAiStudioSheetView: View {
    let store: AppStore?
    let attachment: ComposeAttachment?
    let localeCode: String
    let isDemoActive: Bool
    let report: ComposeWatermarkAiReport?
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var tone: WatermarkNoticeTone
    let isAnalyzing: Bool
    let errorMessage: String?
    let onRunAnalysis: () async -> Void
    let onApplyRecommendation: (WatermarkAiRecommendation) -> Void
    let onInsertCoverNote: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editedNoticeText: String = ""
    @State private var appliedWatermarkFeedback: Bool = false
    @State private var toastText: String? = nil
    @State private var toastTask: Task<Void, Never>? = nil

    private var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }
    private var isLocalEndpoint: Bool { store?.settings.ai.isLocalEndpoint ?? false }
    private var endpointHost: String { store?.settings.ai.endpointDisplayHost ?? "AI" }
    private var isCloudBlockedByPrivacy: Bool {
        (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint
    }

    private func l(_ key: String) -> String {
        ComposeWatermarkAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ComposeWatermarkAiL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners
                    if let report {
                        sensitivityCard(report)
                        recommendationCard(report)
                        bilingualNoticeComparisonCard(report)
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(minWidth: 680, idealWidth: 720, minHeight: 560, idealHeight: 600)
        .background(palette.canvasDetail)
        .task {
            if report == nil {
                await onRunAnalysis()
            }
            syncNoticeFromReport()
        }
        .onChange(of: report) { _, _ in
            syncNoticeFromReport()
        }
        .onChange(of: targetLanguage) { _, _ in
            Task { await onRunAnalysis() }
        }
        .onChange(of: tone) { _, _ in
            Task { await onRunAnalysis() }
        }
        .onDisappear {
            toastTask?.cancel()
            toastTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "seal.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("wm_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if let tier = report?.tier {
                        pillBadge(
                            tier.localizedTitle(localeCode: localeCode),
                            fg: palette.accentPrimary,
                            bg: palette.accentPrimarySoft
                        )
                    }
                }
                Text(l("wm_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            provenancePill

            Button(l("wm_ai.studio.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var provenancePill: some View {
        if report?.usedLiveAi == true && isAiEnabled && !isCloudBlockedByPrivacy {
            let text = isLocalEndpoint
                ? lf("wm_ai.studio.provenance_local", endpointHost)
                : lf("wm_ai.studio.provenance_ai", endpointHost)
            pillBadge(
                text,
                fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
            )
        } else if isDemoActive {
            pillBadge(l("wm_ai.studio.provenance_demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("wm_ai.studio.provenance_offline"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Picker(l("wm_ai.studio.target_lang"), selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .frame(width: 118)

            HStack(spacing: 4) {
                ForEach(WatermarkNoticeTone.allCases) { item in
                    let selected = tone == item
                    let shape = Capsule()
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            tone = item
                        }
                    } label: {
                        Text(item.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(selected ? .semibold : .medium)
                            .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(shape.fill(selected ? palette.accentPrimarySoft : palette.surfaceCard))
                            .overlay(
                                shape.strokeBorder(
                                    selected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                                    lineWidth: 0.75
                                )
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .focusEffectDisabled()
                }
            }

            Spacer(minLength: PlumeMetrics.space1)

            Button {
                Task { await onRunAnalysis() }
            } label: {
                HStack(spacing: 4) {
                    if isAnalyzing {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(l(isAnalyzing ? "wm_ai.studio.analyzing" : "wm_ai.studio.reanalyze"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isAnalyzing)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    // MARK: - Banners & Content Cards

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerView(
                icon: "lock.shield",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("wm_ai.studio.banner_privacy_title"),
                subtitle: l("wm_ai.studio.banner_privacy_subtitle")
            )
        } else if !isAiEnabled && !isDemoActive {
            bannerView(
                icon: "sparkles.rectangle.stack",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("wm_ai.studio.banner_disabled_title"),
                subtitle: l("wm_ai.studio.banner_disabled_subtitle")
            )
        }
        if let errorMessage, !errorMessage.isEmpty {
            bannerView(
                icon: "exclamationmark.triangle.fill",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: lf("wm_ai.studio.error_fmt", errorMessage),
                subtitle: nil
            )
        }
    }

    private func sensitivityCard(_ report: ComposeWatermarkAiReport) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                Image(systemName: report.tier.sfSymbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)

                if let att = attachment {
                    Text(lf("wm_ai.studio.attachment_fmt", att.filename))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 4)

                pillBadge(
                    ComposeWatermarkAiL10n.format("wm_ai.studio.risk_fmt", localeCode: localeCode, Int64(report.riskScore)),
                    fg: report.riskScore >= 80 ? palette.accentDanger : palette.accentWarning,
                    bg: report.riskScore >= 80 ? palette.accentDangerSoft : palette.accentWarningSoft
                )
            }

            if let warning = report.externalAudienceWarning, !warning.isEmpty {
                bannerView(
                    icon: "person.badge.shield.checkmark.fill",
                    tint: palette.accentWarning,
                    bg: palette.accentWarningSoft,
                    title: l("wm_ai.studio.external_warning_title"),
                    subtitle: warning
                )
            }

            Text(l("wm_ai.studio.rationale_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            Text(report.rationale)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Divider().overlay(palette.borderSubtle)

            Text(l("wm_ai.studio.cues_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if report.cues.isEmpty {
                Text(l("wm_ai.studio.cues_empty"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(report.cues) { cue in
                        HStack(alignment: .top, spacing: 8) {
                            pillBadge(cue.category, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\"\(cue.excerpt)\"")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(2)
                                Text(cue.explanation)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func recommendationCard(_ report: ComposeWatermarkAiReport) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let rec = report.recommendation
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l("wm_ai.studio.rec_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Button {
                    onApplyRecommendation(rec)
                    appliedWatermarkFeedback = true
                    showToast(l("wm_ai.feedback.rec_applied"))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: appliedWatermarkFeedback ? "checkmark.circle.fill" : "wand.and.stars")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l(appliedWatermarkFeedback ? "wm_ai.studio.applied_to_preview" : "wm_ai.studio.apply_to_preview"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: appliedWatermarkFeedback ? .secondary : .primary, compact: true))
            }

            HStack(spacing: 8) {
                Text(l("wm_ai.studio.rec_stamp"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Text(rec.stampText)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentDangerSoft)
                    )
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                pillBadge(
                    ComposeWatermarkAiL10n.format("wm_ai.studio.rec_opacity_fmt", localeCode: localeCode, Int64((rec.opacity * 100).rounded())),
                    fg: palette.inkPrimary,
                    bg: palette.surfaceSubtle
                )
                pillBadge(
                    ComposeWatermarkAiL10n.format("wm_ai.studio.rec_angle_fmt", localeCode: localeCode, Int64(rec.rotationDegrees.rounded())),
                    fg: palette.inkPrimary,
                    bg: palette.surfaceSubtle
                )
                pillBadge(
                    l(rec.tiled ? "wm_ai.studio.rec_layout_tiled" : "wm_ai.studio.rec_layout_center"),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
                if rec.includeRecipient {
                    pillBadge(l("wm_ai.studio.rec_trace_recipient_on"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }
                if rec.includeDate {
                    pillBadge(l("wm_ai.studio.rec_trace_date_on"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func bilingualNoticeComparisonCard(_ report: ComposeWatermarkAiReport) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(report.bilingualNoticeTitle)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                pillBadge(report.targetLanguage.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("wm_ai.studio.notice_target_title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                    TextEditor(text: $editedNoticeText)
                        .font(.system(size: 12))
                        .scrollContentBackground(.hidden)
                        .padding(7)
                        .frame(minHeight: 112, maxHeight: 150)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 5) {
                    Text(l("wm_ai.studio.notice_back_title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    ScrollView(.vertical, showsIndicators: true) {
                        Text(report.bilingualNoticeBackTranslation)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(minHeight: 112, maxHeight: 150)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .frame(maxWidth: .infinity)
            }

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .padding(.top, 1.5)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("wm_ai.studio.cultural_note_title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)
                    Text(report.culturalLegalNote)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.55)))
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer & Helpers

    private var footerContent: some View {
        let trimmedNotice = editedNoticeText.trimmingCharacters(in: .whitespacesAndNewlines)
        let canInsert = !trimmedNotice.isEmpty && onInsertCoverNote != nil

        return HStack(spacing: PlumeMetrics.space2) {
            if let toastText {
                Label(toastText, systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
            }

            Spacer(minLength: PlumeMetrics.space1)

            Button(l("wm_ai.studio.copy_notice")) {
                guard !trimmedNotice.isEmpty else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(trimmedNotice, forType: .string)
                showToast(l("wm_ai.feedback.notice_copied"))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .disabled(trimmedNotice.isEmpty)

            Button {
                onInsertCoverNote?(trimmedNotice)
                showToast(l("wm_ai.feedback.notice_inserted"))
                dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "text.insert").font(.system(size: 11, weight: .semibold))
                    Text(l("wm_ai.studio.insert_notice"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            .disabled(!canInsert)
        }
    }

    private func syncNoticeFromReport() {
        if let report {
            editedNoticeText = report.bilingualNoticeTarget
        }
    }

    private func showToast(_ text: String) {
        toastText = text
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                toastText = nil
            }
        }
    }

    private func bannerView(icon: String, tint: Color, bg: Color, title: String, subtitle: String?) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 1.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(tint)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(bg))
        .overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule(style: .continuous).fill(bg))
            .lineLimit(1)
            .fixedSize()
    }
}
