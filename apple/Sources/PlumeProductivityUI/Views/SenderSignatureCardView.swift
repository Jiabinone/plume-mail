import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

/// Compact inline business card rendered inside `SenderDossierPopover`
/// when signature fields (role, company, phone, WeChat, location, or links) are detected.
struct SenderSignatureCardView: View {
    @Bindable var store: AppStore
    let senderAddr: String
    let fallbackName: String

    @Environment(\.plumePalette) private var palette

    @State private var card: HarvestedContactCard? = nil
    @State private var copiedToken: String? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private var normalizedAddr: String {
        ContactsDirectoryBuilder.normalizeEmail(senderAddr)
    }

    var body: some View {
        Group {
            if let card, card.hasRichFields {
                cardBody(card)
            }
        }
        .task(id: "\(normalizedAddr):\(store.selectedDetail?.summary.id ?? "")") {
            resolveSignatureCard()
        }
    }

    private func cardBody(_ card: HarvestedContactCard) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "person.text.rectangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(l("harvester.dossier.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 4)

                let vcardCopied = copiedToken == "vcard"
                Button {
                    copyVCard(card)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: vcardCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(l(vcardCopied ? "harvester.action.copied_vcard" : "harvester.action.copy_vcard"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(vcardCopied ? palette.accentSuccess : palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(vcardCopied ? palette.accentSuccessSoft : palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                vcardCopied ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                                lineWidth: 0.75
                            )
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .help(l("harvester.dossier.copy_vcard_help"))
            }

            if let role = card.roleSummary {
                HStack(spacing: 5) {
                    Image(systemName: "briefcase.fill")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(role)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                }
            }

            SignatureCardChipsView(
                card: card,
                localeCode: localeCode,
                copiedToken: copiedToken,
                onCopyValue: { value, token in copyString(value, token: token) }
            )
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Resolution & Actions

    private func resolveSignatureCard() {
        let harvesterStore = SignatureHarvesterStore(isDemoMode: isDemoActive)

        if let detail = store.selectedDetail,
           ContactsDirectoryBuilder.normalizeEmail(detail.summary.from.address) == normalizedAddr,
           let parsed = SignatureHarvesterEngine.parseFromMessage(
               senderAddr: detail.summary.from.address,
               senderName: detail.summary.from.name ?? fallbackName,
               textBody: detail.textBody,
               messageId: detail.summary.id,
               subject: detail.summary.subject,
               dateTs: detail.summary.dateTs
           ) {
            harvesterStore.upsertCachedCards([parsed])
            card = parsed
            return
        }

        if let cached = harvesterStore.cachedCard(for: normalizedAddr), cached.hasRichFields {
            card = cached
            return
        }

        if isDemoActive,
           let demoMatch = SignatureHarvesterEngine.demoShowcaseCards(localeCode: localeCode)
               .first(where: { $0.email == normalizedAddr }) {
            card = demoMatch
            return
        }

        card = nil
    }

    private func copyVCard(_ card: HarvestedContactCard) {
        let vcf = SignatureHarvesterEngine.exportVCard([card])
        copyString(vcf, token: "vcard")
    }

    private func copyString(_ value: String, token: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        copiedToken = token
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if copiedToken == token {
                copiedToken = nil
            }
        }
    }

    private func l(_ key: String) -> String {
        SignatureHarvesterL10n.string(key, localeCode: localeCode)
    }
}

package func signaturePlatformIconName(_ platform: HarvestedSocialPlatform) -> String {
    switch platform {
    case .linkedin: "briefcase.fill"
    case .github: "chevron.left.forwardslash.chevron.right"
    case .twitterX: "at"
    case .website: "globe"
    }
}

/// Reusable wrapping chip strip for phones, WeChat, location, and social/website links.
struct SignatureCardChipsView: View {
    let card: HarvestedContactCard
    let localeCode: String
    let copiedToken: String?
    let onCopyValue: (String, String) -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let hasAny = !card.phones.isEmpty || card.wechatId != nil || card.location != nil || !card.socialLinks.isEmpty
        if hasAny {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(card.phones, id: \.self) { phone in
                    let token = "phone:\(card.email):\(phone)"
                    let copied = copiedToken == token
                    Button {
                        onCopyValue(phone, token)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: copied ? "checkmark" : "phone.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(phone)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .lineLimit(1)
                        }
                        .foregroundStyle(copied ? palette.accentSuccess : palette.accentPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(copied ? palette.accentSuccessSoft : palette.accentPrimarySoft))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                }

                if let wechat = card.wechatId {
                    let token = "wechat:\(card.email):\(wechat)"
                    let copied = copiedToken == token
                    Button {
                        onCopyValue(wechat, token)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: copied ? "checkmark" : "message.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("\(SignatureHarvesterL10n.string("harvester.field.wechat", localeCode: localeCode)): \(wechat)")
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                }

                if let location = card.location {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 9.5, weight: .medium))
                        Text(location)
                            .plumeFont(PlumeTypography.timestamp)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }

                ForEach(card.socialLinks) { link in
                    Button {
                        if let url = URL(string: link.urlString) {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: signaturePlatformIconName(link.platform))
                                .font(.system(size: 9.5, weight: .medium))
                            Text(SignatureHarvesterL10n.string("harvester.platform.\(link.platform.rawValue)", localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.surfaceSubtle))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                    .help(link.urlString)
                }
            }
        }
    }
}
