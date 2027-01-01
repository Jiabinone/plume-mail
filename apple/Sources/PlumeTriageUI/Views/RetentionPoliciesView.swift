import PlumeModels
import PlumeAppCore
import SwiftUI

package struct RetentionPoliciesView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var controller = RetentionController()
    @State private var pendingDeletePolicy: RetentionPolicy? = nil

    private var locale: String { store.effectiveLocaleCode }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func t(_ key: String) -> String {
        RetentionL10n.string(key, localeCode: locale)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            // Inline status / error toast
            if let err = controller.errorMessage, !err.isEmpty {
                feedbackStrip(
                    text: err,
                    icon: "exclamationmark.triangle.fill",
                    tint: palette.accentDanger,
                    background: palette.accentDangerSoft
                ) {
                    controller.errorMessage = nil
                }
            } else if let status = controller.statusMessage, !status.isEmpty {
                feedbackStrip(
                    text: status,
                    icon: "checkmark.circle.fill",
                    tint: palette.accentSuccess,
                    background: palette.accentSuccessSoft
                ) {
                    controller.statusMessage = nil
                }
            }

            SettingsSectionCard(
                title: t("retention.section.title"),
                footer: t("retention.section.footer")
            ) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    // Header row: subtitle + "+ New Policy"
                    HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                        Text(t("retention.section.subtitle"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: PlumeMetrics.space2)

                        Button {
                            controller.openNewEditor(localeCode: locale)
                        } label: {
                            Label(t("retention.new_button"), systemImage: "plus")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                    }

                    // Quick Presets strip
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        Text(t("retention.presets.label"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)

                        let presets = RetentionPolicy.presets(localeCode: locale)
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: PlumeMetrics.space2),
                                GridItem(.flexible(), spacing: PlumeMetrics.space2),
                            ],
                            alignment: .leading,
                            spacing: PlumeMetrics.space2
                        ) {
                            ForEach(Array(presets.enumerated()), id: \.offset) { _, preset in
                                presetChip(preset)
                            }
                        }
                    }

                    SettingsRowDivider()

                    // Policy rows or empty state
                    if controller.isLoading && controller.policies.isEmpty {
                        HStack(spacing: PlumeMetrics.space2) {
                            ProgressView().controlSize(.small)
                            Text(t("retention.section.title"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, PlumeMetrics.space3)
                    } else if controller.policies.isEmpty {
                        emptyState
                    } else {
                        ForEach(Array(controller.policies.enumerated()), id: \.element.id) { index, policy in
                            if index > 0 {
                                SettingsRowDivider()
                            }
                            policyRow(policy)
                        }
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: controller.policies.count)
        .task {
            await controller.refresh(store: store)
        }
        .sheet(item: $controller.editorSession) { session in
            RetentionPolicyEditorSheet(
                store: store,
                controller: controller,
                initialPolicy: session.policy,
                isEditingExisting: session.isEditingExisting
            )
        }
        .sheet(item: $controller.previewSession) { session in
            RetentionPreviewSheet(
                store: store,
                controller: controller,
                session: session
            )
        }
        .alert(
            t("retention.delete_confirm.title"),
            isPresented: Binding(
                get: { pendingDeletePolicy != nil },
                set: { if !$0 { pendingDeletePolicy = nil } }
            ),
            presenting: pendingDeletePolicy
        ) { policy in
            Button(t("retention.editor.cancel"), role: .cancel) {
                pendingDeletePolicy = nil
            }
            Button(t("retention.delete_confirm.delete"), role: .destructive) {
                let target = policy
                pendingDeletePolicy = nil
                Task { await controller.deletePolicy(target, store: store) }
            }
        } message: { policy in
            Text(
                RetentionL10n.format(
                    "retention.delete_confirm.message",
                    localeCode: locale,
                    policy.localizedDisplayName(localeCode: locale)
                )
            )
        }
    }

    private func presetChip(_ preset: RetentionPolicy) -> some View {
        let chipKey: String = switch preset.scope {
        case .otp: "retention.preset.otp"
        case .promotions: "retention.preset.promotions"
        case .newsletters: "retention.preset.newsletters"
        case .notifications: "retention.preset.notifications"
        case .senderDomain: "retention.scope.sender_domain"
        }
        return Button {
            controller.openNewEditor(preset: preset, localeCode: locale)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: preset.scope.kind.systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(t(chipKey))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .focusEffectDisabled()
    }

    private var emptyState: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(palette.accentPrimary)
            Text(t("retention.empty.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(t("retention.empty.desc"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private func policyRow(_ policy: RetentionPolicy) -> some View {
        let isBusy = controller.busyPolicyIds.contains(policy.id)
        let summary = RetentionL10n.format(
            "retention.summary.format",
            localeCode: locale,
            policy.scope.localizedSummary(localeCode: locale),
            Int64(policy.olderThanDays),
            policy.action.localizedTitle(localeCode: locale)
        )
        let guardrails = policy.protectedGuardrails(localeCode: locale)

        return HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Toggle(
                "",
                isOn: Binding(
                    get: { policy.enabled },
                    set: { _ in
                        Task { await controller.toggleEnabled(policy, store: store) }
                    }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .disabled(isBusy)
            .focusEffectDisabled()

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: policy.scope.kind.systemImage)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(policy.enabled ? palette.accentPrimary : palette.inkTertiary)

                    Text(policy.localizedDisplayName(localeCode: locale))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(policy.enabled ? palette.inkPrimary : palette.inkSecondary)
                        .lineLimit(1)

                    if policy.onlyIfRead {
                        pill(
                            t("retention.badge.only_read"),
                            foreground: palette.inkSecondary,
                            background: palette.surfaceSubtle
                        )
                    }
                }

                Text(summary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if !guardrails.isEmpty {
                        let protectsText = RetentionL10n.format(
                            "retention.badge.protects",
                            localeCode: locale,
                            guardrails.joined(separator: " · ")
                        )
                        HStack(spacing: 4) {
                            Image(systemName: "shield.checkered")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(protectsText)
                        }
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentSuccess)
                    }

                    Text("·")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)

                    Text(lastRunLabel(policy))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                Button {
                    Task { await controller.openPreview(for: policy, store: store) }
                } label: {
                    Text(t("retention.button.preview"))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isBusy)
                .focusEffectDisabled()

                Button {
                    Task { await controller.runSweep(for: policy, store: store) }
                } label: {
                    HStack(spacing: 4) {
                        if isBusy {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.75)
                        }
                        Text(t(isBusy ? "retention.button.sweeping" : "retention.button.sweep_now"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isBusy)
                .focusEffectDisabled()

                PlumeIconButton(
                    systemImage: "pencil",
                    size: 26,
                    iconSize: 11.5,
                    helpText: t("retention.button.edit_help")
                ) {
                    controller.openEditEditor(policy)
                }
                .focusEffectDisabled()

                PlumeIconButton(
                    systemImage: "trash",
                    isDestructive: true,
                    size: 26,
                    iconSize: 11.5,
                    helpText: t("retention.button.delete_help")
                ) {
                    pendingDeletePolicy = policy
                }
                .focusEffectDisabled()
            }
        }
    }

    private func lastRunLabel(_ policy: RetentionPolicy) -> String {
        guard let ts = policy.lastRunTs else {
            return t("retention.last_run.never")
        }
        let dateStr = PlumeDateFormatterPool.shared.string(
            from: Date(timeIntervalSince1970: TimeInterval(ts)),
            dateFormat: "yyyy-MM-dd HH:mm",
            locale: Locale(identifier: locale)
        )
        return RetentionL10n.format(
            "retention.last_run.format",
            localeCode: locale,
            dateStr,
            Int64(policy.lastMatchedCount)
        )
    }

    private func pill(_ text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(foreground)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
    }

    private func feedbackStrip(
        text: String,
        icon: String,
        tint: Color,
        background: Color,
        onDismiss: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(background))
        .overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }
}

