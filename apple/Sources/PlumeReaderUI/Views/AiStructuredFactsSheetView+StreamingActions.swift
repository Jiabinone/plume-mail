import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

extension AiStructuredFactsSheetView {
    private struct HighPriorityTaskTarget {
        let id: String
        let title: String
        let dueHint: String?
        let dueDate: Date?
    }

    func sl(_ key: String) -> String {
        AiStructuredFactsStreamL10n.string(key, localeCode: localeCode)
    }

    func slf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: sl(key),
            locale: Locale(identifier: AiStructuredFactsStreamL10n.resolvedLocaleCode(from: localeCode)),
            arguments: args
        )
    }

    // MARK: - Live Streaming & Reasoning Banner

    @ViewBuilder
    var streamingBannerSection: some View {
        if let liveState = controller.liveState(for: messageId) {
            AiStructuredFactsStreamBannerView(
                liveState: liveState,
                localeCode: localeCode,
                compact: false
            ) {
                controller.cancelExtraction(for: messageId, using: store.client)
            }
        } else if isLoading {
            AiStructuredFactsStreamBannerView(
                liveState: AiStructuredFactsLiveState(isStreaming: true),
                localeCode: localeCode,
                compact: false
            ) {
                controller.cancelExtraction(for: messageId, using: store.client)
            }
        }
    }

    // MARK: - Action Workbench Toolbar

    @ViewBuilder
    func streamingActionToolbar(report: AiStructuredFactsReport) -> some View {
        if !report.isEmpty {
            let allTargets = highPriorityTaskTargets(from: report)
            let pendingTargets = allTargets.filter { !addedTaskItemIds.contains($0.id) }
            let allAdded = !allTargets.isEmpty && pendingTargets.isEmpty

            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.horizontal.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(sl("facts.stream.actions.title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                }

                Spacer(minLength: PlumeMetrics.space2)

                if let batchAddedCount, batchAddedCount > 0 {
                    Text(slf("facts.stream.actions.batch_toast", Int64(batchAddedCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                        .fixedSize()
                }

                PlumeSubtlePillButton(
                    title: batchButtonTitle(allTargetsCount: allTargets.count, pendingCount: pendingTargets.count, allAdded: allAdded),
                    systemImage: allAdded ? "checkmark.circle.fill" : "checklist",
                    prominentTint: allAdded ? palette.accentSuccess : (pendingTargets.isEmpty ? nil : palette.accentWarning),
                    horizontalPadding: 10,
                    isDisabled: pendingTargets.isEmpty || isLoading
                ) {
                    batchAddHighPriorityTasks(pendingTargets)
                }

                replyConfirmationMenu(report: report)
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space2)
            .background(palette.canvasList.opacity(0.45))
        }
    }

    private func replyConfirmationMenu(report: AiStructuredFactsReport) -> some View {
        Menu {
            Button {
                handoffConfirmationReply(report: report, bilingual: true)
            } label: {
                Label(sl("facts.stream.actions.reply_bilingual"), systemImage: "globe")
            }

            Button {
                handoffConfirmationReply(report: report, bilingual: false)
            } label: {
                Label(sl("facts.stream.actions.reply_localized"), systemImage: "text.bubble")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrowshape.turn.up.left.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(sl("facts.stream.actions.reply_menu"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .opacity(0.85)
            }
            .foregroundStyle(palette.inkOnAccent)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(isLoading)
    }

    // MARK: - Actions

    private func highPriorityTaskTargets(from report: AiStructuredFactsReport) -> [HighPriorityTaskTarget] {
        var targets: [HighPriorityTaskTarget] = []

        for deadline in report.deadlines where deadline.urgency == .high {
            let parsedDate = AiStructuredFactsEngine.parseDeadlineDate(
                isoHint: deadline.isoDateHint,
                dateText: deadline.dateText
            )
            targets.append(HighPriorityTaskTarget(
                id: deadline.id,
                title: deadline.title,
                dueHint: deadline.dateText,
                dueDate: parsedDate
            ))
        }

        for commitment in report.commitments where commitment.status == .atRisk {
            targets.append(HighPriorityTaskTarget(
                id: commitment.id,
                title: "\(commitment.owner): \(commitment.summary)",
                dueHint: commitment.dueHint,
                dueDate: commitment.dueHint.map {
                    AiStructuredFactsEngine.parseDeadlineDate(isoHint: nil, dateText: $0)
                }
            ))
        }

        for clause in report.contractClauses where clause.severity == .high {
            targets.append(HighPriorityTaskTarget(
                id: clause.id,
                title: "[\(clause.clauseType.localizedTitle(localeCode: localeCode))] \(clause.title)",
                dueHint: nil,
                dueDate: nil
            ))
        }

        return targets
    }

    private func batchButtonTitle(allTargetsCount: Int, pendingCount: Int, allAdded: Bool) -> String {
        if allTargetsCount == 0 {
            return sl("facts.stream.actions.batch_tasks_empty")
        }
        if allAdded {
            return sl("facts.stream.actions.batch_tasks_done")
        }
        return slf("facts.stream.actions.batch_tasks", Int64(pendingCount))
    }

    private func batchAddHighPriorityTasks(_ targets: [HighPriorityTaskTarget]) {
        guard !targets.isEmpty else { return }
        var addedNow = 0
        for target in targets where !addedTaskItemIds.contains(target.id) {
            onAddActionTask(target.title, target.dueHint, target.dueDate)
            addedTaskItemIds.insert(target.id)
            addedNow += 1
        }
        guard addedNow > 0 else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            batchAddedCount = addedNow
        }
        store.showActionToast(slf("facts.stream.actions.batch_toast", Int64(addedNow)))
    }

    private func handoffConfirmationReply(report: AiStructuredFactsReport, bilingual: Bool) {
        let draft = AiStructuredFactsStreamParser.buildConfirmationReplyDraft(
            detail: detail,
            report: report,
            bilingual: bilingual,
            localeCode: localeCode
        )
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty
            ? (store.accounts.first?.id ?? "")
            : store.composeState.accountId
        store.composeState.accountId = acctId
        store.composeState.to = draft.to
        store.composeState.subject = draft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: draft.body,
            signature: store.signatureForAccount(id: acctId, context: .reply)
        )
        store.composeState.inReplyTo = detail.summary.id
        openWindow(id: "compose")
        store.onRestoreComposeWindow?()
        store.showActionToast(sl("facts.stream.actions.reply_toast"))
        dismiss()
    }
}
