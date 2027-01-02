import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline drawer inside the Reader Selection Studio for 1-click glossary locking
/// into both `TranslationGlossaryStore.shared` and the Rust SQLite daemon (`ai.glossary_upsert`).
package struct SelectionGlossaryQuickLockView: View {
    package let store: AppStore?
    package let selectionText: String
    package let translatedText: String?
    package let localeCode: String
    package let onRetranslateEmail: (() -> Void)?

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draft: SelectionGlossaryDraft
    @State private var isSaving: Bool = false
    @State private var savedState: SavedLockState? = nil
    @State private var validationError: String? = nil
    @State private var userEditedTarget: Bool = false
    @State private var saveTask: Task<Void, Never>? = nil

    private enum SavedLockState: Equatable {
        case syncedToDaemon
        case localOnly
    }

    package init(
        store: AppStore?,
        selectionText: String,
        translatedText: String?,
        localeCode: String,
        onRetranslateEmail: (() -> Void)? = nil
    ) {
        self.store = store
        self.selectionText = selectionText
        self.translatedText = translatedText
        self.localeCode = localeCode
        self.onRetranslateEmail = onRetranslateEmail
        self._draft = State(
            initialValue: SelectionStreamingQaEngine.initialGlossaryDraft(
                selectionText: selectionText,
                translatedText: translatedText
            )
        )
    }

    private func s(_ key: String) -> String {
        SelectionStreamingQaL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow
            sourceFieldRow
            targetAndPreserveRow
            domainAndNoteRow

            if let validationError {
                Text(validationError)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentDanger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            actionRow
        }
        .padding(10)
        .background(shape.fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.72 : 0.85)))
        .overlay(shape.strokeBorder(palette.accentPrimary.opacity(0.22), lineWidth: 1))
        .onChange(of: selectionText) { _, newSelection in
            resetDraft(selection: newSelection, translation: translatedText)
        }
        .onChange(of: translatedText) { _, newTranslation in
            guard !userEditedTarget, savedState == nil else { return }
            let sanitized = SelectionStreamingQaEngine.sanitizeTermText(newTranslation ?? "")
            if !sanitized.isEmpty && draft.trimmedTarget.isEmpty {
                draft.targetTerm = sanitized
            }
        }
        .onDisappear {
            saveTask?.cancel()
            saveTask = nil
        }
    }

    // MARK: - Header & Form Rows

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
            Text(s("qa_studio.glossary.title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkPrimary)

            Spacer(minLength: 4)

            if let savedState {
                HStack(spacing: 3.5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(s(savedState == .syncedToDaemon ? "qa_studio.glossary.saved_badge" : "qa_studio.glossary.saved_local_only"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentSuccessSoft))
                .transition(.opacity)
            }
        }
    }

    private var sourceFieldRow: some View {
        HStack(spacing: 8) {
            Text(s("qa_studio.glossary.source_label"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 44, alignment: .leading)

            TextField(s("qa_studio.glossary.source_placeholder"), text: $draft.sourceTerm)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
                .onChange(of: draft.sourceTerm) { _, _ in
                    savedState = nil
                    validationError = nil
                }
        }
    }

    private var targetAndPreserveRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(s("qa_studio.glossary.target_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 44, alignment: .leading)

                if draft.preserveOriginal {
                    HStack(spacing: 5) {
                        Image(systemName: "lock.shield")
                            .font(.system(size: 10, weight: .medium))
                        Text(s("qa_studio.glossary.target_preserved_hint"))
                            .plumeFont(PlumeTypography.caption)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard.opacity(0.55))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                } else {
                    TextField(s("qa_studio.glossary.target_placeholder"), text: $draft.targetTerm)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                        .onChange(of: draft.targetTerm) { _, _ in
                            userEditedTarget = true
                            savedState = nil
                        }
                }
            }

            Toggle(isOn: $draft.preserveOriginal) {
                Text(s("qa_studio.glossary.preserve_toggle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .onChange(of: draft.preserveOriginal) { _, _ in
                savedState = nil
            }
        }
    }

    private var domainAndNoteRow: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(SelectionGlossaryDomain.allCases) { domain in
                    Button {
                        draft.domainOption = domain
                        savedState = nil
                    } label: {
                        HStack {
                            Text(domain.localizedTitle(localeCode: localeCode))
                            if draft.domainOption == domain {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(draft.domainOption.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(s("qa_studio.glossary.domain_label"))

            TextField(s("qa_studio.glossary.note_placeholder"), text: $draft.note)
                .textFieldStyle(.plain)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
                .onChange(of: draft.note) { _, _ in
                    savedState = nil
                }
        }
    }

    // MARK: - Actions

    private var actionRow: some View {
        HStack(spacing: 6) {
            Button {
                triggerSave()
            } label: {
                HStack(spacing: 4.5) {
                    if isSaving {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.7)
                            .frame(width: 10, height: 10)
                    } else {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    Text(s(isSaving ? "qa_studio.glossary.saving" : "qa_studio.glossary.save_button"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(draft.canSave ? palette.accentPrimary : palette.accentPrimary.opacity(0.42))
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .disabled(!draft.canSave || isSaving)

            if savedState != nil, let onRetranslateEmail {
                Button {
                    onRetranslateEmail()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 10, weight: .semibold))
                        Text(s("qa_studio.glossary.retranslate_email"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .transition(.opacity)
            }

            Spacer(minLength: 0)
        }
    }

    private func resetDraft(selection: String, translation: String?) {
        saveTask?.cancel()
        saveTask = nil
        isSaving = false
        savedState = nil
        validationError = nil
        userEditedTarget = false
        draft = SelectionStreamingQaEngine.initialGlossaryDraft(
            selectionText: selection,
            translatedText: translation
        )
    }

    private func triggerSave() {
        let trimmedSource = draft.trimmedSource
        guard !trimmedSource.isEmpty else {
            validationError = s("qa_studio.glossary.error.empty_source")
            return
        }

        let effectivePreserve = draft.preserveOriginal || draft.trimmedTarget.isEmpty
        let effectiveTarget = effectivePreserve ? "" : draft.trimmedTarget
        let trimmedNote = draft.trimmedNote
        let domain = draft.domain
        let isDemo = store?.isDemoMode == true || store?.launchDemoMode == true

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isDemo,
            localeCode: localeCode
        )
        _ = TranslationGlossaryStore.shared.addEntry(
            source: trimmedSource,
            target: effectiveTarget,
            preserveOriginal: effectivePreserve,
            note: trimmedNote
        )

        validationError = nil
        isSaving = true
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            var daemonSynced = false
            if let store, store.isConnected {
                let item = DaemonTranslationGlossaryUpsertItem(
                    sourceTerm: trimmedSource,
                    targetTerm: effectiveTarget,
                    preserveOriginal: effectivePreserve,
                    note: trimmedNote,
                    domain: domain,
                    isEnabled: true
                )
                if (try? await store.client.upsertTranslationGlossary(entries: [item])) != nil {
                    daemonSynced = true
                }
            }
            guard !Task.isCancelled else { return }
            isSaving = false
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                savedState = daemonSynced ? .syncedToDaemon : .localOnly
            }
            store?.showActionToast(
                SelectionStreamingQaL10n.format(
                    "qa_studio.glossary.toast.locked",
                    localeCode: localeCode,
                    trimmedSource
                )
            )
        }
    }
}
