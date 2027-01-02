import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

/// Double-pane Atelier studio sheet (780×580) for configuring outbound webhook rules,
/// SSRF validation, HMAC-SHA256 secrets, live payload previews, and delivery audit logs.
struct WebhookNotifierStudioSheetView: View {
    enum StudioTab: String, CaseIterable, Identifiable {
        case rules
        case logs
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    @Bindable var webhookStore: WebhookNotifierStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: StudioTab = .rules
    @State var selectedRuleId: String? = nil
    @State var previewEventKind: WebhookEventKind = .vipMessage
    @State private var showPayloadPreview: Bool = true
    @State private var isSendingPing: Bool = false
    @State private var pingFeedback: (message: String, isSuccess: Bool)? = nil
    @State var showAiArchitectSheet: Bool = false

    var locale: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private func l(_ key: String) -> String { WebhookNotifierL10n.string(key, localeCode: locale) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = WebhookNotifierL10n.resolvedLocaleCode(from: locale)
        return String(format: WebhookNotifierL10n.string(key, localeCode: resolved), locale: Locale(identifier: resolved), arguments: args)
    }
    var selectedRule: WebhookRule? {
        guard let selectedRuleId else { return webhookStore.rules.first }
        return webhookStore.rules.first(where: { $0.id == selectedRuleId }) ?? webhookStore.rules.first
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if isDemoActive {
                demoBanner
                Divider().overlay(palette.borderSubtle)
            }

            if activeTab == .rules {
                rulesSplitContent
            } else {
                logsContent
            }
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            webhookStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
            if selectedRuleId == nil {
                selectedRuleId = webhookStore.rules.first?.id
            }
        }
        .sheet(isPresented: $showAiArchitectSheet) { webhookAiArchitectSheet }
    }

