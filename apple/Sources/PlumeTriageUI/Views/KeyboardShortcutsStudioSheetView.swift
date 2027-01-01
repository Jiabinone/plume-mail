import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI
import UniformTypeIdentifiers

/// Atelier studio sheet (760×580) for switching keymap presets (Plume/Gmail/Superhuman/Vim),
/// recording custom key combinations safely, resolving duplicate/reserved conflicts, and JSON portability.
struct KeyboardShortcutsStudioSheetView: View {
    @Bindable var store: AppStore
    @Bindable var shortcutStore: KeyboardShortcutStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedCategory: KeyboardShortcutCategory? = nil
    @State private var searchQuery: String = ""
    @State private var recordingActionId: KeyboardActionId? = nil
    @State private var keyMonitor: Any? = nil
    @State private var statusBanner: (message: String, isError: Bool)? = nil

    private var locale: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private func l(_ key: String) -> String {
        KeyboardShortcutL10n.string(key, localeCode: locale)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = KeyboardShortcutL10n.resolvedLocaleCode(from: locale)
        let template = KeyboardShortcutL10n.string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    private var filteredActions: [KeyboardActionId] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return KeyboardActionId.allCases.filter { action in
            if let selectedCategory, action.category != selectedCategory {
                return false
            }
            guard !query.isEmpty else { return true }
            let title = action.localizedTitle(localeCode: locale).lowercased()
            let combo = shortcutStore.effectiveCombo(for: action)
            let sig = combo.normalizedSignature.lowercased()
            let display = combo.displayString.lowercased()
            return title.contains(query) || sig.contains(query) || display.contains(query)
        }
    }

