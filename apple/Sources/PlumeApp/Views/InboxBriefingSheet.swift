import PlumeModels
import SwiftUI

struct InboxBriefingSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var askFieldFocused: Bool

    private let windowOptions: [(hours: Int, key: String)] = [
        (24, "briefing.window.24h"),
        (48, "briefing.window.48h"),
        (168, "briefing.window.7d"),
    ]

    private var starterPrompts: [String] {
        [
            store.l("briefing.ask.starter.1"),
            store.l("briefing.ask.starter.2"),
            store.l("briefing.ask.starter.3"),
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            Group {
                switch store.briefingMode {
                case .briefing:
                    briefingTabContent
                case .ask:
                    askInboxTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)
        }
        .frame(width: 720, height: 580)
        .background(palette.canvasDetail)
        .task(id: store.isConnected) {
            if store.briefingMode == .ask {
                try? await Task.sleep(for: .milliseconds(50))
                if store.briefingMode == .ask {
                    askFieldFocused = true
                }
            }
            guard store.isConnected else { return }
            if store.briefingMode == .briefing
                && store.dailyBriefing == nil
                && !store.isLoadingBriefing
                && !store.briefingNeedsAiConfig
                && store.briefingError == nil
            {
                await store.loadDailyBriefing(forceRefresh: false)
            }
        }
        .onChange(of: store.briefingMode) { _, newMode in
            if newMode == .briefing {
                guard store.isConnected else { return }
                if store.dailyBriefing == nil
                    && !store.isLoadingBriefing
                    && !store.briefingNeedsAiConfig
                    && store.briefingError == nil
                {
                    Task { await store.loadDailyBriefing(forceRefresh: false) }
                }
            } else if newMode == .ask {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    askFieldFocused = true
                }
            }
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22),
                        lineWidth: 1
                    )
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 28, height: 28)

            Text(store.l("briefing.sheet.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: PlumeMetrics.space2)

            modeSegmentedControl

            if store.briefingMode == .briefing {
                Button {
                    Task { await store.loadDailyBriefing(forceRefresh: true) }
                } label: {
                    HStack(spacing: 4) {
                        if store.isLoadingBriefing {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.7)
                                .frame(width: 12, height: 12)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(store.l("briefing.action.refresh"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(store.isLoadingBriefing ? palette.inkTertiary : palette.inkSecondary)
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
                .focusEffectDisabled()
                .disabled(store.isLoadingBriefing || !store.isConnected)
                .fixedSize(horizontal: true, vertical: false)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                accessibilityLabelText: store.l("briefing.action.close")
            ) {
                store.showBriefingSheet = false
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3 + 1)
        .background(reduceTransparency ? palette.canvasList : palette.canvasList.opacity(0.92))
    }

    private var modeSegmentedControl: some View {
        HStack(spacing: 2) {
            ForEach(BriefingDrawerMode.allCases) { mode in
                let isSelected = store.briefingMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.briefingMode = mode
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: mode == .briefing ? "sparkles.rectangle.stack" : "text.magnifyingglass")
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                        Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98, pressedOpacity: 0.94))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Daily Briefing Tab

    @ViewBuilder
    private var briefingTabContent: some View {
        if store.briefingNeedsAiConfig {
            aiSetupCard
        } else if store.isLoadingBriefing && store.dailyBriefing == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView()
                    .controlSize(.regular)
                Text(store.l("briefing.loading"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let err = store.briefingError, store.dailyBriefing == nil {
            errorStateCard(message: err) {
                Task { await store.loadDailyBriefing(forceRefresh: true) }
            }
        } else if let briefing = store.dailyBriefing {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    briefingHeroCard(briefing)

                    if let err = store.briefingError {
                        inlineErrorBanner(message: err)
                    }

                    let nonEmptySections = briefing.sections.filter { !$0.items.isEmpty }
                    if nonEmptySections.isEmpty {
                        PlumeGlassCard(
                            cornerRadius: PlumeMetrics.radiusMd,
                            padding: EdgeInsets(
                                top: PlumeMetrics.space5,
                                leading: PlumeMetrics.space5,
                                bottom: PlumeMetrics.space5,
                                trailing: PlumeMetrics.space5
                            ),
                            elevation: .card
                        ) {
                            VStack(spacing: PlumeMetrics.space2) {
                                Image(systemName: "checkmark.seal")
                                    .font(.system(size: 22, weight: .medium))
                                    .foregroundStyle(palette.accentSuccess)
                                Text(store.l("briefing.empty.title"))
                                    .plumeFont(PlumeTypography.callout)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                Text(store.l("briefing.empty.subtitle"))
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(nonEmptySections) { section in
                            briefingSectionCard(section)
                        }
                    }
                }
                .padding(PlumeMetrics.space5)
            }
        } else if !store.isConnected {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView()
                    .controlSize(.regular)
                Text(store.l("briefing.loading"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(store.l("briefing.sheet.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Button {
                    Task { await store.loadDailyBriefing(forceRefresh: false) }
                } label: {
                    Text(store.l("briefing.action.generate"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, PlumeMetrics.space4)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                                .fill(palette.accentPrimary)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(!store.isConnected)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func briefingHeroCard(_ briefing: AiDailyBriefingResult) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    HStack(spacing: 5) {
                        Image(systemName: "tray.full")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(store.lf("briefing.hero.analyzed_count", Int64(briefing.analyzedCount)))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)
                    }

                    if store.isLoadingBriefing {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.68)
                            .frame(width: 12, height: 12)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    HStack(spacing: 4) {
                        ForEach(windowOptions, id: \.hours) { opt in
                            let isSelected = store.briefingWindowHours == opt.hours
                            Button {
                                guard store.briefingWindowHours != opt.hours else { return }
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    store.briefingWindowHours = opt.hours
                                }
                                Task { await store.loadDailyBriefing(forceRefresh: false) }
                            } label: {
                                Text(store.l(opt.key))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(isSelected ? .semibold : .medium)
                                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(
                                            isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle,
                                            lineWidth: 1
                                        )
                                    )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .focusEffectDisabled()
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }

                Text(briefing.headline)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func briefingSectionCard(_ section: BriefingSection) -> some View {
        let accent = accentColor(for: section)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: iconName(for: section.kind))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)
                    Text(section.title)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text("\(section.items.count)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(accent.opacity(palette.isDark ? 0.24 : 0.14)))
                        .overlay(
                            Capsule().strokeBorder(accent.opacity(palette.isDark ? 0.42 : 0.28), lineWidth: 1)
                        )
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(section.items) { item in
                        briefingItemRow(item)
                    }
                }
            }
        }
    }

    private func briefingItemRow(_ item: BriefingItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                Text(item.senderName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text("·")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)

                Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                if item.urgency == .high {
                    Text(store.l("briefing.urgency.high"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentDangerSoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentDanger.opacity(palette.isDark ? 0.55 : 0.45),
                                lineWidth: 1
                            )
                        )
                        .fixedSize(horizontal: true, vertical: false)
                }

                Spacer(minLength: PlumeMetrics.space2)

                if item.dateTs > 0 {
                    Text(
                        item.date.formatted(
                            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: true, vertical: false)
                }

                openSourceButton(messageId: item.messageId)
            }

            Text(item.summary)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceSubtle)
        )
    }

    // MARK: - Ask My Inbox Tab

    private var askInboxTabContent: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                askInputBar

                BriefingFlowLayout(spacing: PlumeMetrics.space2, lineSpacing: PlumeMetrics.space2) {
                    ForEach(starterPrompts, id: \.self) { prompt in
                        Button {
                            Task { await store.submitAskInbox(question: prompt) }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(palette.accentAi)
                                Text(prompt)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(palette.surfaceSubtle)
                            )
                            .overlay(
                                Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .disabled(store.isAskingInbox || !store.isConnected)
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.top, PlumeMetrics.space4)
            .padding(.bottom, PlumeMetrics.space3 + 2)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            if store.askInboxNeedsAiConfig {
                aiSetupCard
            } else if store.isAskingInbox {
                VStack(spacing: PlumeMetrics.space3) {
                    ProgressView()
                        .controlSize(.regular)
                    Text(store.l("briefing.ask.loading"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let err = store.askInboxError {
                errorStateCard(message: err) {
                    Task { await store.submitAskInbox() }
                }
            } else if let result = store.askInboxResult {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                        askAnswerCard(result)
                        askCitationsSection(result.citations)
                    }
                    .padding(PlumeMetrics.space5)
                }
            } else {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .fill(palette.accentAiSoft)
                        Image(systemName: "text.magnifyingglass")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }
                    .frame(width: 42, height: 42)

                    Text(store.l("briefing.ask.empty.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    Text(store.l("briefing.ask.empty.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(PlumeMetrics.space5)
            }
        }
    }

    private var askInputBar: some View {
        let trimmed = store.askInboxQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        let isSubmitDisabled = trimmed.isEmpty || store.isAskingInbox || !store.isConnected

        return HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(trimmed.isEmpty ? palette.inkTertiary : palette.accentAi)

            TextField(
                "",
                text: $store.askInboxQuestion,
                prompt: Text(store.l("briefing.ask.placeholder"))
                    .foregroundStyle(palette.inkTertiary)
            )
            .textFieldStyle(.plain)
            .focusEffectDisabled()
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .focused($askFieldFocused)
            .onSubmit {
                guard !isSubmitDisabled else { return }
                Task { await store.submitAskInbox() }
            }

            if !store.askInboxQuestion.isEmpty {
                Button {
                    store.askInboxQuestion = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityLabel(store.l("list.search.clear"))
            }

            Button {
                Task { await store.submitAskInbox() }
            } label: {
                HStack(spacing: 5) {
                    if store.isAskingInbox {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.7)
                            .frame(width: 12, height: 12)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    Text(store.l("briefing.ask.submit"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(isSubmitDisabled ? palette.inkSecondary : palette.inkOnAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(isSubmitDisabled ? palette.surfaceSubtle : palette.accentPrimary)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(isSubmitDisabled ? palette.borderStrong : Color.clear, lineWidth: 1)
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isSubmitDisabled)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space3 + 2)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.borderStrong, lineWidth: 1)
        )
    }

    private func askAnswerCard(_ result: AiAskInboxResult) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(store.l("briefing.ask.answer_title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(store.lf("briefing.ask.retrieved_count", Int64(result.retrievedCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentAiSoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                                lineWidth: 1
                            )
                        )
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text(result.answer)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func askCitationsSection(_ citations: [InboxCitation]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(store.l("briefing.ask.citations_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                if !citations.isEmpty {
                    Text("\(citations.count)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: 0)
            }

            if citations.isEmpty {
                Text(store.l("briefing.ask.no_citations"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(citations) { citation in
                        citationCard(citation)
                    }
                }
            }
        }
    }

    private func citationCard(_ citation: InboxCitation) -> some View {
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
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                    Text(citation.senderName)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text("·")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)

                    Text(citation.subject.isEmpty ? store.l("common.no_subject") : citation.subject)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)

                    Spacer(minLength: PlumeMetrics.space2)

                    if citation.dateTs > 0 {
                        Text(
                            citation.date.formatted(
                                Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    openSourceButton(messageId: citation.messageId)
                }

                if !citation.snippet.isEmpty {
                    Text(citation.snippet)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Shared Components

    private func openSourceButton(messageId: String) -> some View {
        Button {
            store.openCitedMessage(id: messageId)
            dismiss()
        } label: {
            HStack(spacing: 3) {
                Text(store.l("briefing.open_email"))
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

    private var aiSetupCard: some View {
        VStack {
            Spacer()
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusLg,
                padding: EdgeInsets(
                    top: PlumeMetrics.space5 + 4,
                    leading: PlumeMetrics.space5 + 4,
                    bottom: PlumeMetrics.space5 + 4,
                    trailing: PlumeMetrics.space5 + 4
                ),
                elevation: .card
            ) {
                VStack(spacing: PlumeMetrics.space3) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .fill(palette.accentAiSoft)
                        Image(systemName: "sparkles")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }
                    .frame(width: 46, height: 46)

                    Text(store.l("briefing.ai_setup.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    Text(store.l("briefing.ai_setup.subtitle"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 420)

                    Button {
                        store.selectedSettingsTab = .ai
                        store.pendingOpenSettingsFromSheet = true
                        store.showBriefingSheet = false
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(store.l("briefing.ai_setup.action"))
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, PlumeMetrics.space4 + 2)
                        .padding(.vertical, 8)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.accentPrimary)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .padding(.top, PlumeMetrics.space1)
                }
                .frame(maxWidth: 460)
            }
            Spacer()
        }
        .padding(PlumeMetrics.space5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorStateCard(message: String, retry: @escaping () -> Void) -> some View {
        VStack {
            Spacer()
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(
                    top: PlumeMetrics.space5,
                    leading: PlumeMetrics.space5,
                    bottom: PlumeMetrics.space5,
                    trailing: PlumeMetrics.space5
                ),
                elevation: .card,
                accentBarColor: palette.accentDanger
            ) {
                VStack(spacing: PlumeMetrics.space3) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(palette.accentDanger)
                    Text(message)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: retry) {
                        Text(store.l("briefing.action.retry"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkOnAccent)
                            .padding(.horizontal, PlumeMetrics.space4)
                            .padding(.vertical, 6)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                                    .fill(palette.accentPrimary)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
                .frame(maxWidth: 440)
            }
            Spacer()
        }
        .padding(PlumeMetrics.space5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func inlineErrorBanner(message: String) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentDangerSoft)
        )
    }

    private func accentColor(for section: BriefingSection) -> Color {
        switch section.kind {
        case .urgentReplies:
            return section.items.contains(where: { $0.urgency == .high })
                ? palette.accentDanger
                : palette.accentWarning
        case .billsAndDeliveries:
            return palette.accentPrimary
        case .followUps:
            return palette.accentOtp
        case .highlights:
            return palette.accentAi
        }
    }

    private func iconName(for kind: BriefingSectionKind) -> String {
        switch kind {
        case .urgentReplies: "arrowshape.turn.up.left.fill"
        case .billsAndDeliveries: "doc.text.fill"
        case .followUps: "bell.badge.fill"
        case .highlights: "sparkles"
        }
    }
}

// MARK: - Wrapping Flow Layout for Starter Prompt Pills

private struct BriefingFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            totalWidth = max(totalWidth, currentX - spacing)
        }

        return CGSize(
            width: maxWidth.isFinite ? maxWidth : totalWidth,
            height: currentY + lineHeight
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
