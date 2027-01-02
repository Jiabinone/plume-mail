import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Curated Rule Templates Gallery

package struct RuleTemplatesGalleryView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @Binding private var isExpanded: Bool
    @State private var installingTemplateId: String? = nil
    @State var selectedAiTemplateId: String = MailRuleTemplate.builtInTemplates().first?.id ?? "invoices-star"
    @State var aiSelectedLanguages: [RuleTemplateAiLanguagePack] = RuleTemplateAiLanguagePack.defaultSelection
    @State var aiCustomPrompt: String = ""
    @State var aiLocalizedPlan: RuleTemplateAiLocalizedPlan? = nil
    @State var aiEnabledConditionIds: Set<String> = []
    @State var isRunningAiLocalizer: Bool = false
    @State var isInstallingAiRule: Bool = false
    @State var aiLocalizerError: String? = nil
    @State var aiInstallFeedback: String? = nil
    @State var showAiDrawer: Bool = false
    @State var showRuleTemplatesAiStudio: Bool = false
    @State var aiLocalizerTask: Task<Void, Never>? = nil

    var locale: String { store.effectiveLocaleCode }


    package init(store: AppStore, isExpanded: Binding<Bool>) {
        self.store = store
        self._isExpanded = isExpanded
    }

    private func t(_ key: String) -> String {
        RuleTemplatesAndPortabilityL10n.string(key, localeCode: locale)
    }

    package var body: some View {
        let templates = MailRuleTemplate.builtInTemplates()

        let title = t("rules.gallery.section")
        let toggle = t(isExpanded ? "rules.gallery.toggle_collapse" : "rules.gallery.toggle_expand")
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "square.grid.2x2")
                            .foregroundStyle(palette.accentPrimary)
                            .accessibilityHidden(true)
                        Text(title)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer(minLength: 4)
                        Text(toggle)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(minHeight: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title) · \(toggle)")

                aiGalleryEntryButton
            }

            if showAiDrawer {
                ruleTemplatesAiDrawerSection
            }

            if isExpanded {
                Text(t("rules.gallery.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: PlumeMetrics.space2),
                        GridItem(.flexible(), spacing: PlumeMetrics.space2),
                    ],
                    alignment: .leading, spacing: PlumeMetrics.space2
                ) {
                    ForEach(templates) { template in
                        templateCard(template)
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.increasedContrast ? palette.borderStrong : palette.borderSubtle, lineWidth: 1))
        .sheet(isPresented: $showRuleTemplatesAiStudio) {
            ruleTemplatesAiStudioSheet
        }
        .onDisappear {
            aiLocalizerTask?.cancel()
        }
    }

    private func templateCard(_ template: MailRuleTemplate) -> some View {
        let isInstalled = store.isRuleTemplateInstalled(template)
        let isInstalling = installingTemplateId == template.id
        let tone = accentColors(for: template.accentStyle)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .fill(tone.soft)
                        .frame(width: 26, height: 26)
                    Image(systemName: template.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tone.solid)
                }

                Text(t(template.titleKey))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)
            }

            Text(t(template.subtitleKey))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            HStack(spacing: PlumeMetrics.space1 + 2) {
                if isInstalled {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(t("rules.gallery.added"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentSuccessSoft))
                } else {
                    Button {
                        guard installingTemplateId == nil else { return }
                        installingTemplateId = template.id
                        Task {
                            defer { installingTemplateId = nil }
                            await store.installRuleTemplate(template)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if isInstalling {
                                ProgressView()
                                    .controlSize(.mini)
                                    .scaleEffect(0.7)
                            } else {
                                Image(systemName: "plus")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(t("rules.gallery.add"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(installingTemplateId != nil)
                }

                Spacer(minLength: PlumeMetrics.space1)

                aiTemplateCardButton(for: template)

                Button {
                    store.openRuleTemplateInEditor(template)
                } label: {
                    Text(t("rules.gallery.customize"))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                isInstalled ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    private func accentColors(for style: RuleTemplateAccent) -> (solid: Color, soft: Color) {
        switch style {
        case .star: (palette.accentStar, palette.accentStarSoft)
        case .ai: (palette.accentAi, palette.accentAiSoft)
        case .otp: (palette.accentOtp, palette.accentOtpSoft)
        case .warning: (palette.accentWarning, palette.accentWarningSoft)
        case .primary: (palette.accentPrimary, palette.accentPrimarySoft)
        case .success: (palette.accentSuccess, palette.accentSuccessSoft)
        }
    }
}

// MARK: - Rule JSON Import Preview Sheet

package struct RuleImportPreviewSheet: View {
    @Bindable package var store: AppStore
    package let preview: MailRuleImportPreview

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @State private var isImporting: Bool = false

    private var locale: String { store.effectiveLocaleCode }


    package init(
        store: AppStore,
        preview: MailRuleImportPreview
    ) {
        self.store = store
        self.preview = preview
    }
    private func t(_ key: String) -> String {
        RuleTemplatesAndPortabilityL10n.string(key, localeCode: locale)
    }

    package var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("rules.import_preview.title"))
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)

                    Text(
                        RuleTemplatesAndPortabilityL10n.formatted(
                            "rules.import_preview.subtitle",
                            localeCode: locale,
                            Int64(preview.schemaVersion)
                        )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                }

                Spacer()

                PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11) {
                    dismiss()
                }
                .focusEffectDisabled()
                .disabled(isImporting)
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space3)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    statBadge(
                        count: preview.rulesToImport.count,
                        label: t("rules.import_preview.stat_new"),
                        tint: palette.accentPrimary,
                        background: palette.accentPrimarySoft
                    )
                    statBadge(
                        count: preview.duplicateSkippedCount,
                        label: t("rules.import_preview.stat_duplicate"),
                        tint: palette.inkSecondary,
                        background: palette.surfaceSubtle
                    )
                    statBadge(
                        count: preview.invalidSkippedCount,
                        label: t("rules.import_preview.stat_invalid"),
                        tint: preview.invalidSkippedCount > 0 ? palette.accentWarning : palette.inkSecondary,
                        background: preview.invalidSkippedCount > 0 ? palette.accentWarningSoft : palette.surfaceSubtle
                    )
                }

                if preview.rulesToImport.isEmpty {
                    VStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "checkmark.seal")
                            .font(.system(size: 24, weight: .medium))
                            .foregroundStyle(palette.inkTertiary)
                        Text(t("rules.import_preview.empty_title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(t("rules.import_preview.empty_desc"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, PlumeMetrics.space5)
                } else {
                    ScrollView {
                        PlumeGlassCard(
                            cornerRadius: PlumeMetrics.radiusMd,
                            padding: EdgeInsets(
                                top: PlumeMetrics.space3,
                                leading: PlumeMetrics.space4,
                                bottom: PlumeMetrics.space3,
                                trailing: PlumeMetrics.space4
                            ),
                            elevation: .card
                        ) {
                            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                                ForEach(Array(preview.rulesToImport.enumerated()), id: \.offset) { index, rule in
                                    if index > 0 {
                                        SettingsRowDivider()
                                    }
                                    previewRuleRow(rule)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            SettingsFooterBar {
                Spacer()

                Button(store.l("action.cancel")) {
                    dismiss()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                .focusEffectDisabled()
                .disabled(isImporting)

                Button {
                    guard !isImporting, !preview.rulesToImport.isEmpty else { return }
                    isImporting = true
                    Task {
                        defer { isImporting = false }
                        _ = await store.commitImportedMailRules(preview)
                        dismiss()
                    }
                } label: {
                    HStack(spacing: 6) {
                        if isImporting {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.75)
                            Text(t("rules.import_preview.importing"))
                        } else {
                            Text(
                                RuleTemplatesAndPortabilityL10n.formatted(
                                    "rules.import_preview.confirm",
                                    localeCode: locale,
                                    Int64(preview.rulesToImport.count)
                                )
                            )
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .focusEffectDisabled()
                .disabled(preview.rulesToImport.isEmpty || isImporting)
            }
        }
        .background(palette.canvasList)
        .frame(width: 540, height: 460)
    }

    private func statBadge(count: Int, label: String, tint: Color, background: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(count)")
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(tint)
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(background))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func previewRuleRow(_ rule: MailRule) -> some View {
        let condSummary = MailRuleHelper.conditionSummary(for: rule, localeCode: locale)
        let actSummary = MailRuleHelper.actionSummary(for: rule, localeCode: locale)
        let modeKey = rule.matchMode == .all ? "rules.import_preview.match_all" : "rules.import_preview.match_any"

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(rule.name)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text(t(modeKey))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.surfaceSubtle))
            }

            Text("\(condSummary) → \(actSummary)")
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
        }
    }
}

@MainActor
package enum RulePortabilityFilePanel {
    package static func exportRules(store: AppStore) {
        let locale = store.effectiveLocaleCode
        guard !store.mailRules.isEmpty else {
            store.ruleStatusMessage = nil
            store.ruleErrorMessage = RuleTemplatesAndPortabilityL10n.string(
                "rules.portability.export_empty",
                localeCode: locale
            )
            return
        }

        let panel = NSSavePanel()
        panel.title = RuleTemplatesAndPortabilityL10n.string(
            "rules.portability.export_panel_title",
            localeCode: locale
        )
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = RuleTemplatesAndPortabilityL10n.string(
            "rules.portability.export_default_filename",
            localeCode: locale
        )
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try store.exportMailRulesBundleData()
            try data.write(to: url, options: .atomic)
            store.ruleErrorMessage = nil
            store.ruleStatusMessage = RuleTemplatesAndPortabilityL10n.formatted(
                "rules.portability.export_success",
                localeCode: locale,
                Int64(store.mailRules.count),
                url.lastPathComponent
            )
        } catch {
            store.ruleStatusMessage = nil
            store.ruleErrorMessage = RuleTemplatesAndPortabilityL10n.formatted(
                "rules.portability.export_failed",
                localeCode: locale,
                error.localizedDescription
            )
        }
    }

    package static func previewImport(store: AppStore) -> MailRuleImportPreview? {
        let locale = store.effectiveLocaleCode
        let panel = NSOpenPanel()
        panel.title = RuleTemplatesAndPortabilityL10n.string(
            "rules.portability.import_panel_title",
            localeCode: locale
        )
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            store.ruleStatusMessage = nil
            store.ruleErrorMessage = RuleTemplatesAndPortabilityL10n.formatted(
                "rules.portability.import_read_failed",
                localeCode: locale,
                error.localizedDescription
            )
            return nil
        }

        do {
            let preview = try store.previewImportMailRules(from: data)
            store.ruleErrorMessage = nil
            return preview
        } catch let err as MailRulePortabilityError {
            store.ruleStatusMessage = nil
            store.ruleErrorMessage = err.localizedMessage(localeCode: locale)
            return nil
        } catch {
            store.ruleStatusMessage = nil
            store.ruleErrorMessage = RuleTemplatesAndPortabilityL10n.formatted(
                "rules.portability.import_read_failed",
                localeCode: locale,
                error.localizedDescription
            )
            return nil
        }
    }
}