    private var conflictsByAction: [KeyboardActionId: [ShortcutConflict]] {
        var map: [KeyboardActionId: [ShortcutConflict]] = [:]
        for conflict in shortcutStore.conflicts {
            switch conflict {
            case let .duplicate(actionIds, _):
                for id in actionIds {
                    map[id, default: []].append(conflict)
                }
            case let .systemReserved(actionId, _, _):
                map[actionId, default: []].append(conflict)
            }
        }
        return map
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if isDemoActive {
                demoBanner
                Divider().overlay(palette.borderSubtle)
            }

            presetAndStatusSection
            Divider().overlay(palette.borderSubtle)

            if !shortcutStore.conflicts.isEmpty {
                conflictAlertBanner
                Divider().overlay(palette.borderSubtle)
            }

            filterAndSearchBar
            Divider().overlay(palette.borderSubtle)

            actionsListContent

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 760, height: 580)
        .background(palette.canvasDetail)
        .interactiveDismissDisabled(recordingActionId != nil)
        .onAppear {
            shortcutStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
        }
        .onDisappear {
            stopRecording()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stopRecording()
        }
    }

    // MARK: - Header & Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "keyboard.badge.ellipsis")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("shortcuts.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("shortcuts.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if recordingActionId != nil {
                Text(l("shortcuts.studio.recording_prompt"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(palette.accentPrimarySoft))
            }

            Button(l("shortcuts.studio.done")) {
                stopRecording()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var demoBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("shortcuts.studio.demo_banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentAiSoft.opacity(0.75))
    }

    private var presetAndStatusSection: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Picker("", selection: Binding(
                get: { shortcutStore.activePreset },
                set: { newPreset in
                    stopRecording()
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        shortcutStore.applyPreset(newPreset)
                    }
                    statusBanner = nil
                }
            )) {
                ForEach(KeymapPreset.allCases) { preset in
                    Text(preset.localizedTitle(localeCode: locale)).tag(preset)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Spacer(minLength: PlumeMetrics.space2)

            let customized = shortcutStore.customizedCount
            HStack(spacing: 5) {
                Circle()
                    .fill(customized > 0 ? palette.accentPrimary : palette.inkTertiary)
                    .frame(width: 6, height: 6)
                Text(
                    customized > 0
                        ? lf("shortcuts.studio.customized_badge", Int64(customized))
                        : l("shortcuts.studio.default_badge")
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(customized > 0 ? palette.accentPrimary : palette.inkSecondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous).fill(
                    customized > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
                )
            )
            .fixedSize()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    private var conflictAlertBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(lf("shortcuts.studio.conflict_banner", Int64(shortcutStore.conflicts.count)))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentDangerSoft.opacity(0.85))
    }

    private var filterAndSearchBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    categoryChip(nil, title: l("shortcuts.category.all"))
                    ForEach(KeyboardShortcutCategory.allCases) { category in
                        categoryChip(category, title: category.localizedTitle(localeCode: locale))
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("shortcuts.studio.search_placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .frame(width: 150)
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 1)
    }

    private func categoryChip(_ category: KeyboardShortcutCategory?, title: String) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            selectedCategory = category
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(
                    Capsule(style: .continuous).fill(
                        isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle
                    )
                )
                .overlay(
                    Capsule(style: .continuous).strokeBorder(
                        isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
    }

    // MARK: - Actions List

    private var actionsListContent: some View {
        Group {
            if filteredActions.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l("shortcuts.studio.empty_search"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredActions) { action in
                            actionRow(action)
                        }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private func actionRow(_ action: KeyboardActionId) -> some View {
        let combo = shortcutStore.effectiveCombo(for: action)
        let isCustomized = shortcutStore.isCustomized(action)
        let isRecording = recordingActionId == action
        let rowConflicts = conflictsByAction[action] ?? []
        let duplicatePartner = firstDuplicatePartner(for: action, in: rowConflicts)
        let reservedReason = firstReservedReason(in: rowConflicts)
        let hasConflict = !rowConflicts.isEmpty
        let isReservedOnly = duplicatePartner == nil && reservedReason != nil

        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        return HStack(spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(action.localizedTitle(localeCode: locale))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)

                    Text(action.category.localizedTitle(localeCode: locale))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))

                    if isCustomized {
                        Text(l("shortcuts.studio.modified_tag"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule(style: .continuous).fill(palette.accentPrimarySoft))
                    }
                }

                if let duplicatePartner {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 10.5))
                        Text(lf("shortcuts.studio.conflict_duplicate", duplicatePartner.localizedTitle(localeCode: locale)))
                            .plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.accentDanger)
                } else if let reservedReason {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10.5))
                        Text(reservedReason)
                            .plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.accentWarning)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let partner = duplicatePartner {
                Button(l("shortcuts.studio.swap")) {
                    stopRecording()
                    shortcutStore.swapConflict(action, with: partner)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            if isCustomized {
                Button(l("shortcuts.studio.reset_action")) {
                    stopRecording()
                    shortcutStore.resetAction(action)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording(for: action)
                }
            } label: {
                Text(isRecording ? l("shortcuts.studio.recording_pill") : combo.displayString)
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(
                        isRecording
                            ? palette.accentPrimary
                            : (hasConflict ? (isReservedOnly ? palette.accentWarning : palette.accentDanger) : palette.inkPrimary)
                    )
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .frame(minWidth: 74)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(
                            isRecording
                                ? palette.accentPrimarySoft
                                : (hasConflict
                                    ? (isReservedOnly ? palette.accentWarningSoft : palette.accentDangerSoft)
                                    : palette.surfaceSubtle)
                        )
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(
                            isRecording
                                ? palette.accentPrimary
                                : (hasConflict
                                    ? (isReservedOnly ? palette.accentWarning.opacity(0.6) : palette.accentDanger.opacity(0.7))
                                    : palette.borderStrong.opacity(0.65)),
                            lineWidth: isRecording ? 1.4 : 1
                        )
                    )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(rowShape.fill(palette.surfaceCard))
        .overlay(
            rowShape.strokeBorder(
                hasConflict
                    ? (isReservedOnly ? palette.accentWarning.opacity(0.45) : palette.accentDanger.opacity(0.55))
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(l("shortcuts.studio.reset_all")) {
                stopRecording()
                shortcutStore.resetAll()
                statusBanner = nil
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(shortcutStore.customizedCount == 0)

            if let statusBanner {
                HStack(spacing: 5) {
                    Image(systemName: statusBanner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11))
                    Text(statusBanner.message)
                        .plumeFont(PlumeTypography.caption)
                        .lineLimit(1)
                }
                .foregroundStyle(statusBanner.isError ? palette.accentDanger : palette.accentSuccess)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(l("shortcuts.studio.import_json")) {
                stopRecording()
                importKeymapFromFile()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(l("shortcuts.studio.export_json")) {
                stopRecording()
                exportKeymapToFile()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceSubtle.opacity(0.55))
    }

    // MARK: - Conflict Helpers

    private func firstDuplicatePartner(
        for action: KeyboardActionId,
        in conflicts: [ShortcutConflict]
    ) -> KeyboardActionId? {
        for conflict in conflicts {
            if case let .duplicate(actionIds, _) = conflict,
               let partner = actionIds.first(where: { $0 != action }) {
                return partner
            }
        }
        return nil
    }

    private func firstReservedReason(in conflicts: [ShortcutConflict]) -> String? {
        for conflict in conflicts {
            if case let .systemReserved(_, _, reasonKey) = conflict {
                return KeyboardShortcutL10n.string(reasonKey, localeCode: locale)
            }
        }
        return nil
    }

    // MARK: - Safe Local NSEvent Monitor

    private func startRecording(for actionId: KeyboardActionId) {
        stopRecording()
        recordingActionId = actionId
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Escape cancels recording without changing any binding.
            if event.keyCode == 53 {
                stopRecording()
                return nil
            }

            let modifiers = modifierMask(from: event.modifierFlags)

            // Bare Delete / Backspace restores the action's preset default.
            if (event.keyCode == 51 || event.keyCode == 117) && modifiers.isEmpty {
                shortcutStore.resetAction(actionId)
                stopRecording()
                return nil
            }

            if let combo = KeyBindingCombo.from(
                keyCode: event.keyCode,
                charactersIgnoringModifiers: event.charactersIgnoringModifiers,
                modifiers: modifiers
            ) {
                shortcutStore.setBinding(combo, for: actionId)
                stopRecording()
                return nil
            }

            NSSound.beep()
            return nil
        }
    }

    private func stopRecording() {
        recordingActionId = nil
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    private func modifierMask(from flags: NSEvent.ModifierFlags) -> KeyModifierMask {
        let masked = flags.intersection(.deviceIndependentFlagsMask)
        var mask: KeyModifierMask = []
        if masked.contains(.control) { mask.insert(.control) }
        if masked.contains(.option) { mask.insert(.option) }
        if masked.contains(.shift) { mask.insert(.shift) }
        if masked.contains(.command) { mask.insert(.command) }
        return mask
    }

    // MARK: - JSON File Import / Export

    private func exportKeymapToFile() {
        let panel = NSSavePanel()
        panel.title = l("shortcuts.studio.export_panel_title")
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = l("shortcuts.studio.export_default_name")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try shortcutStore.exportData()
            try data.write(to: url, options: .atomic)
            statusBanner = (lf("shortcuts.studio.export_ok", url.lastPathComponent), false)
        } catch {
            statusBanner = (lf("shortcuts.studio.export_err", error.localizedDescription), true)
        }
    }

    private func importKeymapFromFile() {
        let panel = NSOpenPanel()
        panel.title = l("shortcuts.studio.import_panel_title")
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            try shortcutStore.importData(data)
            let presetName = shortcutStore.activePreset.localizedTitle(localeCode: locale)
            statusBanner = (
                lf("shortcuts.studio.import_ok", presetName, Int64(shortcutStore.customizedCount)),
                false
            )
        } catch let err as KeymapImportError {
            statusBanner = (lf("shortcuts.studio.import_err", err.localizedMessage(localeCode: locale)), true)
        } catch {
            statusBanner = (lf("shortcuts.studio.import_err", error.localizedDescription), true)
        }
    }
}
