import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

/// Inbox Insights 2.0: Atelier Health Grade card (A–F), Markdown/JSON export bar,
/// and quick governance strip for high-volume low-read-rate noisy senders.
struct InboxInsightsDigestCardView: View {
    let report: InboxInsightsReport
    let localeCode: String
    let isSenderVip: (String) -> Bool
    let onFilterSender: (NoisySenderCandidate) -> Void
    let onToggleVip: (NoisySenderCandidate) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var copiedFeedback: Bool = false
    @State private var copyFeedbackTask: Task<Void, Never>? = nil
    @State private var exportFeedback: (message: String, isError: Bool)? = nil
    @State private var exportFeedbackTask: Task<Void, Never>? = nil

    private var assessment: InboxHealthAssessment {
        InboxInsightsDigestEngine.assess(report: report, localeCode: localeCode)
    }

    var body: some View {
        let currentAssessment = assessment
        let gradeTint = tintColor(for: currentAssessment.grade)
        let gradeSoftTint = softTintColor(for: currentAssessment.grade)

        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            // Top Row: Grade Badge + Score + Recommendations + Copy/Export Controls
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                gradeBadge(
                    grade: currentAssessment.grade,
                    score: currentAssessment.score,
                    tint: gradeTint,
                    softTint: gradeSoftTint
                )

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(currentAssessment.grade.localizedLabel(localeCode: localeCode))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)

                        metricPill(
                            text: InboxInsightsDigestL10n.format(
                                "insights.digest.metric.unread_ratio",
                                localeCode: localeCode,
                                InboxInsightsReport.formatPercent(currentAssessment.unreadRatio * 100.0)
                            )
                        )

                        metricPill(
                            text: InboxInsightsDigestL10n.format(
                                "insights.digest.metric.noise_ratio",
                                localeCode: localeCode,
                                InboxInsightsReport.formatPercent(currentAssessment.automatedNoiseRatio * 100.0)
                            )
                        )
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(currentAssessment.recommendations.prefix(2)) { rec in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Circle()
                                    .fill(recommendationTint(rec.severity))
                                    .frame(width: 5.5, height: 5.5)
                                    .offset(y: -1)
                                Text(shortRecommendation(rec))
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 6) {
                        copyMarkdownButton(assessment: currentAssessment)
                        exportMenuButton(assessment: currentAssessment)
                    }

