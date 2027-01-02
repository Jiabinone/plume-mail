import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Summary metrics strip across the top of the Cross-Language Entity Resolution Studio.
package struct ContactsEntityMetricsStripView: View {
    package let totalClusters: Int
    package let safeMergeCount: Int
    package let needsCheckCount: Int
    package let homonymTrapCount: Int
    package let mergedSessionCount: Int
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        ContactsEntityResolutionL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            metricTile(title: s("cer.metric.total"), value: totalClusters, tint: palette.accentPrimary)
            metricTile(title: s("cer.metric.safe"), value: safeMergeCount, tint: palette.accentSuccess)
            metricTile(title: s("cer.metric.check"), value: needsCheckCount, tint: palette.accentWarning)
            metricTile(title: s("cer.metric.homonym"), value: homonymTrapCount, tint: palette.accentDanger)
            metricTile(title: s("cer.metric.merged"), value: mergedSessionCount, tint: palette.accentAi)
        }
    }

    private func metricTile(title: String, value: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

/// Reversible Undo Last Merge banner shown after executing a safe merge in the current session.
package struct ContactsEntityUndoBannerView: View {
    package let snapshot: ContactMergeUndoSnapshot
    package let localeCode: String
    package let onUndo: () -> Void

    @Environment(\.plumePalette) private var palette

    package var body: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(
                    ContactsEntityResolutionL10n.format(
                        "cer.undo.banner_title",
                        localeCode: localeCode,
                        snapshot.canonicalName.isEmpty ? snapshot.primaryEmail : snapshot.canonicalName,
                        snapshot.primaryEmail
                    )
                )
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

                let consolidatedCount = max(1, snapshot.mergedMemberEmails.count - 1)
                Text(
                    ContactsEntityResolutionL10n.format(
                        "cer.undo.banner_subtitle",
                        localeCode: localeCode,
                        Int64(consolidatedCount)
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                onUndo()
            } label: {
                Label(
                    ContactsEntityResolutionL10n.string("cer.action.undo_merge", localeCode: localeCode),
                    systemImage: "arrow.uturn.backward"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentSuccessSoft))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.accentSuccess.opacity(0.32), lineWidth: 1)
        )
    }
}

