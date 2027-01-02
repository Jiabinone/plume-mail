import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

/// Dedicated 840×600 Atelier modal sheet hosting the Cross-Archive Bilingual Historian
/// (Executive Overview, Chronological Milestones with clickable `[#N]` citations, Key
/// Entities & Figures Ledger) and Multi-Turn Cross-Archive Cited Q&A Copilot.
package struct LocalArchiveAiHistorianSheetView: View {
    @Bindable package var store: AppStore
    package let archiveName: String
    package let scopedMessages: [LocalArchiveMessage]
    @Binding package var activeTab: LocalArchiveHistorianTab
    @Binding package var targetLanguage: TranslationTargetLanguage
    package let dossier: LocalArchiveHistorianDossier?
    package let dossierFromCache: Bool
    package let isRunningDossier: Bool
    package let dossierError: String?
    package let qaTurns: [LocalArchiveQaTurn]
    package let isRunningQa: Bool
    package let onRefreshDossier: () -> Void
    package let onSendQuestion: (String) -> Void
    package let onStopQa: () -> Void
    package let onClearQa: () -> Void
    package let onJumpToMessage: (Int) -> Void
    package let onCopyDossierMarkdown: () -> Void
    package let onSaveDossierMarkdown: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette

    @State private var questionInput: String = ""

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiLive: Bool { store.settings.ai.enabled }

    package init(
        store: AppStore,
        archiveName: String,
        scopedMessages: [LocalArchiveMessage],
        activeTab: Binding<LocalArchiveHistorianTab>,
        targetLanguage: Binding<TranslationTargetLanguage>,
        dossier: LocalArchiveHistorianDossier?,
        dossierFromCache: Bool,
        isRunningDossier: Bool,
        dossierError: String?,
        qaTurns: [LocalArchiveQaTurn],
        isRunningQa: Bool,
        onRefreshDossier: @escaping () -> Void,
        onSendQuestion: @escaping (String) -> Void,
        onStopQa: @escaping () -> Void,
        onClearQa: @escaping () -> Void,
        onJumpToMessage: @escaping (Int) -> Void,
        onCopyDossierMarkdown: @escaping () -> Void,
        onSaveDossierMarkdown: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.store = store
        self.archiveName = archiveName
        self.scopedMessages = scopedMessages
        self._activeTab = activeTab
        self._targetLanguage = targetLanguage
        self.dossier = dossier
        self.dossierFromCache = dossierFromCache
        self.isRunningDossier = isRunningDossier
        self.dossierError = dossierError
        self.qaTurns = qaTurns
        self.isRunningQa = isRunningQa
        self.onRefreshDossier = onRefreshDossier
        self.onSendQuestion = onSendQuestion
        self.onStopQa = onStopQa
        self.onClearQa = onClearQa
        self.onJumpToMessage = onJumpToMessage
        self.onCopyDossierMarkdown = onCopyDossierMarkdown
        self.onSaveDossierMarkdown = onSaveDossierMarkdown
        self.onOpenAiSettings = onOpenAiSettings
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)

            if !isDemoActive && !isAiLive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            Group {
                switch activeTab {
                case .dossier:
                    dossierTabContent
                case .qa:
                    qaTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 840, height: 600)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
    }

    // MARK: - Header & Tab Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("local_archive_ai.historian.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    pill(
                        lf("local_archive_ai.historian.scope_pill", Int64(min(scopedMessages.count, LocalArchiveAiEngine.defaultMaxHistorianMessages)), Int64(scopedMessages.count)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                    statusBadge
                }

                Text("\(archiveName) · \(l("local_archive_ai.historian.subtitle"))")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 100)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                size: 24,
                iconSize: 10.5,
                helpText: l("local_archive_ai.historian.refresh_help"),
                accessibilityLabelText: l("local_archive_ai.historian.refresh_help"),
                action: onRefreshDossier
            )
            .disabled(isRunningDossier)

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: l("local_archive_ai.historian.close"),
                accessibilityLabelText: l("local_archive_ai.historian.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    @ViewBuilder
    private var statusBadge: some View {
        if let dossier {
            if dossierFromCache {
                pill(l("local_archive_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if isDemoActive {
                pill(l("local_archive_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else if dossier.isHeuristicFallback {
                pill(l("local_archive_ai.badge.local"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            } else {
                pill(l("local_archive_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 3) {
                ForEach(LocalArchiveHistorianTab.allCases) { tab in
                    let active = activeTab == tab
                    Button { activeTab = tab } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.sfSymbolName)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(l(tab.l10nKey))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(active ? .semibold : .medium)
                        }
                        .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .fill(active ? palette.surfaceCardElevated : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Spacer()

            if let dossier {
                factGuardBannerPill(dossier.factGuard)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList)
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "cpu")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(l("local_archive_ai.ai_disabled.banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
            Spacer()
            Button(l("local_archive_ai.ai_disabled.open_settings"), action: onOpenAiSettings)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentWarningSoft)
    }

    // MARK: - Tab 1: Bilingual Dossier & Timeline

    @ViewBuilder
    private var dossierTabContent: some View {
        if isRunningDossier {
            VStack(spacing: 10) {
                ProgressView().controlSize(.regular)
                Text(l("local_archive_ai.historian.loading"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let dossierError {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(palette.accentDanger)
                Text(dossierError)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                Button(l("local_archive_ai.drawer.retry"), action: onRefreshDossier)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(PlumeMetrics.space6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let dossier {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    overviewCard(dossier)
                    timelineSection(dossier.milestones)
                    factsLedgerSection(dossier.keyFacts)
                }
                .padding(PlumeMetrics.space4)
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "books.vertical")
                    .font(.system(size: 26))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("local_archive_ai.historian.empty"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                Button(l("local_archive_ai.historian.generate_now"), action: onRefreshDossier)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func overviewCard(_ dossier: LocalArchiveHistorianDossier) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(l("local_archive_ai.historian.overview_heading"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentAi)
                    .textCase(.uppercase)
                Spacer()
                Text(dossier.targetLanguage.nativeName)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }
            Text(dossier.executiveOverview)
                .plumeFont(PlumeTypography.body)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func timelineSection(_ milestones: [LocalArchiveTimelineMilestone]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("local_archive_ai.historian.timeline_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            if milestones.isEmpty {
                Text(l("local_archive_ai.historian.timeline_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(milestones) { ms in
                        milestoneRow(ms)
                    }
                }
            }
        }
    }

    private func milestoneRow(_ ms: LocalArchiveTimelineMilestone) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(spacing: 3) {
                Circle()
                    .fill(palette.accentAi)
                    .frame(width: 8, height: 8)
                    .padding(.top, 5)
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1.5)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if !ms.dateLabel.isEmpty {
                        Text(ms.dateLabel)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                    Text(ms.title)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer(minLength: 4)
                    citationChipsRow(ms.citedMessageIndices)
                }

                Text(ms.detail)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.canvasList))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func factsLedgerSection(_ facts: [LocalArchiveKeyFactItem]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("local_archive_ai.historian.facts_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            if facts.isEmpty {
                Text(l("local_archive_ai.historian.facts_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(facts) { fact in
                        factLedgerCard(fact)
                    }
                }
            }
        }
    }

    private func factLedgerCard(_ fact: LocalArchiveKeyFactItem) -> some View {
        let tint = factTint(fact.kind)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: fact.kind.sfSymbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(fact.label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                citationChipsRow(fact.citedMessageIndices)
            }
            Text(fact.value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
            if !fact.context.isEmpty {
                Text(fact.context)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Cross-Archive Q&A

    private var qaTabContent: some View {
        VStack(spacing: 0) {
            quickPromptsBar
            Divider().overlay(palette.borderSubtle)

            if qaTurns.isEmpty && !isRunningQa {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "bubble.left.and.text.bubble.right.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(palette.accentAi)
                    Text(l("local_archive_ai.qa.empty_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("local_archive_ai.qa.empty_desc"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 480)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                            ForEach(qaTurns) { turn in
                                qaTurnBubble(turn).id(turn.id)
                            }
                            if isRunningQa {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text(l("local_archive_ai.qa.thinking"))
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                }
                                .padding(10)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                                .id("qa-thinking")
                            }
                        }
                        .padding(PlumeMetrics.space4)
                    }
                    .onChange(of: qaTurns.count) { _, _ in
                        if let lastId = qaTurns.last?.id {
                            withAnimation { proxy.scrollTo(lastId, anchor: .bottom) }
                        }
                    }
                }
            }

            Divider().overlay(palette.borderSubtle)
            qaInputBar
        }
    }

    private var quickPromptsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(l("local_archive_ai.qa.starter_heading"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)

            AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                starterPromptChip(l("local_archive_ai.qa.prompt.decisions"))
                starterPromptChip(l("local_archive_ai.qa.prompt.commitments"))
                starterPromptChip(l("local_archive_ai.qa.prompt.senders"))
            }

            Spacer(minLength: 4)

            if !qaTurns.isEmpty {
                Button {
                    onClearQa()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "trash").font(.system(size: 10))
                        Text(l("local_archive_ai.qa.clear")).plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList)
    }

    private func starterPromptChip(_ text: String) -> some View {
        Button {
            questionInput = ""
            onSendQuestion(text)
        } label: {
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.accentAiSoft))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isRunningQa)
    }

    private func qaTurnBubble(_ turn: LocalArchiveQaTurn) -> some View {
        let isUser = turn.role == .user
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: isUser ? "person.crop.circle.fill" : "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isUser ? palette.accentPrimary : palette.accentAi)
                Text(l(isUser ? "local_archive_ai.qa.role_user" : "local_archive_ai.qa.role_assistant"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 4)

                if let fg = turn.factGuard, fg.totalCount > 0 {
                    factGuardBannerPill(fg)
                }
                if !turn.citedMessageIndices.isEmpty {
                    citationChipsRow(turn.citedMessageIndices)
                }
            }

            Text(turn.text)
                .plumeFont(PlumeTypography.body)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(isUser ? palette.accentPrimarySoft.opacity(0.45) : palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(isUser ? palette.accentPrimary.opacity(0.25) : palette.borderSubtle, lineWidth: 1)
        )
    }

    private var qaInputBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            TextField(l("local_archive_ai.qa.placeholder"), text: $questionInput)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceCard)
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                )
                .onSubmit { submitQuestion() }

            if isRunningQa {
                Button(action: onStopQa) {
                    HStack(spacing: 4) {
                        Image(systemName: "stop.fill").font(.system(size: 10))
                        Text(l("local_archive_ai.qa.stop"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            } else {
                Button(action: submitQuestion) {
                    HStack(spacing: 4) {
                        Image(systemName: "paperplane.fill").font(.system(size: 10))
                        Text(l("local_archive_ai.qa.send"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(questionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || scopedMessages.isEmpty)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private func submitQuestion() {
        let trimmed = questionInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isRunningQa else { return }
        questionInput = ""
        onSendQuestion(trimmed)
    }

    // MARK: - Footer & Shared Components

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: onCopyDossierMarkdown) {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .semibold))
                    Text(l("local_archive_ai.historian.copy_md"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(dossier == nil && qaTurns.isEmpty)

            Button(action: onSaveDossierMarkdown) {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.arrow.down").font(.system(size: 11, weight: .semibold))
                    Text(l("local_archive_ai.historian.save_md"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(dossier == nil && qaTurns.isEmpty)

            Spacer()

            Button(l("local_archive_ai.historian.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func citationChipsRow(_ indices: [Int]) -> some View {
        HStack(spacing: 4) {
            ForEach(indices, id: \.self) { idx in
                let msg = (idx >= 1 && idx <= scopedMessages.count) ? scopedMessages[idx - 1] : nil
                Button {
                    onJumpToMessage(idx)
                } label: {
                    Text(lf("local_archive_ai.historian.cite_chip", Int64(idx)))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }
                .buttonStyle(.plain)
                .help(msg.map { "[#\(idx)] \($0.subject)" } ?? lf("local_archive_ai.historian.cite_help", Int64(idx)))
            }
        }
    }

    @ViewBuilder
    private func factGuardBannerPill(_ report: LocalArchiveFactGuardReport) -> some View {
        if report.totalCount == 0 {
            pill(l("local_archive_ai.guard.empty"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else if report.allPreserved {
            pill(
                lf("local_archive_ai.guard.clean", Int64(report.totalCount)),
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )
        } else {
            let missing = report.missingTokens.map(\.token).joined(separator: ", ")
            pill(
                lf("local_archive_ai.guard.warning", Int64(report.preservedCount), Int64(report.totalCount), missing),
                fg: palette.accentWarning,
                bg: palette.accentWarningSoft
            )
        }
    }

    private func factTint(_ kind: LocalArchiveKeyFactKind) -> Color {
        switch kind {
        case .amount: palette.accentSuccess
        case .date: palette.accentPrimary
        case .owner: palette.inkSecondary
        case .decision: palette.accentAi
        case .risk: palette.accentDanger
        case .reference: palette.accentWarning
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func l(_ key: String) -> String {
        LocalArchiveAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: LocalArchiveAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }
}
