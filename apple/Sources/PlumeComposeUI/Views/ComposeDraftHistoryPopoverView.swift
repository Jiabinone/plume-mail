import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct ComposeDraftHistoryButton: View {
    @Bindable package var store: AppStore
    package let onRestored: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showPopover: Bool = false
    @State private var historyStore: DraftVersionHistoryStore
    @State private var trackedDraftKey: String = ""
    @State private var trackedSessionId: UUID? = nil
    @State private var lastAutoBaseline: String = ""
    @State private var lastAutoSavedAt: Date = Date()

    package init(store: AppStore, onRestored: @escaping () -> Void) {
        self.store = store
        self.onRestored = onRestored
        let demoActive = store.isDemoMode || CommandLine.arguments.contains("--demo")
        _historyStore = State(initialValue: DraftVersionHistoryStore(isDemoMode: demoActive))
    }

    private var isDemoActive: Bool { store.isDemoMode || CommandLine.arguments.contains("--demo") }
    private var localeCode: String { store.effectiveLocaleCode }

    private var currentDraftKey: String {
        DraftVersionHistoryHelpers.draftKey(
            accountId: store.composeState.accountId,
            replyMessageId: store.composeState.inReplyTo,
            draftUid: store.composeState.draftUid,
            sessionId: store.composeState.sessionId
        )
    }

    private var snapshotCount: Int { historyStore.snapshots(for: currentDraftKey).count }

    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let helpText = DraftVersionHistoryL10n.string("history.toolbar.help", localeCode: localeCode)
        let isActive = showPopover

        Button {
            if isDemoActive {
                historyStore.seedDemoSnapshotsIfNeeded(draftKey: currentDraftKey, localeCode: localeCode)
            }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showPopover.toggle() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 12, weight: .medium))
                if snapshotCount > 0 {
                    Text("\(snapshotCount)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 0.5)
                        .background(Capsule().fill(palette.accentPrimary.opacity(palette.isDark ? 0.22 : 0.14)))
                }
            }
            .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, snapshotCount > 0 ? 7 : 8)
            .padding(.vertical, 6)
            .background(pillShape.fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(
                pillShape.strokeBorder(
                    isActive ? palette.accentPrimary.opacity(0.32) : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(helpText)
        .accessibilityLabel(DraftVersionHistoryL10n.string("history.toolbar.accessibility", localeCode: localeCode))
        .onAppear { syncTrackingState(forceReset: true) }
        .onChange(of: store.composeState.sessionId) { _, _ in syncTrackingState(forceReset: true) }
        .onChange(of: store.composeState.draftUid) { _, _ in migrateDraftKeyIfNeeded() }
        .onChange(of: store.composeState.accountId) { _, _ in migrateDraftKeyIfNeeded() }
        .task(id: store.composeState.sessionId) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                if Task.isCancelled { break }
                recordAutoCheckpointIfNeeded()
            }
        }
        .popover(isPresented: $showPopover, arrowEdge: .top) {
            ComposeDraftHistoryPopoverView(
                store: store,
                historyStore: historyStore,
                draftKey: currentDraftKey,
                isDemoActive: isDemoActive,
                onRestored: {
                    lastAutoBaseline = combinedDraftText
                    lastAutoSavedAt = Date()
                    onRestored()
                }
            )
        }
    }

    private var combinedDraftText: String { store.composeState.subject + "\n" + store.composeState.body }

    private func syncTrackingState(forceReset: Bool) {
        historyStore.syncDemoMode(isDemoActive)
        let session = store.composeState.sessionId
        if forceReset || trackedSessionId != session {
            trackedSessionId = session
            trackedDraftKey = currentDraftKey
            lastAutoBaseline = combinedDraftText
            lastAutoSavedAt = Date()
        }
    }

    private func migrateDraftKeyIfNeeded() {
        let newKey = currentDraftKey
        guard trackedSessionId == store.composeState.sessionId,
              !trackedDraftKey.isEmpty,
              trackedDraftKey != newKey else { return }
        historyStore.migrateDraftKey(from: trackedDraftKey, to: newKey)
        trackedDraftKey = newKey
    }

    private func recordAutoCheckpointIfNeeded() {
        let subject = store.composeState.subject
        let body = store.composeState.body
        let hasContent = !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasContent else { return }

        let current = combinedDraftText
        let commonPrefixLen = current.commonPrefix(with: lastAutoBaseline).count
        let deltaChars = max(current.count, lastAutoBaseline.count) - commonPrefixLen
        guard deltaChars >= 15, Date().timeIntervalSince(lastAutoSavedAt) >= 45 else { return }

        if historyStore.saveSnapshot(draftKey: currentDraftKey, subject: subject, body: body, source: .auto) != nil {
            lastAutoBaseline = current
            lastAutoSavedAt = Date()
        }
    }
}