// MARK: - Policy Editor Sheet

private struct RetentionPolicyEditorSheet: View {
    @Bindable var store: AppStore
    @Bindable var controller: RetentionController
    @Environment(\.plumePalette) private var palette
    @Environment(\.dismiss) private var dismiss

    let isEditingExisting: Bool
    @State private var name: String
    @State private var scopeKind: RetentionScopeKind
    @State private var domainInput: String
    @State private var olderThanDays: Int
    @State private var action: RetentionAction
    @State private var onlyIfRead: Bool
    @State private var excludeStarred: Bool
    @State private var excludePinned: Bool
    @State private var excludeVip: Bool
    @State private var enabled: Bool
    @State private var isSaving: Bool = false

    private let existingPolicy: RetentionPolicy
    private var locale: String { store.effectiveLocaleCode }

    init(
        store: AppStore,
        controller: RetentionController,
        initialPolicy: RetentionPolicy,
        isEditingExisting: Bool
    ) {
        self.store = store
        self.controller = controller
        self.existingPolicy = initialPolicy
        self.isEditingExisting = isEditingExisting
        _name = State(initialValue: initialPolicy.name)
        _scopeKind = State(initialValue: initialPolicy.scope.kind)
        _domainInput = State(initialValue: initialPolicy.scope.domainValue)
        _olderThanDays = State(initialValue: Int(initialPolicy.olderThanDays))
        _action = State(initialValue: initialPolicy.action)
        _onlyIfRead = State(initialValue: initialPolicy.onlyIfRead)
        _excludeStarred = State(initialValue: initialPolicy.excludeStarred)
        _excludePinned = State(initialValue: initialPolicy.excludePinned)
        _excludeVip = State(initialValue: initialPolicy.excludeVip)
        _enabled = State(initialValue: initialPolicy.enabled)
    }

