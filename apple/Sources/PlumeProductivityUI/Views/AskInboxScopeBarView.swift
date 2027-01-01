import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package struct AskInboxScopeBarView: View {
    @Bindable package var controller: AskInboxScopeController
    package let localeCode: String
    package let isDisabled: Bool
    package var isDemoMode: Bool = false
    package var messages: [MessageSummary] = []

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showSenderPopover: Bool = false
    @State private var senderDraft: String = ""
    @State private var cachedContacts: [ContactSuggestion] = []
    @FocusState private var senderFieldFocused: Bool


    package init(
        controller: AskInboxScopeController,
        localeCode: String,
        isDisabled: Bool,
        isDemoMode: Bool = false,
        messages: [MessageSummary] = []
    ) {
        self.controller = controller
        self.localeCode = localeCode
        self.isDisabled = isDisabled
        self.isDemoMode = isDemoMode
        self.messages = messages
    }
    package var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            timeWindowSegmentedGroup

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 14)

            toggleChip(
                title: AskInboxScopeL10n.string("ask_scope.filter.vip", localeCode: localeCode),
                systemImage: "crown.fill",
                isActive: controller.scope.vipOnly
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.toggleVipOnly()
                }
            }

            toggleChip(
                title: AskInboxScopeL10n.string("ask_scope.filter.attachments", localeCode: localeCode),
                systemImage: "paperclip",
                isActive: controller.scope.hasAttachment
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.toggleHasAttachment()
                }
            }

            senderFilterChip

            Spacer(minLength: 0)

            if !controller.scope.isDefault {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        controller.resetScope()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .semibold))
                        Text(AskInboxScopeL10n.string("ask_scope.filter.reset", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(isDisabled)
                .fixedSize(horizontal: true, vertical: false)
                .transition(PlumeMotion.scaleRevealTransition(anchor: .trailing, reduceMotion: reduceMotion))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AskInboxScopeL10n.string("ask_scope.a11y.bar", localeCode: localeCode))
    }

    // MARK: - Subviews

    private var timeWindowSegmentedGroup: some View {
        HStack(spacing: 2) {
            ForEach(AskInboxTimeWindow.allCases) { window in
                let isSelected = controller.scope.timeWindow == window
                Button {
                    guard controller.scope.timeWindow != window else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        controller.setTimeWindow(window)
                    }
                } label: {
                    Text(window.chipTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm - 1)
                                .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm - 1)
                                .strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1)
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98, pressedOpacity: 0.94))
                .focusEffectDisabled()
                .disabled(isDisabled)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(2.5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func toggleChip(
        title: String,
        systemImage: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isActive ? .semibold : .medium)
                    .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(isActive ? palette.accentAiSoft : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    isActive
                        ? palette.accentAi.opacity(palette.isDark ? 0.42 : 0.28)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isActive)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isDisabled)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var senderFilterChip: some View {
        let activeSender = controller.scope.normalizedSender
        let isActive = activeSender != nil

        return HStack(spacing: 4) {
            Button {
                senderDraft = controller.scope.normalizedSender ?? ""
                showSenderPopover = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)
                    if let activeSender {
                        Text(
                            AskInboxScopeL10n.format(
                                "ask_scope.filter.sender_with_value",
                                localeCode: localeCode,
                                activeSender
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    } else {
                        Text(AskInboxScopeL10n.string("ask_scope.filter.sender", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isDisabled)
            .help(AskInboxScopeL10n.string("ask_scope.sender.help", localeCode: localeCode))

            if isActive {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        controller.clearSender()
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .disabled(isDisabled)
                .accessibilityLabel(AskInboxScopeL10n.string("ask_scope.sender.clear", localeCode: localeCode))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .frame(maxWidth: 185)
        .background(
            Capsule().fill(isActive ? palette.accentAiSoft : palette.surfaceSubtle)
        )
        .overlay(
            Capsule().strokeBorder(
                isActive
                    ? palette.accentAi.opacity(palette.isDark ? 0.42 : 0.28)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .popover(isPresented: $showSenderPopover, arrowEdge: .bottom) {
            senderPopoverContent
        }
    }

    private var senderSuggestions: [AskInboxSenderSuggestion] {
        AskInboxSenderSuggester.suggest(
            query: senderDraft,
            contacts: cachedContacts,
            messages: messages,
            limit: 5
        )
    }

    private var senderPopoverContent: some View {
        let suggestions = senderSuggestions

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            Text(AskInboxScopeL10n.string("ask_scope.sender.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            TextField(
                "",
                text: $senderDraft,
                prompt: Text(AskInboxScopeL10n.string("ask_scope.sender.placeholder", localeCode: localeCode))
                    .foregroundStyle(palette.inkTertiary)
            )
            .textFieldStyle(.plain)
            .focusEffectDisabled()
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .focused($senderFieldFocused)
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, PlumeMetrics.space2 - 1)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderStrong, lineWidth: 1)
            )
            .onSubmit {
                applySenderDraft()
            }

            if !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(AskInboxScopeL10n.string("ask_scope.sender.suggestions", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)

                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(suggestions) { suggestion in
                            senderSuggestionRow(suggestion)
                        }
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                if !senderDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || controller.scope.normalizedSender != nil {
                    Button {
                        senderDraft = ""
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            controller.clearSender()
                        }
                        showSenderPopover = false
                    } label: {
                        Text(AskInboxScopeL10n.string("ask_scope.sender.clear", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.surfaceSubtle)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }

                Spacer(minLength: 0)

                Button {
                    applySenderDraft()
                } label: {
                    Text(AskInboxScopeL10n.string("ask_scope.sender.apply", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimary)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 280)
        .background(palette.surfaceFloating)
        .task {
            let contactStore = ContactAutocompleteStore(
                storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: isDemoMode)
            )
            contactStore.seedDemoContactsIfEmpty(isDemoMode: isDemoMode)
            cachedContacts = contactStore.allContacts()
            try? await Task.sleep(for: .milliseconds(40))
            senderFieldFocused = true
        }
    }

    private func senderSuggestionRow(_ suggestion: AskInboxSenderSuggestion) -> some View {
        let primaryText = suggestion.displayName.isEmpty ? suggestion.email : suggestion.displayName
        let showSecondaryEmail = !suggestion.displayName.isEmpty && !suggestion.email.isEmpty

        return Button {
            senderDraft = suggestion.filterValue
            applySenderDraft()
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: suggestion.isPinned ? "crown.fill" : "person.crop.circle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(suggestion.isPinned ? palette.accentAi : palette.inkTertiary)
                    .frame(width: 14)

                VStack(alignment: .leading, spacing: 1) {
                    Text(primaryText)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if showSecondaryEmail {
                        Text(suggestion.email)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle.opacity(0.65))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99, pressedOpacity: 0.9))
        .focusEffectDisabled()
    }

    private func applySenderDraft() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            controller.setSender(senderDraft)
        }
        showSenderPopover = false
    }
}
