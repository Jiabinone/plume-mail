#if canImport(AppKit)
import AppKit
#endif
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI

struct SecurityAuditCardView: View {
    @Bindable var store: AppStore
    let report: SecurityAuditReport?
    let isLoading: Bool
    let errorMessage: String?
    let busyDomains: Set<String>
    let onRescan: () -> Void
    let onApplyDomainPolicy: (String, DomainTrustLevel) -> Void
    var onOpenMessage: ((String) -> Void)? = nil

    @Environment(\.plumePalette) private var palette

    private enum SeverityFilter: String, CaseIterable, Identifiable {
        case all
        case high
        case medium
        case low

        var id: String { rawValue }

        var severity: SecurityAuditSeverity? {
            switch self {
            case .all: return nil
            case .high: return .high
            case .medium: return .medium
            case .low: return .low
            }
        }
    }

    @State private var selectedFilter: SeverityFilter = .all
    @State private var copiedMarkdown: Bool = false
    @State private var showCredentialLeakRadar: Bool = false

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private func s(_ key: String) -> String {
        SecurityAuditL10n.string(key, localeCode: localeCode)
    }

    private var visibleFindings: [SecurityAuditFinding] {
        guard let report else { return [] }
        return report.filteredFindings(severity: selectedFilter.severity)
    }

    var body: some View {
        SettingsSectionCard(
            title: s("security.audit.section_title"),
            footer: s("security.audit.section_footer"),
            headerAccessory: {
                credentialLeakRadarButton
            }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                headerRow

                if let errorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                        Text(errorMessage)
                            .plumeFont(PlumeTypography.timestamp)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(palette.accentDangerSoft)
                    )
                }