                    if let exportFeedback {
                        Text(exportFeedback.message)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(exportFeedback.isError ? palette.accentDanger : palette.accentSuccess)
                            .lineLimit(1)
                            .transition(.opacity)
                    }
                }
            }

            // Bottom Strip: Noisy Senders Quick Governance (up to 3 chips)
            if !currentAssessment.noisySenders.isEmpty {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                noisySendersStrip(Array(currentAssessment.noisySenders.prefix(3)))
            }
        }
        .padding(12)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(gradeTint)
                .frame(width: 3)
                .padding(.vertical, 10)
                .padding(.leading, 4)
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
            exportFeedbackTask?.cancel()
        }
    }

    // MARK: - Subviews

    private func gradeBadge(
        grade: InboxHealthGrade,
        score: Int,
        tint: Color,
        softTint: Color
    ) -> some View {
        VStack(spacing: 2) {
            Text(grade.rawValue)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            Text(
                InboxInsightsDigestL10n.format(
                    "insights.digest.score_out_of",
                    localeCode: localeCode,
                    Int64(score)
                )
            )
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(palette.inkSecondary)
        }
        .frame(width: 56, height: 56)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(softTint)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(tint.opacity(palette.isDark ? 0.35 : 0.25), lineWidth: 1)
        )
        .padding(.leading, 6)
    }

    private func metricPill(text: String) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private func copyMarkdownButton(assessment: InboxHealthAssessment) -> some View {
        Button {
            copyMarkdownToPasteboard(assessment: assessment)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                Text(
                    InboxInsightsDigestL10n.string(
                        copiedFeedback ? "insights.digest.action.copied" : "insights.digest.action.copy_md",
                        localeCode: localeCode
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
            }
            .foregroundStyle(copiedFeedback ? palette.accentSuccess : palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(copiedFeedback ? palette.accentSuccessSoft : palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        copiedFeedback ? palette.accentSuccess.opacity(0.35) : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func exportMenuButton(assessment: InboxHealthAssessment) -> some View {
        Menu {
            Button {
                exportDigest(format: .markdown, assessment: assessment)
            } label: {
                Label(
                    InboxInsightsDigestL10n.string("insights.digest.export.markdown", localeCode: localeCode),
                    systemImage: "doc.richtext"
                )
            }

            Button {
                exportDigest(format: .json, assessment: assessment)
            } label: {
                Label(
                    InboxInsightsDigestL10n.string("insights.digest.export.json", localeCode: localeCode),
                    systemImage: "curlybraces"
                )
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 11, weight: .semibold))
                Text(InboxInsightsDigestL10n.string("insights.digest.action.export", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentPrimarySoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentPrimary.opacity(0.25), lineWidth: 1)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func noisySendersStrip(_ candidates: [NoisySenderCandidate]) -> some View {
        let columns = candidates.count <= 1
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                Text(InboxInsightsDigestL10n.string("insights.digest.noisy.header", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(InboxInsightsDigestL10n.string("insights.digest.noisy.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(candidates) { candidate in
                    noisySenderChip(candidate)
                }
            }
        }
    }

    private func noisySenderChip(_ candidate: NoisySenderCandidate) -> some View {
        let vip = isSenderVip(candidate.senderAddr)

        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(candidate.displayTitle)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text(
                    InboxInsightsDigestL10n.format(
                        "insights.digest.noisy.stats",
                        localeCode: localeCode,
                        Int64(candidate.unreadCount),
                        candidate.formattedReadRate
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentWarning)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                onFilterSender(candidate)
            } label: {
                Text(InboxInsightsDigestL10n.string("insights.digest.action.filter", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.surfaceCard))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(
                InboxInsightsDigestL10n.format(
                    "insights.digest.action.filter_help",
                    localeCode: localeCode,
                    candidate.displayTitle
                )
            )

            Button {
                onToggleVip(candidate)
            } label: {
                Image(systemName: vip ? "crown.fill" : "crown")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(vip ? palette.accentStar : palette.inkSecondary)
                    .frame(width: 22, height: 22)
                    .background(
                        Circle().fill(vip ? palette.accentStarSoft : palette.surfaceCard)
                    )
                    .overlay(
                        Circle().strokeBorder(
                            vip ? palette.accentStar.opacity(0.35) : palette.borderSubtle,
                            lineWidth: 0.75
                        )
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(
                InboxInsightsDigestL10n.format(
                    vip ? "insights.digest.action.vip_help_remove" : "insights.digest.action.vip_help_add",
                    localeCode: localeCode,
                    candidate.displayTitle
                )
            )
            .accessibilityLabel(
                InboxInsightsDigestL10n.string(
                    vip ? "insights.digest.action.vip_remove" : "insights.digest.action.vip_add",
                    localeCode: localeCode
                )
            )
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Actions & Styling

    private func copyMarkdownToPasteboard(assessment: InboxHealthAssessment) {
        let markdown = InboxInsightsDigestEngine.renderMarkdownDigest(
            report: report,
            assessment: assessment,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)

        copyFeedbackTask?.cancel()
        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
            copiedFeedback = true
        }
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                copiedFeedback = false
            }
        }
    }

    private func exportDigest(
        format: InboxDigestExportFormat,
        assessment: InboxHealthAssessment
    ) {
        let now = Date()
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = InboxInsightsDigestEngine.suggestedFilename(
            windowDays: report.overview.windowDays,
            format: format,
            generatedAt: now
        )
        switch format {
        case .markdown:
            panel.title = InboxInsightsDigestL10n.string("insights.digest.export.panel_title_md", localeCode: localeCode)
            let mdType = UTType(filenameExtension: "md") ?? .plainText
            panel.allowedContentTypes = [mdType, .plainText]
        case .json:
            panel.title = InboxInsightsDigestL10n.string("insights.digest.export.panel_title_json", localeCode: localeCode)
            panel.allowedContentTypes = [.json]
        }

        guard panel.runModal() == .OK, let destURL = panel.url else {
            return
        }

        do {
            let content: String
            switch format {
            case .markdown:
                content = InboxInsightsDigestEngine.renderMarkdownDigest(
                    report: report,
                    assessment: assessment,
                    localeCode: localeCode,
                    generatedAt: now
                )
            case .json:
                content = try InboxInsightsDigestEngine.renderJSONDigest(
                    report: report,
                    assessment: assessment,
                    generatedAt: now
                )
            }
            try Data(content.utf8).write(to: destURL, options: .atomic)
            showExportFeedback(
                InboxInsightsDigestL10n.format(
                    "insights.digest.feedback.exported",
                    localeCode: localeCode,
                    destURL.lastPathComponent
                ),
                isError: false
            )
        } catch {
            showExportFeedback(
                InboxInsightsDigestL10n.format(
                    "insights.digest.feedback.export_failed",
                    localeCode: localeCode,
                    error.localizedDescription
                ),
                isError: true
            )
        }
    }

    private func showExportFeedback(_ message: String, isError: Bool) {
        exportFeedbackTask?.cancel()
        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
            exportFeedback = (message, isError)
        }
        exportFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                exportFeedback = nil
            }
        }
    }

    private func tintColor(for grade: InboxHealthGrade) -> Color {
        switch grade {
        case .a: return palette.accentSuccess
        case .b: return palette.accentPrimary
        case .c: return palette.accentOtp
        case .d: return palette.accentWarning
        case .f: return palette.accentDanger
        }
    }

    private func softTintColor(for grade: InboxHealthGrade) -> Color {
        switch grade {
        case .a: return palette.accentSuccessSoft
        case .b: return palette.accentPrimarySoft
        case .c: return palette.accentOtpSoft
        case .d: return palette.accentWarningSoft
        case .f: return palette.accentDangerSoft
        }
    }

    private func shortRecommendation(_ recommendation: InboxHealthRecommendation) -> String {
        let key = "insights.digest.tip.\(recommendation.id)"
        guard InboxInsightsDigestL10n.enTable[key] != nil else { return recommendation.actionHint }
        return InboxInsightsDigestL10n.string(key, localeCode: localeCode)
    }

    private func recommendationTint(_ severity: InboxHealthRecommendationSeverity) -> Color {
        switch severity {
        case .positive: return palette.accentSuccess
        case .advisory: return palette.accentPrimary
        case .warning: return palette.accentWarning
        }
    }
}
