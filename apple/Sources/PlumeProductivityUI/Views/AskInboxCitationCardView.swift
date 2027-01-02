import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

package struct AskInboxCitationCardView: View {
    package let citation: InboxCitation
    package let translationState: AskInboxCitationTranslationState
    package let localeCode: String
    package let effectiveLocale: Locale
    package let noSubjectLabel: String
    package let openEmailLabel: String
    package let isTranslationDisabled: Bool
    package let onToggleTranslation: () -> Void
    package let onOpenEmail: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        citation: InboxCitation,
        translationState: AskInboxCitationTranslationState,
        localeCode: String,
        effectiveLocale: Locale,
        noSubjectLabel: String,
        openEmailLabel: String,
        isTranslationDisabled: Bool = false,
        onToggleTranslation: @escaping () -> Void,
        onOpenEmail: @escaping () -> Void
    ) {
        self.citation = citation
        self.translationState = translationState
        self.localeCode = localeCode
        self.effectiveLocale = effectiveLocale
        self.noSubjectLabel = noSubjectLabel
        self.openEmailLabel = openEmailLabel
        self.isTranslationDisabled = isTranslationDisabled
        self.onToggleTranslation = onToggleTranslation
        self.onOpenEmail = onOpenEmail
    }

    package var body: some View {
        let detectedCode = AskInboxConversationEngine.detectCitationLanguageCode(citation)
        let isForeign = AskInboxConversationEngine.isForeignCitation(citation, uiLocaleCode: localeCode)
        let langBadge = AskInboxConversationEngine.languageBadgeLabel(
            for: detectedCode,
            localeCode: localeCode
        )
        let subjectText = citation.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? noSubjectLabel
            : citation.subject

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3 + 2,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3 + 2
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    Text(citation.senderName)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text("·")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)

                    Text(subjectText)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let langBadge {
                        Text(langBadge)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(isForeign ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(isForeign ? palette.accentAiSoft : palette.surfaceSubtle)
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    isForeign
                                        ? palette.accentAi.opacity(palette.isDark ? 0.38 : 0.24)
                                        : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    if citation.dateTs > 0 {
                        Text(
                            citation.date.formatted(
                                Date.FormatStyle(date: .abbreviated, time: .shortened, locale: effectiveLocale)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    translationToggleButton(isForeign: isForeign)
                    openEmailButton
                }

                if !citation.snippet.isEmpty {
                    Text(citation.snippet)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(3)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if case .translated(let payload, let showing) = translationState, showing {
                    bilingualTranslationBlock(payload)
                        .transition(PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion))
                } else if case .failed(let message) = translationState {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentDanger)
                        Text(message)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(2)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                            .fill(palette.accentDangerSoft)
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func translationToggleButton(isForeign: Bool) -> some View {
        let isHighlighted: Bool = {
            switch translationState {
            case .translated(_, let showing): return showing
            case .idle: return isForeign
            case .loading, .failed: return false
            }
        }()

        let labelText: String = {
            switch translationState {
            case .idle:
                return AskInboxConversationL10n.string("ask_chat.citation.translate", localeCode: localeCode)
            case .loading:
                return AskInboxConversationL10n.string("ask_chat.citation.translating", localeCode: localeCode)
            case .translated(_, let showing):
                return AskInboxConversationL10n.string(
                    showing ? "ask_chat.citation.show_original" : "ask_chat.citation.show_translation",
                    localeCode: localeCode
                )
            case .failed:
                return AskInboxConversationL10n.string("ask_chat.citation.retry_translate", localeCode: localeCode)
            }
        }()

        Button(action: onToggleTranslation) {
            HStack(spacing: 4) {
                if translationState.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.62)
                        .frame(width: 10, height: 10)
                } else {
                    Image(systemName: "translate")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                Text(labelText)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(isHighlighted ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(isHighlighted ? palette.accentAiSoft : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    isHighlighted
                        ? palette.accentAi.opacity(palette.isDark ? 0.42 : 0.28)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isTranslationDisabled || translationState.isLoading)
        .fixedSize(horizontal: true, vertical: false)
        .help(AskInboxConversationL10n.string("ask_chat.citation.translate_help", localeCode: localeCode))
    }

    private var openEmailButton: some View {
        Button(action: onOpenEmail) {
            HStack(spacing: 3) {
                Text(openEmailLabel)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                    .fill(palette.accentPrimarySoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                    .strokeBorder(palette.surfaceSelectionBorder, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private func bilingualTranslationBlock(_ payload: AskInboxTranslatedCitation) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(palette.accentAi)
                .frame(width: 2.5)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(AskInboxConversationL10n.string("ask_chat.citation.bilingual_label", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)

                    if payload.isOfflineDemo {
                        Text(AskInboxConversationL10n.string("ask_chat.citation.demo_badge", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(palette.surfaceSubtle))
                    }
                }

                if !payload.translatedSubject.isEmpty
                    && payload.translatedSubject.caseInsensitiveCompare(citation.subject) != .orderedSame {
                    Text(payload.translatedSubject)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !payload.translatedSnippet.isEmpty {
                    Text(payload.translatedSnippet)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .lineSpacing(2)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentAiSoft.opacity(palette.isDark ? 0.55 : 0.72))
        )
    }
}