    private func t(_ key: String) -> String {
        RetentionL10n.string(key, localeCode: locale)
    }

    private var builtPolicy: RetentionPolicy {
        let scope: RetentionScope = switch scopeKind {
        case .otp: .otp
        case .promotions: .promotions
        case .newsletters: .newsletters
        case .notifications: .notifications
        case .senderDomain: .senderDomain(domain: domainInput)
        }
        return RetentionPolicy(
            id: existingPolicy.id,
            name: name,
            enabled: enabled,
            scope: scope,
            olderThanDays: UInt32(max(1, min(365, olderThanDays))),
            onlyIfRead: onlyIfRead,
            excludeStarred: excludeStarred,
            excludePinned: excludePinned,
            excludeVip: excludeVip,
            action: action,
            lastRunTs: existingPolicy.lastRunTs,
            lastMatchedCount: existingPolicy.lastMatchedCount,
            createdAtTs: existingPolicy.createdAtTs,
            updatedAtTs: existingPolicy.updatedAtTs
        )
    }

    private var domainIsInvalid: Bool {
        scopeKind == .senderDomain && RetentionPolicy.normalizeDomain(domainInput) == nil
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(t(isEditingExisting ? "retention.editor.title_edit" : "retention.editor.title_new"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    // Name
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t("retention.editor.name_label"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        TextField(t("retention.editor.name_placeholder"), text: $name)
                            .textFieldStyle(.roundedBorder)
                    }

                    // Scope picker
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t("retention.editor.scope_label"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $scopeKind) {
                            ForEach(RetentionScopeKind.allCases) { kind in
                                Text(kind.localizedTitle(localeCode: locale)).tag(kind)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }

                    if scopeKind == .senderDomain {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(t("retention.editor.domain_label"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                            TextField(t("retention.editor.domain_placeholder"), text: $domainInput)
                                .textFieldStyle(.roundedBorder)
                            if domainIsInvalid && !domainInput.isEmpty {
                                Text(t("retention.editor.domain_invalid"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.accentDanger)
                            }
                        }
                    }

                    // Age days stepper
                    HStack {
                        Text(t("retention.editor.age_label"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        let ageText = olderThanDays == 1
                            ? t("retention.editor.age_day_one")
                            : RetentionL10n.format("retention.editor.age_days", localeCode: locale, Int64(olderThanDays))
                        Stepper(ageText, value: $olderThanDays, in: 1...365)
                    }

                    // Action picker
                    HStack {
                        Text(t("retention.editor.action_label"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Picker("", selection: $action) {
                            ForEach(RetentionAction.allCases) { act in
                                Text(act.localizedTitle(localeCode: locale)).tag(act)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 220)
                    }

                    Divider()

                    // Safety guardrails
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        Text(t("retention.editor.guardrails_label"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)

                        Toggle(t("retention.editor.only_if_read"), isOn: $onlyIfRead)
                        Toggle(t("retention.editor.exclude_starred"), isOn: $excludeStarred)
                        Toggle(t("retention.editor.exclude_pinned"), isOn: $excludePinned)
                        Toggle(t("retention.editor.exclude_vip"), isOn: $excludeVip)
                        Toggle(t("retention.editor.enabled"), isOn: $enabled)
                    }
                    .toggleStyle(.checkbox)
                }
                .padding(PlumeMetrics.space4)
            }

            Divider()

            HStack {
                Spacer()
                Button(t("retention.editor.cancel")) {
                    dismiss()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.cancelAction)

                Button(t("retention.editor.save")) {
                    guard !isSaving else { return }
                    isSaving = true
                    let candidate = builtPolicy
                    Task {
                        let ok = await controller.savePolicy(candidate, store: store)
                        isSaving = false
                        if ok { dismiss() }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(!builtPolicy.isValidDraft || isSaving)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3)
        }
        .frame(width: 460, height: 470)
        .background(palette.surfaceCard)
    }
}

// MARK: - Dry-Run Preview Sheet

private struct RetentionPreviewSheet: View {
    @Bindable var store: AppStore
    @Bindable var controller: RetentionController
    let session: RetentionPreviewSession

    @Environment(\.plumePalette) private var palette
    @Environment(\.dismiss) private var dismiss

    private var locale: String { store.effectiveLocaleCode }

    private func t(_ key: String) -> String {
        RetentionL10n.string(key, localeCode: locale)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(t("retention.preview.title")) · \(session.policy.localizedDisplayName(localeCode: locale))")
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(t("retention.preview.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3)

            Divider()

            Group {
                if session.isLoading {
                    VStack(spacing: PlumeMetrics.space2) {
                        ProgressView()
                        Text(t("retention.preview.title"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let err = session.errorMessage {
                    Text(err)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.accentDanger)
                        .padding(PlumeMetrics.space4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let preview = session.preview {
                    previewContent(preview)
                }
            }

            Divider()

            HStack {
                if let preview = session.preview, preview.matchedCount > 0 {
                    Text(countHeadline(preview.matchedCount))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                Button(t("retention.preview.close")) {
                    dismiss()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.cancelAction)

                if let preview = session.preview, preview.matchedCount > 0 {
                    Button {
                        Task { await controller.runSweep(for: session.policy, store: store) }
                    } label: {
                        Text(
                            RetentionL10n.format(
                                "retention.preview.sweep_action",
                                localeCode: locale,
                                Int64(preview.matchedCount)
                            )
                        )
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3)
        }
        .frame(width: 540, height: 420)
        .background(palette.surfaceCard)
    }

    @ViewBuilder
    private func previewContent(_ preview: RetentionPreview) -> some View {
        if preview.matchedCount == 0 {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(palette.accentSuccess)
                Text(t("retention.preview.empty_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("retention.preview.empty_desc"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if preview.matchedCount > UInt64(preview.sampleMessages.count) {
                        Text(
                            RetentionL10n.format(
                                "retention.preview.sample_cap",
                                localeCode: locale,
                                Int64(preview.sampleMessages.count),
                                Int64(preview.matchedCount)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, PlumeMetrics.space4)
                        .padding(.top, PlumeMetrics.space2)
                        .padding(.bottom, PlumeMetrics.space1)
                    }

                    ForEach(Array(preview.sampleMessages.enumerated()), id: \.element.id) { idx, msg in
                        if idx > 0 {
                            Divider().padding(.leading, PlumeMetrics.space4)
                        }
                        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(msg.subject.isEmpty ? t("retention.preview.no_subject") : msg.subject)
                                    .plumeFont(PlumeTypography.callout)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Text(msg.from.displayLabel)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: PlumeMetrics.space2)
                            Text(
                                PlumeDateFormatterPool.shared.string(
                                    from: Date(timeIntervalSince1970: TimeInterval(msg.dateTs)),
                                    dateFormat: "yyyy-MM-dd HH:mm",
                                    locale: Locale(identifier: locale)
                                )
                            )
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        }
                        .padding(.horizontal, PlumeMetrics.space4)
                        .padding(.vertical, PlumeMetrics.space2 + 2)
                    }
                }
            }
        }
    }

    private func countHeadline(_ count: UInt64) -> String {
        switch count {
        case 0:
            return t("retention.preview.count_zero")
        case 1:
            return t("retention.preview.count_one")
        default:
            return RetentionL10n.format("retention.preview.count_many", localeCode: locale, Int64(count))
        }
    }
}
