import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// 720×540 Atelier verification modal for inspecting and refining the AI-synthesized bilingual
/// calendar invite title & agenda side-by-side with native back-translation and Schedule Token Guard.
struct CalendarInviteAiBilingualPreviewSheetView: View {
    let draft: CalendarInviteDraft
    let initialPlan: CalendarInviteAiPlan
    let glossaryEntries: [TranslationGlossaryEntry]
    let localeCode: String
    let onApplyEditedPlan: (CalendarInviteAiPlan) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette

    @State private var editedTitle: String
    @State private var editedNotes: String
    @State private var copiedAgenda: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    init(
        draft: CalendarInviteDraft,
        initialPlan: CalendarInviteAiPlan,
        glossaryEntries: [TranslationGlossaryEntry],
        localeCode: String,
        onApplyEditedPlan: @escaping (CalendarInviteAiPlan) -> Void
    ) {
        self.draft = draft
        self.initialPlan = initialPlan
        self.glossaryEntries = glossaryEntries
        self.localeCode = localeCode
        self.onApplyEditedPlan = onApplyEditedPlan
        _editedTitle = State(initialValue: initialPlan.formattedTitle)
        _editedNotes = State(initialValue: initialPlan.formattedNotes)
    }

    private var editedPlan: CalendarInviteAiPlan {
        var copy = initialPlan
        copy.formattedTitle = editedTitle
        copy.formattedNotes = editedNotes
        return copy
    }

    private var tokenGuardResult: CalendarInviteTokenGuardResult {
        CalendarInviteAiEngine.verifyScheduleTokens(
            draft: draft,
            plan: editedPlan,
            glossaryEntries: glossaryEntries,
            localeCode: localeCode
        )
    }

    private var timezoneSummaryText: String {
        var previewDraft = draft
        previewDraft.duration = initialPlan.suggestedDuration
        previewDraft.timeZoneId = initialPlan.suggestedTimeZoneId
        let rows = CalendarInviteAiEngine.evaluateTimezoneImpact(draft: previewDraft, localeCode: localeCode)
        return CalendarInviteAiEngine.formatTimezoneSummaryBlock(rows: rows, localeCode: localeCode)
    }

    private func l(_ key: String) -> String { CalendarInviteAiL10n.string(key, localeCode: localeCode) }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            tokenGuardStrip
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                editableBilingualColumn.frame(width: 400)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                verificationColumn.frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 720, height: 540)
        .background(palette.canvasDetail)
        .onDisappear { copyResetTask?.cancel() }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("cal_invite_ai.verify.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("cal_invite_ai.verify.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            let langLabel = initialPlan.layout == .bilingualDual
                ? "\(initialPlan.targetLanguage.calInviteShortCode) + \(initialPlan.secondaryLanguage.calInviteShortCode)"
                : initialPlan.targetLanguage.calInviteShortCode
            Text(langLabel)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentAiSoft))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Schedule Token Guard Strip

    private var tokenGuardStrip: some View {
        let result = tokenGuardResult
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: result.isAllPreserved ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(result.isAllPreserved ? palette.accentSuccess : palette.accentWarning)

            Text(l("cal_invite_ai.guard.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(result.items) { item in
                        let ok = item.status == .preserved
                        HStack(spacing: 4) {
                            Image(systemName: ok ? "checkmark" : "exclamationmark")
                                .font(.system(size: 9, weight: .bold))
                            Text("\(item.label): \(item.tokenValue)")
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(ok ? palette.accentSuccessSoft : palette.accentWarningSoft))
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Left Column: Editable Bilingual Title & Agenda

    private var editableBilingualColumn: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 5) {
                Text(l("cal_invite_ai.verify.final_title_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                TextField("", text: $editedTitle)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderStrong.opacity(0.7), lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(l("cal_invite_ai.verify.final_notes_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                TextEditor(text: $editedNotes)
                    .font(.system(size: 12.5))
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space4)
    }

    // MARK: - Right Column: Native Back-Translation & World Times

    private var verificationColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentAi)
                        Text(l("cal_invite_ai.verify.back_title"))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    Text(l("cal_invite_ai.verify.back_subtitle"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)

                    Text(initialPlan.backTranslationSummary)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1))
                }
                .padding(12)
                .background(cardShape.fill(palette.accentAiSoft.opacity(0.45)))
                .overlay(cardShape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "clock.badge.checkmark")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentPrimary)
                        Text(l("cal_invite_ai.verify.tz_summary_title"))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    Text(timezoneSummaryText)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardShape.fill(palette.surfaceCard))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space4)
        }
        .background(palette.canvasList.opacity(0.5))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                copyBilingualAgenda()
            } label: {
                Label(
                    copiedAgenda ? l("cal_invite_ai.verify.copied") : l("cal_invite_ai.verify.copy_agenda"),
                    systemImage: copiedAgenda ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))

            Spacer(minLength: 8)

            Button(l("cal_invite_ai.verify.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            .keyboardShortcut(.escape, modifiers: [])

            Button {
                onApplyEditedPlan(editedPlan)
                dismiss()
            } label: {
                Label(l("cal_invite_ai.verify.apply_ics"), systemImage: "checkmark.circle.fill")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
            .disabled(editedTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private func copyBilingualAgenda() {
        let payload = "\(editedTitle)\n\n\(editedNotes)"
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(payload, forType: .string)
        copiedAgenda = true
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            copiedAgenda = false
        }
    }
}