                if let report {
                    metricStrip(report.summary)

                    SettingsRowDivider()

                    if report.findings.isEmpty {
                        cleanEmptyState
                    } else {
                        severityFilterBar(report)

                        if visibleFindings.isEmpty {
                            Text(s("security.audit.filter_empty"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, PlumeMetrics.space2)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(visibleFindings.enumerated()), id: \.element.id) { idx, finding in
                                    if idx > 0 {
                                        SettingsRowDivider()
                                            .padding(.vertical, 4)
                                    }
                                    findingRow(finding)
                                        .padding(.vertical, 3)
                                }
                            }
                        }
                    }
                } else if isLoading {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text(s("security.audit.loading"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, PlumeMetrics.space2)
                }
            }
        }
        .sheet(isPresented: $showCredentialLeakRadar) {
            CredentialLeakRadarSheetView(store: store, onOpenMessage: onOpenMessage)
        }
    }

    // MARK: - Header & Grade Badge

    private var credentialLeakRadarButton: some View {
        Button {
            showCredentialLeakRadar = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "key.viewfinder")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(CredentialLeakL10n.string("cred_leak.entry.button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .fixedSize(horizontal: true, vertical: false)
        .focusEffectDisabled()
        .help(CredentialLeakL10n.string("cred_leak.entry.button_help", localeCode: localeCode))
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 12) {
            gradeBadge(grade: report?.grade ?? .a, isPlaceholder: report == nil)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(
                        report.map {
                            SecurityAuditL10n.format(
                                "security.audit.score_of_100",
                                localeCode: localeCode,
                                Int64($0.score)
                            )
                        } ?? "—"
                    )
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                    if let report, report.summary.highRiskCount > 0 {
                        Text("\(report.summary.highRiskCount) \(SecurityAuditL10n.severityLabel(.high, localeCode: localeCode))")
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentDanger)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(palette.accentDangerSoft)
                            )
                    }
                }

                Text(
                    report.map {
                        SecurityAuditL10n.format(
                            "security.audit.scanned_messages",
                            localeCode: localeCode,
                            Int64($0.summary.scannedMessages)
                        )
                    } ?? s("security.audit.loading")
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                Button {
                    copyMarkdownReport()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copiedMarkdown ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(copiedMarkdown ? s("security.audit.copied") : s("security.audit.copy_markdown"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .disabled(report == nil)

                Button {
                    onRescan()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(s("security.audit.rescan"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .disabled(isLoading)
            }
        }
    }

    private func gradeBadge(grade: SecurityAuditGrade, isPlaceholder: Bool) -> some View {
        let fg = isPlaceholder ? palette.inkTertiary : gradeColor(grade)
        let bg = isPlaceholder ? palette.surfaceSubtle : gradeSoftBackground(grade)
        return ZStack {
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(bg)
                .frame(width: 46, height: 46)
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                        .strokeBorder(fg.opacity(0.28), lineWidth: 1)
                )
            Text(isPlaceholder ? "–" : grade.rawValue)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(fg)
        }
    }

    // MARK: - Compact Metric Strip

    private func metricStrip(_ summary: SecurityAuditSummary) -> some View {
        HStack(spacing: 8) {
            metricTile(
                label: s("security.audit.metric.auth_failures"),
                value: summary.authFailureCount,
                tint: summary.authFailureCount > 0 ? palette.accentDanger : palette.inkSecondary
            )
            metricTile(
                label: s("security.audit.metric.spoof_idn"),
                value: summary.punycodeCount,
                tint: summary.punycodeCount > 0 ? palette.accentDanger : palette.inkSecondary
            )
            metricTile(
                label: s("security.audit.metric.policy_hits"),
                value: summary.policyHitsCount,
                tint: summary.policyHitsCount > 0 ? palette.accentWarning : palette.inkSecondary
            )
            metricTile(
                label: s("security.audit.metric.trackers_blocked"),
                value: summary.trackersBlocked,
                tint: palette.accentPrimary
            )
        }
    }

    private func metricTile(label: String, value: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Text("\(value)")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(0.75))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Severity Filter & Findings

    private func severityFilterBar(_ report: SecurityAuditReport) -> some View {
        HStack(spacing: 3) {
            ForEach(SeverityFilter.allCases) { filter in
                let isSelected = selectedFilter == filter
                let count: Int = switch filter {
                case .all: report.findings.count
                case .high: report.count(for: .high)
                case .medium: report.count(for: .medium)
                case .low: report.count(for: .low)
                }
                let title = "\(s("security.audit.filter.\(filter.rawValue)")) (\(count))"

                Button {
                    selectedFilter = filter
                } label: {
                    Text(title)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
    }

    private func findingRow(_ finding: SecurityAuditFinding) -> some View {
        let sevColor = severityColor(finding.severity)
        let sevBg = severitySoftBackground(finding.severity)
        let domain = finding.remediationDomain
        let isBusy = domain.map { busyDomains.contains($0) } ?? false
        let trimmedMessageId = finding.messageId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let canOpenMessage = onOpenMessage != nil && !trimmedMessageId.isEmpty

        return HStack(alignment: .top, spacing: 10) {
            Text(SecurityAuditL10n.severityLabel(finding.severity, localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(sevColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(
                    Capsule().fill(sevBg)
                )
                .padding(.top, 1)

            if canOpenMessage, let onOpenMessage {
                Button {
                    onOpenMessage(trimmedMessageId)
                } label: {
                    findingSummaryContent(finding, domain: domain)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(s("security.audit.action.open_message_help"))
                .accessibilityLabel(s("security.audit.action.open_message_help"))
            } else {
                findingSummaryContent(finding, domain: domain)
            }

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                if canOpenMessage, let onOpenMessage {
                    Button {
                        onOpenMessage(trimmedMessageId)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.right.square")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(s("security.audit.action.open_message"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .fixedSize(horizontal: true, vertical: false)
                    .help(s("security.audit.action.open_message_help"))
                    .accessibilityLabel(s("security.audit.action.open_message_help"))
                }

                if let domain {
                    Menu {
                        Button {
                            onApplyDomainPolicy(domain, .trusted)
                        } label: {
                            Label(s("security.audit.action.trust_domain"), systemImage: DomainTrustLevel.trusted.symbolName)
                        }
                        Button {
                            onApplyDomainPolicy(domain, .suspicious)
                        } label: {
                            Label(s("security.audit.action.mark_suspicious"), systemImage: DomainTrustLevel.suspicious.symbolName)
                        }
                        Button(role: .destructive) {
                            onApplyDomainPolicy(domain, .blocked)
                        } label: {
                            Label(s("security.audit.action.block_domain"), systemImage: DomainTrustLevel.blocked.symbolName)
                        }
                    } label: {
                        Text(s("security.audit.action.remediate"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .disabled(isBusy)
                }
            }
        }
    }

    private func findingSummaryContent(_ finding: SecurityAuditFinding, domain: String?) -> some View {
        let categoryTitle = SecurityAuditL10n.categoryLabel(finding.category, localeCode: localeCode)
        let hostText = domain ?? finding.senderAddr

        return VStack(alignment: .leading, spacing: 3) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    Text(categoryTitle)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: true, vertical: false)

                    Text("·")
                        .foregroundStyle(palette.inkTertiary)

                    Text(hostText)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(categoryTitle)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text(hostText)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Text(finding.subject?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                 ? finding.subject!
                 : s("security.audit.no_subject"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary.opacity(0.88))
                .lineLimit(1)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)

            Text(finding.detail)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var cleanEmptyState: some View {
        HStack(spacing: 10) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentSuccessSoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(s("security.audit.empty_title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(s("security.audit.empty_desc"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Helpers

    private func gradeColor(_ grade: SecurityAuditGrade) -> Color {
        switch grade {
        case .a, .b: return palette.accentSuccess
        case .c: return palette.accentWarning
        case .d, .f: return palette.accentDanger
        }
    }

    private func gradeSoftBackground(_ grade: SecurityAuditGrade) -> Color {
        switch grade {
        case .a, .b: return palette.accentSuccessSoft
        case .c: return palette.accentWarningSoft
        case .d, .f: return palette.accentDangerSoft
        }
    }

    private func severityColor(_ severity: SecurityAuditSeverity) -> Color {
        switch severity {
        case .high: return palette.accentDanger
        case .medium: return palette.accentWarning
        case .low: return palette.inkSecondary
        }
    }

    private func severitySoftBackground(_ severity: SecurityAuditSeverity) -> Color {
        switch severity {
        case .high: return palette.accentDangerSoft
        case .medium: return palette.accentWarningSoft
        case .low: return palette.surfaceSubtle
        }
    }

    private func copyMarkdownReport() {
        guard let report else { return }
        let markdown = SecurityAuditReportFormatter.toMarkdown(report, localeCode: localeCode)
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        #endif
        copiedMarkdown = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            copiedMarkdown = false
        }
    }
}
