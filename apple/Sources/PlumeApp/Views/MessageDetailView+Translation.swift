import PlumeModels
import PlumeAppCore
import SwiftUI

extension MessageDetailView {
    // MARK: - Inline Translation Controls & Views

    func inlineTranslationCapsule(_ detail: MessageDetail) -> some View {
        let capsuleShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let loadingHelp = store.activeTranslationEngine == .system
            ? store.l("translation.loading_system")
            : store.l("translation.loading_ai")
        let senderPref = store.senderPreference(for: detail.summary.from.address)
        let hasSenderPref = senderPref != nil
        let baseTooltip = "\(store.l("translation.target_label")): \(store.activeTranslationTarget.nativeName) · \(store.l("translation.engine_label")): \(store.activeTranslationEngine.localizedTitle(localeCode: store.effectiveLocaleCode))"
        let settingsTooltip = hasSenderPref
            ? "\(baseTooltip) · \(store.l("translation.sender_pref.active_hint"))"
            : baseTooltip

        return HStack(spacing: 2) {
            if store.translationLoading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.8)
                    .frame(width: 18, height: 18)
                    .padding(.leading, 2)
                    .help(loadingHelp)
                    .accessibilityLabel(loadingHelp)
            }

            HStack(spacing: 2) {
                ForEach(TranslationDisplayMode.allCases) { mode in
                    let isSelected = store.translationDisplayMode == mode
                    Button {
                        PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                            store.translationDisplayMode = mode
                        }
                    } label: {
                        Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(isSelected ? palette.accentPrimary : Color.clear)
                            )
                            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .fixedSize()
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 13)
                .padding(.horizontal, 3)

            Menu {
                Section(store.l("translation.target_label")) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: lang,
                                    engine: store.activeTranslationEngine
                                )
                            }
                        } label: {
                            HStack {
                                Text(lang.nativeName)
                                if lang == store.activeTranslationTarget {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(store.l("translation.engine_label")) {
                    ForEach(TranslationEngine.allCases) { engine in
                        Button {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: store.activeTranslationTarget,
                                    engine: engine
                                )
                            }
                        } label: {
                            HStack {
                                Text(engine.localizedTitle(localeCode: store.effectiveLocaleCode))
                                if engine == store.activeTranslationEngine {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(store.l("translation.sender_pref.section")) {
                    let preferredMode: TranslationDisplayMode = store.translationDisplayMode == .bilingual ? .bilingual : .translated
                    let isRememberedAuto = senderPref?.autoTranslate == true
                        && senderPref?.parsedDisplayMode == preferredMode
                        && senderPref?.parsedEngine == store.activeTranslationEngine
                    Button {
                        Task {
                            await store.rememberSenderTranslationPreference(
                                for: detail.summary.from.address,
                                autoTranslate: true,
                                displayMode: preferredMode,
                                engine: store.activeTranslationEngine
                            )
                        }
                    } label: {
                        HStack {
                            Text(store.l("translation.sender_pref.remember_current"))
                            if isRememberedAuto {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    Button {
                        Task {
                            await store.rememberSenderTranslationPreference(
                                for: detail.summary.from.address,
                                autoTranslate: false,
                                displayMode: nil,
                                engine: nil
                            )
                        }
                    } label: {
                        HStack {
                            Text(store.l("translation.sender_pref.never_auto"))
                            if senderPref?.autoTranslate == false {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    if hasSenderPref {
                        Button(role: .destructive) {
                            Task {
                                await store.resetSenderPreference(for: detail.summary.from.address)
                            }
                        } label: {
                            Label(store.l("translation.sender_pref.reset"), systemImage: "arrow.counterclockwise")
                        }
                    }
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "globe")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(hasSenderPref ? palette.accentPrimary : palette.inkSecondary)
                        .frame(width: 22, height: 22)
                    if hasSenderPref {
                        Circle()
                            .fill(palette.accentPrimary)
                            .frame(width: 5, height: 5)
                            .offset(x: -2, y: 2)
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(settingsTooltip)
            .accessibilityLabel(settingsTooltip)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: store.l("translation.close"),
                accessibilityLabelText: store.l("translation.close")
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    expandedTopCapsule = nil
                    store.dismissTranslation()
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(height: PlumeMetrics.iconButtonSize)
        .background(
            capsuleShape.fill(palette.isDark ? palette.surfaceCard : palette.surfaceSubtle)
        )
        .overlay(
            capsuleShape.strokeBorder(
                palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
    }

    func translationErrorBanner(_ detail: MessageDetail, error err: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 9, leading: 14, bottom: 9, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentWarning,
            tint: palette.accentWarning
        ) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentWarning)
                Text(err)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                Spacer()
                PlumeSubtlePillButton(title: store.l("translation.retry")) {
                    Task {
                        await store.requestTranslation(
                            for: detail,
                            target: store.activeTranslationTarget,
                            engine: store.activeTranslationEngine
                        )
                    }
                }
                if store.activeTranslationEngine == .system {
                    PlumeSubtlePillButton(
                        title: store.l("translation.try_ai"),
                        prominentTint: palette.accentPrimary
                    ) {
                        Task {
                            await store.requestTranslation(
                                for: detail,
                                target: store.activeTranslationTarget,
                                engine: .ai
                            )
                        }
                    }
                }
            }
        }
    }

    func bilingualBodyView(translation: EmailTranslationResult) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PlumeMetrics.space4 + 2) {
                ForEach(translation.paragraphs) { paragraph in
                    VStack(alignment: .leading, spacing: 7) {
                        if !paragraph.original.isEmpty {
                            Text(paragraph.original)
                                .font(.system(size: round(13 * store.readerZoom)))
                                .foregroundStyle(palette.inkSecondary)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                        }
                        if !paragraph.translated.isEmpty {
                            Text(paragraph.translated)
                                .font(.system(size: round(14 * store.readerZoom)))
                                .foregroundStyle(palette.inkPrimary)
                                .lineSpacing(5)
                                .textSelection(.enabled)
                                .padding(.leading, 12.5)
                                .padding(.vertical, 2)
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(palette.accentPrimary.opacity(0.75))
                                        .frame(width: 2.5)
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: store.readerWidthMode.maxContentWidth ?? .infinity, alignment: .leading)
            .padding(.horizontal, PlumeMetrics.space6)
            .padding(.vertical, PlumeMetrics.space5)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    func translatedBodyView(translation: EmailTranslationResult) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                ForEach(translation.paragraphs) { paragraph in
                    if !paragraph.translated.isEmpty {
                        Text(paragraph.translated)
                            .font(.system(size: round(14 * store.readerZoom)))
                            .foregroundStyle(palette.inkPrimary)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxWidth: store.readerWidthMode.maxContentWidth ?? .infinity, alignment: .leading)
            .padding(.horizontal, PlumeMetrics.space6)
            .padding(.vertical, PlumeMetrics.space5)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}
