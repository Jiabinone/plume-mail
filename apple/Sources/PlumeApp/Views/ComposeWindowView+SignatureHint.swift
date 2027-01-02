import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeWindowView {
    var composeSignatureHintStrip: some View {
        let currentSig = mirroredDraftSignature ?? store.activeComposeSignature
        let editableBody = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: currentSig
        ).editableBody
        let analysisText = [
            store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines),
            editableBody.trimmingCharacters(in: .whitespacesAndNewlines),
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n")

        let account = store.accounts.first(where: { $0.id == store.composeState.accountId }) ?? store.accounts.first
        let trimmedEmailName = account?.email.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let accountName = trimmedEmailName.isEmpty ? (account?.displayName ?? "") : trimmedEmailName
        let accountEmail = account?.email.address ?? ""
        let isDemo = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")

        return ComposeLocalizedSignatureHintBar(
            analysisText: analysisText,
            activeSignatureText: currentSig,
            accountName: accountName,
            accountEmail: accountEmail,
            accounts: store.accounts,
            isDemoMode: isDemo,
            localeCode: store.effectiveLocaleCode,
            onSwitchSignature: { profile, renderedSignature in
                let oldSig = mirroredDraftSignature ?? store.activeComposeSignature
                let swapped = ComposeSignatureHelper.swapSignature(
                    in: store.composeState.body,
                    from: oldSig,
                    to: renderedSignature
                )
                if swapped == store.composeState.body,
                   ComposeSignatureHelper.splitBodyAndSignature(store.composeState.body, signature: oldSig)
                       .trailingSignatureBlock.isEmpty
                {
                    store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
                        body: store.composeState.body,
                        signature: renderedSignature
                    )
                } else {
                    store.composeState.body = swapped
                }
                mirroredDraftSignature = renderedSignature
                draftSaved = false
                scheduleDraftAutosave()
                store.showActionToast(
                    SignatureAiLocalizerL10n.format(
                        "sig_ai.compose_hint.switched_toast_fmt",
                        localeCode: store.effectiveLocaleCode,
                        profile.title
                    )
                )
            }
        )
    }
}

/// Subtle dismissible one-click hint chip suggesting a saved localized signature
/// matching the active thread or draft language.
private struct ComposeLocalizedSignatureHintBar: View {
    let analysisText: String
    let activeSignatureText: String?
    let accountName: String
    let accountEmail: String
    let accounts: [AccountInfo]
    let isDemoMode: Bool
    let localeCode: String
    let onSwitchSignature: (SignatureProfile, String) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dismissedKey: String? = nil

    private var suggestion: (profile: SignatureProfile, language: TranslationTargetLanguage)? {
        let studioStore = SignatureStudioStore.shared
        let profiles = studioStore.state.profiles
        guard let matched = SignatureAiLocalizerEngine.suggestedLocalizedProfile(
            forText: analysisText,
            profiles: profiles,
            activeSignatureText: activeSignatureText
        ) else {
            return nil
        }
        let rendered = SignatureStudioEngine.renderBody(
            matched.profile.body,
            accountName: accountName,
            accountEmail: accountEmail
        )
        if ComposeSignatureHelper.normalize(rendered) == ComposeSignatureHelper.normalize(activeSignatureText) {
            return nil
        }
        let key = "\(matched.language.rawValue)::\(matched.profile.id)"
        guard dismissedKey != key else { return nil }
        return matched
    }

    var body: some View {
        Group {
            if let match = suggestion {
                let key = "\(match.language.rawValue)::\(match.profile.id)"
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                HStack(spacing: 6) {
                    Image(systemName: "signature")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(
                        SignatureAiLocalizerL10n.format(
                            "sig_ai.compose_hint.title_fmt",
                            localeCode: localeCode,
                            match.language.nativeName,
                            match.profile.title
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                    Button(SignatureAiLocalizerL10n.string("sig_ai.compose_hint.switch", localeCode: localeCode)) {
                        let rendered = SignatureStudioEngine.renderBody(
                            match.profile.body,
                            accountName: accountName,
                            accountEmail: accountEmail
                        )
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onSwitchSignature(match.profile, rendered)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            dismissedKey = key
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(palette.inkTertiary)
                            .frame(width: 16, height: 16)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(SignatureAiLocalizerL10n.string("sig_ai.compose_hint.dismiss", localeCode: localeCode))
                    .accessibilityLabel(SignatureAiLocalizerL10n.string("sig_ai.compose_hint.dismiss", localeCode: localeCode))
                }
                .padding(.leading, 10)
                .padding(.trailing, 6)
                .padding(.vertical, 4)
                .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.55 : 0.8)))
                .overlay(shape.strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 2)
                .padding(.bottom, 4)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .onAppear {
            SignatureStudioStore.shared.syncDemoSession(
                isDemo: isDemoMode,
                accounts: accounts,
                localeCode: localeCode
            )
        }
    }
}
