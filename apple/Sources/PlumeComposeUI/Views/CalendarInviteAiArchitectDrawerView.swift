import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Trailing 332pt Atelier drawer embedded inside `ComposeCalendarInviteSheetView`
/// for natural-language bilingual invite synthesis, live cross-timezone impact radar,
/// and deterministic schedule token verification.
struct CalendarInviteAiArchitectDrawerView: View {
    @Bindable var store: AppStore
    let draft: CalendarInviteDraft
    @Binding var promptText: String
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var secondaryLanguage: TranslationTargetLanguage
    @Binding var layout: CalendarInviteAiLanguageLayout
    @Binding var tone: CalendarInviteAiTone
    let plan: CalendarInviteAiPlan?
    let isRunning: Bool
    let errorMessage: String?
    let isDemoActive: Bool
    let localeCode: String

    let onGenerateFromPrompt: () -> Void
    let onExtractFromEmail: () -> Void
    let onLocalizeCurrentDraft: () -> Void
    let onShiftTimeHours: (Int) -> Void
    let onInspectVerify: () -> Void
    let onApplyPlan: (CalendarInviteAiPlan) -> Void
    let onDismissForSettings: () -> Void

    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    private var isAiLive: Bool { store.settings.ai.enabled }
    private var glossaryEntries: [TranslationGlossaryEntry] { TranslationGlossaryStore.shared.enabledEntries }
    private var timezoneRows: [CalendarInviteTimezoneImpactRow] {
        CalendarInviteAiEngine.evaluateTimezoneImpact(draft: draft, localeCode: localeCode)
    }
    private var suggestedShiftHours: Int? {
        CalendarInviteAiEngine.suggestBetterShiftHours(for: draft, localeCode: localeCode)
    }

