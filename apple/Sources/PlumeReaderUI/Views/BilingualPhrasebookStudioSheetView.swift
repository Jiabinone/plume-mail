import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

/// 860×620 macOS Atelier sheet for mining bilingual business idioms, decoding cultural subtext,
/// saving reusable templates to the Expression Vault, inserting into Reply/Compose, and exporting.
package struct BilingualPhrasebookStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: PhrasebookStudioTab = .mineEmail
    @State private var explanationLanguage: TranslationTargetLanguage
    @State private var extraction: PhrasebookExtractionResult? = nil
    @State private var isMining: Bool = false
    @State private var errorMessage: String? = nil
    @State private var miningTask: Task<Void, Never>? = nil
    @State private var lastAutoMinedMessageId: String? = nil

    @State private var vaultQuery: String = ""
    @State private var selectedRegister: PhrasebookRegister? = nil
    @State private var favoritesOnly: Bool = false

    @State private var feedbackMessage: String? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    private var vaultStore: BilingualPhrasebookStore { .shared }

    package init(store: AppStore, detail: MessageDetail, onOpenCompose: @escaping () -> Void) {
        self.store = store
        self.detail = detail
        self.onOpenCompose = onOpenCompose
        _explanationLanguage = State(
            initialValue: BilingualPhrasebookEngine.suggestExplanationLanguage(for: store.effectiveLocaleCode)
        )
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String {
        BilingualPhrasebookL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = BilingualPhrasebookL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)

            if isDemoActive && !isAiEnabled {
                infoBanner(icon: "sparkles", tint: palette.accentAi, bg: palette.accentAiSoft.opacity(0.65), text: l("phrasebook.demo.banner"))
            } else if !isAiEnabled && !isDemoActive {
                aiDisabledBanner
            }

            if let errorMessage {
                infoBanner(icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, bg: palette.accentWarningSoft, text: errorMessage)
            }

            Group {
                switch selectedTab {
                case .mineEmail: mineEmailTab
                case .vault: vaultTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 860, height: 620)
        .background(palette.canvasDetail)
        .onAppear {
            vaultStore.configureForMode(isDemo: isDemoActive, localeCode: localeCode)
            if lastAutoMinedMessageId != detail.summary.id {
                lastAutoMinedMessageId = detail.summary.id
                if isAiEnabled || isDemoActive { triggerMining() }
            }
        }
        .onDisappear {
            miningTask?.cancel(); miningTask = nil
            feedbackResetTask?.cancel(); feedbackResetTask = nil
        }
    }

    // MARK: - Header & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                Image(systemName: "text.book.closed.fill").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(l("phrasebook.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if let extraction {
                        let isDemo = extraction.usedDemoFallback
                        Text(l(isDemo ? "phrasebook.badge.demo" : "phrasebook.badge.ai"))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                            .foregroundStyle(isDemo ? palette.accentPrimary : palette.accentAi)
                            .padding(.horizontal, 7.5).padding(.vertical, 2)
                            .background(Capsule().fill(isDemo ? palette.accentPrimarySoft : palette.accentAiSoft))
                    }
                }
                Text(l("phrasebook.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer()
            explanationLanguageMenu
            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("phrasebook.sheet.close"), accessibilityLabelText: l("phrasebook.sheet.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var explanationLanguageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    explanationLanguage = lang
                    if isAiEnabled || isDemoActive { triggerMining() }
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == explanationLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 11, weight: .semibold))
                Text("\(l("phrasebook.lang.explain")): \(explanationLanguage.nativeName)")
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(PhrasebookStudioTab.allCases) { tab in
                let isSelected = selectedTab == tab
                let badgeCount: Int? = switch tab {
                case .mineEmail: extraction?.entries.count
                case .vault: vaultStore.entries.count
                }
                Button {
                    PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { selectedTab = tab }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.sfSymbol).font(.system(size: 11.5, weight: .semibold))
                        Text(tab.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                        if let badgeCount {
                            Text("\(badgeCount)")
                                .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).monospacedDigit()
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                        }
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentAiSoft.opacity(0.65) : Color.clear))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.45))
    }

    // MARK: - Banners

    private var aiDisabledBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("phrasebook.ai_disabled.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
            PlumeSubtlePillButton(
                title: l("phrasebook.ai_disabled.settings"), prominentTint: palette.accentPrimary, horizontalPadding: 9
            ) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 8)
        .background(palette.accentAiSoft.opacity(0.65))
    }

    private func infoBanner(icon: String, tint: Color, bg: Color, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 7)
        .background(bg)
    }

    // MARK: - Tab 1: Extract from Current Email

    private var mineEmailTab: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(detail.summary.subject).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Text(detail.summary.from.displayLabel).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }
                Spacer()
                if let extraction {
                    Text(lf("phrasebook.mine.detected_lang", extraction.detectedLanguage))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(palette.surfaceSubtle))
                }
                PlumeSubtlePillButton(
                    title: isMining ? l("phrasebook.action.mining") : l(extraction == nil ? "phrasebook.action.mine" : "phrasebook.action.reanalyze"),
                    systemImage: "sparkles", prominentTint: palette.accentAi, horizontalPadding: 11,
                    isLoading: isMining, isDisabled: isMining || (!isAiEnabled && !isDemoActive)
                ) { triggerMining() }
            }
            .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, PlumeMetrics.space2 + 2)
            .background(palette.surfaceCard.opacity(0.35))

            Divider().overlay(palette.borderSubtle)

            if isMining && extraction == nil {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.regular)
                    Text(l("phrasebook.mine.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let extraction, !extraction.entries.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        toneSummaryCard(extraction)
                        ForEach(extraction.entries) { phraseCard($0, isVaultMode: false) }
                    }
                    .padding(PlumeMetrics.space4)
                }
            } else {
                emptyStateView(icon: "text.book.closed", title: l("phrasebook.mine.empty_title"), subtitle: l("phrasebook.mine.empty_subtitle"))
            }
        }
    }

    private func toneSummaryCard(_ extraction: PhrasebookExtractionResult) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat, accentBarColor: palette.accentAi, tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.path.ecg").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(l("phrasebook.mine.tone_summary")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                }
                Text(extraction.toneSummary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
            }
        }
    }

    // MARK: - Tab 2: My Expression Vault

    private var vaultTab: some View {
        let filtered = vaultStore.filteredEntries(query: vaultQuery, register: selectedRegister, favoritesOnly: favoritesOnly)

        return VStack(spacing: 0) {
            VStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass").font(.system(size: 11.5)).foregroundStyle(palette.inkTertiary)
                        TextField(l("phrasebook.vault.search_placeholder"), text: $vaultQuery)
                            .textFieldStyle(.plain).plumeFont(PlumeTypography.caption)
                        if !vaultQuery.isEmpty {
                            Button { vaultQuery = "" } label: {
                                Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                    PlumeSubtlePillButton(
                        title: l("phrasebook.vault.favorites_only"),
                        systemImage: favoritesOnly ? "star.fill" : "star",
                        prominentTint: favoritesOnly ? palette.accentStar : nil, horizontalPadding: 10
                    ) { favoritesOnly.toggle() }

                    exportVaultMenu(entries: filtered)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        registerFilterPill(title: l("phrasebook.register.all"), register: nil, tint: palette.accentPrimary)
                        ForEach(PhrasebookRegister.allCases) { reg in
                            registerFilterPill(title: reg.localizedTitle(localeCode: localeCode), register: reg, tint: color(for: reg))
                        }
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, PlumeMetrics.space2 + 2)
            .background(palette.surfaceCard.opacity(0.35))

            Divider().overlay(palette.borderSubtle)

            if vaultStore.entries.isEmpty {
                emptyStateView(icon: "books.vertical", title: l("phrasebook.vault.empty_title"), subtitle: l("phrasebook.vault.empty_subtitle"))
            } else if filtered.isEmpty {
                VStack(spacing: 12) {
                    emptyStateView(icon: "line.3.horizontal.decrease.circle", title: l("phrasebook.vault.no_match_title"), subtitle: l("phrasebook.vault.no_match_subtitle"))
                    PlumeSubtlePillButton(title: l("phrasebook.vault.clear_filters"), systemImage: "arrow.counterclockwise", horizontalPadding: 11) {
                        vaultQuery = ""; selectedRegister = nil; favoritesOnly = false
                    }
                    Spacer()
                }.padding(.top, 24)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(filtered) { phraseCard($0, isVaultMode: true) }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private func registerFilterPill(title: String, register: PhrasebookRegister?, tint: Color) -> some View {
        let isSelected = selectedRegister == register
        return Button {
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { selectedRegister = register }
        } label: {
            HStack(spacing: 4) {
                if let register { Image(systemName: register.sfSymbol).font(.system(size: 10, weight: .semibold)) }
                Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? tint : palette.inkSecondary)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Capsule().fill(isSelected ? tint.opacity(palette.isDark ? 0.22 : 0.14) : palette.surfaceCard))
            .overlay(Capsule().strokeBorder(isSelected ? tint.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    private func exportVaultMenu(entries: [BilingualPhraseEntry]) -> some View {
        Menu {
            Button { copyMarkdownStudySheet(entries: entries) } label: {
                Label(l("phrasebook.export.copy_markdown"), systemImage: "doc.richtext")
            }.disabled(entries.isEmpty)
            Button { Task { await exportAnkiTsv(entries: entries) } } label: {
                Label(l("phrasebook.export.anki_tsv"), systemImage: "rectangle.stack.badge.plus")
            }.disabled(entries.isEmpty)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 11, weight: .semibold))
                Text(l("phrasebook.export.menu")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: - Expression Card

    private func phraseCard(_ entry: BilingualPhraseEntry, isVaultMode: Bool) -> some View {
        let regTint = color(for: entry.register)
        let alreadySaved = vaultStore.isSaved(expression: entry.expression)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card, accentBarColor: regTint
        ) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(entry.sourceLanguage)
                                .plumeFont(PlumeTypography.timestamp).fontWeight(.bold).foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(palette.surfaceSubtle))
                            Label(entry.register.localizedTitle(localeCode: localeCode), systemImage: entry.register.sfSymbol)
                                .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(regTint)
                                .padding(.horizontal, 7.5).padding(.vertical, 2)
                                .background(Capsule().fill(regTint.opacity(palette.isDark ? 0.22 : 0.13)))
                        }
                        Text(entry.expression).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    }
                    Spacer(minLength: 8)
                    if isVaultMode {
                        HStack(spacing: 4) {
                            PlumeIconButton(
                                systemImage: entry.isFavorite ? "star.fill" : "star", isActive: entry.isFavorite,
                                activeTint: palette.accentStar, size: 26, iconSize: 12,
                                helpText: l(entry.isFavorite ? "phrasebook.card.favorite_remove" : "phrasebook.card.favorite_add")
                            ) { vaultStore.toggleFavorite(id: entry.id) }
                            PlumeIconButton(
                                systemImage: "trash", isDestructive: true, size: 26, iconSize: 11.5, helpText: l("phrasebook.card.remove")
                            ) {
                                vaultStore.remove(id: entry.id)
                                showFeedback(lf("phrasebook.toast.removed", entry.expression))
                            }
                        }
                    } else {
                        PlumeSubtlePillButton(
                            title: l(alreadySaved ? "phrasebook.card.saved" : "phrasebook.card.save"),
                            systemImage: alreadySaved ? "checkmark.circle.fill" : "bookmark",
                            prominentTint: alreadySaved ? palette.accentSuccess : palette.accentPrimary, horizontalPadding: 9
                        ) {
                            vaultStore.save(entry)
                            showFeedback(lf("phrasebook.toast.saved", entry.expression))
                        }
                    }
                }

                labeledSection(title: l("phrasebook.card.translation"), body: entry.nativeTranslation, font: PlumeTypography.body, color: palette.inkPrimary)

                if !entry.nuanceExplanation.isEmpty || !entry.usageGuidance.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("phrasebook.card.nuance_use")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        if !entry.nuanceExplanation.isEmpty {
                            Text(entry.nuanceExplanation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        }
                        if !entry.usageGuidance.isEmpty {
                            Text(entry.usageGuidance).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                        }
                    }
                }

                if !entry.avoidWhen.isEmpty {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning).padding(.top, 2)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l("phrasebook.card.avoid_when")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentWarning)
                            Text(entry.avoidWhen).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft.opacity(0.65)))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("phrasebook.card.template")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                    Text(entry.reusableTemplate)
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft.opacity(0.5)))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentPrimary.opacity(0.22), lineWidth: 1))

                if !entry.exampleSentence.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("phrasebook.card.example")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        Text(entry.exampleSentence).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                        if !entry.exampleTranslation.isEmpty {
                            Text(entry.exampleTranslation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        }
                    }
                }

                if isVaultMode && (!entry.sourceSubject.isEmpty || !entry.sourceSender.isEmpty) {
                    Text(lf("phrasebook.vault.source_prefix", entry.sourceSender, entry.sourceSubject))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }

                HStack(spacing: 8) {
                    PlumeSubtlePillButton(title: l("phrasebook.card.copy_expression"), systemImage: "doc.on.doc", horizontalPadding: 9) {
                        copyToClipboard(entry.expression, toastKey: "phrasebook.toast.copied_expression")
                    }
                    PlumeSubtlePillButton(title: l("phrasebook.card.copy_template"), systemImage: "curlybraces", horizontalPadding: 9) {
                        copyToClipboard(entry.reusableTemplate, toastKey: "phrasebook.toast.copied_template")
                    }
                    Spacer()
                    PlumeSubtlePillButton(
                        title: l(isVaultMode ? "phrasebook.card.use_compose" : "phrasebook.card.insert_reply"),
                        systemImage: isVaultMode ? "square.and.pencil" : "arrowshape.turn.up.left.fill",
                        prominentTint: palette.accentAi, horizontalPadding: 11
                    ) {
                        if isVaultMode { insertIntoNewCompose(template: entry.reusableTemplate) }
                        else { insertIntoReply(template: entry.reusableTemplate) }
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    private func labeledSection(title: String, body: String, font: PlumeTextStyle, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
            Text(body).plumeFont(font).foregroundStyle(color).textSelection(.enabled)
        }
    }

    private func emptyStateView(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 26)).foregroundStyle(palette.inkTertiary)
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            if let feedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
                    Text(feedbackMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                }
            } else {
                Text(lf("phrasebook.footer.vault_stats", Int64(vaultStore.entries.count), Int64(vaultStore.favoriteCount)))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 9)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions & Helpers

    private func color(for register: PhrasebookRegister) -> Color {
        switch register {
        case .executive: palette.accentPrimary
        case .diplomatic: palette.accentAi
        case .negotiation: palette.accentStar
        case .technical: palette.accentOtp
        case .warmFollowUp: palette.accentSuccess
        case .legalCaution: palette.accentWarning
        }
    }

    private func triggerMining() {
        miningTask?.cancel()
        errorMessage = nil
        isMining = true

        let targetDetail = detail
        let explainLang = explanationLanguage
        let aiOn = isAiEnabled
        let demoOn = isDemoActive
        let locale = localeCode
        let client = store.client

        miningTask = Task {
            do {
                let result = try await BilingualPhrasebookEngine.mineExpressions(
                    from: targetDetail, explanationLanguage: explainLang,
                    aiEnabled: aiOn, isDemo: demoOn, localeCode: locale
                ) { system, prompt, scenario, outputLanguage, responseFormat in
                    try await client.aiCompleteText(
                        system: system, prompt: prompt, scenario: scenario,
                        outputLanguage: outputLanguage, responseFormat: responseFormat
                    )
                }
                guard !Task.isCancelled else { return }
                extraction = result
                isMining = false
            } catch {
                guard !Task.isCancelled else { return }
                isMining = false
                errorMessage = lf("phrasebook.error.failed", error.localizedDescription)
            }
        }
    }

    private func copyToClipboard(_ text: String, toastKey: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        let msg = l(toastKey)
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func insertIntoReply(template: String) {
        store.prepareReply(detail: detail, replyAll: false)
        store.composeState.body = ReplyTemplateRenderer.insertRendered(template, into: store.composeState.body)
        store.showActionToast(l("phrasebook.toast.inserted_reply"))
        dismiss()
        onOpenCompose()
    }

    private func insertIntoNewCompose(template: String) {
        store.prepareNewCompose()
        store.composeState.body = ReplyTemplateRenderer.insertRendered(template, into: store.composeState.body)
        store.showActionToast(l("phrasebook.toast.inserted_compose"))
        dismiss()
        onOpenCompose()
    }

    private func copyMarkdownStudySheet(entries: [BilingualPhraseEntry]) {
        let md = BilingualPhrasebookEngine.exportMarkdown(entries: entries, localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        let msg = l("phrasebook.toast.copied_markdown")
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func exportAnkiTsv(entries: [BilingualPhraseEntry]) async {
        let tsv = BilingualPhrasebookEngine.exportAnkiTsv(entries: entries)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "plume-phrasebook-anki.tsv"
        panel.allowedContentTypes = [UTType.tabSeparatedText, .plainText]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false

        let response: NSApplication.ModalResponse = if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            await panel.beginSheetModal(for: window)
        } else {
            await panel.begin()
        }
        guard response == .OK, let url = panel.url else { return }

        do {
            try Data(tsv.utf8).write(to: url, options: .atomic)
            let msg = lf("phrasebook.toast.exported_anki", url.lastPathComponent)
            showFeedback(msg)
            store.showActionToast(msg)
        } catch {
            let msg = lf("phrasebook.toast.export_failed", error.localizedDescription)
            showFeedback(msg)
            store.showActionToast(msg)
        }
    }

    private func showFeedback(_ text: String) {
        feedbackResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { feedbackMessage = text }
        feedbackResetTask = Task {
            try? await Task.sleep(for: .seconds(3.0))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { feedbackMessage = nil }
        }
    }
}
