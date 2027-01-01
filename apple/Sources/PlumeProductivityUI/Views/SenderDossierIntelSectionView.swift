import AppKit
import PlumeModels
import PlumeAppCore
import SwiftUI

/// Relationship cadence badge, same-organization (`@domain`) colleague chips,
/// 1-click Markdown brief copy, and 100% local private CRM note editor.
struct SenderDossierIntelSectionView: View {
    let senderAddr: String
    let displayName: String
    let isVip: Bool
    let profile: SenderProfile?
    let insights: SenderRelationshipInsights
    let persistedNote: String
    let localeCode: String
    let onFilterDomain: (String) -> Void
    let onSelectColleague: (String) -> Void
    let onSaveNote: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var noteDraft: String = ""
    @State private var copiedBrief: Bool = false
    @State private var noteFeedbackKey: String? = nil
    @State private var hoveredColleagueId: String? = nil
    @FocusState private var isNoteFocused: Bool

    private var trimmedDraft: String {
        noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedPersisted: String {
        persistedNote.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasUnsavedChanges: Bool {
        trimmedDraft != trimmedPersisted
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            cadenceAndBriefRow

            if let domain = insights.organizationDomain {
                colleaguesSection(domain: domain)
            }

            privateNoteSection
        }
        .onAppear {
            noteDraft = persistedNote
        }
        .onChange(of: senderAddr) { _, _ in
            noteDraft = persistedNote
            noteFeedbackKey = nil
        }
        .onChange(of: persistedNote) { _, newValue in
            if !isNoteFocused {
                noteDraft = newValue
            }
        }
        .onChange(of: isNoteFocused) { wasFocused, nowFocused in
            if wasFocused && !nowFocused && hasUnsavedChanges {
                commitNote(noteDraft, feedbackKey: trimmedDraft.isEmpty ? "dossier.notes.cleared" : "dossier.notes.saved")
            }
        }
        .onDisappear {
            if hasUnsavedChanges {
                onSaveNote(noteDraft)
            }
        }
    }

    // MARK: - Cadence & Copy Brief

    private var cadenceAndBriefRow: some View {
        HStack(spacing: 6) {
            cadencePill

            Text(cadenceMetaLabel)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 4)

            Button {
                copyMarkdownBrief()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: copiedBrief ? "checkmark" : "doc.text")
                        .font(.system(size: 10, weight: .semibold))
                    Text(
                        SenderRelationshipL10n.string(
                            copiedBrief ? "dossier.intel.copied_brief" : "dossier.intel.copy_brief",
                            localeCode: localeCode
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                }
                .foregroundStyle(copiedBrief ? palette.accentSuccess : palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(copiedBrief ? palette.accentSuccessSoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            copiedBrief ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                            lineWidth: 0.75
                        )
                )
                .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .help(SenderRelationshipL10n.string("dossier.intel.copy_brief_help", localeCode: localeCode))
        }
    }

    private var cadencePill: some View {
        let style = cadenceStyle(for: insights.cadence)
        return HStack(spacing: 4) {
            Image(systemName: style.icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(insights.cadence.localizedTitle(localeCode: localeCode))
                .font(.system(size: 10.5, weight: .semibold))
        }
        .foregroundStyle(style.tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(style.softBg))
        .overlay(
            Capsule().strokeBorder(
                style.tint.opacity(palette.isDark ? 0.34 : 0.25),
                lineWidth: 0.75
            )
        )
        .fixedSize()
    }

    private var cadenceMetaLabel: String {
        let unreadPart = SenderRelationshipL10n.format(
            "dossier.intel.unread_rate",
            localeCode: localeCode,
            Int64(insights.unreadRatioPercent)
        )
        let attachPart = SenderRelationshipL10n.format(
            "dossier.intel.attachment_rate",
            localeCode: localeCode,
            Int64(insights.attachmentRatioPercent)
        )
        return "\(unreadPart) · \(attachPart)"
    }

    private func cadenceStyle(for tier: SenderCadenceTier) -> (icon: String, tint: Color, softBg: Color) {
        switch tier {
        case .frequent:
            return ("flame.fill", palette.accentSuccess, palette.accentSuccessSoft)
        case .active:
            return ("waveform.path.ecg", palette.accentPrimary, palette.accentPrimarySoft)
        case .occasional:
            return ("clock", palette.accentWarning, palette.accentWarningSoft)
        case .firstContact:
            return ("sparkle", palette.accentAi, palette.accentAiSoft)
        }
    }

    // MARK: - Same-Organization Colleagues

    private func colleaguesSection(domain: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "building.2")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)

                Text(SenderRelationshipL10n.format("dossier.org.title", localeCode: localeCode, domain))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                Button {
                    onFilterDomain(domain)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 10, weight: .medium))
                        Text(SenderRelationshipL10n.format("dossier.org.filter_domain", localeCode: localeCode, domain))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(palette.accentPrimarySoft)
                    )
                    .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .help(SenderRelationshipL10n.format("dossier.org.filter_domain_help", localeCode: localeCode, domain))
            }

            if insights.colleagues.isEmpty {
                Text(SenderRelationshipL10n.string("dossier.org.empty", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(insights.colleagues) { colleague in
                        colleagueChip(colleague)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func colleagueChip(_ colleague: SenderColleagueSummary) -> some View {
        let isHovered = hoveredColleagueId == colleague.id
        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            onSelectColleague(colleague.email)
        } label: {
            HStack(spacing: 5) {
                PlumeAvatarBadge(
                    name: colleague.effectiveLabel,
                    color: deterministicAvatarColor(for: colleague.email),
                    size: 15,
                    shape: .circle
                )

                Text(colleague.effectiveLabel)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text("\(colleague.messageCount)")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3.5)
            .background(chipShape.fill(isHovered ? palette.surfaceHover : palette.surfaceSubtle))
            .overlay(
                chipShape.strokeBorder(
                    isHovered ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 0.75
                )
            )
            .contentShape(chipShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .onHover { hovering in
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                hoveredColleagueId = hovering ? colleague.id : (hoveredColleagueId == colleague.id ? nil : hoveredColleagueId)
            }
        }
        .help(SenderRelationshipL10n.format("dossier.org.filter_colleague_help", localeCode: localeCode, colleague.email))
    }

    // MARK: - Private Local Note

    private var privateNoteSection: some View {
        let boxShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)

                Text(SenderRelationshipL10n.string("dossier.notes.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkTertiary)

                Spacer(minLength: 4)

                if let feedbackKey = noteFeedbackKey {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(SenderRelationshipL10n.string(feedbackKey, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.accentSuccess)
                    .transition(.opacity)
                } else {
                    Text(SenderRelationshipL10n.string("dossier.notes.local_only", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary.opacity(0.85))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                TextField(
                    SenderRelationshipL10n.string("dossier.notes.placeholder", localeCode: localeCode),
                    text: $noteDraft,
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2...4)
                .focused($isNoteFocused)

                if hasUnsavedChanges || !trimmedDraft.isEmpty {
                    HStack(spacing: 6) {
                        Spacer(minLength: 0)

                        if !trimmedDraft.isEmpty {
                            Button {
                                noteDraft = ""
                                commitNote("", feedbackKey: "dossier.notes.cleared")
                            } label: {
                                Text(SenderRelationshipL10n.string("dossier.notes.clear", localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkTertiary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                            }
                            .buttonStyle(.plain)
                            .focusEffectDisabled()
                        }

                        if hasUnsavedChanges {
                            Button {
                                commitNote(
                                    noteDraft,
                                    feedbackKey: trimmedDraft.isEmpty ? "dossier.notes.cleared" : "dossier.notes.saved"
                                )
                            } label: {
                                Text(SenderRelationshipL10n.string("dossier.notes.save", localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.accentPrimary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                            .fill(palette.accentPrimarySoft)
                                    )
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                            .focusEffectDisabled()
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6.5)
            .background(boxShape.fill(palette.surfaceSubtle))
            .overlay(
                boxShape.strokeBorder(
                    isNoteFocused ? palette.accentPrimary.opacity(0.55) : palette.borderSubtle,
                    lineWidth: isNoteFocused ? 1.25 : 0.75
                )
            )
        }
    }

    // MARK: - Actions

    private func commitNote(_ text: String, feedbackKey: String) {
        onSaveNote(text)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            noteFeedbackKey = feedbackKey
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            if noteFeedbackKey == feedbackKey {
                PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                    noteFeedbackKey = nil
                }
            }
        }
    }

    private func copyMarkdownBrief() {
        let brief = SenderRelationshipEngine.formatMarkdownBrief(
            displayName: displayName,
            senderAddr: senderAddr,
            isVip: isVip,
            profile: profile,
            insights: insights,
            privateNote: trimmedDraft,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(brief, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedBrief = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                copiedBrief = false
            }
        }
    }
}
