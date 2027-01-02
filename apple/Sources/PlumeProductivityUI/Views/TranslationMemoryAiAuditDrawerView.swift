import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// AI Terminology Consistency & Drift Auditor view embedded inside Tab 3 of
/// `TranslationMemoryHubSheetView`, offering one-click glossary locking and stale cache invalidation.
package struct TranslationMemoryAiAuditDrawerView: View {
    package let result: TranslationConsistencyAuditResult?
    package let isAuditing: Bool
    package let glossaryCount: Int
    package let lockedDriftIds: Set<UUID>
    package let addedCandidateIds: Set<UUID>
    package let localeCode: String
    package let errorMessage: String?
    package let onRunAudit: () -> Void
    package let onLockAndInvalidate: (TranslationTermDriftItem) -> Void
    package let onAddCandidate: (TranslationGlossaryCandidate) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        result: TranslationConsistencyAuditResult?,
        isAuditing: Bool,
        glossaryCount: Int,
        lockedDriftIds: Set<UUID>,
        addedCandidateIds: Set<UUID>,
        localeCode: String,
        errorMessage: String?,
        onRunAudit: @escaping () -> Void,
        onLockAndInvalidate: @escaping (TranslationTermDriftItem) -> Void,
        onAddCandidate: @escaping (TranslationGlossaryCandidate) -> Void
    ) {
        self.result = result
        self.isAuditing = isAuditing
        self.glossaryCount = glossaryCount
        self.lockedDriftIds = lockedDriftIds
        self.addedCandidateIds = addedCandidateIds
        self.localeCode = localeCode
        self.errorMessage = errorMessage
        self.onRunAudit = onRunAudit
        self.onLockAndInvalidate = onLockAndInvalidate
        self.onAddCandidate = onAddCandidate
    }

    private func t(_ key: String) -> String {
        TranslationMemoryAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = TranslationMemoryAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private func scoreAccent(for score: Int) -> (fg: Color, bg: Color) {
        if score >= 88 {
            return (palette.accentSuccess, palette.accentSuccessSoft)
        } else if score >= 70 {
            return (palette.accentWarning, palette.accentWarningSoft)
        }
        return (palette.accentDanger, palette.accentDangerSoft)
    }

    private func severityAccent(for severity: TranslationDriftSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .low: (palette.accentPrimary, palette.accentPrimarySoft)
        }
    }

    package var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                headerCard

                if let errorMessage, !errorMessage.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentDanger)
                        Text(errorMessage)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentDanger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                }

                if let result {
                    scoreOverviewCard(result)

                    if result.driftItems.isEmpty {
                        cleanStateCard
                    } else {
                        driftSection(result.driftItems)
                    }

                    if !result.glossaryCandidates.isEmpty {
                        candidatesSection(result.glossaryCandidates)
                    }
                } else if !isAuditing {
                    idleStateCard
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var headerCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentAi
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(t("audit.title"))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Text(tf("audit.glossary_count", Int64(glossaryCount)))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                    }
                    Text(t("audit.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(action: onRunAudit) {
                    HStack(spacing: 6) {
                        if isAuditing {
                            ProgressView().controlSize(.small)
                            Text(t("audit.running"))
                        } else {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(result == nil ? t("audit.run") : t("audit.rerun"))
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isAuditing)
                .focusEffectDisabled()
            }
        }
    }

    private func scoreOverviewCard(_ audit: TranslationConsistencyAuditResult) -> some View {
        let accent = scoreAccent(for: audit.healthScore)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card
        ) {
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                VStack(spacing: 2) {
                    Text("\(audit.healthScore)")
                        .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accent.fg)
                    Text(t("audit.score_label"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                }
                .frame(width: 96, height: 58)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(accent.bg))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(audit.headline)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)

                        Text(audit.usedLiveAi ? t("audit.badge.live") : t("audit.badge.demo"))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(audit.usedLiveAi ? palette.accentAi : palette.accentWarning)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(audit.usedLiveAi ? palette.accentAiSoft : palette.accentWarningSoft))

                        Text(tf("audit.scanned_badge", Int64(audit.scannedEntries)))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.surfaceSubtle))
                    }

                    Text(audit.summary)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func driftSection(_ items: [TranslationTermDriftItem]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(tf("audit.drift.section", Int64(items.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 2)

            ForEach(items) { item in
                driftCard(item)
            }
        }
    }

    private func driftCard(_ item: TranslationTermDriftItem) -> some View {
        let sev = severityAccent(for: item.severity)
        let isLocked = lockedDriftIds.contains(item.id)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 13, bottom: 11, trailing: 13),
            elevation: .flat,
            accentBarColor: isLocked ? palette.accentSuccess : sev.fg
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(item.term)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    HStack(spacing: 3) {
                        Image(systemName: item.severity.systemImage)
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(TranslationMemoryAiL10n.severityLabel(item.severity, localeCode: localeCode))
                            .plumeFont(PlumeTypography.keycap)
                    }
                    .foregroundStyle(sev.fg)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(sev.bg))

                    if !item.affectedCacheKeys.isEmpty {
                        Text(tf("audit.drift.affected_keys", Int64(item.affectedCacheKeys.count)))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.inkSecondary)
                    }

                    Spacer(minLength: 8)

                    Button {
                        onLockAndInvalidate(item)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: isLocked ? "checkmark.circle.fill" : "lock.shield.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text(isLocked ? t("audit.drift.locked") : t("audit.drift.lock_and_invalidate"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: isLocked ? .secondary : .primary, compact: true))
                    .disabled(isLocked)
                    .focusEffectDisabled()
                }

                HStack(spacing: 6) {
                    Text(t("audit.drift.variants"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(item.variants, id: \.self) { variant in
                        Text(variant)
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.accentDanger)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentDangerSoft))
                    }
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Text(t("audit.drift.recommended"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                    Text(item.recommendedTarget)
                        .plumeFont(PlumeTypography.keycap)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                }

                if !item.rationale.isEmpty {
                    Text(item.rationale)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func candidatesSection(_ candidates: [TranslationGlossaryCandidate]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(tf("audit.candidates.section", Int64(candidates.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 2)

            ForEach(candidates) { cand in
                let isAdded = addedCandidateIds.contains(cand.id)
                HStack(spacing: PlumeMetrics.space2) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(cand.source)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10))
                                .foregroundStyle(palette.inkTertiary)
                            Text(cand.recommendedTarget)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.accentPrimary)
                            Text(tf("audit.candidates.occurrences", Int64(cand.occurrences)))
                                .plumeFont(PlumeTypography.keycap)
                                .foregroundStyle(palette.inkTertiary)
                        }
                        if !cand.note.isEmpty {
                            Text(cand.note)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                        }
                    }

                    Spacer(minLength: 8)

                    Button {
                        onAddCandidate(cand)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isAdded ? "checkmark" : "plus")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(isAdded ? t("audit.candidates.added") : t("audit.candidates.add"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isAdded)
                    .focusEffectDisabled()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private var idleStateCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "text.magnifyingglass")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(palette.accentAi)
            Text(t("audit.empty.idle_title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
            Text(t("audit.empty.idle_subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var cleanStateCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 20))
                .foregroundStyle(palette.accentSuccess)
            VStack(alignment: .leading, spacing: 2) {
                Text(t("audit.empty.clean_title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("audit.empty.clean_subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentSuccessSoft))
    }
}