    private func l(_ key: String) -> String { CalendarInviteAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let localeId = AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"
        return String(format: l(key), locale: Locale(identifier: localeId), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !isAiLive && !isDemoActive {
                        aiDisabledBanner
                    }
                    languageAndToneCard
                    briefComposerCard
                    if let errorMessage, !errorMessage.isEmpty {
                        errorBanner(errorMessage)
                    }
                    timezoneRadarCard
                    blueprintPreviewCard
                }
                .padding(PlumeMetrics.space3)
            }
        }
        .background(palette.canvasList.opacity(0.75))
    }

    // MARK: - Header

    private var drawerHeader: some View {
        HStack(spacing: 8) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft)
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text(l("cal_invite_ai.drawer.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("cal_invite_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            statusBadge(
                isAiLive ? l("cal_invite_ai.badge.live") : (isDemoActive ? l("cal_invite_ai.badge.demo") : l("cal_invite_ai.badge.heuristic")),
                fg: isAiLive ? palette.accentSuccess : palette.accentAi,
                bg: isAiLive ? palette.accentSuccessSoft : palette.accentAiSoft
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - AI Disabled Banner

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                Text(l("cal_invite_ai.disabled.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            Text(l("cal_invite_ai.disabled.subtitle"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(l("cal_invite_ai.disabled.open_settings")) {
                onDismissForSettings()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    // MARK: - Language, Layout & Tone Card

    private var languageAndToneCard: some View {
        drawerCard {
            HStack(spacing: 8) {
                Text(l("cal_invite_ai.layout.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $layout) {
                    ForEach(CalendarInviteAiLanguageLayout.allCases) { mode in
                        Text(mode.localizedLabel(localeCode: localeCode)).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
            }

            HStack(spacing: 6) {
                languageMenu(label: l("cal_invite_ai.lang.primary"), selection: $targetLanguage)
                if layout == .bilingualDual {
                    languageMenu(label: l("cal_invite_ai.lang.secondary"), selection: $secondaryLanguage)
                }
            }

            HStack(spacing: 6) {
                Text(l("cal_invite_ai.tone.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                Menu {
                    ForEach(CalendarInviteAiTone.allCases) { candidate in
                        Button {
                            tone = candidate
                        } label: {
                            Label(candidate.localizedLabel(localeCode: localeCode), systemImage: candidate.systemImage)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: tone.systemImage).font(.system(size: 10, weight: .semibold))
                        Text(tone.localizedLabel(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 8))
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Spacer(minLength: 4)

                if !glossaryEntries.isEmpty {
                    statusBadge(
                        lf("cal_invite_ai.badge.glossary_fmt", Int64(glossaryEntries.count)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
            }
        }
    }

    private func languageMenu(label: String, selection: Binding<TranslationTargetLanguage>) -> some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button("\(lang.calInviteShortCode) · \(lang.nativeName)") {
                    selection.wrappedValue = lang
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(label)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Text(selection.wrappedValue.nativeName)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
    }

    // MARK: - Brief Composer & Quick Starters

    private var briefComposerCard: some View {
        drawerCard {
            Text(l("cal_invite_ai.prompt.label"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            ZStack(alignment: .topLeading) {
                if promptText.isEmpty {
                    Text(l("cal_invite_ai.prompt.placeholder"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $promptText)
                    .font(.system(size: 12))
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
            }
            .frame(height: 68)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            VStack(alignment: .leading, spacing: 5) {
                Text(l("cal_invite_ai.presets.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(CalendarInviteAiStarterPrompt.curatedPresets) { preset in
                        Button {
                            promptText = preset.promptText(localeCode: localeCode)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: preset.systemImage).font(.system(size: 9.5, weight: .medium))
                                Text(preset.title(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .focusEffectDisabled()
                    }
                }
            }

            VStack(spacing: 6) {
                Button {
                    onGenerateFromPrompt()
                } label: {
                    HStack(spacing: 6) {
                        if isRunning {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "wand.and.stars").font(.system(size: 11, weight: .semibold))
                        }
                        Text(isRunning ? l("cal_invite_ai.action.generating") : l("cal_invite_ai.action.generate"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isRunning)

                HStack(spacing: 6) {
                    Button {
                        onExtractFromEmail()
                    } label: {
                        Label(l("cal_invite_ai.action.from_email"), systemImage: "envelope.open")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isRunning)
                    .help(l("cal_invite_ai.action.from_email_help"))

                    Button {
                        onLocalizeCurrentDraft()
                    } label: {
                        Label(l("cal_invite_ai.action.localize_draft"), systemImage: "globe")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isRunning)
                    .help(l("cal_invite_ai.action.localize_draft_help"))
                }
            }
        }
    }

    // MARK: - Live Cross-Timezone Impact Radar

    private var timezoneRadarCard: some View {
        drawerCard {
            HStack(spacing: 6) {
                Image(systemName: "globe.asia.australia.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(l("cal_invite_ai.tz.title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }

            if draft.isAllDay {
                Text(l("cal_invite_ai.tz.all_day_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                VStack(spacing: 5) {
                    ForEach(timezoneRows) { row in
                        timezoneImpactRowView(row)
                    }
                }

                if let shiftHours = suggestedShiftHours {
                    let delta = shiftHours > 0 ? "+\(shiftHours)h" : "\(shiftHours)h"
                    Button {
                        onShiftTimeHours(shiftHours)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "clock.arrow.2.circlepath").font(.system(size: 10.5, weight: .semibold))
                            Text(lf("cal_invite_ai.tz.shift_cta_fmt", delta))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.accentSuccess)
                        Text(l("cal_invite_ai.tz.all_comfortable"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
            }
        }
    }

    private func timezoneImpactRowView(_ row: CalendarInviteTimezoneImpactRow) -> some View {
        let dotColor: Color = switch row.health {
        case .businessHours: palette.accentSuccess
        case .stretchHours: palette.accentWarning
        case .offHours: palette.accentDanger
        }
        let softBg: Color = switch row.health {
        case .businessHours: palette.accentSuccessSoft
        case .stretchHours: palette.accentWarningSoft
        case .offHours: palette.accentDangerSoft
        }

        return HStack(spacing: 6) {
            Circle().fill(dotColor).frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(row.regionLabel)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(row.isPrimaryInviteZone ? .semibold : .medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if row.isPrimaryInviteZone {
                        Text(l("cal_invite_ai.tz.primary_badge"))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                }
                if !row.attendeeHints.isEmpty {
                    Text(row.attendeeHints.joined(separator: ", "))
                        .font(.system(size: 10))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Text(row.localTimeRange)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                if let dayTag = row.dayOffsetLabel {
                    Text(dayTag)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accentWarning)
                }
                Text(row.health.localizedLabel(localeCode: localeCode))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(dotColor)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(softBg))
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle.opacity(0.75)))
    }

    // MARK: - Generated Blueprint Preview Card

    private var blueprintPreviewCard: some View {
        drawerCard {
            HStack(spacing: 6) {
                Text(l("cal_invite_ai.plan.title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if let plan {
                    if plan.fromCache {
                        statusBadge(l("cal_invite_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    } else if plan.isHeuristicFallback {
                        statusBadge(l("cal_invite_ai.badge.heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                }
            }

            if let plan {
                let guardResult = CalendarInviteAiEngine.verifyScheduleTokens(
                    draft: draft,
                    plan: plan,
                    glossaryEntries: glossaryEntries,
                    localeCode: localeCode
                )

                Text(plan.formattedTitle)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    statusBadge(
                        lf("cal_invite_ai.plan.agenda_count_fmt", Int64(plan.agendaItems.count), Int64(plan.suggestedDuration.minutes)),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                    statusBadge(
                        guardResult.isAllPreserved
                            ? lf("cal_invite_ai.guard.all_ok_fmt", Int64(guardResult.preservedCount), Int64(guardResult.items.count))
                            : lf("cal_invite_ai.guard.flagged_fmt", Int64(guardResult.flaggedCount)),
                        fg: guardResult.isAllPreserved ? palette.accentSuccess : palette.accentWarning,
                        bg: guardResult.isAllPreserved ? palette.accentSuccessSoft : palette.accentWarningSoft
                    )
                }

                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(plan.agendaItems.prefix(4).enumerated()), id: \.element.id) { idx, item in
                        HStack(alignment: .top, spacing: 5) {
                            Text("\(idx + 1).")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.accentAi)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(item.primaryTitle) (\(item.minutes)m)")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkPrimary)
                                if let sec = item.secondaryTitle, !sec.isEmpty, plan.layout == .bilingualDual {
                                    Text(sec)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(palette.inkSecondary)
                                }
                            }
                        }
                    }
                }

                if !plan.suggestedAttendees.isEmpty {
                    Text(lf("cal_invite_ai.plan.attendees_fmt", Int64(plan.suggestedAttendees.count)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentPrimary)
                }

                HStack(spacing: 6) {
                    Button {
                        onInspectVerify()
                    } label: {
                        Label(l("cal_invite_ai.plan.inspect_verify"), systemImage: "checkmark.shield")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                    Button {
                        onApplyPlan(plan)
                    } label: {
                        Label(l("cal_invite_ai.plan.apply"), systemImage: "arrow.down.doc.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            } else {
                Text(l("cal_invite_ai.plan.empty_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Helpers

    private func drawerCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func statusBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    private func errorBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentDangerSoft))
    }
}