    // MARK: - Header & Demo Banner

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("webhook.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("webhook.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiArchitectHeaderButton

            Picker("", selection: $activeTab) {
                Text(l("webhook.studio.tab_rules")).tag(StudioTab.rules)
                Text("\(l("webhook.studio.tab_logs")) (\(webhookStore.logs.count))").tag(StudioTab.logs)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 196)

            Button(l("webhook.studio.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var demoBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("webhook.studio.demo_banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentAiSoft.opacity(0.75))
    }

    // MARK: - Rules Split Pane

    private var rulesSplitContent: some View {
        HStack(spacing: 0) {
            rulesSidebar
                .frame(width: 238)
                .background(palette.canvasList)

            Rectangle().fill(palette.borderSubtle).frame(width: 1)

            Group {
                if let rule = selectedRule {
                    ruleEditorPane(rule: rule)
                } else {
                    emptyStatePane(
                        icon: "antenna.radiowaves.left.and.right",
                        title: nil,
                        subtitle: l("webhook.studio.empty_selection")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)
        }
    }

    private var rulesSidebar: some View {
        VStack(spacing: 0) {
            Button {
                createNewRule()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text(l("webhook.studio.new_rule"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                    Spacer()
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .padding(10)

            if webhookStore.rules.isEmpty {
                emptyStatePane(icon: "tray", title: nil, subtitle: l("webhook.studio.empty_rules"))
                    .padding(PlumeMetrics.space3)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(webhookStore.rules) { rule in
                            sidebarRow(rule)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 10)
                }
            }
        }
    }

    private func sidebarRow(_ rule: WebhookRule) -> some View {
        let isSelected = selectedRule?.id == rule.id
        return HStack(spacing: 8) {
            Image(systemName: rule.channel.systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(rule.enabled ? palette.accentPrimary : palette.inkTertiary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(rule.name.isEmpty ? rule.channel.localizedTitle(localeCode: locale) : rule.name)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(rule.enabled ? palette.inkPrimary : palette.inkTertiary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(rule.channel.localizedTitle(localeCode: locale))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Text("·").foregroundStyle(palette.inkTertiary)
                    Text("\(rule.events.count)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }

            Spacer(minLength: 4)

            Toggle("", isOn: Binding(
                get: { rule.enabled },
                set: { _ in webhookStore.toggleRuleEnabled(id: rule.id) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .help(l("webhook.studio.toggle_rule_help"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceSelection : Color.clear))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(isSelected ? palette.surfaceSelectionBorder : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedRuleId = rule.id
            pingFeedback = nil
        }
    }

    // MARK: - Rule Editor

    private func ruleBinding(_ rule: WebhookRule) -> Binding<WebhookRule> {
        Binding(
            get: { webhookStore.rules.first(where: { $0.id == rule.id }) ?? rule },
            set: { webhookStore.upsertRule($0) }
        )
    }

    private func ruleEditorPane(rule: WebhookRule) -> some View {
        let binding = ruleBinding(rule)
        let current = binding.wrappedValue
        let validation = WebhookNotifierEngine.validateEndpointUrl(
            current.endpointUrl,
            allowInsecureLocalHttp: current.allowInsecureLocalHttp
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                webhookAiAuditorDrawer(rule: current)
                basicsCard(rule: binding, validation: validation)
                triggersCard(rule: binding)
                privacyCard(rule: binding)
                previewAndPingCard(rule: current, validation: validation)
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func basicsCard(rule: Binding<WebhookRule>, validation: WebhookUrlValidationResult) -> some View {
        editorSectionCard(
            titleKey: "webhook.editor.section_basics",
            trailing: {
                Button(role: .destructive) {
                    let targetId = rule.wrappedValue.id
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                        webhookStore.deleteRule(id: targetId)
                        selectedRuleId = webhookStore.rules.first?.id
                        pingFeedback = nil
                    }
                } label: {
                    Label(l("webhook.studio.delete_rule"), systemImage: "trash")
                        .plumeFont(PlumeTypography.caption)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
            }
        ) {
            labeledFieldRow("webhook.editor.rule_name", width: 112) {
                TextField(l("webhook.editor.rule_name_placeholder"), text: rule.name)
                    .textFieldStyle(.roundedBorder)
            }

            SettingsRowDivider()

            labeledFieldRow("webhook.editor.channel", width: 112) {
                Picker("", selection: rule.channel) {
                    ForEach(WebhookChannelKind.allCases) { channel in
                        Label(channel.localizedTitle(localeCode: locale), systemImage: channel.systemImage).tag(channel)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 210, alignment: .leading)
                Spacer()
                Toggle(l("webhook.editor.enabled"), isOn: rule.enabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .plumeFont(PlumeTypography.caption)
            }

            SettingsRowDivider()

            VStack(alignment: .leading, spacing: 6) {
                labeledFieldRow("webhook.editor.endpoint", width: 112) {
                    TextField(rule.wrappedValue.channel.endpointPlaceholder, text: rule.endpointUrl)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                }
                HStack(spacing: 6) {
                    Image(systemName: validation.isValid ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(validation.isValid ? palette.accentSuccess : palette.accentWarning)
                    Text(validation.localizedMessage(localeCode: locale))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(validation.isValid ? palette.accentSuccess : palette.accentWarning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SettingsRowDivider()

            toggleDescriptionRow(
                titleKey: "webhook.editor.allow_local_http",
                hintKey: "webhook.editor.allow_local_http_hint",
                isOn: rule.allowInsecureLocalHttp
            )

            if rule.wrappedValue.channel.supportsSigningSecret {
                SettingsRowDivider()
                VStack(alignment: .leading, spacing: 4) {
                    labeledFieldRow("webhook.editor.signing_secret", width: 112) {
                        SecureField(l("webhook.editor.signing_secret_placeholder"), text: rule.signingSecret)
                            .textFieldStyle(.roundedBorder)
                    }
                    Text(l("webhook.editor.signing_secret_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
        }
    }

    private func triggersCard(rule: Binding<WebhookRule>) -> some View {
        editorSectionCard(titleKey: "webhook.editor.section_triggers") {
            VStack(alignment: .leading, spacing: 6) {
                Text(l("webhook.editor.events")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                HStack(spacing: 6) {
                    ForEach(WebhookEventKind.allCases) { kind in
                        let active = rule.wrappedValue.events.contains(kind)
                        chipButton(title: kind.localizedTitle(localeCode: locale), icon: kind.systemImage, isSelected: active) {
                            toggleSetElement(kind, in: &rule.wrappedValue.events)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }

            if !store.accounts.isEmpty {
                SettingsRowDivider()
                VStack(alignment: .leading, spacing: 6) {
                    Text(l("webhook.editor.accounts")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            chipButton(title: l("webhook.editor.accounts_all"), icon: "tray.2", isSelected: rule.wrappedValue.accountIds.isEmpty) {
                                rule.wrappedValue.accountIds.removeAll()
                            }
                            ForEach(store.accounts) { account in
                                let active = rule.wrappedValue.accountIds.contains(account.id)
                                chipButton(title: account.displayName, icon: "at", isSelected: active) {
                                    toggleSetElement(account.id, in: &rule.wrappedValue.accountIds)
                                }
                            }
                        }
                    }
                }
            }

            SettingsRowDivider()

            VStack(alignment: .leading, spacing: 6) {
                Text(l("webhook.editor.categories")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                HStack(spacing: 6) {
                    chipButton(title: l("webhook.editor.categories_all"), icon: "line.3.horizontal.decrease.circle", isSelected: rule.wrappedValue.categories.isEmpty) {
                        rule.wrappedValue.categories.removeAll()
                    }
                    ForEach(MailCategory.allCases) { category in
                        let active = rule.wrappedValue.categories.contains(category)
                        chipButton(title: category.localizedTitle(localeCode: locale), icon: nil, isSelected: active) {
                            toggleSetElement(category, in: &rule.wrappedValue.categories)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }

            SettingsRowDivider()

            labeledFieldRow("webhook.editor.sender_filter", width: 140) {
                TextField(l("webhook.editor.sender_filter_placeholder"), text: rule.senderDomainFilter)
                    .textFieldStyle(.roundedBorder)
            }

            labeledFieldRow("webhook.editor.subject_filter", width: 140) {
                TextField(l("webhook.editor.subject_filter_placeholder"), text: rule.subjectKeywordFilter)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }

    private func privacyCard(rule: Binding<WebhookRule>) -> some View {
        editorSectionCard(titleKey: "webhook.editor.section_privacy") {
            toggleDescriptionRow(
                titleKey: "webhook.editor.include_snippet",
                hintKey: "webhook.editor.include_snippet_hint",
                isOn: rule.includeSnippet
            )

            SettingsRowDivider()

            toggleDescriptionRow(
                titleKey: "webhook.editor.mask_otp",
                hintKey: "webhook.editor.mask_otp_hint",
                isOn: rule.maskOtpCode
            )

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space3) {
                Text(l("webhook.editor.cooldown"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(lf("webhook.editor.cooldown_unit", Int64(rule.wrappedValue.cooldownSeconds)))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .monospacedDigit()
                Stepper(
                    "",
                    value: Binding(
                        get: { rule.wrappedValue.cooldownSeconds },
                        set: { rule.wrappedValue.cooldownSeconds = WebhookRule.clampedCooldown($0) }
                    ),
                    in: WebhookRule.cooldownRange,
                    step: 5
                )
                .labelsHidden()
            }
        }
    }

    private func previewAndPingCard(rule: WebhookRule, validation: WebhookUrlValidationResult) -> some View {
        let sample = WebhookNotifierEngine.sampleEvent(for: previewEventKind)
        let built = WebhookNotifierEngine.buildRequest(rule: rule, event: sample, nowTs: sample.timestamp)

        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                DisclosureGroup(isExpanded: $showPayloadPreview) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(l("webhook.preview.sample_event"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                            Picker("", selection: $previewEventKind) {
                                ForEach(WebhookEventKind.allCases) { kind in
                                    Text(kind.localizedTitle(localeCode: locale)).tag(kind)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 150)

                            Spacer()

                            Text(lf("webhook.preview.masked_host", WebhookNotifierEngine.maskedEndpointHost(for: rule.endpointUrl)))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                        }

                        if let built {
                            ScrollView {
                                Text(built.bodyPreview)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(palette.inkPrimary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                            }
                            .frame(maxHeight: 118)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        } else {
                            Text(l("webhook.preview.invalid_endpoint"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.accentWarning)
                        }
                    }
                    .padding(.top, 6)
                } label: {
                    Text(l("webhook.preview.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                }

                SettingsRowDivider()

                HStack(spacing: PlumeMetrics.space3) {
                    Button {
                        Task { await runTestPing(rule: rule) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "paperplane.fill").font(.system(size: 11))
                            Text(isSendingPing ? l("webhook.ping.sending") : l("webhook.ping.button"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(!validation.isValid || isSendingPing)

                    if let pingFeedback {
                        HStack(spacing: 5) {
                            Image(systemName: pingFeedback.isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(pingFeedback.isSuccess ? palette.accentSuccess : palette.accentWarning)
                            Text(pingFeedback.message)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(pingFeedback.isSuccess ? palette.accentSuccess : palette.accentWarning)
                                .lineLimit(2)
                        }
                    }

                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: - Delivery Logs Tab

    private var logsContent: some View {
        VStack(spacing: 0) {
            HStack {
                Text(lf("webhook.logs.count", Int64(webhookStore.logs.count)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                Button(l("webhook.logs.clear")) {
                    webhookStore.clearLogs()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(webhookStore.logs.isEmpty)
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space2 + 2)

            Divider().overlay(palette.borderSubtle)

            if webhookStore.logs.isEmpty {
                emptyStatePane(
                    icon: "list.bullet.rectangle",
                    title: l("webhook.logs.empty_title"),
                    subtitle: l("webhook.logs.empty_subtitle")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(webhookStore.logs) { logRow($0) }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private func logRow(_ record: WebhookDeliveryRecord) -> some View {
        let statusText = !record.success
            ? l("webhook.logs.status_failed")
            : (record.isSimulated ? l("webhook.logs.status_simulated") : l("webhook.logs.status_ok"))
        let statusTint: Color = !record.success
            ? palette.accentWarning
            : (record.isSimulated ? palette.accentAi : palette.accentSuccess)
        let statusBg: Color = !record.success
            ? palette.accentWarningSoft
            : (record.isSimulated ? palette.accentAiSoft : palette.accentSuccessSoft)

        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusSm, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(statusText)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(statusTint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(statusBg))

                    Text(record.ruleName.isEmpty ? record.channel.localizedTitle(localeCode: locale) : record.ruleName)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text(record.channel.localizedTitle(localeCode: locale))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)

                    Text(record.eventKind.localizedTitle(localeCode: locale))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentPrimary)

                    Spacer()

                    if let code = record.statusCode {
                        Text(lf("webhook.logs.http_code", Int64(code)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .monospacedDigit()
                    }
                    Text(lf("webhook.logs.latency", Int64(record.latencyMs)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .monospacedDigit()
                }

                HStack(spacing: 8) {
                    Text(record.endpointHost)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)

                    if let error = record.errorSummary, !error.isEmpty {
                        Text("· \(error)")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentWarning)
                            .lineLimit(1)
                    }

                    Spacer()

                    Text(Date(timeIntervalSince1970: TimeInterval(record.attemptedAtTs)), style: .relative)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
        }
    }

    // MARK: - Reusable Layout Helpers

    private func editorSectionCard<Trailing: View, Content: View>(
        titleKey: String,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) -> some View {
        let bodyContent = content()
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l(titleKey))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                trailing()
            }
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
            ) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    bodyContent
                }
            }
        }
    }

    private func labeledFieldRow<Field: View>(
        _ labelKey: String,
        width: CGFloat,
        @ViewBuilder field: () -> Field
    ) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Text(l(labelKey))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .frame(width: width, alignment: .leading)
            field()
        }
    }

    private func toggleDescriptionRow(titleKey: String, hintKey: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(l(titleKey)).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                Text(l(hintKey)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            Spacer()
            Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }

    private func emptyStatePane(icon: String, title: String?, subtitle: String) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Spacer()
            Image(systemName: icon).font(.system(size: 26, weight: .light)).foregroundStyle(palette.inkTertiary)
            if let title { Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary) }
            Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 360)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func chipButton(title: String, icon: String?, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).font(.system(size: 10, weight: .semibold)) }
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .regular).lineLimit(1)
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(Capsule(style: .continuous).strokeBorder(isSelected ? palette.accentPrimary.opacity(0.38) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    private func toggleSetElement<T: Hashable>(_ element: T, in set: inout Set<T>) {
        if set.contains(element) { set.remove(element) } else { set.insert(element) }
    }

    private func createNewRule() {
        let newRule = WebhookRule(
            name: "\(l("webhook.studio.new_rule")) \(webhookStore.rules.count + 1)",
            channel: .genericJson,
            endpointUrl: "https://automation.example.com/webhooks/plume"
        )
        webhookStore.upsertRule(newRule)
        selectedRuleId = newRule.id
        pingFeedback = nil
    }

    private func runTestPing(rule: WebhookRule) async {
        isSendingPing = true
        defer { isSendingPing = false }
        let result = await WebhookNotifierService.shared.sendTestPing(rule: rule, eventKind: previewEventKind, isDemo: isDemoActive)
        if result.success {
            let msg = result.isSimulated
                ? lf("webhook.ping.simulated", Int64(result.latencyMs))
                : lf("webhook.ping.success", Int64(result.statusCode ?? 200), Int64(result.latencyMs))
            pingFeedback = (msg, true)
        } else {
            pingFeedback = (lf("webhook.ping.failed", result.errorSummary ?? l("webhook.ping.invalid_rule")), false)
        }
    }
}
