import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

/// Compact inline Atelier player bar for navigating and controlling email Read-Aloud synthesis.
package struct EmailReadAloudBarView: View {
    package let service: EmailReadAloudService
    package let detail: MessageDetail
    package let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var languageBadgeTitle: String {
        switch service.document?.language ?? .enUS {
        case .enUS:
            EmailReadAloudL10n.l("read_aloud.player.lang_en", localeCode: localeCode)
        case .zhHans:
            EmailReadAloudL10n.l("read_aloud.player.lang_zh", localeCode: localeCode)
        }
    }

    private var remainingTimeText: String {
        EmailReadAloudL10n.formatRemainingDuration(
            seconds: service.estimatedRemainingSeconds,
            localeCode: localeCode
        )
    }

    private var chunkProgressText: String {
        let total = max(1, service.chunkCount)
        let current = min(total, service.currentChunkIndex + 1)
        return EmailReadAloudL10n.lf(
            "read_aloud.player.chunk_progress",
            localeCode: localeCode,
            Int64(current),
            Int64(total)
        )
    }


    package init(
        service: EmailReadAloudService,
        detail: MessageDetail,
        localeCode: String
    ) {
        self.service = service
        self.detail = detail
        self.localeCode = localeCode
    }
    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 10),
            elevation: .flat,
            accentBarColor: palette.accentPrimary,
            tint: palette.accentPrimary
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                transportControls
                dividerLine
                progressAndPreview
                Spacer(minLength: PlumeMetrics.space2)
                utilityControls
            }
        }
    }

    private var transportControls: some View {
        HStack(spacing: 2) {
            PlumeIconButton(
                systemImage: service.isPlaying ? "pause.fill" : "play.fill",
                isActive: true,
                activeTint: palette.accentPrimary,
                size: 26,
                iconSize: 11,
                helpText: EmailReadAloudL10n.l(
                    service.isPlaying ? "read_aloud.player.pause" : "read_aloud.player.play",
                    localeCode: localeCode
                )
            ) {
                service.togglePlayPause()
            }

            PlumeIconButton(
                systemImage: "backward.end.fill",
                isDisabled: !service.canStepPrevious,
                size: 24,
                iconSize: 10.5,
                helpText: EmailReadAloudL10n.l("read_aloud.player.previous", localeCode: localeCode)
            ) {
                service.previousChunk()
            }

            PlumeIconButton(
                systemImage: "forward.end.fill",
                isDisabled: !service.canStepNext,
                size: 24,
                iconSize: 10.5,
                helpText: EmailReadAloudL10n.l("read_aloud.player.next", localeCode: localeCode)
            ) {
                service.nextChunk()
            }
        }
        .fixedSize()
    }

    private var progressAndPreview: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(languageBadgeTitle)
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(palette.accentPrimary.opacity(palette.isDark ? 0.20 : 0.12))
                )
                .fixedSize()

            Text(chunkProgressText)
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize()

            Text(
                service.currentChunk?.text
                    ?? EmailReadAloudL10n.l("read_aloud.player.empty_notice", localeCode: localeCode)
            )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(minWidth: 60, maxWidth: .infinity, alignment: .leading)
        }
    }

    private var utilityControls: some View {
        HStack(spacing: PlumeMetrics.space2 - 2) {
            Text(remainingTimeText)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize()

            speedMenu

            quotesToggleChip

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10,
                helpText: EmailReadAloudL10n.l("read_aloud.player.close", localeCode: localeCode)
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    service.stop()
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var speedMenu: some View {
        Menu {
            ForEach(EmailReadAloudSpeed.allCases) { preset in
                Button {
                    service.setSpeed(preset)
                } label: {
                    HStack {
                        Text(preset.displayLabel)
                        if preset == service.speed {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Text(service.speed.displayLabel)
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(
            EmailReadAloudL10n.lf(
                "read_aloud.player.speed_help",
                localeCode: localeCode,
                service.speed.displayLabel
            )
        )
    }

    private var quotesToggleChip: some View {
        let active = service.includeQuotes
        return Button {
            service.setIncludeQuotes(!active, for: detail)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: active ? "quote.bubble.fill" : "quote.bubble")
                    .font(.system(size: 10, weight: .semibold))
                Text(EmailReadAloudL10n.l("read_aloud.player.quotes_toggle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(active ? .semibold : .medium)
            }
            .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(active ? palette.accentPrimary.opacity(palette.isDark ? 0.20 : 0.13) : palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        active ? palette.accentPrimary.opacity(0.30) : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(
            EmailReadAloudL10n.l(
                active ? "read_aloud.player.quotes_help_on" : "read_aloud.player.quotes_help_off",
                localeCode: localeCode
            )
        )
    }

    private var dividerLine: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(width: 1, height: 14)
    }
}