struct ComposeDraftHistoryPopoverView: View {
    private enum InspectorMode: String, CaseIterable, Identifiable {
        case inlineDiff, snapshotBody
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    @Bindable var historyStore: DraftVersionHistoryStore
    let draftKey: String
    let isDemoActive: Bool
    let onRestored: () -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var selectedSnapshotId: UUID? = nil
    @State var showAiEvolutionSheet: Bool = false
    @State private var inspectorMode: InspectorMode = .inlineDiff
    @State private var checkpointNote: String = ""
    @State private var showSavedFeedback: Bool = false
    @State private var showRestoredFeedback: Bool = false
    @State private var feedbackTask: Task<Void, Never>? = nil

    var localeCode: String { store.effectiveLocaleCode }
    private func l(_ key: String) -> String { DraftVersionHistoryL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(format: l(key), locale: locale, arguments: args)
    }

    private var snapshots: [DraftSnapshot] { historyStore.snapshots(for: draftKey) }

    var selectedSnapshot: DraftSnapshot? {
        if let selectedSnapshotId, let matched = snapshots.first(where: { $0.id == selectedSnapshotId }) {
            return matched
        }
        return snapshots.first
    }

    private var canSaveCurrentDraft: Bool {
        !store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var currentDiff: DraftDiffResult? {
        guard let selected = selectedSnapshot else { return nil }
        return DraftDiffEngine.diff(old: selected.body, new: store.composeState.body)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerSection
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            if snapshots.isEmpty {
                emptyStateView
            } else {
                HStack(spacing: 0) {
                    timelineRail
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    inspectorPane
                }
            }
        }
        .frame(width: 540, height: 400)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
        .onAppear {
            if isDemoActive {
                historyStore.seedDemoSnapshotsIfNeeded(draftKey: draftKey, localeCode: localeCode)
            }
            if selectedSnapshotId == nil {
                selectedSnapshotId = snapshots.first?.id
            }
        }
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
        }
        .sheet(isPresented: $showAiEvolutionSheet) {
            if let snapshot = selectedSnapshot {
                ComposeDraftAiEvolutionSheetView(
                    store: store,
                    historyStore: historyStore,
                    draftKey: draftKey,
                    snapshot: snapshot,
                    isDemoActive: isDemoActive,
                    onApplySynthesis: { subject, body in
                        applyEvolutionSynthesis(subject: subject, body: body)
                    }
                )
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(l("history.popover.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                if !snapshots.isEmpty {
                    Text(lf("history.popover.count_fmt", Int64(snapshots.count)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }
                Spacer(minLength: 0)
                if showSavedFeedback {
                    Label(l("history.popover.saved_feedback"), systemImage: "checkmark.circle.fill")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentSuccess)
                        .transition(.opacity)
                }
                aiEvolutionHeaderButton
            }

            HStack(spacing: PlumeMetrics.space2) {
                TextField(l("history.popover.label_placeholder"), text: $checkpointNote)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .onSubmit { saveManualCheckpoint() }

                Button { saveManualCheckpoint() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle.fill").font(.system(size: 11, weight: .semibold))
                        Text(l("history.popover.save_checkpoint")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentPrimary.opacity(0.32), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(!canSaveCurrentDraft)
                .opacity(canSaveCurrentDraft ? 1 : 0.45)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3 + 2)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var timelineRail: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 5) {
                ForEach(snapshots) { snap in
                    let isSelected = snap.id == selectedSnapshot?.id
                    let delta = DraftDiffEngine.diff(old: snap.body, new: store.composeState.body).stats
                    timelineRow(snap, isSelected: isSelected, delta: delta)
                }
            }
            .padding(PlumeMetrics.space2)
        }
        .frame(width: 202)
        .background(palette.canvasList.opacity(palette.isDark ? 0.35 : 0.55))
    }

    private func timelineRow(_ snapshot: DraftSnapshot, isSelected: Bool, delta: DraftDiffStats) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let date = Date(timeIntervalSince1970: TimeInterval(snapshot.createdAtTs))
        let relTime = PlumeRelativeTimeFormatter.string(for: date, localeCode: localeCode)

        return Button {
            PlumeMotion.perform(PlumeMotion.keyboard, reduceMotion: reduceMotion) {
                selectedSnapshotId = snapshot.id
                showRestoredFeedback = false
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    sourceBadge(snapshot.source)
                    Spacer(minLength: 2)
                    Text(relTime)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
                if let label = snapshot.label, !label.isEmpty {
                    Text(label)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
                Text(snapshot.previewSnippet(maxLength: 54))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(lf("history.stats.words_fmt", Int64(snapshot.wordCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    Spacer(minLength: 0)
                    if delta.addedWords > 0 {
                        Text(lf("history.stats.added_fmt", Int64(delta.addedWords)))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentSuccess)
                    }
                    if delta.removedWords > 0 {
                        Text(lf("history.stats.removed_fmt", Int64(delta.removedWords)))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentDanger)
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
            .overlay(shape.strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private func sourceBadge(_ source: DraftSnapshotSource) -> some View {
        let (title, fg, bg): (String, Color, Color) = {
            switch source {
            case .manual: return (l("history.source.manual"), palette.accentPrimary, palette.accentPrimarySoft)
            case .auto: return (l("history.source.auto"), palette.inkSecondary, palette.surfaceSubtle)
            case .beforeRestore: return (l("history.source.before_restore"), palette.accentWarning, palette.accentWarningSoft)
            }
        }()
        return Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
    }

    private var inspectorPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let selected = selectedSnapshot {
                inspectorTopBar(selected)
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                if selected.subject != store.composeState.subject {
                    subjectComparisonStrip(snapshotSubject: selected.subject)
                    Rectangle().fill(palette.borderSubtle).frame(height: 1)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        if inspectorMode == .inlineDiff, let diff = currentDiff {
                            inlineDiffContent(diff)
                        } else {
                            snapshotBodyContent(selected)
                        }
                    }
                    .padding(PlumeMetrics.space3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                inspectorFooterBar(selected)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func inspectorTopBar(_ selected: DraftSnapshot) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Picker("", selection: $inspectorMode) {
                Text(l("history.mode.diff")).tag(InspectorMode.inlineDiff)
                Text(l("history.mode.snapshot")).tag(InspectorMode.snapshotBody)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 162)

            Spacer(minLength: 4)

            if let diff = currentDiff {
                if !diff.stats.hasChanges && selected.subject == store.composeState.subject {
                    Text(l("history.diff.no_changes"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceSubtle))
                } else {
                    HStack(spacing: 4) {
                        if diff.stats.addedWords > 0 {
                            Text(lf("history.stats.added_fmt", Int64(diff.stats.addedWords))).foregroundStyle(palette.accentSuccess)
                        }
                        if diff.stats.removedWords > 0 {
                            Text(lf("history.stats.removed_fmt", Int64(diff.stats.removedWords))).foregroundStyle(palette.accentDanger)
                        }
                    }
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
    }

    private func subjectComparisonStrip(snapshotSubject: String) -> some View {
        let currentSubject = store.composeState.subject
        let oldDisplay = snapshotSubject.isEmpty ? l("history.diff.empty_subject") : snapshotSubject
        let newDisplay = currentSubject.isEmpty ? l("history.diff.empty_subject") : currentSubject

        return VStack(alignment: .leading, spacing: 3) {
            Text(l("history.diff.subject_changed"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            if inspectorMode == .inlineDiff {
                Text(oldDisplay)
                    .plumeFont(PlumeTypography.caption)
                    .strikethrough(true, color: palette.accentDanger)
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(1)
                Text(newDisplay)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
                    .lineLimit(1)
            } else {
                Text(oldDisplay)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surfaceSubtle)
    }

    private func inlineDiffContent(_ diff: DraftDiffResult) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(l("history.diff.vs_current"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                if diff.usedFallback {
                    Text(l("history.diff.fallback_note"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.accentWarning)
                }
            }
            if diff.segments.isEmpty {
                Text(l("history.diff.empty_body")).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkTertiary)
            } else {
                Text(buildDiffAttributedString(diff.segments))
                    .plumeFont(PlumeTypography.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func snapshotBodyContent(_ snapshot: DraftSnapshot) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            if !snapshot.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(snapshot.subject).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
            }
            if snapshot.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(l("history.diff.empty_body")).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkTertiary)
            } else {
                Text(snapshot.body).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
            }
        }
    }

    private func inspectorFooterBar(_ selected: DraftSnapshot) -> some View {
        let isIdenticalToCurrent = selected.subject == store.composeState.subject && selected.body == store.composeState.body
        return HStack(spacing: PlumeMetrics.space2) {
            Button { deleteSelectedSnapshot(selected) } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.accentDanger)
                    .padding(6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .help(l("history.action.delete_help"))
            .accessibilityLabel(l("history.action.delete_help"))

            if snapshots.count > 1 {
                Button(l("history.action.clear_all")) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        historyStore.clearSnapshots(for: draftKey)
                        selectedSnapshotId = nil
                    }
                }
                .buttonStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
            }

            Spacer(minLength: 4)

            if showRestoredFeedback {
                Text(l("history.action.restored_feedback"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
                    .transition(.opacity)
            }

            Button { restoreSelectedSnapshot(selected) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.uturn.backward.circle.fill").font(.system(size: 12, weight: .semibold))
                    Text(l("history.action.restore")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(isIdenticalToCurrent ? palette.accentPrimary.opacity(0.4) : palette.accentPrimary)
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .disabled(isIdenticalToCurrent)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
    }

    private var emptyStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(minLength: 0)
            Image(systemName: "clock.arrow.circlepath").font(.system(size: 26, weight: .light)).foregroundStyle(palette.inkTertiary)
            Text(l("history.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("history.empty.hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 320)
            if isDemoActive {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        historyStore.seedDemoSnapshotsIfNeeded(draftKey: draftKey, localeCode: localeCode)
                        selectedSnapshotId = historyStore.snapshots(for: draftKey).first?.id
                    }
                } label: {
                    Text(l("history.empty.load_demo"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space4)
    }

    private func buildDiffAttributedString(_ segments: [DraftDiffSegment]) -> AttributedString {
        var result = AttributedString()
        for segment in segments {
            var part = AttributedString(segment.text)
            switch segment {
            case .unchanged:
                part.foregroundColor = palette.inkPrimary
            case .added:
                part.foregroundColor = palette.accentSuccess
                part.backgroundColor = palette.accentSuccessSoft
            case .removed:
                part.foregroundColor = palette.accentDanger
                part.backgroundColor = palette.accentDangerSoft
                part.strikethroughStyle = .single
            }
            result.append(part)
        }
        return result
    }

    private func saveManualCheckpoint() {
        guard canSaveCurrentDraft else { return }
        if let saved = historyStore.saveSnapshot(
            draftKey: draftKey, subject: store.composeState.subject, body: store.composeState.body,
            source: .manual, label: checkpointNote
        ) {
            checkpointNote = ""
            selectedSnapshotId = saved.id
            triggerTemporaryFeedback(saved: true)
        }
    }

    private func deleteSelectedSnapshot(_ snapshot: DraftSnapshot) {
        let currentIndex = snapshots.firstIndex(where: { $0.id == snapshot.id })
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            historyStore.deleteSnapshot(id: snapshot.id, draftKey: draftKey)
            let updated = historyStore.snapshots(for: draftKey)
            selectedSnapshotId = (currentIndex != nil && !updated.isEmpty) ? updated[min(currentIndex!, updated.count - 1)].id : updated.first?.id
        }
    }

    private func restoreSelectedSnapshot(_ snapshot: DraftSnapshot) {
        let restored = historyStore.restoreSnapshot(snapshot, currentSubject: store.composeState.subject, currentBody: store.composeState.body)
        store.composeState.subject = restored.subject
        store.composeState.body = restored.body
        if let preRestore = restored.preRestoreSnapshot { selectedSnapshotId = preRestore.id }
        onRestored()
        triggerTemporaryFeedback(saved: false)
    }

    func triggerTemporaryFeedback(saved: Bool) {
        feedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showSavedFeedback = saved
            showRestoredFeedback = !saved
        }
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showSavedFeedback = false
                showRestoredFeedback = false
            }
        }
    }
}
