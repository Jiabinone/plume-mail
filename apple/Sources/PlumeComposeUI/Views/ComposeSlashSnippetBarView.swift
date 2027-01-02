import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

@MainActor
private final class SlashKeyHandlerBox {
    var onKeyDown: ((NSEvent) -> NSEvent?)?
}

package struct ComposeSlashSnippetBarView: View {
    package let store: AppStore?
    @Binding package var bodyText: String
    package let sessionId: UUID
    package let templates: [ReplyTemplate]
    package let templateContext: ReplyTemplateRenderer.Context
    package let signatureBlock: String
    package let localeCode: String
    @Binding package var externalExpandVariablesToken: Int
    package let onRecordTemplateUse: (String) -> Void
    package let onBodyCommitted: () -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var dismissedSlashBody: String? = nil
    @State var isVariableStudioExpanded: Bool = false
    @State var variableValues: [String: String] = [:]
    @State private var hoveredTemplateId: String? = nil
    @State var selectedIndex: Int = 0
    @State private var keyMonitor: Any? = nil
    @State private var keyHandlerBox = SlashKeyHandlerBox()
    @State var showAiExpanderSheet: Bool = false
    @State var aiExpanderInitialPrompt: String = ""
    @State var aiExpanderInitialTemplate: ReplyTemplate? = nil
    @State var aiVariableSuggestions: [String: ComposeSlashVariableSuggestion] = [:]
    @State var isAiAutofilling: Bool = false
    @State var dismissedAiSlashBody: String? = nil

    var activeSlashQuery: SlashSnippetQuery? {
        guard activeAiSlashQuery == nil, dismissedSlashBody != bodyText else { return nil }
        return ComposeSnippetEngine.detectTrailingSlashQuery(in: bodyText, signatureBlock: signatureBlock)
    }

    private var slashMatches: [ReplyTemplate] {
        guard let query = activeSlashQuery else { return [] }
        return ComposeSnippetEngine.matchTemplates(
            query: query.token,
            templates: templates,
            limit: 5
        )
    }

    private var clampedSelectedIndex: Int {
        ComposeSnippetEngine.clampedSelectionIndex(selectedIndex, count: slashMatches.count)
    }

    private var customPlaceholders: [String] {
        ComposeSnippetEngine.extractCustomPlaceholders(from: bodyText)
    }

    var unresolvedPlaceholders: [String] {
        ComposeSnippetEngine.unresolvedPlaceholders(in: bodyText)
    }

    var studioFields: [String] {
        customPlaceholders.isEmpty ? unresolvedPlaceholders : customPlaceholders
    }

    private var hasAnyFilledVariableInput: Bool {
        studioFields.contains { key in
            !(variableValues[key]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        }
    }

    private var hasVisibleStrip: Bool {
        activeAiSlashQuery != nil || activeSlashQuery != nil
            || (isVariableStudioExpanded && !studioFields.isEmpty)
            || !unresolvedPlaceholders.isEmpty
    }


    package init(
        store: AppStore? = nil,
        bodyText: Binding<String>,
        sessionId: UUID,
        templates: [ReplyTemplate],
        templateContext: ReplyTemplateRenderer.Context,
        signatureBlock: String,
        localeCode: String,
        externalExpandVariablesToken: Binding<Int>,
        onRecordTemplateUse: @escaping (String) -> Void,
        onBodyCommitted: @escaping () -> Void
    ) {
        self.store = store
        self._bodyText = bodyText
        self.sessionId = sessionId
        self.templates = templates
        self.templateContext = templateContext
        self.signatureBlock = signatureBlock
        self.localeCode = localeCode
        self._externalExpandVariablesToken = externalExpandVariablesToken
        self.onRecordTemplateUse = onRecordTemplateUse
        self.onBodyCommitted = onBodyCommitted
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if hasVisibleStrip {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    if let aiQuery = activeAiSlashQuery {
                        aiSlashInlineDrawer(query: aiQuery)
                            .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
                    } else if let query = activeSlashQuery {
                        slashSuggestionsPanel(query: query)
                            .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
                    }

                    if isVariableStudioExpanded && !studioFields.isEmpty {
                        variableFillStudioPanel
                            .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
                    } else if !unresolvedPlaceholders.isEmpty {
                        unresolvedGuardPill
                            .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space2)
            }
        }
        .onAppear { installSlashKeyMonitor() }
        .onDisappear { removeSlashKeyMonitor() }
        .onChange(of: sessionId) { _, _ in
            dismissedSlashBody = nil
            dismissedAiSlashBody = nil
            isVariableStudioExpanded = false
            variableValues = [:]
            aiVariableSuggestions = [:]
            isAiAutofilling = false
            hoveredTemplateId = nil
            selectedIndex = 0
            syncSlashKeyHandler()
        }
        .onChange(of: activeSlashQuery?.token) { _, _ in
            selectedIndex = 0
        }
        .onChange(of: slashMatches.map(\.id)) { _, _ in
            selectedIndex = 0
        }
        .onChange(of: templates) { _, _ in
            syncSlashKeyHandler()
        }
        .onChange(of: templateContext) { _, _ in
            syncSlashKeyHandler()
        }
        .onChange(of: signatureBlock) { _, _ in
            syncSlashKeyHandler()
        }
        .onChange(of: bodyText) { _, newBody in
            if let dismissed = dismissedSlashBody, dismissed != newBody {
                dismissedSlashBody = nil
            }
            if let dismissedAi = dismissedAiSlashBody, dismissedAi != newBody {
                dismissedAiSlashBody = nil
            }
            if ComposeSnippetEngine.unresolvedPlaceholders(in: newBody).isEmpty {
                isVariableStudioExpanded = false
                variableValues = [:]
                aiVariableSuggestions = [:]
            }
        }
        .sheet(isPresented: $showAiExpanderSheet) { aiExpanderSheet }
        .onChange(of: externalExpandVariablesToken) { _, _ in
            if !studioFields.isEmpty {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isVariableStudioExpanded = true
                }
            }
        }
    }

    // MARK: - Slash Suggestions Panel

    private func slashSuggestionsPanel(query: SlashSnippetQuery) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "command")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)

                Text(ComposeSnippetL10n.string("compose.slash.header", localeCode: localeCode))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .fixedSize()

                Text("/\(query.token)")
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(palette.accentPrimarySoft)
                    )
                    .fixedSize()

                Spacer(minLength: PlumeMetrics.space2)

                Text(ComposeSnippetL10n.string("compose.slash.kbd_hint", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                aiBilingualExpandToolbarButton

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        dismissedSlashBody = bodyText
                    }
                } label: {
                    Text(ComposeSnippetL10n.string("compose.slash.dismiss", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .fixedSize()
                .help(ComposeSnippetL10n.string("compose.slash.dismiss_help", localeCode: localeCode))
            }

            if slashMatches.isEmpty {
                Text(ComposeSnippetL10n.format("compose.slash.empty", localeCode: localeCode, query.token))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.vertical, PlumeMetrics.space1)
            } else {
                let activeIndex = clampedSelectedIndex
                VStack(spacing: 3) {
                    ForEach(Array(slashMatches.enumerated()), id: \.element.id) { index, template in
                        slashMatchRow(
                            template: template,
                            query: query,
                            index: index,
                            isSelected: index == activeIndex
                        )
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.borderStrong.opacity(palette.isDark ? 0.7 : 0.6),
                lineWidth: 1
            )
        )
        .plumeShadow(palette.shadowContact)
    }

    private func slashMatchRow(
        template: ReplyTemplate,
        query: SlashSnippetQuery,
        index: Int,
        isSelected: Bool
    ) -> some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let isHovered = hoveredTemplateId == template.id
        let normShortcut = ReplyTemplateRenderer.normalizeShortcut(template.shortcut)
        let customCount = ComposeSnippetEngine.extractCustomPlaceholders(from: template.body).count
        let previewLine = template.body
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return Button {
            insertSlashTemplate(template, query: query)
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                if !normShortcut.isEmpty {
                    Text("/\(normShortcut)")
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(palette.accentPrimarySoft)
                        )
                        .fixedSize()
                }

                Text(template.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text(previewLine)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: PlumeMetrics.space1)

                if customCount > 0 {
                    Text(ComposeSnippetL10n.format("compose.slash.vars_badge", localeCode: localeCode, Int64(customCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(palette.accentAiSoft)
                        )
                        .fixedSize()
                }

                if isSelected {
                    Text("↵")
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(palette.accentPrimary.opacity(palette.isDark ? 0.22 : 0.14))
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .strokeBorder(
                                    palette.accentPrimary.opacity(palette.isDark ? 0.40 : 0.25),
                                    lineWidth: 0.75
                                )
                        )
                        .fixedSize()
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 5)
            .background(
                rowShape.fill(
                    isSelected
                        ? palette.accentPrimarySoft
                        : (isHovered ? palette.surfaceHover : Color.clear)
                )
            )
            .overlay(
                rowShape.strokeBorder(
                    isSelected
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.42 : 0.28)
                        : Color.clear,
                    lineWidth: 1
                )
            )
            .contentShape(rowShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99))
        .focusEffectDisabled()
        .onHover { hovering in
            hoveredTemplateId = hovering ? template.id : (hoveredTemplateId == template.id ? nil : hoveredTemplateId)
            if hovering {
                PlumeMotion.perform(PlumeMotion.keyboard) {
                    selectedIndex = index
                }
            }
        }
        .help(ComposeSnippetL10n.string("compose.slash.insert_help", localeCode: localeCode))
    }

    // MARK: - Interactive Variable Fill Studio

    private var variableFillStudioPanel: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let columns = [GridItem(.adaptive(minimum: 155), spacing: PlumeMetrics.space2)]

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "curlybraces")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)

                Text(ComposeSnippetL10n.string("compose.vars.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Text(ComposeSnippetL10n.string("compose.vars.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space2)

                aiAutoFillVariablesButton
                aiBilingualExpandToolbarButton

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isVariableStudioExpanded = false
                    }
                } label: {
                    Text(ComposeSnippetL10n.string("compose.vars.close", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .help(ComposeSnippetL10n.string("compose.vars.close_help", localeCode: localeCode))

                Button {
                    applyVariableValues()
                } label: {
                    Text(ComposeSnippetL10n.string("compose.vars.apply", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimary)
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .disabled(!hasAnyFilledVariableInput)
                .opacity(hasAnyFilledVariableInput ? 1 : 0.45)
                .help(ComposeSnippetL10n.string("compose.vars.apply_help", localeCode: localeCode))
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: PlumeMetrics.space2) {
                ForEach(studioFields, id: \.self) { key in
                    variableInputCell(key: key)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
        .plumeShadow(palette.shadowContact)
    }

    private func variableInputCell(key: String) -> some View {
        let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let valueBinding = Binding<String>(
            get: { variableValues[key] ?? "" },
            set: { variableValues[key] = $0 }
        )
        return VStack(alignment: .leading, spacing: 3) {
            Text("{{\(key)}}")
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.accentPrimary)
                .lineLimit(1)

            TextField(
                ComposeSnippetL10n.format("compose.vars.placeholder", localeCode: localeCode, key),
                text: valueBinding
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4.5)
            .background(fieldShape.fill(palette.surfaceSubtle))
            .overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            .onSubmit {
                applyVariableValues()
            }
        }
    }

    // MARK: - Unresolved Placeholder Guard Pill

    private var unresolvedGuardPill: some View {
        let pillShape = Capsule()
        let count = unresolvedPlaceholders.count
        let labelText = count == 1
            ? ComposeSnippetL10n.format("compose.vars.guard_single", localeCode: localeCode, unresolvedPlaceholders[0])
            : ComposeSnippetL10n.format("compose.vars.guard_plural", localeCode: localeCode, Int64(count))

        return HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)

                Text(labelText)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentWarning)
                    .lineLimit(1)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isVariableStudioExpanded = true
                    }
                } label: {
                    Text(ComposeSnippetL10n.string("compose.vars.fill_now", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(palette.accentWarning.opacity(palette.isDark ? 0.22 : 0.16))
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .help(ComposeSnippetL10n.string("compose.vars.fill_now_help", localeCode: localeCode))

                aiAutoFillVariablesButton
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(pillShape.fill(palette.accentWarningSoft))
            .overlay(
                pillShape.strokeBorder(
                    palette.accentWarning.opacity(palette.isDark ? 0.36 : 0.28),
                    lineWidth: 1
                )
            )

            Spacer(minLength: 0)
        }
    }

    // MARK: - Scoped Keyboard Monitor

    private func syncSlashKeyHandler() {
        keyHandlerBox.onKeyDown = { event in
            handleSlashKeyDown(event)
        }
    }

    private func installSlashKeyMonitor() {
        syncSlashKeyHandler()
        guard keyMonitor == nil else { return }
        let box = keyHandlerBox
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            box.onKeyDown?(event) ?? event
        }
    }

    private func removeSlashKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        keyHandlerBox.onKeyDown = nil
    }

    @MainActor
    package static func isBodyEditorResponder(_ responder: NSResponder?, bodyText: String) -> Bool {
        guard let textView = responder as? NSTextView,
              textView.isEditable,
              !textView.isFieldEditor else {
            return false
        }
        return textView.string == bodyText
    }

    private func handleSlashKeyDown(_ event: NSEvent) -> NSEvent? {
        guard let query = activeSlashQuery else { return event }
        guard let keyWindow = NSApp.keyWindow,
              let rawId = keyWindow.identifier?.rawValue,
              rawId == "compose" || rawId.hasPrefix("compose-") else {
            return event
        }
        guard Self.isBodyEditorResponder(keyWindow.firstResponder, bodyText: bodyText) else {
            return event
        }
        let disallowedModifiers: NSEvent.ModifierFlags = [.command, .option, .control]
        guard event.modifierFlags.intersection(disallowedModifiers).isEmpty else {
            return event
        }
        if let textClient = keyWindow.firstResponder as? NSTextInputClient,
           textClient.hasMarkedText() {
            return event
        }

        if event.keyCode == 53 {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                dismissedSlashBody = bodyText
            }
            return nil
        }

        let matches = slashMatches
        guard !matches.isEmpty else { return event }

        switch event.keyCode {
        case 125:
            PlumeMotion.perform(PlumeMotion.keyboard) {
                selectedIndex = ComposeSnippetEngine.moveSelectionIndex(
                    current: selectedIndex,
                    count: matches.count,
                    delta: 1
                )
            }
            return nil
        case 126:
            PlumeMotion.perform(PlumeMotion.keyboard) {
                selectedIndex = ComposeSnippetEngine.moveSelectionIndex(
                    current: selectedIndex,
                    count: matches.count,
                    delta: -1
                )
            }
            return nil
        case 36, 76, 48:
            guard let template = ComposeSnippetEngine.selectedTemplate(
                in: matches,
                index: selectedIndex
            ) else {
                return event
            }
            insertSlashTemplate(template, query: query)
            return nil
        default:
            return event
        }
    }

    // MARK: - Actions

    private func insertSlashTemplate(_ template: ReplyTemplate, query: SlashSnippetQuery) {
        let rendered = ReplyTemplateRenderer.render(body: template.body, context: templateContext)
        let updatedBody = ComposeSnippetEngine.applySlashCompletion(
            in: bodyText,
            query: query,
            expandedText: rendered
        )
        let remainingCustom = ComposeSnippetEngine.extractCustomPlaceholders(from: updatedBody)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            dismissedSlashBody = nil
            hoveredTemplateId = nil
            selectedIndex = 0
            bodyText = updatedBody
            if !remainingCustom.isEmpty {
                isVariableStudioExpanded = true
                for key in remainingCustom where variableValues[key] == nil {
                    variableValues[key] = ""
                }
            }
        }
        onRecordTemplateUse(template.id)
        onBodyCommitted()
    }

    private func applyVariableValues() {
        let updated = ComposeSnippetEngine.substitutePlaceholders(
            in: bodyText,
            values: variableValues
        )
        guard updated != bodyText else { return }

        let remaining = ComposeSnippetEngine.unresolvedPlaceholders(in: updated)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            bodyText = updated
            for key in studioFields {
                if let val = variableValues[key],
                   !val.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    variableValues.removeValue(forKey: key)
                }
            }
            if remaining.isEmpty {
                isVariableStudioExpanded = false
            }
        }
        onBodyCommitted()
    }
}
