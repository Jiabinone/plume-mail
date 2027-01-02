import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Lightweight banner surfaced above the compose editor when replying to a foreign-language
/// email while drafting in a different language, offering one-click translation & verification.
package struct ComposeReplyLanguageBannerView: View {
    package let mismatch: ComposeReplyLanguageMismatch
    package let register: ComposeCulturalRegister
    package let localeCode: String
    package let onConvertAndVerify: () -> Void
    package let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        mismatch: ComposeReplyLanguageMismatch,
        register: ComposeCulturalRegister,
        localeCode: String,
        onConvertAndVerify: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.mismatch = mismatch
        self.register = register
        self.localeCode = localeCode
        self.onConvertAndVerify = onConvertAndVerify
        self.onDismiss = onDismiss
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let prompt = ComposeCrossLangL10n.format(
            "compose.crosslang.banner.prompt",
            localeCode: localeCode,
            mismatch.recipientLanguage.nativeName,
            mismatch.draftLanguage.nativeName
        )
        let convertLabel = ComposeCrossLangL10n.format(
            "compose.crosslang.banner.convert",
            localeCode: localeCode,
            mismatch.recipientLanguage.nativeName
        )
        let convertHelp = ComposeCrossLangL10n.format(
            "compose.crosslang.banner.convert_help",
            localeCode: localeCode,
            mismatch.recipientLanguage.nativeName,
            register.localizedTitle(localeCode: localeCode)
        )

        HStack(spacing: PlumeMetrics.space2) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(palette.accentPrimary)
                .frame(width: 3, height: 18)

            Image(systemName: "character.bubble.fill")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(prompt)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Text(register.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(palette.accentPrimarySoft)
                .clipShape(Capsule())
                .lineLimit(1)

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onConvertAndVerify()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(convertLabel)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimary)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .fixedSize()
            .help(convertHelp)

            PlumeIconButton(
                systemImage: "xmark",
                size: 20,
                iconSize: 9.5,
                helpText: ComposeCrossLangL10n.string("compose.crosslang.banner.dismiss", localeCode: localeCode)
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onDismiss()
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentPrimarySoft.opacity(palette.isDark ? 0.55 : 0.72)))
        .overlay(
            shape.strokeBorder(
                palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
    }
}