/// Side-by-side contact comparison, AI confidence meter, editable merge controls,
/// and homonym trap safeguard card for a single duplicate cluster.
package struct ContactsEntityClusterCardView: View {
    package let cluster: ContactDuplicateCluster
    package let assessment: ContactClusterAiAssessment
    @Binding package var canonicalName: String
    @Binding package var primaryEmail: String
    package let localeCode: String
    package let onMergeSafely: () -> Void
    package let onMarkDistinct: () -> Void
    package let onDraftCheckEmail: () -> Void
    package let onCopyCheckNote: () -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        ContactsEntityResolutionL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let template = s(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var verdictStyle: (title: String, icon: String, fg: Color, bg: Color) {
        switch assessment.verdict {
        case .confirmedSamePerson:
            (s("cer.verdict.confirmed_same_person"), "checkmark.shield.fill", palette.accentSuccess, palette.accentSuccessSoft)
        case .likelyAliasOrMove:
            (s("cer.verdict.likely_alias_or_move"), "questionmark.circle.fill", palette.accentWarning, palette.accentWarningSoft)
        case .distinctHomonym:
            (s("cer.verdict.distinct_homonym"), "exclamationmark.triangle.fill", palette.accentDanger, palette.accentDangerSoft)
        }
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            cardHeaderRow
            membersComparisonGrid
            rationaleBox
            if assessment.verdict == .distinctHomonym {
                homonymSafetyBox
            } else {
                mergeEditorControls
            }
            if assessment.verdict == .likelyAliasOrMove,
               let note = assessment.verificationNoteDraft, !note.isEmpty {
                verificationPreviewBox(note)
            }
            cardActionsRow
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(
                    assessment.verdict == .distinctHomonym
                        ? palette.accentDanger.opacity(0.32)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
        )
    }

    private var cardHeaderRow: some View {
        let style = verdictStyle
        return HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 4) {
                Image(systemName: style.icon).font(.system(size: 10.5, weight: .semibold))
                Text(style.title).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .foregroundStyle(style.fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(style.bg))

            if !cluster.sharedScriptHint.isEmpty {
                Text(cluster.sharedScriptHint)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentAiSoft))
            }

            ForEach(cluster.signals.prefix(3), id: \.rawValue) { signal in
                Text(signalTitle(signal))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.surfaceSubtle))
            }

            if cluster.isDemoSample {
                Text(s("cer.card.demo_badge"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                ProgressView(value: Double(assessment.confidencePercent), total: 100)
                    .progressViewStyle(.linear)
                    .tint(style.fg)
                    .frame(width: 54)
                Text(sf("cer.card.confidence", Int64(assessment.confidencePercent)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }
        }
    }

    private var membersComparisonGrid: some View {
        let columns = [
            GridItem(.flexible(minimum: 220), spacing: PlumeMetrics.space2),
            GridItem(.flexible(minimum: 220), spacing: PlumeMetrics.space2)
        ]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: PlumeMetrics.space2) {
            ForEach(cluster.members) { member in
                memberCard(member)
            }
        }
    }

    private func memberCard(_ member: ContactCandidateRecord) -> some View {
        let isSelectedPrimary = (member.email == primaryEmail && assessment.verdict != .distinctHomonym)
        return HStack(spacing: PlumeMetrics.space2 + 2) {
            PlumeAvatarBadge(name: member.effectiveTitle, size: 28, shape: .circle)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(member.effectiveTitle)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if member.isVip {
                        miniBadge(s("cer.card.vip_badge"), fg: palette.accentStar, bg: palette.accentStarSoft)
                    }
                    if member.isPinned {
                        miniBadge(s("cer.card.pinned_badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }

                Text(member.email)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: 6) {
                    if member.interactionCount > 0 {
                        Text(sf("cer.card.interactions", Int64(member.interactionCount)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    if let dept = member.departmentHint {
                        HStack(spacing: 3) {
                            Image(systemName: "building.2").font(.system(size: 9.5))
                            Text(dept).lineLimit(1)
                        }
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(assessment.verdict == .distinctHomonym ? palette.accentDanger : palette.inkSecondary)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(isSelectedPrimary ? palette.accentPrimarySoft.opacity(0.45) : palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(
                    isSelectedPrimary ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle,
                    lineWidth: 1
                )
        )
    }

    private var rationaleBox: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 2)
            Text(assessment.rationale)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle.opacity(0.8)))
    }

    private var homonymSafetyBox: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(s("cer.card.homonym_warning_box"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentDangerSoft))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.accentDanger.opacity(0.28), lineWidth: 1)
        )
    }

    private var mergeEditorControls: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("cer.card.canonical_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    TextField("", text: $canonicalName)
                        .textFieldStyle(.roundedBorder)
                        .plumeFont(PlumeTypography.callout)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(s("cer.card.primary_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $primaryEmail) {
                        ForEach(cluster.members) { member in
                            Text(member.email).tag(member.email)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .frame(minWidth: 230, alignment: .leading)
            }

            let aliases = cluster.members.map(\.email).filter { $0 != primaryEmail }
            HStack(spacing: PlumeMetrics.space3) {
                if !aliases.isEmpty {
                    Text(sf("cer.card.aliases_preserved", aliases.joined(separator: ", ")))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if assessment.shouldInheritVip {
                    HStack(spacing: 4) {
                        Image(systemName: "crown.fill").font(.system(size: 9.5))
                        Text(s("cer.card.vip_inherit_note"))
                    }
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentStar)
                }
            }
        }
    }

    private func verificationPreviewBox(_ note: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s("cer.card.verification_preview"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
            Text(note)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentWarningSoft.opacity(0.55)))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.accentWarning.opacity(0.25), lineWidth: 1)
        )
    }

    private var cardActionsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                onMarkDistinct()
            } label: {
                Label(s("cer.action.mark_distinct"), systemImage: "person.2.slash")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Spacer(minLength: PlumeMetrics.space2)

            if assessment.verdict == .likelyAliasOrMove {
                Button {
                    onCopyCheckNote()
                } label: {
                    Label(s("cer.action.copy_check_note"), systemImage: "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button {
                    onDraftCheckEmail()
                } label: {
                    Label(s("cer.action.draft_check_email"), systemImage: "envelope.badge")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button {
                onMergeSafely()
            } label: {
                Label(s("cer.action.merge_safely"), systemImage: "arrow.triangle.merge")
            }
            .buttonStyle(
                SettingsActionButtonStyle(
                    variant: assessment.verdict == .distinctHomonym ? .destructive : .primary,
                    compact: true
                )
            )
            .disabled(assessment.verdict == .distinctHomonym)
        }
    }

    private func miniBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(bg))
    }

    private func signalTitle(_ signal: ContactMatchSignalKind) -> String {
        s("cer.signal.\(signal.rawValue)")
    }
}
