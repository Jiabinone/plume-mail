import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct DraftRecoveryBannerView: View {
    package let status: DraftRecoveryStatus
    package let localeCode: String
    package let onRestore: (LocalDraftSnapshot) -> Void
    package let onDiscard: (LocalDraftSnapshot) -> Void

    @Environment(\.plumePalette) private var palette


    package init(
        status: DraftRecoveryStatus,
        localeCode: String,
        onRestore: @escaping (LocalDraftSnapshot) -> Void,
        onDiscard: @escaping (LocalDraftSnapshot) -> Void
    ) {
        self.status = status
        self.localeCode = localeCode
        self.onRestore = onRestore
        self.onDiscard = onDiscard
    }
    package var body: some View {
        if let snapshot = status.snapshot {
            let isConflict: Bool = {
                if case .remoteNewerConflict = status { return true }
                return false
            }()
            let accent = isConflict ? palette.accentWarning : palette.accentPrimary
            let savedTimeText = relativeTimeString(
                for: Date(timeIntervalSince1970: TimeInterval(snapshot.updatedAtTs)),
                localeCode: localeCode
            )
            let preview = snapshot.previewText()
            let previewLabel = preview.isEmpty
                ? ComposeProductivityL10n.string("compose.recovery.preview_empty", localeCode: localeCode)
                : preview

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
                elevation: .flat,
                accentBarColor: accent,
                tint: accent
            ) {
                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    Image(systemName: isConflict ? "exclamationmark.triangle.fill" : "clock.arrow.circlepath")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 22, height: 22)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(isConflict ? palette.accentWarningSoft : palette.accentPrimarySoft)
                        )

                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: PlumeMetrics.space2) {
                            Text(ComposeProductivityL10n.string(
                                isConflict ? "compose.recovery.conflict_title" : "compose.recovery.title",
                                localeCode: localeCode
                            ))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                            Text(ComposeProductivityL10n.format(
                                "compose.recovery.meta",
                                localeCode: localeCode,
                                savedTimeText,
                                Int64(snapshot.characterCount)
                            ))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .fixedSize()
                        }

                        if case .remoteNewerConflict(_, let remoteTs) = status {
                            let remoteTimeText = relativeTimeString(
                                for: Date(timeIntervalSince1970: TimeInterval(remoteTs)),
                                localeCode: localeCode
                            )
                            Text(ComposeProductivityL10n.format(
                                "compose.recovery.conflict_detail",
                                localeCode: localeCode,
                                remoteTimeText,
                                savedTimeText
                            ))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentWarning)
                            .lineLimit(1)
                        }

                        Text(previewLabel)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    HStack(spacing: 6) {
                        Button {
                            onRestore(snapshot)
                        } label: {
                            Text(ComposeProductivityL10n.string(
                                isConflict ? "compose.recovery.restore_local" : "compose.recovery.restore",
                                localeCode: localeCode
                            ))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkOnAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentPrimary)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .fixedSize()
                        .help(ComposeProductivityL10n.string("compose.recovery.restore_help", localeCode: localeCode))

                        Button {
                            onDiscard(snapshot)
                        } label: {
                            Text(ComposeProductivityL10n.string("compose.recovery.discard", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .fixedSize()
                        .help(ComposeProductivityL10n.string("compose.recovery.discard_help", localeCode: localeCode))
                    }
                }
            }
        }
    }
}
