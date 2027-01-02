import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

/// Compact Plume Atelier bar displaying SQLite daemon synchronization status,
/// Daemon Auto-Injection indicator, bidirectional Sync & Push, portable CSV/TSV
/// import-export, and a Live Match Probe popover.
package struct TranslationGlossarySyncBarView: View {
    package let store: AppStore?
    package let glossaryStore: TranslationGlossaryStore
    package let activeMessageContext: GlossaryMessageContext?
    package let localeCode: String
    package let isDemoMode: Bool
    package var onSyncFeedback: ((String) -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var syncState: GlossarySyncState = .idle
    @State private var lastSyncedFingerprint: String? = nil
    @State private var didPerformInitialSync: Bool = false
    @State private var showProbePopover: Bool = false
    @State private var probeText: String = ""
    @State private var isProbing: Bool = false
    @State private var probeSnapshot: GlossaryMatchPreviewSnapshot? = nil
    @State private var probeError: String? = nil
    @State private var syncTask: Task<Void, Never>? = nil
    @State private var probeTask: Task<Void, Never>? = nil

    package init(
        store: AppStore?,
        glossaryStore: TranslationGlossaryStore,
        activeMessageContext: GlossaryMessageContext?,
        localeCode: String,
        isDemoMode: Bool,
        onSyncFeedback: ((String) -> Void)? = nil
    ) {
        self.store = store
        self.glossaryStore = glossaryStore
        self.activeMessageContext = activeMessageContext
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.onSyncFeedback = onSyncFeedback
    }

    private func l(_ key: String) -> String {
        TranslationGlossarySyncL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = TranslationGlossarySyncL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var isDaemonConnected: Bool { store?.isConnected ?? false }

    private var hasUnsyncedLocalEdits: Bool {
        guard let lastSyncedFingerprint else { return false }
        return lastSyncedFingerprint != glossaryStore.glossaryFingerprint
    }

    package var body: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            statusCluster
            Spacer(minLength: 8)
            actionsCluster
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.65 : 0.72))
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: syncState)
        .task {
            guard !didPerformInitialSync else { return }
            didPerformInitialSync = true
            await performSync(pushMergedToDaemon: false, announceFeedback: false)
        }
        .onDisappear {
            syncTask?.cancel()
            syncTask = nil
            probeTask?.cancel()
            probeTask = nil
        }
    }

    // MARK: - Status Cluster

    private var statusCluster: some View {
        let visual = statusVisual
        return HStack(spacing: 8) {
            HStack(spacing: 5.5) {
                if syncState.isSyncing {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.65)
                        .frame(width: 10, height: 10)
                } else {
                    Circle().fill(visual.fg).frame(width: 6.5, height: 6.5)
                }
                Text(visual.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(visual.fg)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(visual.bg))
            .overlay(Capsule().strokeBorder(visual.border, lineWidth: 0.8))

            HStack(spacing: 4) {
                Image(systemName: "bolt.horizontal.circle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(l("sync.badge.auto_inject"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(isDaemonConnected || isDemoMode ? palette.accentAi : palette.inkTertiary)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(
                    isDaemonConnected || isDemoMode ? palette.accentAiSoft : palette.surfaceCard
                )
            )
            .help(l("sync.badge.auto_inject.help"))

            if hasUnsyncedLocalEdits && !syncState.isSyncing {
                HStack(spacing: 4) {
                    Circle().fill(palette.accentWarning).frame(width: 5.5, height: 5.5)
                    Text(l("sync.status.dirty"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentWarning)
                        .lineLimit(1)
                }
                .transition(.opacity)
            } else if case .synced(_, _, _, let syncedAt) = syncState {
                Text(lf("sync.status.last_synced", syncedAt.formatted(date: .omitted, time: .shortened)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }

    private var statusVisual: (title: String, fg: Color, bg: Color, border: Color) {
        switch syncState {
        case .idle:
            return (l("sync.status.idle"), palette.inkSecondary, palette.surfaceCard, palette.borderSubtle)
        case .syncing:
            return (l("sync.status.syncing"), palette.accentPrimary, palette.accentPrimarySoft, palette.accentPrimary.opacity(0.28))
        case .synced(let count, _, let isDemoSeeded, _):
            let title = lf(isDemoSeeded ? "sync.status.synced_demo" : "sync.status.synced", count)
            return (title, palette.accentSuccess, palette.accentSuccessSoft, palette.accentSuccess.opacity(0.28))
        case .offlineLocalOnly:
            return (l("sync.status.offline"), palette.accentWarning, palette.accentWarningSoft, palette.accentWarning.opacity(0.28))
        case .error:
            return (l("sync.status.error"), palette.accentDanger, palette.accentDangerSoft, palette.accentDanger.opacity(0.32))
        }
    }

    // MARK: - Action Cluster

    private var actionsCluster: some View {
        HStack(spacing: 6) {
            PlumeSubtlePillButton(
                title: l("sync.btn.merge"),
                systemImage: "arrow.triangle.2.circlepath",
                horizontalPadding: 8,
                isLoading: syncState.isSyncing,
                isDisabled: !isDaemonConnected
            ) { triggerManualSync(pushMergedToDaemon: true) }
            .help(l("sync.btn.merge.help"))

            PlumeSubtlePillButton(
                title: l("sync.btn.push"),
                systemImage: "icloud.and.arrow.up",
                prominentTint: hasUnsyncedLocalEdits && isDaemonConnected ? palette.accentPrimary : nil,
                horizontalPadding: 8,
                isLoading: syncState.isSyncing,
                isDisabled: !isDaemonConnected
            ) { triggerPushToDaemon() }
            .help(l("sync.btn.push.help"))

            csvMenuButton

            PlumeSubtlePillButton(
                title: l("sync.btn.probe"),
                systemImage: "scope",
                horizontalPadding: 8
            ) { openProbePopover() }
            .help(l("sync.btn.probe.help"))
            .popover(isPresented: $showProbePopover, arrowEdge: .bottom) { probePopoverContent }
        }
    }

    private var csvMenuButton: some View {
        Menu {
            Button { importCsvOrTsvFile() } label: {
                Label(l("sync.btn.csv.import"), systemImage: "square.and.arrow.down")
            }
            Divider()
            Button { exportCsvFile() } label: {
                Label(l("sync.btn.csv.export"), systemImage: "square.and.arrow.up")
            }
            .disabled(glossaryStore.entries.isEmpty)
            Button { copyCsvToClipboard() } label: {
                Label(l("sync.btn.csv.copy"), systemImage: "doc.on.doc")
            }
            .disabled(glossaryStore.entries.isEmpty)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "tablecells").font(.system(size: 11, weight: .semibold))
                Text(l("sync.btn.csv")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(l("sync.btn.csv.help"))
    }

    // MARK: - Live Match Probe Popover

    private var probePopoverContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: 8) {
                Image(systemName: "scope")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(l("probe.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(l("probe.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                if let snapshot = probeSnapshot {
                    let key = snapshot.isFromDaemon
                        ? (snapshot.isDemoSeeded ? "probe.source.demo" : "probe.source.daemon")
                        : "probe.source.local"
                    Text(l(key))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(snapshot.isFromDaemon ? palette.accentSuccess : palette.accentWarning)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(snapshot.isFromDaemon ? palette.accentSuccessSoft : palette.accentWarningSoft))
                }
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $probeText)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 82)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                if probeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(l("probe.input.placeholder"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
            }

            HStack(spacing: 6) {
                if activeMessageContext != nil {
                    PlumeSubtlePillButton(title: l("probe.btn.use_email"), systemImage: "envelope.open", horizontalPadding: 8) {
                        populateProbeFromActiveEmail()
                        runMatchProbe()
                    }
                }
                PlumeSubtlePillButton(title: l("probe.btn.use_sample"), systemImage: "text.quote", horizontalPadding: 8) {
                    probeText = l("probe.sample_text")
                    runMatchProbe()
                }
                Spacer()
                PlumeSubtlePillButton(
                    title: l("probe.btn.run"),
                    systemImage: "play.fill",
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 10,
                    isLoading: isProbing,
                    isDisabled: probeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    runMatchProbe()
                }
            }

            if let probeError {
                Text(probeError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
            }

            Divider().overlay(palette.borderSubtle)

            if let snapshot = probeSnapshot {
                HStack(spacing: 8) {
                    probeStatChip(lf("probe.stats.matched", snapshot.matchedRecords.count), tint: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    probeStatChip(lf("probe.stats.enabled", snapshot.totalEnabledInStore), tint: palette.inkSecondary, bg: palette.surfaceSubtle)
                    probeStatChip(lf("probe.stats.injected", snapshot.effectiveInjectionCount), tint: palette.accentAi, bg: palette.accentAiSoft)
                }

                if snapshot.matchedRecords.isEmpty {
                    if snapshot.effectiveInjectionCount > 0 {
                        Text(lf("probe.fallback.notice", snapshot.effectiveInjectionCount))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    } else {
                        probeEmptyState
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(snapshot.matchedRecords) { probeMatchRow($0) }
                        }
                    }
                    .frame(maxHeight: 168)
                }
            } else {
                probeEmptyState
            }
        }
        .padding(PlumeMetrics.space4)
        .frame(width: 440)
        .background(palette.surfaceCard)
        .environment(\.plumePalette, palette)
    }

    private func probeStatChip(_ text: String, tint: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .monospacedDigit()
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }

    private func probeMatchRow(_ record: GlossarySyncRecordSnapshot) -> some View {
        HStack(spacing: 8) {
            Text(record.sourceTerm)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))

            Image(systemName: "arrow.right")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)

            if record.effectivePreserveOriginal {
                Text(l("probe.badge.preserve"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentPrimarySoft))
            } else {
                Text(record.targetTerm)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)
            if !record.note.isEmpty {
                Text(record.note).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.6)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.8))
    }

    private var probeEmptyState: some View {
        VStack(spacing: 4) {
            Text(l("probe.empty.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            Text(l("probe.empty.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }

    // MARK: - Sync & Probe Actions

    private func triggerManualSync(pushMergedToDaemon: Bool) {
        syncTask?.cancel()
        syncTask = Task { @MainActor in
            await performSync(pushMergedToDaemon: pushMergedToDaemon, announceFeedback: true)
        }
    }

    private func triggerPushToDaemon() {
        syncTask?.cancel()
        syncTask = Task { @MainActor in await performPushOnly() }
    }

    @MainActor
    private func performSync(pushMergedToDaemon: Bool, announceFeedback: Bool) async {
        guard let store, store.isConnected else {
            syncState = .offlineLocalOnly
            lastSyncedFingerprint = glossaryStore.glossaryFingerprint
            if announceFeedback { onSyncFeedback?(l("sync.error.daemon_offline")) }
            return
        }

        syncState = .syncing
        do {
            let remote = try await store.client.listTranslationGlossary()
            try Task.checkCancellation()

            let outcome = TranslationGlossarySyncEngine.merge(
                local: glossaryStore.entries,
                daemon: remote.entries.map(Self.toSyncSnapshot)
            )
            if outcome.addedFromDaemon > 0 || outcome.updated > 0 {
                applyMergedEntriesToLocalStore(outcome.mergedEntries)
            }

            let shouldPush = pushMergedToDaemon
                || (!remote.isDemoSeeded && outcome.pushedFromLocal > 0 && !isDemoMode)

            if shouldPush {
                let items = glossaryStore.entries.map { DaemonTranslationGlossaryUpsertItem(entry: $0) }
                let synced = try await store.client.syncReplaceTranslationGlossary(entries: items)
                try Task.checkCancellation()
                syncState = .synced(daemonCount: synced.syncedCount, enabledCount: synced.enabledCount, isDemoSeeded: false, syncedAt: Date())
                lastSyncedFingerprint = glossaryStore.glossaryFingerprint
                if announceFeedback {
                    onSyncFeedback?(lf("sync.feedback.merged", outcome.addedFromDaemon, outcome.updated, synced.syncedCount))
                }
            } else {
                syncState = .synced(daemonCount: remote.entries.count, enabledCount: remote.enabledCount, isDemoSeeded: remote.isDemoSeeded, syncedAt: Date())
                lastSyncedFingerprint = glossaryStore.glossaryFingerprint
                if announceFeedback {
                    onSyncFeedback?(lf("sync.feedback.merged", outcome.addedFromDaemon, outcome.updated, glossaryStore.entries.count))
                }
            }
        } catch is CancellationError {
            return
        } catch {
            syncState = .error(error.localizedDescription)
        }
    }

    @MainActor
    private func performPushOnly() async {
        guard let store, store.isConnected else {
            syncState = .offlineLocalOnly
            onSyncFeedback?(l("sync.error.daemon_offline"))
            return
        }
        syncState = .syncing
        do {
            let items = glossaryStore.entries.map { DaemonTranslationGlossaryUpsertItem(entry: $0) }
            let synced = try await store.client.syncReplaceTranslationGlossary(entries: items)
            try Task.checkCancellation()
            syncState = .synced(daemonCount: synced.syncedCount, enabledCount: synced.enabledCount, isDemoSeeded: false, syncedAt: Date())
            lastSyncedFingerprint = glossaryStore.glossaryFingerprint
            onSyncFeedback?(lf("sync.feedback.pushed", synced.syncedCount))
        } catch is CancellationError {
            return
        } catch {
            syncState = .error(error.localizedDescription)
        }
    }

    @MainActor
    private func applyMergedEntriesToLocalStore(_ merged: [TranslationGlossaryEntry]) {
        for entry in merged {
            let norm = TranslationGlossarySyncEngine.normalizeTerm(entry.source)
            guard !norm.isEmpty else { continue }
            if let existing = glossaryStore.entries.first(where: { TranslationGlossarySyncEngine.normalizeTerm($0.source) == norm }) {
                glossaryStore.updateEntry(id: existing.id, source: entry.source, target: entry.target, preserveOriginal: entry.effectivePreserveOriginal, note: entry.note)
                if existing.isEnabled != entry.isEnabled { glossaryStore.toggleEntry(id: existing.id) }
            } else {
                let added = glossaryStore.addEntry(source: entry.source, target: entry.target, preserveOriginal: entry.effectivePreserveOriginal, note: entry.note)
                if added, !entry.isEnabled, let inserted = glossaryStore.entries.first(where: { TranslationGlossarySyncEngine.normalizeTerm($0.source) == norm }) {
                    glossaryStore.toggleEntry(id: inserted.id)
                }
            }
        }
    }

    private func openProbePopover() {
        if probeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if activeMessageContext != nil { populateProbeFromActiveEmail() }
            else { probeText = l("probe.sample_text") }
        }
        showProbePopover = true
        runMatchProbe()
    }

    private func populateProbeFromActiveEmail() {
        guard let ctx = activeMessageContext else { return }
        probeText = [ctx.subject, ctx.bodyExcerpt]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    private func runMatchProbe() {
        let queryText = probeText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !queryText.isEmpty else { return }
        probeTask?.cancel()
        probeError = nil

        guard let store, store.isConnected else {
            probeSnapshot = TranslationGlossarySyncEngine.localMatchPreview(text: queryText, entries: glossaryStore.entries, isDemoSeeded: isDemoMode)
            return
        }

        probeTask = Task { @MainActor in
            isProbing = true
            defer { isProbing = false }
            do {
                let res = try await store.client.previewTranslationGlossaryMatches(text: queryText)
                try Task.checkCancellation()
                probeSnapshot = GlossaryMatchPreviewSnapshot(
                    matchedRecords: res.matchedEntries.map(Self.toSyncSnapshot),
                    totalEnabledInStore: res.totalEnabledInStore,
                    effectiveInjectionCount: res.effectiveInjectionCount,
                    isFromDaemon: true,
                    isDemoSeeded: res.isDemoSeeded
                )
            } catch is CancellationError {
                return
            } catch {
                probeError = error.localizedDescription
                probeSnapshot = TranslationGlossarySyncEngine.localMatchPreview(text: queryText, entries: glossaryStore.entries, isDemoSeeded: isDemoMode)
            }
        }
    }

    // MARK: - Portable CSV / TSV Actions

    private func importCsvOrTsvFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.commaSeparatedText, .tabSeparatedText, .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let parsed = TranslationGlossarySyncEngine.parseCsvOrTsv(try String(contentsOf: url, encoding: .utf8))
            guard !parsed.entries.isEmpty else {
                onSyncFeedback?(l("sync.error.csv_empty"))
                return
            }
            applyMergedEntriesToLocalStore(parsed.entries)
            onSyncFeedback?(lf("sync.feedback.csv_imported", parsed.entries.count, parsed.detectedDelimiter, parsed.skippedRows))
            if isDaemonConnected && !isDemoMode { triggerPushToDaemon() }
        } catch {
            onSyncFeedback?(lf("sync.error.io_failed", error.localizedDescription))
        }
    }

    private func exportCsvFile() {
        let csv = TranslationGlossarySyncEngine.exportCsv(entries: glossaryStore.entries)
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "plume-glossary.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(csv.utf8).write(to: url, options: .atomic)
            onSyncFeedback?(lf("sync.feedback.csv_exported", glossaryStore.entries.count, url.lastPathComponent))
        } catch {
            onSyncFeedback?(lf("sync.error.io_failed", error.localizedDescription))
        }
    }

    private func copyCsvToClipboard() {
        let csv = TranslationGlossarySyncEngine.exportCsv(entries: glossaryStore.entries)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(csv, forType: .string)
        onSyncFeedback?(lf("sync.feedback.csv_copied", glossaryStore.entries.count))
    }

    private static func toSyncSnapshot(_ record: DaemonTranslationGlossaryRecord) -> GlossarySyncRecordSnapshot {
        GlossarySyncRecordSnapshot(
            id: record.id,
            sourceTerm: record.sourceTerm,
            targetTerm: record.targetTerm,
            preserveOriginal: record.preserveOriginal,
            note: record.note,
            domain: record.domain,
            isEnabled: record.isEnabled,
            updatedAtTs: record.updatedAtTs
        )
    }
}
