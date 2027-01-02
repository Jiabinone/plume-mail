import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package struct McpAgentSetupCardView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var disclosure = McpConfigDisclosure()
    @State private var copiedFeedback: Bool = false
    @State private var copiedResetTask: Task<Void, Never>? = nil

    @State var showAiDrawer: Bool = false
    @State var showAiStudioSheet: Bool = false
    @State var aiIntentText: String = ""
    @State var aiReport: McpAgentAiReport? = nil
    @State var isCompilingAiPolicy: Bool = false
    @State var aiAppliedFeedback: Bool = false
    @State var aiCompileTask: Task<Void, Never>? = nil
    @State var aiAppliedResetTask: Task<Void, Never>? = nil

    var localeCode: String { store.effectiveLocaleCode }

    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func t(_ key: String) -> String {
        McpConfigL10n.string(key, localeCode: localeCode)
    }

    var connectionTarget: McpConnectionTarget {
        if store.appliedConnectionMode == "remote" {
            let url = store.appliedRemoteBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            return .remoteHttp(
                baseURL: url.isEmpty ? "https://mail.example.com" : url,
                tokenFilePath: "~/.plume/api.token"
            )
        }
        let sock = store.appliedLocalSocketPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let customPath = (sock.isEmpty || sock == "~/.plume/plume.sock") ? nil : sock
        return .localSocket(path: customPath)
    }

    private var connectionBadgeText: String {
        if store.appliedConnectionMode == "remote" {
            let url = store.appliedRemoteBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            return McpConfigL10n.format(
                "mcp.connection.remote_hint",
                localeCode: localeCode,
                url.isEmpty ? "https://mail.example.com" : url
            )
        }
        return t("mcp.connection.local_hint")
    }

    var generatedConfigJSON: String {
        McpConfigBuilder.buildJSON(
            target: disclosure.selectedTarget,
            executablePath: McpConfigBuilder.resolveExecutablePath(),
            connection: connectionTarget,
            profile: disclosure.profile
        )
    }

    package var body: some View {
        SettingsSectionCard(
            title: t("mcp.section.title"),
            footer: t("mcp.section.footer"),
            headerAccessory: {
                HStack(spacing: 6) {
                    aiArchitectHeaderButton
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(t("mcp.badge.zero_creds"))
                            .plumeFont(PlumeTypography.keycap)
                    }
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(palette.accentSuccessSoft)
                    .clipShape(Capsule())
                    .fixedSize()
                }
            }
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                if showAiDrawer {
                    aiDrawerSlot
                    SettingsRowDivider()
                }
                SettingsControlRow(label: t("mcp.client.label")) {
                    Picker("", selection: $disclosure.selectedTarget) {
                        ForEach(McpClientTarget.allCases) { target in
                            Text(target.localizedTitle(localeCode: localeCode)).tag(target)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 304)
                }

                SettingsRowDivider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(t("mcp.tier.readonly.label"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer(minLength: PlumeMetrics.space2)
                        Text(t("mcp.tier.readonly.badge"))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(palette.accentSuccessSoft)
                            .clipShape(Capsule())
                    }

                    SettingsRowDivider()

                    SettingsToggleRow(
                        label: t("mcp.tier.triage.label"),
                        isOn: $disclosure.profile.allowTriage
                    )

                    SettingsRowDivider()

                    SettingsToggleRow(
                        label: t("mcp.tier.send.label"),
                        isOn: $disclosure.profile.allowSend
                    )

                    if let warningKey = disclosure.writeWarningKey {
                        Label(t(warningKey), systemImage: "exclamationmark.triangle.fill")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentWarning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                SettingsRowDivider()

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: PlumeMetrics.space2) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.inkSecondary)
                            Text(t("mcp.preview.title"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                            Text(connectionBadgeText)
                                .plumeFont(PlumeTypography.keycap)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .fill(palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer(minLength: PlumeMetrics.space2)

                        if disclosure.isExpanded {
                            Button {
                                copyConfigToPasteboard()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                                        .font(.system(size: 11, weight: .semibold))
                                        .contentTransition(.symbolEffect(.replace))
                                    Text(copiedFeedback ? t("mcp.action.copied") : t("mcp.action.copy"))
                                }
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: copiedFeedback ? .primary : .secondary, compact: true))
                            .fixedSize()
                        }

                        Button {
                            disclosure.isExpanded.toggle()
                        } label: {
                            Text(t(disclosure.isExpanded ? "mcp.preview.collapse" : "mcp.preview.expand"))
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .fixedSize()
                    }
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, 7)
                    .background(palette.surfaceHover.opacity(palette.isDark ? 0.55 : 0.45))

                    if disclosure.isExpanded {
                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)

                        Text(generatedConfigJSON)
                            .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                            .lineSpacing(1.5)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, PlumeMetrics.space3)
                            .padding(.vertical, 9)

                        Rectangle()
                            .fill(palette.borderSubtle.opacity(0.65))
                            .frame(height: 1)

                        HStack(spacing: 5) {
                            Image(systemName: "doc.text")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                            Text(disclosure.selectedTarget.configPathHint)
                                .font(.system(size: 10, weight: .regular, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, PlumeMetrics.space3)
                        .padding(.vertical, 6)
                        .background(palette.surfaceHover.opacity(palette.isDark ? 0.30 : 0.25))
                    }
                }
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle)
                )
                .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
            }
        }
        .task(id: policyAuditRefreshKey) {
            refreshLocalAuditReport()
        }
        .sheet(isPresented: $showAiStudioSheet) {
            mcpAgentAiStudioSheet
        }
        .onDisappear {
            copiedResetTask?.cancel()
            aiCompileTask?.cancel()
            aiAppliedResetTask?.cancel()
        }
    }

    private func copyConfigToPasteboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(generatedConfigJSON, forType: .string)

        copiedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedFeedback = true
        }
        copiedResetTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    copiedFeedback = false
                }
            }
        }
    }
}
