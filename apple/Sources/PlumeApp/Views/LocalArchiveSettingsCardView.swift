import PlumeModels
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeReaderKit
import SwiftUI

/// Atelier settings card inside Connection Settings providing one-click access
/// to the offline `.eml` / `.mbox` Archive Inspector & Safe Preview Studio.
struct LocalArchiveSettingsCardView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @State private var showInspector: Bool = false
    @State private var showVaultExport: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }

    private func l(_ key: String) -> String {
        LocalArchiveL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        SettingsSectionCard(
            title: l("local_archive.card.title"),
            footer: l("local_archive.card.footer"),
            headerAccessory: {
                offlineBadge
            }
        ) {
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "archivebox.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                Text(l("local_archive.card.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        showVaultExport = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "books.vertical")
                                .font(.system(size: 11, weight: .semibold))
                            Text(KnowledgeVaultL10n.string("vault.entry.settings_button", localeCode: localeCode))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .help(KnowledgeVaultL10n.string("vault.entry.settings_help", localeCode: localeCode))

                    Button {
                        showInspector = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "doc.text.magnifyingglass")
                                .font(.system(size: 11, weight: .semibold))
                            Text(l("local_archive.card.open_button"))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            .padding(.vertical, 2)

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                capabilityPill(icon: "doc.plaintext", text: l("local_archive.card.pill_formats"))
                capabilityPill(icon: "hand.raised.slash", text: l("local_archive.card.pill_privacy"))
                capabilityPill(icon: "square.and.arrow.up", text: l("local_archive.card.pill_export"))
                Spacer(minLength: 0)
            }
        }
        .sheet(isPresented: $showInspector) {
            LocalArchiveInspectorSheetView(store: store)
        }
        .sheet(isPresented: $showVaultExport) {
            KnowledgeVaultExportSheetView(store: store)
        }
    }

    private var offlineBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "lock.shield")
                .font(.system(size: 10, weight: .semibold))
            Text(l("local_archive.card.badge"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
        }
        .foregroundStyle(palette.accentSuccess)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(palette.accentSuccessSoft))
    }

    private func capabilityPill(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .medium))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(palette.inkSecondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                .fill(palette.surfaceSubtle)
        )
    }
}

// MARK: - Shared Inspector Subviews & Date Formatter

struct LocalArchiveEmptyLandingView: View {
    let localeCode: String
    let onOpenFile: () -> Void
    let onLoadSample: () -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        LocalArchiveL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 56, height: 56)
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
            }

            Text(l("local_archive.empty.title"))
                .plumeFont(PlumeTypography.windowTitle)
                .foregroundStyle(palette.inkPrimary)

            Text(l("local_archive.empty.desc"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    onOpenFile()
                } label: {
                    Text(l("local_archive.action.open_file"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))

                Button {
                    onLoadSample()
                } label: {
                    Text(l("local_archive.action.load_sample"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            }
            .padding(.top, PlumeMetrics.space1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }
}

struct LocalArchiveDropOverlayView: View {
    let localeCode: String
    @Environment(\.plumePalette) private var palette

    var body: some View {
        ZStack {
            palette.canvasDetail.opacity(0.86)
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(LocalArchiveL10n.string("local_archive.drop.overlay", localeCode: localeCode))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(PlumeMetrics.space6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                    .strokeBorder(palette.accentPrimary, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                            .fill(palette.accentPrimarySoft)
                    )
            )
            .padding(PlumeMetrics.space5)
        }
    }
}

struct LocalArchiveAttachmentsStripView: View {
    let attachments: [LocalArchiveAttachment]
    let localeCode: String
    let onSave: (LocalArchiveAttachment) -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LocalArchiveL10n.format("local_archive.attachments.title", localeCode: localeCode, Int64(attachments.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PlumeMetrics.space2) {
                    ForEach(attachments) { att in
                        HStack(spacing: 8) {
                            Image(systemName: "paperclip")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(att.safeFilename)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Text("\(att.contentType) · \(ByteCountFormatter.string(fromByteCount: Int64(att.sizeBytes), countStyle: .file))")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                            }

                            Button {
                                onSave(att)
                            } label: {
                                Text(LocalArchiveL10n.string("local_archive.action.save_attachment", localeCode: localeCode))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceCard)
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                        )
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList)
    }
}

@MainActor
enum LocalArchiveDisplayFormatters {
    private static var formattersByLocale: [String: DateFormatter] = [:]

    static func shortDate(ts: Int64?, fallback: String, localeCode: String) -> String {
        guard let ts else { return fallback }
        let resolved = LocalArchiveL10n.resolvedLocaleCode(from: localeCode)
        let formatter: DateFormatter
        if let cached = formattersByLocale[resolved] {
            formatter = cached
        } else {
            let df = DateFormatter()
            df.locale = Locale(identifier: resolved)
            df.dateStyle = .medium
            df.timeStyle = .short
            formattersByLocale[resolved] = df
            formatter = df
        }
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}
